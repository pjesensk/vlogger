package com.vlogger.ai.tools;

import com.influxdb.client.InfluxDBClient;
import com.influxdb.client.QueryApi;
import com.influxdb.query.FluxRecord;
import com.influxdb.query.FluxTable;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

import java.time.Instant;
import java.util.Collections;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.when;

/**
 * Unit tests for TelemetryTools — anomaly detection and tool methods.
 * <p>
 * Task: G.1e (deferred from F.11)
 * Verifies: FR-702 (detect anomalies in telemetry data)
 * Verifies: FR-706 (allow user to query vehicle data in natural language)
 */
@ExtendWith(MockitoExtension.class)
class TelemetryToolsTest {

    @Mock
    private InfluxDBClient influxDBClient;

    @Mock
    private QueryApi queryApi;

    private TelemetryTools telemetryTools;

    private static final String BUCKET = "telemetry";
    private static final String ORG = "vlogger";

    @BeforeEach
    void setUp() {
        when(influxDBClient.getQueryApi()).thenReturn(queryApi);
        telemetryTools = new TelemetryTools(influxDBClient, BUCKET, ORG);
    }

    // =========================================================================
    // listVehicles
    // =========================================================================

    @Nested
    @DisplayName("listVehicles")
    class ListVehiclesTests {

        @Test
        @DisplayName("returns vehicle names when data exists")
        void returnsVehicleNames() {
            FluxRecord record = createMockRecord("bmw_m140i", null, null);
            FluxTable table = createTable(List.of(record));
            when(queryApi.query(anyString(), eq(ORG))).thenReturn(List.of(table));

            String result = telemetryTools.listVehicles();

            assertThat(result).contains("bmw_m140i");
        }

        @Test
        @DisplayName("returns no vehicles message when empty")
        void returnsNoVehiclesMessage() {
            when(queryApi.query(anyString(), eq(ORG))).thenReturn(Collections.emptyList());

            String result = telemetryTools.listVehicles();

            assertThat(result).contains("No vehicles found");
        }
    }

    // =========================================================================
    // checkAnomalies
    // =========================================================================

    @Nested
    @DisplayName("checkAnomalies")
    class CheckAnomaliesTests {

        @Test
        @DisplayName("detects coolant temperature anomaly > 105°C")
        void detectsCoolantOverheating() {
            // Max values — coolant temp over threshold
            FluxRecord coolantRecord = createPidRecord("108.5", "05", "Coolant Temperature");
            FluxTable maxTable = createTable(List.of(coolantRecord));

            // Min values — normal
            FluxRecord voltageRecord = createPidRecord("13.2", "42", "Control Module Voltage");
            FluxTable minTable = createTable(List.of(voltageRecord));

            when(queryApi.query(anyString(), eq(ORG)))
                    .thenReturn(List.of(maxTable))  // first call = max
                    .thenReturn(List.of(minTable)); // second call = min

            String result = telemetryTools.checkAnomalies("bmw_m140i", 24);

            assertThat(result).contains("⚠️");
            assertThat(result).contains("Coolant temperature");
            assertThat(result).contains("108.5");
        }

        @Test
        @DisplayName("detects low battery voltage < 11.5V")
        void detectsLowVoltage() {
            // Max values — normal
            FluxRecord rpmRecord = createPidRecord("4500.0", "0C", "Engine RPM");
            FluxTable maxTable = createTable(List.of(rpmRecord));

            // Min values — voltage below threshold
            FluxRecord voltageRecord = createPidRecord("10.8", "42", "Control Module Voltage");
            FluxTable minTable = createTable(List.of(voltageRecord));

            when(queryApi.query(anyString(), eq(ORG)))
                    .thenReturn(List.of(maxTable))
                    .thenReturn(List.of(minTable));

            String result = telemetryTools.checkAnomalies("bmw_m140i", 24);

            assertThat(result).contains("⚠️");
            assertThat(result).contains("Battery voltage");
            assertThat(result).contains("10.8");
        }

        @Test
        @DisplayName("detects RPM over-rev > 7000")
        void detectsOverRev() {
            // Max values — RPM over threshold
            FluxRecord rpmRecord = createPidRecord("7500.0", "0C", "Engine RPM");
            FluxTable maxTable = createTable(List.of(rpmRecord));

            // Min values — normal
            FluxRecord voltageRecord = createPidRecord("13.8", "42", "Control Module Voltage");
            FluxTable minTable = createTable(List.of(voltageRecord));

            when(queryApi.query(anyString(), eq(ORG)))
                    .thenReturn(List.of(maxTable))
                    .thenReturn(List.of(minTable));

            String result = telemetryTools.checkAnomalies("bmw_m140i", 24);

            assertThat(result).contains("⚠️");
            assertThat(result).contains("RPM");
            assertThat(result).contains("7500");
        }

        @Test
        @DisplayName("reports no anomalies when all values normal")
        void reportsNoAnomalies() {
            // Max values — all normal
            FluxRecord coolantRecord = createPidRecord("92.0", "05", "Coolant Temperature");
            FluxRecord rpmRecord = createPidRecord("5500.0", "0C", "Engine RPM");
            FluxTable maxTable = createTable(List.of(coolantRecord, rpmRecord));

            // Min values — all normal
            FluxRecord voltageRecord = createPidRecord("13.5", "42", "Control Module Voltage");
            FluxTable minTable = createTable(List.of(voltageRecord));

            when(queryApi.query(anyString(), eq(ORG)))
                    .thenReturn(List.of(maxTable))
                    .thenReturn(List.of(minTable));

            String result = telemetryTools.checkAnomalies("bmw_m140i", 24);

            assertThat(result).contains("✅");
            assertThat(result).contains("No anomalies");
        }

        @Test
        @DisplayName("detects fuel trim, O2 and intake-pressure anomalies by PID with real profile names")
        void detectsIdleInstabilityByPid() {
            FluxTable maxTable = createTable(List.of(
                    createPidRecord("12.5", "07", "Long-Term Fuel Trim Bank 1"),
                    createPidRecord("18.0", "06", "Short-Term Fuel Trim Bank 1"),
                    createPidRecord("58.0", "0B", "Intake Manifold Pressure")));
            FluxTable minTable = createTable(List.of(
                    createPidRecord("0.1", "14", "O2 Sensor B1S1 Voltage"),
                    createPidRecord("480.0", "0C", "Engine RPM")));

            when(queryApi.query(anyString(), eq(ORG)))
                    .thenReturn(List.of(maxTable))
                    .thenReturn(List.of(minTable));

            String result = telemetryTools.checkAnomalies("chevrolet_lacetti", 24);

            assertThat(result).contains("Long-term fuel trim");
            assertThat(result).contains("Short-term fuel trim");
            assertThat(result).contains("Intake pressure");
            assertThat(result).contains("O2 sensor B1S1");
            assertThat(result).contains("Idle instability");
        }

        @Test
        @DisplayName("does not match on metric_name: a snake_case name without a PID is not a threshold")
        void ignoresMetricNameWithoutPid() {
            FluxTable maxTable = createTable(List.of(createMockRecord("7500.0", "engine_rpm", null)));
            FluxTable minTable = createTable(List.of(createMockRecord("13.5", "battery_voltage", null)));

            when(queryApi.query(anyString(), eq(ORG)))
                    .thenReturn(List.of(maxTable))
                    .thenReturn(List.of(minTable));

            String result = telemetryTools.checkAnomalies("bmw_m140i", 24);

            assertThat(result).contains("No anomalies");
        }

        @Test
        @DisplayName("reports no data when vehicle not found")
        void reportsNoData() {
            when(queryApi.query(anyString(), eq(ORG))).thenReturn(Collections.emptyList());

            String result = telemetryTools.checkAnomalies("unknown_car", 24);

            assertThat(result).contains("No data found");
        }
    }

    // =========================================================================
    // getLatestReadings
    // =========================================================================

    @Nested
    @DisplayName("getLatestReadings")
    class GetLatestReadingsTests {

        @Test
        @DisplayName("returns formatted readings for vehicle")
        void returnsFormattedReadings() {
            FluxRecord record = createFullRecord("Engine RPM", "0C", 3200.0, "rpm", Instant.now());
            FluxTable table = createTable(List.of(record));
            when(queryApi.query(anyString(), eq(ORG))).thenReturn(List.of(table));

            String result = telemetryTools.getLatestReadings("bmw_m140i");

            assertThat(result).contains("Latest readings for bmw_m140i");
        }

        @Test
        @DisplayName("reports no data when empty")
        void reportsNoDataWhenEmpty() {
            when(queryApi.query(anyString(), eq(ORG))).thenReturn(Collections.emptyList());

            String result = telemetryTools.getLatestReadings("bmw_m140i");

            assertThat(result).contains("No data found");
        }
    }

    // =========================================================================
    // getStatistics
    // =========================================================================

    @Nested
    @DisplayName("getStatistics")
    class GetStatisticsTests {

        @Test
        @DisplayName("returns formatted statistics table")
        void returnsFormattedStats() {
            FluxRecord record = createPidRecord("3200.0", "0C", "Engine RPM");
            FluxTable table = createTable(List.of(record));
            when(queryApi.query(anyString(), eq(ORG))).thenReturn(List.of(table));

            String result = telemetryTools.getStatistics("bmw_m140i", 24);

            assertThat(result).contains("Statistics for bmw_m140i");
            assertThat(result).contains("Engine RPM");
        }

        @Test
        @DisplayName("reports no data when vehicle has no readings")
        void reportsNoDataForMissingVehicle() {
            when(queryApi.query(anyString(), eq(ORG))).thenReturn(Collections.emptyList());

            String result = telemetryTools.getStatistics("unknown", 24);

            assertThat(result).contains("No data found");
        }
    }

    // =========================================================================
    // findSessions
    // =========================================================================

    @Nested
    @DisplayName("findSessions")
    class FindSessionsTests {

        @Test
        @DisplayName("reports no sessions when no data")
        void reportsNoSessions() {
            when(queryApi.query(anyString(), eq(ORG))).thenReturn(Collections.emptyList());

            String result = telemetryTools.findSessions("bmw_m140i", 5);

            assertThat(result).contains("No driving sessions found");
        }

        @Test
        @DisplayName("detects sessions separated by > 5 min gaps")
        void detectsSessionsByGaps() {
            // Create timestamps with a >5min gap in the middle
            Instant t1 = Instant.parse("2026-06-27T10:00:00Z");
            Instant t2 = Instant.parse("2026-06-27T10:01:00Z");
            Instant t3 = Instant.parse("2026-06-27T10:02:00Z");
            // Gap > 5 minutes
            Instant t4 = Instant.parse("2026-06-27T10:10:00Z");
            Instant t5 = Instant.parse("2026-06-27T10:11:00Z");

            FluxRecord r1 = createTimestampRecord(t1);
            FluxRecord r2 = createTimestampRecord(t2);
            FluxRecord r3 = createTimestampRecord(t3);
            FluxRecord r4 = createTimestampRecord(t4);
            FluxRecord r5 = createTimestampRecord(t5);

            FluxTable table = createTable(List.of(r1, r2, r3, r4, r5));
            when(queryApi.query(anyString(), eq(ORG))).thenReturn(List.of(table));

            String result = telemetryTools.findSessions("bmw_m140i", 5);

            assertThat(result).contains("Found 2 total sessions");
        }
    }

    // =========================================================================
    // Helper methods to create mock FluxRecords/FluxTables
    // =========================================================================

    /**
     * Creates a record as the uploader stores it: hex {@code pid} tag plus the profile's display
     * name in {@code metric_name} (FR-PROD-014).
     */
    private FluxRecord createPidRecord(String value, String pid, String metricName) {
        FluxRecord record = createMockRecord(value, metricName, null);
        record.getValues().put("pid", pid);
        record.getValues().put("_measurement", "prometheus");
        return record;
    }

    /**
     * Creates a mock FluxRecord with a value for queryValues().
     */
    private FluxRecord createMockRecord(String value, String metricName, Instant time) {
        FluxRecord record = new FluxRecord(0);
        record.getValues().put("result", "_result");
        record.getValues().put("_value", value);
        if (metricName != null) {
            record.getValues().put("metric_name", metricName);
        }
        if (time != null) {
            record.getValues().put("_time", time);
        }
        return record;
    }

    /**
     * Creates a FluxRecord with full metadata for formatQueryResults().
     */
    private FluxRecord createFullRecord(String metricName, String pid, Double value, String unit, Instant time) {
        FluxRecord record = new FluxRecord(0);
        record.getValues().put("result", "_result");
        record.getValues().put("metric_name", metricName);
        record.getValues().put("pid", pid);
        record.getValues().put("_value", value);
        record.getValues().put("unit", unit);
        record.getValues().put("_time", time);
        record.getValues().put("_measurement", "prometheus");
        return record;
    }

    /**
     * Creates a FluxRecord for timestamp-only queries (findSessions).
     */
    private FluxRecord createTimestampRecord(Instant time) {
        FluxRecord record = new FluxRecord(0);
        record.getValues().put("result", "_result");
        record.getValues().put("_time", time);
        record.getValues().put("_value", "");
        return record;
    }

    /**
     * Creates a FluxTable containing the given records.
     */
    private FluxTable createTable(List<FluxRecord> records) {
        FluxTable table = new FluxTable();
        for (FluxRecord record : records) {
            table.getRecords().add(record);
        }
        return table;
    }
}
