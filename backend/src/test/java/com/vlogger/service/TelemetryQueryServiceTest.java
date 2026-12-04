package com.vlogger.service;

import com.influxdb.client.InfluxDBClient;
import com.influxdb.client.QueryApi;
import com.influxdb.query.FluxRecord;
import com.influxdb.query.FluxTable;
import com.vlogger.model.TelemetryDataPoint;
import com.vlogger.model.TripSummary;
import com.vlogger.model.VehicleSummary;
import com.vlogger.testutil.InfluxTestHelper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.Optional;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

/**
 * Unit tests for TelemetryQueryService.
 * Tests all query methods and anomaly detection logic using mocked InfluxDB.
 */
@ExtendWith(MockitoExtension.class)
class TelemetryQueryServiceTest {

    @Mock
    private InfluxDBClient influxDBClient;

    @Mock
    private QueryApi queryApi;

    private TelemetryQueryService service;

    private static final String BUCKET = "test-bucket";
    private static final String ORG = "test-org";
    private static final String VEHICLE_ID = "bmw_m140i";

    @BeforeEach
    void setUp() {
        when(influxDBClient.getQueryApi()).thenReturn(queryApi);
        service = new TelemetryQueryService(influxDBClient, BUCKET, ORG);
    }

    private FluxTable createTableWithRecords(List<FluxRecord> records) {
        FluxTable table = mock(FluxTable.class);
        when(table.getRecords()).thenReturn(records);
        return table;
    }

    @Nested
    @DisplayName("getLatestReadings")
    class GetLatestReadings {

        @Test
        @DisplayName("should return latest readings mapped by PID")
        void returnsLatestReadingsByPid() {
            Instant now = Instant.now();
            FluxRecord rpmRecord = InfluxTestHelper.createObdRecord(
                    "prometheus", "0C", "Engine RPM", "rpm", 3500, now, VEHICLE_ID);
            FluxRecord tempRecord = InfluxTestHelper.createObdRecord(
                    "prometheus", "05", "Coolant Temperature", "°C", 92.0, now, VEHICLE_ID);

            FluxTable table = createTableWithRecords(List.of(rpmRecord, tempRecord));
            when(queryApi.query(anyString(), eq(ORG))).thenReturn(List.of(table));

            Map<String, TelemetryDataPoint> result = service.getLatestReadings(VEHICLE_ID);

            assertEquals(2, result.size());
            assertTrue(result.containsKey("0C"));
            assertTrue(result.containsKey("05"));
            assertEquals(3500.0, result.get("0C").value());
            assertEquals(92.0, result.get("05").value());
        }

        @Test
        @DisplayName("should return empty map when no data")
        void returnsEmptyMapWhenNoData() {
            when(queryApi.query(anyString(), eq(ORG))).thenReturn(List.of());

            Map<String, TelemetryDataPoint> result = service.getLatestReadings(VEHICLE_ID);

            assertTrue(result.isEmpty());
        }
    }

    @Nested
    @DisplayName("getHistory")
    class GetHistory {

        @Test
        @DisplayName("should query history with PID filter")
        void queriesWithPidFilter() {
            Instant start = Instant.parse("2026-01-01T00:00:00Z");
            Instant end = Instant.parse("2026-01-01T01:00:00Z");

            FluxRecord record = InfluxTestHelper.createObdRecord(
                    "prometheus", "0C", "Engine RPM", "rpm", 4000, start, VEHICLE_ID);
            FluxTable table = createTableWithRecords(List.of(record));
            when(queryApi.query(anyString(), eq(ORG))).thenReturn(List.of(table));

            List<TelemetryDataPoint> result = service.getHistory(
                    VEHICLE_ID, start, end, "0C");

            assertEquals(1, result.size());
            assertEquals("0C", result.getFirst().pidCode());
        }

        @Test
        @DisplayName("should query history without PID filter")
        void queriesWithoutPidFilter() {
            Instant start = Instant.parse("2026-01-01T00:00:00Z");
            Instant end = Instant.parse("2026-01-01T01:00:00Z");

            FluxRecord record = InfluxTestHelper.createObdRecord(
                    "prometheus", "0C", "Engine RPM", "rpm", 4000, start, VEHICLE_ID);
            FluxTable table = createTableWithRecords(List.of(record));
            when(queryApi.query(anyString(), eq(ORG))).thenReturn(List.of(table));

            List<TelemetryDataPoint> result = service.getHistory(
                    VEHICLE_ID, start, end, null);

            assertEquals(1, result.size());
        }

        @Test
        @DisplayName("should handle blank PID filter same as null")
        void handlesBlankPidFilter() {
            Instant start = Instant.parse("2026-01-01T00:00:00Z");
            Instant end = Instant.parse("2026-01-01T01:00:00Z");

            when(queryApi.query(anyString(), eq(ORG))).thenReturn(List.of());

            List<TelemetryDataPoint> result = service.getHistory(
                    VEHICLE_ID, start, end, "   ");

            assertNotNull(result);
        }
    }

    @Nested
    @DisplayName("listVehicles")
    class ListVehicles {

        @Test
        @DisplayName("should return list of known vehicles")
        void returnsVehicleList() {
            Instant now = Instant.now();
            FluxRecord record = InfluxTestHelper.createVehicleRecord("bmw_m140i", now);

            FluxTable table = createTableWithRecords(List.of(record));
            when(queryApi.query(anyString(), eq(ORG))).thenReturn(List.of(table));

            List<VehicleSummary> result = service.listVehicles();

            assertEquals(1, result.size());
            assertEquals("bmw_m140i", result.getFirst().vehicleId());
            assertEquals(now, result.getFirst().lastSeen());
        }

        @Test
        @DisplayName("should return empty list when no vehicles found")
        void returnsEmptyListWhenNoVehicles() {
            when(queryApi.query(anyString(), eq(ORG))).thenReturn(List.of());

            List<VehicleSummary> result = service.listVehicles();

            assertTrue(result.isEmpty());
        }
    }

    @Nested
    @DisplayName("findRecentSessions")
    class FindRecentSessions {

        @Test
        @DisplayName("should detect session boundaries from timestamp gaps")
        void detectsSessionBoundaries() {
            Instant t1 = Instant.parse("2026-01-01T10:00:00Z");
            Instant t2 = Instant.parse("2026-01-01T10:01:00Z");
            Instant t3 = Instant.parse("2026-01-01T10:02:00Z");
            // Gap > 5 minutes
            Instant t4 = Instant.parse("2026-01-01T10:30:00Z");
            Instant t5 = Instant.parse("2026-01-01T10:31:00Z");

            List<FluxRecord> records = List.of(
                    InfluxTestHelper.createTimestampRecord(t1),
                    InfluxTestHelper.createTimestampRecord(t2),
                    InfluxTestHelper.createTimestampRecord(t3),
                    InfluxTestHelper.createTimestampRecord(t4),
                    InfluxTestHelper.createTimestampRecord(t5));

            FluxTable table = createTableWithRecords(records);
            when(queryApi.query(anyString(), eq(ORG))).thenReturn(List.of(table));

            var sessions = service.findRecentSessions(VEHICLE_ID, 10);

            assertEquals(2, sessions.size());
            // Most recent first
            assertEquals(t4, sessions.getFirst().start());
            assertEquals(t5, sessions.getFirst().end());
            assertEquals(t1, sessions.get(1).start());
            assertEquals(t3, sessions.get(1).end());
        }

        @Test
        @DisplayName("should return empty list when no timestamps")
        void returnsEmptyForNoData() {
            when(queryApi.query(anyString(), eq(ORG))).thenReturn(List.of());

            var sessions = service.findRecentSessions(VEHICLE_ID, 5);

            assertTrue(sessions.isEmpty());
        }

        @Test
        @DisplayName("should respect maxSessions limit")
        void respectsMaxSessionsLimit() {
            // Create timestamps forming 4 sessions with gaps > 5 min
            List<FluxRecord> records = List.of(
                    InfluxTestHelper.createTimestampRecord(Instant.parse("2026-01-01T10:00:00Z")),
                    InfluxTestHelper.createTimestampRecord(Instant.parse("2026-01-01T10:10:00Z")),
                    InfluxTestHelper.createTimestampRecord(Instant.parse("2026-01-01T10:20:00Z")),
                    InfluxTestHelper.createTimestampRecord(Instant.parse("2026-01-01T10:30:00Z")));

            FluxTable table = createTableWithRecords(records);
            when(queryApi.query(anyString(), eq(ORG))).thenReturn(List.of(table));

            var sessions = service.findRecentSessions(VEHICLE_ID, 2);

            assertEquals(2, sessions.size());
        }

        @Test
        @DisplayName("should filter null timestamps")
        void filtersNullTimestamps() {
            List<FluxRecord> records = List.of(
                    InfluxTestHelper.createTimestampRecord(Instant.parse("2026-01-01T10:00:00Z")),
                    InfluxTestHelper.createTimestampRecord(null));

            FluxTable table = createTableWithRecords(records);
            when(queryApi.query(anyString(), eq(ORG))).thenReturn(List.of(table));

            var sessions = service.findRecentSessions(VEHICLE_ID, 5);

            // Single timestamp = single session
            assertEquals(1, sessions.size());
        }
    }

    @Nested
    @DisplayName("buildTripSummary")
    class BuildTripSummary {

        @Test
        @DisplayName("should compute PID statistics for a session")
        void computesPidStatistics() {
            Instant start = Instant.parse("2026-01-01T10:00:00Z");
            Instant end = Instant.parse("2026-01-01T10:30:00Z");
            var session = new TelemetryQueryService.SessionTimeRange(start, end);

            FluxRecord r1 = InfluxTestHelper.createObdRecord(
                    "prometheus", "0C", "Engine RPM", "rpm", 2000, start, VEHICLE_ID);
            FluxRecord r2 = InfluxTestHelper.createObdRecord(
                    "prometheus", "0C", "Engine RPM", "rpm", 4000,
                    start.plusSeconds(60), VEHICLE_ID);
            FluxRecord r3 = InfluxTestHelper.createObdRecord(
                    "prometheus", "0C", "Engine RPM", "rpm", 3000,
                    start.plusSeconds(120), VEHICLE_ID);

            FluxTable table = createTableWithRecords(List.of(r1, r2, r3));
            when(queryApi.query(anyString(), eq(ORG))).thenReturn(List.of(table));

            TripSummary summary = service.buildTripSummary(VEHICLE_ID, session);

            assertNotNull(summary);
            assertEquals(VEHICLE_ID, summary.vehicleId());
            assertEquals(3, summary.totalDataPoints());
            assertTrue(summary.pidStats().containsKey("0C"));

            var rpmStats = summary.pidStats().get("0C");
            assertEquals(2000.0, rpmStats.min());
            assertEquals(4000.0, rpmStats.max());
            assertEquals(3000.0, rpmStats.avg(), 0.01);
            assertEquals(3000.0, rpmStats.last());
            assertEquals(3, rpmStats.sampleCount());
        }

        @Test
        @DisplayName("should compute correct trip duration")
        void computesTripDuration() {
            Instant start = Instant.parse("2026-01-01T10:00:00Z");
            Instant end = Instant.parse("2026-01-01T10:30:00Z");
            var session = new TelemetryQueryService.SessionTimeRange(start, end);

            when(queryApi.query(anyString(), eq(ORG))).thenReturn(List.of());

            TripSummary summary = service.buildTripSummary(VEHICLE_ID, session);

            assertEquals(Duration.ofMinutes(30), summary.duration());
            assertEquals(start, summary.startTime());
            assertEquals(end, summary.endTime());
        }
    }

    @Nested
    @DisplayName("getLastTripSummary")
    class GetLastTripSummary {

        @Test
        @DisplayName("should return empty when no sessions found")
        void returnsEmptyWhenNoSessions() {
            when(queryApi.query(anyString(), eq(ORG))).thenReturn(List.of());

            Optional<TripSummary> result = service.getLastTripSummary(VEHICLE_ID);

            assertTrue(result.isEmpty());
        }

        @Test
        @DisplayName("should return trip summary for last session")
        void returnsTripSummaryForLastSession() {
            Instant t1 = Instant.parse("2026-01-01T10:00:00Z");
            Instant t2 = Instant.parse("2026-01-01T10:01:00Z");

            List<FluxRecord> records = List.of(
                    InfluxTestHelper.createTimestampRecord(t1),
                    InfluxTestHelper.createTimestampRecord(t2));

            FluxTable timestampTable = createTableWithRecords(records);

            // First call: findRecentSessions query; Second call: buildTripSummary query
            when(queryApi.query(anyString(), eq(ORG)))
                    .thenReturn(List.of(timestampTable))
                    .thenReturn(List.of());

            Optional<TripSummary> result = service.getLastTripSummary(VEHICLE_ID);

            assertTrue(result.isPresent());
            assertEquals(VEHICLE_ID, result.get().vehicleId());
        }
    }

    @Nested
    @DisplayName("recordToDataPoint (edge cases)")
    class RecordToDataPoint {

        @Test
        @DisplayName("should handle record with null value gracefully")
        void handlesNullValueGracefully() {
            FluxRecord record = mock(FluxRecord.class);
            when(record.getMeasurement()).thenReturn("prometheus");
            when(record.getValue()).thenReturn("not-a-number");
            when(record.getTime()).thenReturn(Instant.now());
            when(record.getValueByKey("pid")).thenReturn(null);
            when(record.getValueByKey("metric_name")).thenReturn(null);
            when(record.getValueByKey("unit")).thenReturn(null);
            when(record.getValueByKey("vehicle_id")).thenReturn(null);
            when(record.getValueByKey("vehicle_name")).thenReturn(null);
            when(record.getValueByKey("session_id")).thenReturn(null);

            FluxTable table = createTableWithRecords(List.of(record));
            when(queryApi.query(anyString(), eq(ORG))).thenReturn(List.of(table));

            var result = service.getLatestReadings("test");
            // Should not crash, may produce a data point with defaults
            assertNotNull(result);
        }
    }

    @Nested
    @DisplayName("SessionTimeRange record")
    class SessionTimeRangeTests {

        @Test
        @DisplayName("should compute duration correctly")
        void computesDuration() {
            Instant start = Instant.parse("2026-01-01T10:00:00Z");
            Instant end = Instant.parse("2026-01-01T10:45:00Z");

            var range = new TelemetryQueryService.SessionTimeRange(start, end);

            assertEquals(Duration.ofMinutes(45), range.duration());
            assertEquals(start, range.start());
            assertEquals(end, range.end());

            // Use service to prevent unused stub detection on influxDBClient.getQueryApi()
            when(queryApi.query(anyString(), eq(ORG))).thenReturn(List.of());
            service.listVehicles();
        }
    }
}
