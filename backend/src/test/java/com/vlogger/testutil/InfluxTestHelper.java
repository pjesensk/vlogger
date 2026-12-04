package com.vlogger.testutil;

import com.influxdb.client.InfluxDBClient;
import com.influxdb.client.QueryApi;
import com.influxdb.query.FluxRecord;
import com.influxdb.query.FluxTable;

import java.time.Instant;
import java.util.List;

import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

/**
 * Test utility for setting up InfluxDB mocks consistently.
 * Eliminates duplicated mock setup across multiple test classes.
 *
 * <p>Usage:
 * <pre>
 *   var helper = new InfluxTestHelper(influxDBClient, "test-org");
 *   helper.mockQueryReturning(record);
 *   helper.mockEmptyQuery();
 * </pre>
 */
public final class InfluxTestHelper {

    private final InfluxDBClient influxDBClient;
    private final String org;
    private final QueryApi queryApi;

    public InfluxTestHelper(InfluxDBClient influxDBClient, String org) {
        this.influxDBClient = influxDBClient;
        this.org = org;
        this.queryApi = mock(QueryApi.class);
        when(influxDBClient.getQueryApi()).thenReturn(queryApi);
    }

    /** Get the mocked QueryApi for additional setup. */
    public QueryApi getQueryApi() {
        return queryApi;
    }

    /** Configure mock to return a single table with given records. */
    public void mockQueryReturning(FluxRecord... records) {
        FluxTable table = mock(FluxTable.class);
        when(table.getRecords()).thenReturn(List.of(records));
        when(queryApi.query(anyString(), eq(org))).thenReturn(List.of(table));
    }

    /** Configure mock to return an empty result set. */
    public void mockEmptyQuery() {
        when(queryApi.query(anyString(), eq(org))).thenReturn(List.of());
    }

    /** Configure mock to return a table with the given list of records. */
    public void mockQueryReturningList(List<FluxRecord> records) {
        FluxTable table = mock(FluxTable.class);
        when(table.getRecords()).thenReturn(records);
        when(queryApi.query(anyString(), eq(org))).thenReturn(List.of(table));
    }

    /** Configure mock to return multiple tables. */
    public void mockQueryReturningTables(List<FluxTable> tables) {
        when(queryApi.query(anyString(), eq(org))).thenReturn(tables);
    }

    /**
     * Create a mock FluxRecord with common telemetry fields.
     *
     * @param field     The _field value (e.g., "rpm")
     * @param value     The _value
     * @param time      The _time timestamp
     * @param vehicleId The vehicle_id tag
     * @return Configured mock FluxRecord
     */
    public static FluxRecord createTelemetryRecord(
            String field, Object value, Instant time, String vehicleId) {
        FluxRecord record = mock(FluxRecord.class);
        when(record.getField()).thenReturn(field);
        when(record.getValue()).thenReturn(value);
        when(record.getTime()).thenReturn(time);
        when(record.getValueByKey("vehicle_id")).thenReturn(vehicleId);
        when(record.getValueByKey("_field")).thenReturn(field);
        when(record.getValueByKey("_value")).thenReturn(value);
        return record;
    }

    /**
     * Create a minimal mock FluxRecord for vehicle list queries.
     *
     * @param vehicleId The vehicle_id value
     * @param time      Last seen time
     * @return Configured mock FluxRecord
     */
    public static FluxRecord createVehicleRecord(String vehicleId, Instant time) {
        FluxRecord record = mock(FluxRecord.class);
        when(record.getValue()).thenReturn(vehicleId);
        when(record.getTime()).thenReturn(time);
        return record;
    }

    /**
     * Create a mock FluxRecord with the stored telemetry record fields (FR-PROD-014) matching
     * TelemetryQueryService.recordToDataPoint key expectations.
     * <p>
     * Shared across AnomalyDetectionTest and TelemetryQueryServiceTest.
     *
     * @param measurement Measurement name (e.g., "prometheus")
     * @param pid         PID code (e.g., "0C")
     * @param metricName  Profile display name (e.g., "Engine RPM")
     * @param unit        Unit string (e.g., "rpm")
     * @param value       Numeric value
     * @param time        Timestamp
     * @param vehicleId   Vehicle identifier
     * @return Configured mock FluxRecord
     */
    public static FluxRecord createObdRecord(
            String measurement, String pid, String metricName,
            String unit, double value, Instant time, String vehicleId) {
        FluxRecord record = mock(FluxRecord.class);
        when(record.getMeasurement()).thenReturn(measurement);
        when(record.getTime()).thenReturn(time);
        when(record.getValue()).thenReturn(value);
        when(record.getValueByKey("pid")).thenReturn(pid);
        when(record.getValueByKey("metric_name")).thenReturn(metricName);
        when(record.getValueByKey("unit")).thenReturn(unit);
        when(record.getValueByKey("vehicle_id")).thenReturn(vehicleId);
        when(record.getValueByKey("vehicle_name")).thenReturn(vehicleId);
        when(record.getValueByKey("session_id")).thenReturn("session_001");
        return record;
    }

    /**
     * Create a mock FluxRecord with only a timestamp set.
     * Used for session-detection tests where only _time matters.
     *
     * @param time The timestamp
     * @return Configured mock FluxRecord
     */
    public static FluxRecord createTimestampRecord(Instant time) {
        FluxRecord record = mock(FluxRecord.class);
        when(record.getTime()).thenReturn(time);
        return record;
    }
}
