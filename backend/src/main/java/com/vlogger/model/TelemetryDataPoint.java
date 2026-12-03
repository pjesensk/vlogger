package com.vlogger.model;

import com.influxdb.query.FluxRecord;

import java.time.Instant;

/**
 * Represents a single telemetry data point from InfluxDB.
 * Maps to the OTLP metric format defined in plan.md Section 5.2.
 */
public record TelemetryDataPoint(
        Instant timestamp,
        String vehicleId,
        String vehicleName,
        String sessionId,
        String pidCode,
        String metricName,
        double value,
        String unit
) {
    /**
     * Create a TelemetryDataPoint from an InfluxDB FluxRecord.
     */
    public static TelemetryDataPoint fromFluxRecord(FluxRecord record) {
        return new TelemetryDataPoint(
                record.getTime(),
                getTagOrDefault(record, "vehicle.id", "unknown"),
                getTagOrDefault(record, "vehicle.name", "Unknown Vehicle"),
                getTagOrDefault(record, "session.id", ""),
                getTagOrDefault(record, "pid.code", ""),
                record.getMeasurement() != null ? record.getMeasurement() : "",
                record.getValue() instanceof Number n ? n.doubleValue() : 0.0,
                getTagOrDefault(record, "unit", "")
        );
    }

    private static String getTagOrDefault(FluxRecord record, String key, String defaultValue) {
        Object value = record.getValueByKey(key);
        return value != null ? value.toString() : defaultValue;
    }
}
