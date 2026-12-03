package com.vlogger.model;

import com.influxdb.query.FluxRecord;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

/**
 * Unit tests for model records: TelemetryDataPoint, TripSummary, VehicleSummary.
 */
class ModelTest {

    @Nested
    @DisplayName("TelemetryDataPoint")
    class TelemetryDataPointTests {

        @Test
        @DisplayName("fromFluxRecord should map all fields correctly")
        void fromFluxRecordMapsAllFields() {
            Instant now = Instant.now();
            FluxRecord record = mock(FluxRecord.class);
            when(record.getTime()).thenReturn(now);
            when(record.getMeasurement()).thenReturn("coolant_temp");
            when(record.getValue()).thenReturn(92.5);
            when(record.getValueByKey("vehicle.id")).thenReturn("bmw_m140i");
            when(record.getValueByKey("vehicle.name")).thenReturn("BMW M140i");
            when(record.getValueByKey("session.id")).thenReturn("session_42");
            when(record.getValueByKey("pid.code")).thenReturn("05");
            when(record.getValueByKey("unit")).thenReturn("°C");

            TelemetryDataPoint dp = TelemetryDataPoint.fromFluxRecord(record);

            assertNotNull(dp);
            assertEquals(now, dp.timestamp());
            assertEquals("bmw_m140i", dp.vehicleId());
            assertEquals("BMW M140i", dp.vehicleName());
            assertEquals("session_42", dp.sessionId());
            assertEquals("05", dp.pidCode());
            assertEquals("coolant_temp", dp.metricName());
            assertEquals(92.5, dp.value());
            assertEquals("°C", dp.unit());
        }

        @Test
        @DisplayName("fromFluxRecord should use defaults when tags are null")
        void fromFluxRecordUsesDefaults() {
            FluxRecord record = mock(FluxRecord.class);
            when(record.getTime()).thenReturn(Instant.now());
            when(record.getMeasurement()).thenReturn(null);
            when(record.getValue()).thenReturn(null); // not a Number
            when(record.getValueByKey("vehicle.id")).thenReturn(null);
            when(record.getValueByKey("vehicle.name")).thenReturn(null);
            when(record.getValueByKey("session.id")).thenReturn(null);
            when(record.getValueByKey("pid.code")).thenReturn(null);
            when(record.getValueByKey("unit")).thenReturn(null);

            TelemetryDataPoint dp = TelemetryDataPoint.fromFluxRecord(record);

            assertNotNull(dp);
            assertEquals("unknown", dp.vehicleId());
            assertEquals("Unknown Vehicle", dp.vehicleName());
            assertEquals("", dp.sessionId());
            assertEquals("", dp.pidCode());
            assertEquals("", dp.metricName());
            assertEquals(0.0, dp.value());
            assertEquals("", dp.unit());
        }

        @Test
        @DisplayName("fromFluxRecord should handle non-Number value")
        void fromFluxRecordHandlesNonNumericValue() {
            FluxRecord record = mock(FluxRecord.class);
            when(record.getTime()).thenReturn(Instant.now());
            when(record.getMeasurement()).thenReturn("test");
            when(record.getValue()).thenReturn("string-value");
            when(record.getValueByKey("vehicle.id")).thenReturn("v1");
            when(record.getValueByKey("vehicle.name")).thenReturn("V1");
            when(record.getValueByKey("session.id")).thenReturn("s1");
            when(record.getValueByKey("pid.code")).thenReturn("0C");
            when(record.getValueByKey("unit")).thenReturn("rpm");

            TelemetryDataPoint dp = TelemetryDataPoint.fromFluxRecord(record);

            assertEquals(0.0, dp.value());
        }

        @Test
        @DisplayName("record accessors should work correctly")
        void recordAccessorsWork() {
            Instant now = Instant.now();
            TelemetryDataPoint dp = new TelemetryDataPoint(
                    now, "v1", "Vehicle 1", "s1", "0C", "RPM", 3500, "rpm");

            assertEquals(now, dp.timestamp());
            assertEquals("v1", dp.vehicleId());
            assertEquals("Vehicle 1", dp.vehicleName());
            assertEquals("s1", dp.sessionId());
            assertEquals("0C", dp.pidCode());
            assertEquals("RPM", dp.metricName());
            assertEquals(3500.0, dp.value());
            assertEquals("rpm", dp.unit());
        }
    }

    @Nested
    @DisplayName("TripSummary")
    class TripSummaryTests {

        @Test
        @DisplayName("record accessors should work correctly")
        void recordAccessorsWork() {
            Instant start = Instant.parse("2026-01-01T10:00:00Z");
            Instant end = Instant.parse("2026-01-01T10:30:00Z");
            Duration duration = Duration.ofMinutes(30);

            TripSummary.PidStatistics pidStats = new TripSummary.PidStatistics(
                    "0C", "RPM", "rpm", 1000, 5000, 3000, 2800, 50);

            TripSummary trip = new TripSummary(
                    "session_1", "bmw_m140i", start, end, duration,
                    150, Map.of("0C", pidStats), List.of("HIGH RPM"));

            assertEquals("session_1", trip.sessionId());
            assertEquals("bmw_m140i", trip.vehicleId());
            assertEquals(start, trip.startTime());
            assertEquals(end, trip.endTime());
            assertEquals(duration, trip.duration());
            assertEquals(150, trip.totalDataPoints());
            assertEquals(1, trip.pidStats().size());
            assertEquals(1, trip.anomalies().size());
            assertEquals("HIGH RPM", trip.anomalies().getFirst());
        }
    }

    @Nested
    @DisplayName("TripSummary.PidStatistics")
    class PidStatisticsTests {

        @Test
        @DisplayName("toSummaryString should format correctly")
        void toSummaryStringFormatsCorrectly() {
            TripSummary.PidStatistics stats = new TripSummary.PidStatistics(
                    "0C", "Engine RPM", "rpm", 800.0, 6500.0, 3200.5, 2800.0, 120);

            String summary = stats.toSummaryString();

            assertNotNull(summary);
            assertEquals(
                    "Engine RPM (0C): min=800.0, max=6500.0, avg=3200.5, last=2800.0 rpm (120 samples)",
                    summary);
        }

        @Test
        @DisplayName("record accessors should work correctly")
        void recordAccessorsWork() {
            TripSummary.PidStatistics stats = new TripSummary.PidStatistics(
                    "05", "Coolant Temp", "°C", 80.0, 105.0, 92.5, 90.0, 50);

            assertEquals("05", stats.pidCode());
            assertEquals("Coolant Temp", stats.metricName());
            assertEquals("°C", stats.unit());
            assertEquals(80.0, stats.min());
            assertEquals(105.0, stats.max());
            assertEquals(92.5, stats.avg());
            assertEquals(90.0, stats.last());
            assertEquals(50, stats.sampleCount());
        }
    }

    @Nested
    @DisplayName("VehicleSummary")
    class VehicleSummaryTests {

        @Test
        @DisplayName("record accessors should work correctly")
        void recordAccessorsWork() {
            Instant now = Instant.now();
            VehicleSummary vs = new VehicleSummary("lada_niva", now);

            assertEquals("lada_niva", vs.vehicleId());
            assertEquals(now, vs.lastSeen());
        }
    }
}
