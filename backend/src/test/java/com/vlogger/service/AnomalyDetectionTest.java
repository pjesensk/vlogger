package com.vlogger.service;

import com.influxdb.client.InfluxDBClient;
import com.influxdb.client.QueryApi;
import com.influxdb.query.FluxRecord;
import com.influxdb.query.FluxTable;
import com.vlogger.model.TripSummary;
import com.vlogger.testutil.InfluxTestHelper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

import java.time.Instant;
import java.util.ArrayList;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

/**
 * Unit tests for TelemetryQueryService anomaly detection logic.
 * Separated from TelemetryQueryServiceTest for code metrics compliance.
 */
@ExtendWith(MockitoExtension.class)
class AnomalyDetectionTest {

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

    private TripSummary buildSummaryWithPid(
            String pidCode, String metricName, double... values) {
        Instant start = Instant.parse("2026-01-01T10:00:00Z");
        Instant end = Instant.parse("2026-01-01T10:30:00Z");
        var session = new TelemetryQueryService.SessionTimeRange(start, end);

        List<FluxRecord> records = new ArrayList<>();
        for (int i = 0; i < values.length; i++) {
            FluxRecord r = InfluxTestHelper.createObdRecord(
                    "obd", pidCode, metricName, "",
                    values[i], start.plusSeconds(i * 60L), VEHICLE_ID);
            records.add(r);
        }

        FluxTable table = mock(FluxTable.class);
        when(table.getRecords()).thenReturn(records);
        when(queryApi.query(anyString(), eq(ORG))).thenReturn(List.of(table));

        return service.buildTripSummary(VEHICLE_ID, session);
    }

    @Test
    @DisplayName("should detect high coolant temperature anomaly")
    void detectsHighCoolantTemp() {
        TripSummary summary = buildSummaryWithPid("05", "Coolant Temp", 90, 95, 110);
        assertTrue(summary.anomalies().stream()
                .anyMatch(a -> a.contains("HIGH COOLANT TEMP")));
    }

    @Test
    @DisplayName("should not flag normal coolant temperature")
    void doesNotFlagNormalCoolant() {
        TripSummary summary = buildSummaryWithPid("05", "Coolant Temp", 80, 85, 90);
        assertTrue(summary.anomalies().stream()
                .noneMatch(a -> a.contains("HIGH COOLANT TEMP")));
    }

    @Test
    @DisplayName("should detect low voltage anomaly")
    void detectsLowVoltage() {
        TripSummary summary = buildSummaryWithPid("42", "Battery Voltage", 11.0, 12.5, 13.0);
        assertTrue(summary.anomalies().stream()
                .anyMatch(a -> a.contains("LOW VOLTAGE")));
    }

    @Test
    @DisplayName("should detect high RPM anomaly")
    void detectsHighRpm() {
        TripSummary summary = buildSummaryWithPid("0C", "RPM", 3000, 5000, 7500);
        assertTrue(summary.anomalies().stream()
                .anyMatch(a -> a.contains("HIGH RPM")));
    }

    @Test
    @DisplayName("should detect boost instability anomaly")
    void detectsBoostInstability() {
        // range > 150 AND avg < 50: values [10, 10, 10, 10, 200] → range=190, avg=48
        TripSummary summary = buildSummaryWithPid("0B", "Boost", 10, 10, 10, 10, 200);
        assertTrue(summary.anomalies().stream()
                .anyMatch(a -> a.contains("BOOST INSTABILITY")));
    }

    @Test
    @DisplayName("should detect high fuel consumption anomaly")
    void detectsHighFuelConsumption() {
        TripSummary summary = buildSummaryWithPid("2F", "Fuel Level", 80, 60, 40);
        assertTrue(summary.anomalies().stream()
                .anyMatch(a -> a.contains("HIGH FUEL CONSUMPTION")));
    }

    @Test
    @DisplayName("should detect check engine light anomaly")
    void detectsCheckEngineLight() {
        TripSummary summary = buildSummaryWithPid("01", "DTC Count", 2, 2, 2);
        assertTrue(summary.anomalies().stream()
                .anyMatch(a -> a.contains("CHECK ENGINE LIGHT")));
    }

    @Test
    @DisplayName("should not flag zero DTCs")
    void doesNotFlagZeroDtcs() {
        TripSummary summary = buildSummaryWithPid("01", "DTC Count", 0, 0, 0);
        assertTrue(summary.anomalies().stream()
                .noneMatch(a -> a.contains("CHECK ENGINE LIGHT")));
    }
}
