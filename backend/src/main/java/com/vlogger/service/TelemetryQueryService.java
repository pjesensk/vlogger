package com.vlogger.service;

import com.influxdb.client.InfluxDBClient;
import com.influxdb.client.QueryApi;
import com.influxdb.query.FluxRecord;
import com.influxdb.query.FluxTable;
import com.vlogger.model.TelemetryDataPoint;
import com.vlogger.model.TripSummary;
import com.vlogger.model.VehicleSummary;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;

import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.stream.Collectors;

/**
 * Service for querying telemetry data from InfluxDB.
 * Supports per-vehicle, per-session, and trip-based queries.
 * <p>
 * Implements: FR-605 (query API for historical data retrieval)
 * Implements: FR-701 (analyze telemetry patterns — data retrieval layer)
 * Implements: FR-706 (natural language query — data context provider)
 */
@Service
public class TelemetryQueryService {

    private static final Logger log = LoggerFactory.getLogger(TelemetryQueryService.class);

    private final InfluxDBClient influxDBClient;
    private final String bucket;
    private final String org;

    public TelemetryQueryService(
            InfluxDBClient influxDBClient,
            @Value("${influxdb.bucket}") String bucket,
            @Value("${influxdb.org}") String org) {
        this.influxDBClient = influxDBClient;
        this.bucket = bucket;
        this.org = org;
    }

    /**
     * Get the latest reading for each PID for a given vehicle.
     */
    public Map<String, TelemetryDataPoint> getLatestReadings(String vehicleId) {
        String flux = String.format("""
                from(bucket: "%s")
                  |> range(start: -24h)
                  |> filter(fn: (r) => r["vehicle_id"] == "%s")
                  |> last()
                """, bucket, vehicleId);

        return executeQuery(flux).stream()
                .collect(Collectors.toMap(
                        TelemetryDataPoint::pidCode,
                        dp -> dp,
                        (a, b) -> b // keep latest if duplicates
                ));
    }

    /**
     * Query historical telemetry for a vehicle within a time range.
     */
    public List<TelemetryDataPoint> getHistory(String vehicleId, Instant start, Instant end, String pidFilter) {
        String pidClause = (pidFilter != null && !pidFilter.isBlank())
                ? String.format("|> filter(fn: (r) => r[\"pid\"] == \"%s\")", pidFilter)
                : "";

        String flux = String.format("""
                from(bucket: "%s")
                  |> range(start: %s, stop: %s)
                  |> filter(fn: (r) => r["vehicle_id"] == "%s")
                  %s
                  |> sort(columns: ["_time"])
                """, bucket, start.toString(), end.toString(), vehicleId, pidClause);

        return executeQuery(flux);
    }

    /**
     * List all known vehicles that have reported telemetry.
     */
    public List<VehicleSummary> listVehicles() {
        String flux = String.format("""
                from(bucket: "%s")
                  |> range(start: -30d)
                  |> keep(columns: ["vehicle_id"])
                  |> distinct(column: "vehicle_id")
                """, bucket);

        QueryApi queryApi = influxDBClient.getQueryApi();
        List<FluxTable> tables = queryApi.query(flux, org);

        return tables.stream()
                .flatMap(table -> table.getRecords().stream())
                .map(record -> new VehicleSummary(
                        Objects.toString(record.getValue(), "unknown"),
                        record.getTime()
                ))
                .toList();
    }

    /**
     * Detect session boundaries for a vehicle — gaps in telemetry > 5 minutes indicate session breaks.
     * Returns the most recent N sessions as time ranges.
     */
    public List<SessionTimeRange> findRecentSessions(String vehicleId, int maxSessions) {
        // Query all timestamps for the last 30 days to find gaps
        // Use group() to merge all series, then unique() on _time to deduplicate
        String flux = String.format("""
                from(bucket: "%s")
                  |> range(start: -30d)
                  |> filter(fn: (r) => r["vehicle_id"] == "%s")
                  |> group()
                  |> sort(columns: ["_time"], desc: false)
                """, bucket, vehicleId);

        QueryApi queryApi = influxDBClient.getQueryApi();
        List<FluxTable> tables = queryApi.query(flux, org);

        // Deduplicate timestamps (multiple PIDs at same instant)
        List<Instant> timestamps = tables.stream()
                .flatMap(table -> table.getRecords().stream())
                .map(FluxRecord::getTime)
                .filter(Objects::nonNull)
                .distinct()
                .sorted()
                .toList();

        if (timestamps.isEmpty()) {
            return List.of();
        }

        // Detect sessions: gaps > 5 minutes indicate new session
        Duration sessionGapThreshold = Duration.ofMinutes(5);
        List<SessionTimeRange> sessions = new ArrayList<>();
        Instant sessionStart = timestamps.getFirst();
        Instant lastTimestamp = sessionStart;

        for (int i = 1; i < timestamps.size(); i++) {
            Instant current = timestamps.get(i);
            if (Duration.between(lastTimestamp, current).compareTo(sessionGapThreshold) > 0) {
                // Gap detected — close previous session
                sessions.add(new SessionTimeRange(sessionStart, lastTimestamp));
                sessionStart = current;
            }
            lastTimestamp = current;
        }
        // Close last session
        sessions.add(new SessionTimeRange(sessionStart, lastTimestamp));

        // Return most recent N sessions
        int fromIndex = Math.max(0, sessions.size() - maxSessions);
        return sessions.subList(fromIndex, sessions.size()).reversed();
    }

    /**
     * Build a TripSummary with aggregated statistics for a session time range.
     * This provides rich context for LLM analysis.
     * <p>
     * Implements: FR-701 (analyze telemetry patterns)
     */
    public TripSummary buildTripSummary(String vehicleId, SessionTimeRange session) {
        String flux = String.format("""
                from(bucket: "%s")
                  |> range(start: %s, stop: %s)
                  |> filter(fn: (r) => r["vehicle_id"] == "%s")
                  |> sort(columns: ["_time"])
                """, bucket, session.start().toString(), session.end().plusSeconds(1).toString(), vehicleId);

        List<TelemetryDataPoint> dataPoints = executeQuery(flux);

        // Group by PID and compute statistics
        Map<String, List<TelemetryDataPoint>> byPid = dataPoints.stream()
                .collect(Collectors.groupingBy(TelemetryDataPoint::pidCode));

        Map<String, TripSummary.PidStatistics> pidStats = new LinkedHashMap<>();
        List<String> anomalies = new ArrayList<>();

        for (var entry : byPid.entrySet()) {
            List<TelemetryDataPoint> pidData = entry.getValue();
            if (pidData.isEmpty()) {
                continue;
            }

            double min = pidData.stream().mapToDouble(TelemetryDataPoint::value).min().orElse(0);
            double max = pidData.stream().mapToDouble(TelemetryDataPoint::value).max().orElse(0);
            double avg = pidData.stream().mapToDouble(TelemetryDataPoint::value).average().orElse(0);
            double last = pidData.getLast().value();
            String metricName = pidData.getFirst().metricName();
            String unit = pidData.getFirst().unit();

            pidStats.put(entry.getKey(), new TripSummary.PidStatistics(
                    entry.getKey(), metricName, unit, min, max, avg, last, pidData.size()
            ));

            // Simple anomaly detection (rule-based — flags for LLM to analyze further)
            detectAnomalies(entry.getKey(), metricName, min, max, avg, pidData, anomalies);
        }

        Duration duration = Duration.between(session.start(), session.end());

        return new TripSummary(
                "session_" + session.start().getEpochSecond(),
                vehicleId,
                session.start(),
                session.end(),
                duration,
                dataPoints.size(),
                pidStats,
                anomalies
        );
    }

    /**
     * Get the last trip (most recent session) summary for a vehicle.
     * Directly supports questions like "Provide me insights to my last car travel".
     */
    public Optional<TripSummary> getLastTripSummary(String vehicleId) {
        List<SessionTimeRange> sessions = findRecentSessions(vehicleId, 1);
        if (sessions.isEmpty()) {
            return Optional.empty();
        }
        return Optional.of(buildTripSummary(vehicleId, sessions.getFirst()));
    }

    // --- Private helpers ---

    private List<TelemetryDataPoint> executeQuery(String flux) {
        QueryApi queryApi = influxDBClient.getQueryApi();
        List<FluxTable> tables = queryApi.query(flux, org);

        return tables.stream()
                .flatMap(table -> table.getRecords().stream())
                .map(this::recordToDataPoint)
                .filter(Objects::nonNull)
                .toList();
    }

    private TelemetryDataPoint recordToDataPoint(FluxRecord record) {
        try {
            String measurement = record.getMeasurement();
            String pidCode = Objects.toString(record.getValueByKey("pid"), measurement);
            String metricName = Objects.toString(record.getValueByKey("metric_name"), measurement);
            String unit = Objects.toString(record.getValueByKey("unit"), "");
            double value = record.getValue() instanceof Number num ? num.doubleValue() : 0.0;
            Instant timestamp = record.getTime();
            String vehicleId = Objects.toString(record.getValueByKey("vehicle_id"), "unknown");
            String vehicleName = Objects.toString(record.getValueByKey("vehicle_name"), "Unknown Vehicle");
            String sessionId = Objects.toString(record.getValueByKey("session_id"), "");

            return new TelemetryDataPoint(
                    timestamp, vehicleId, vehicleName, sessionId,
                    pidCode, metricName, value, unit);
        } catch (Exception e) {
            log.warn("Failed to parse InfluxDB record: {}", e.getMessage());
            return null;
        }
    }

    private void detectAnomalies(String pidCode, String metricName, double min, double max,
                                  double avg, List<TelemetryDataPoint> pidData, List<String> anomalies) {
        // Coolant temperature anomaly: > 105°C
        if (pidCode.equalsIgnoreCase("05") && max > 105) {
            anomalies.add(String.format("HIGH COOLANT TEMP: %s reached %.1f°C (max safe ~100°C)", metricName, max));
        }

        // Battery voltage drop: < 11.5V
        if (pidCode.equalsIgnoreCase("42") && min < 11.5) {
            anomalies.add(String.format("LOW VOLTAGE: %s dropped to %.1fV (threshold 11.5V)", metricName, min));
        }

        // RPM spike: > 7000
        if (pidCode.equalsIgnoreCase("0C") && max > 7000) {
            anomalies.add(String.format("HIGH RPM: %s peaked at %.0f RPM", metricName, max));
        }

        // Large variance in boost pressure may indicate boost leak
        if (pidCode.equalsIgnoreCase("0B")) {
            double range = max - min;
            if (range > 150 && avg < 50) { // kPa values
                anomalies.add(String.format(
                        "BOOST INSTABILITY: %s range=%.0f kPa with low avg=%.0f kPa",
                        metricName, range, avg));
            }
        }

        // Fuel level drop: > 30% in a single session may indicate fuel leak or sensor issue
        if (pidCode.equalsIgnoreCase("2F")) {
            double drop = pidData.getFirst().value() - pidData.getLast().value();
            if (drop > 30) {
                anomalies.add(String.format("HIGH FUEL CONSUMPTION: %s dropped %.1f%% during session (%.0f%% → %.0f%%)",
                        metricName, drop, pidData.getFirst().value(), pidData.getLast().value()));
            }
        }

        // MIL (Check Engine Light) active with DTC count
        if (pidCode.equalsIgnoreCase("01") && max > 0) {
            anomalies.add(String.format("CHECK ENGINE LIGHT ON: %s reports %.0f active DTC(s)", metricName, max));
        }
    }

    /**
     * Time range representing a detected driving session.
     */
    public record SessionTimeRange(Instant start, Instant end) {
        public Duration duration() {
            return Duration.between(start, end);
        }
    }
}
