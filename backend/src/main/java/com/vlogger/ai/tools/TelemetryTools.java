package com.vlogger.ai.tools;

import com.influxdb.client.InfluxDBClient;
import com.influxdb.client.QueryApi;
import com.influxdb.query.FluxRecord;
import com.influxdb.query.FluxTable;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.ai.tool.annotation.Tool;
import org.springframework.ai.tool.annotation.ToolParam;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.stream.Collectors;

/**
 * Spring AI Tool (Function Calling) definitions for the LLM agent.
 * These tools allow the LLM to autonomously query InfluxDB telemetry data
 * based on user questions — true agentic approach.
 * <p>
 * The LLM decides WHICH tool to call and with WHAT parameters based on the user's
 * natural-language question. This replaces the "stuff everything in prompt" approach.
 * <p>
 * Implements: FR-701 (analyze telemetry patterns using LLM)
 * Implements: FR-706 (allow user to query vehicle data in natural language)
 */
@Component
public class TelemetryTools {

    private static final Logger log = LoggerFactory.getLogger(TelemetryTools.class);

    private final InfluxDBClient influxDBClient;
    private final String bucket;
    private final String org;

    public TelemetryTools(
            InfluxDBClient influxDBClient,
            @Value("${influxdb.bucket}") String bucket,
            @Value("${influxdb.org}") String org) {
        this.influxDBClient = influxDBClient;
        this.bucket = bucket;
        this.org = org;
    }

    // ============================================================
    // TOOL: List available vehicles
    // ============================================================

    @Tool(description = "List all vehicles that have reported telemetry data. " +
            "Use this to discover which vehicles are available before querying specific data.")
    public String listVehicles() {
        log.info("[AI Tool] listVehicles called");

        String flux = String.format("""
                from(bucket: "%s")
                  |> range(start: -30d)
                  |> keep(columns: ["vehicle_id"])
                  |> distinct(column: "vehicle_id")
                """, bucket);

        List<String> vehicles = queryValues(flux);
        if (vehicles.isEmpty()) {
            return "No vehicles found in the telemetry database.";
        }
        return "Available vehicles: " + String.join(", ", vehicles);
    }

    // ============================================================
    // TOOL: Get latest readings for a vehicle
    // ============================================================

    @Tool(description = "Get the most recent telemetry readings for a specific vehicle. " +
            "Returns the last known value for each PID (sensor). " +
            "Use this for questions about current vehicle state.")
    public String getLatestReadings(
            @ToolParam(description = "Vehicle identifier (e.g., 'bmw_m140i', 'lada_niva')") String vehicleId) {
        log.info("[AI Tool] getLatestReadings called for vehicle: {}", vehicleId);

        String flux = String.format("""
                from(bucket: "%s")
                  |> range(start: -24h)
                  |> filter(fn: (r) => r["vehicle_id"] == "%s")
                  |> last()
                """, bucket, vehicleId);

        return formatQueryResults(flux, "Latest readings for " + vehicleId);
    }

    // ============================================================
    // TOOL: Get telemetry history for a time range
    // ============================================================

    @Tool(description = "Query historical telemetry data for a vehicle within a time range. " +
            "Use this to analyze trends, find anomalies over time, or investigate specific periods. " +
            "The 'hoursAgo' parameter specifies how far back to look (e.g., 1 for last hour, 24 for last day). " +
            "Optionally filter by PID code (e.g., '0C' for RPM, '05' for coolant temp, '0D' for speed, '42' for voltage, '0B' for boost pressure).")
    public String getHistoricalData(
            @ToolParam(description = "Vehicle identifier") String vehicleId,
            @ToolParam(description = "How many hours back to query (e.g., 1, 6, 24, 168 for a week)") int hoursAgo,
            @ToolParam(description = "Optional PID code filter (e.g., '0C' for RPM). Leave empty for all PIDs.") String pidFilter) {
        log.info("[AI Tool] getHistoricalData called for vehicle: {}, hours: {}, pid: {}",
                vehicleId, hoursAgo, pidFilter);

        String pidClause = (pidFilter != null && !pidFilter.isBlank())
                ? String.format("|> filter(fn: (r) => r[\"pid\"] == \"%s\")", pidFilter)
                : "";

        String flux = String.format("""
                from(bucket: "%s")
                  |> range(start: -%dh)
                  |> filter(fn: (r) => r["vehicle_id"] == "%s")
                  %s
                  |> sort(columns: ["_time"])
                """, bucket, hoursAgo, vehicleId, pidClause);

        return formatQueryResults(flux, String.format("Historical data for %s (last %dh%s)",
                vehicleId, hoursAgo, pidFilter != null && !pidFilter.isBlank() ? ", PID " + pidFilter : ""));
    }

    // ============================================================
    // TOOL: Get statistics (aggregated) for a time range
    // ============================================================

    @Tool(description = "Get aggregated statistics (min, max, mean, count) for a vehicle's telemetry over a time range. " +
            "This is useful for understanding overall driving patterns, finding anomalies, or summarizing a trip. " +
            "Use this for questions about averages, peaks, or general trip summaries.")
    public String getStatistics(
            @ToolParam(description = "Vehicle identifier") String vehicleId,
            @ToolParam(description = "How many hours back to aggregate (e.g., 1 for last trip, 24 for last day)") int hoursAgo) {
        log.info("[AI Tool] getStatistics called for vehicle: {}, hours: {}", vehicleId, hoursAgo);

        // Get min, max, mean for each PID
        String fluxMin = String.format("""
                from(bucket: "%s")
                  |> range(start: -%dh)
                  |> filter(fn: (r) => r["vehicle_id"] == "%s")
                  |> min()
                """, bucket, hoursAgo, vehicleId);

        String fluxMax = String.format("""
                from(bucket: "%s")
                  |> range(start: -%dh)
                  |> filter(fn: (r) => r["vehicle_id"] == "%s")
                  |> max()
                """, bucket, hoursAgo, vehicleId);

        String fluxMean = String.format("""
                from(bucket: "%s")
                  |> range(start: -%dh)
                  |> filter(fn: (r) => r["vehicle_id"] == "%s")
                  |> mean()
                """, bucket, hoursAgo, vehicleId);

        String fluxCount = String.format("""
                from(bucket: "%s")
                  |> range(start: -%dh)
                  |> filter(fn: (r) => r["vehicle_id"] == "%s")
                  |> count()
                """, bucket, hoursAgo, vehicleId);

        Map<String, String> mins = queryAsMap(fluxMin);
        Map<String, String> maxs = queryAsMap(fluxMax);
        Map<String, String> means = queryAsMap(fluxMean);
        Map<String, String> counts = queryAsMap(fluxCount);

        if (mins.isEmpty()) {
            return String.format("No data found for vehicle '%s' in the last %d hours.", vehicleId, hoursAgo);
        }

        StringBuilder sb = new StringBuilder();
        sb.append(String.format("Statistics for %s (last %d hours):\n", vehicleId, hoursAgo));
        sb.append(String.format("%-20s | %10s | %10s | %10s | %8s\n", "Metric", "Min", "Max", "Mean", "Samples"));
        sb.append("-".repeat(70)).append("\n");

        for (String key : mins.keySet()) {
            sb.append(String.format("%-20s | %10s | %10s | %10s | %8s\n",
                    key,
                    mins.getOrDefault(key, "N/A"),
                    maxs.getOrDefault(key, "N/A"),
                    means.getOrDefault(key, "N/A"),
                    counts.getOrDefault(key, "N/A")));
        }

        return sb.toString();
    }

    // ============================================================
    // TOOL: Detect driving sessions
    // ============================================================

    @Tool(description = "Find recent driving sessions/trips for a vehicle. " +
            "Sessions are detected by gaps > 5 minutes in telemetry data. " +
            "Returns start time, end time, and duration of each session. " +
            "Use this when the user asks about 'last trip', 'recent drives', or 'sessions'.")
    public String findSessions(
            @ToolParam(description = "Vehicle identifier") String vehicleId,
            @ToolParam(description = "Maximum number of sessions to return (e.g., 5)") int maxSessions) {
        log.info("[AI Tool] findSessions called for vehicle: {}, max: {}", vehicleId, maxSessions);

        String flux = String.format("""
                from(bucket: "%s")
                  |> range(start: -30d)
                  |> filter(fn: (r) => r["vehicle_id"] == "%s")
                  |> keep(columns: ["_time"])
                  |> sort(columns: ["_time"], desc: false)
                  |> distinct()
                """, bucket, vehicleId);

        QueryApi queryApi = influxDBClient.getQueryApi();
        List<FluxTable> tables = queryApi.query(flux, org);

        List<Instant> timestamps = tables.stream()
                .flatMap(table -> table.getRecords().stream())
                .map(FluxRecord::getTime)
                .filter(Objects::nonNull)
                .sorted()
                .toList();

        if (timestamps.isEmpty()) {
            return String.format("No driving sessions found for vehicle '%s' in the last 30 days.", vehicleId);
        }

        // Detect sessions via gaps > 5 minutes
        List<String> sessions = new ArrayList<>();
        Instant sessionStart = timestamps.getFirst();
        Instant lastTs = sessionStart;

        for (int i = 1; i < timestamps.size(); i++) {
            Instant current = timestamps.get(i);
            long gapMinutes = ChronoUnit.MINUTES.between(lastTs, current);
            if (gapMinutes > 5) {
                long durationMin = ChronoUnit.MINUTES.between(sessionStart, lastTs);
                sessions.add(String.format("Session: %s to %s (duration: %d min)",
                        sessionStart, lastTs, durationMin));
                sessionStart = current;
            }
            lastTs = current;
        }
        // Close last session
        long durationMin = ChronoUnit.MINUTES.between(sessionStart, lastTs);
        sessions.add(String.format("Session: %s to %s (duration: %d min)",
                sessionStart, lastTs, durationMin));

        // Return most recent N
        int fromIdx = Math.max(0, sessions.size() - maxSessions);
        List<String> recent = sessions.subList(fromIdx, sessions.size());
        Collections.reverse(recent);

        StringBuilder sb = new StringBuilder();
        sb.append(String.format("Found %d total sessions for %s. Showing %d most recent:\n\n",
                sessions.size(), vehicleId, recent.size()));
        for (int i = 0; i < recent.size(); i++) {
            sb.append(String.format("  %d. %s\n", i + 1, recent.get(i)));
        }
        return sb.toString();
    }

    // ============================================================
    // TOOL: Check for anomalies
    // ============================================================

    @Tool(description = "Check for anomalies in a vehicle's telemetry data over a given time range. " +
            "Looks for: coolant temperature > 105°C, battery voltage < 11.5V, RPM > 7000, " +
            "boost pressure instability, idle instability (RPM < 600), fuel trim drift (LTFT > 10% or STFT > 15%), " +
            "lean O2 sensor (< 0.2V), and high intake pressure at idle (MAP > 50 kPa with speed = 0). " +
            "Use this when the user asks about problems, warnings, unusual behavior, rough idle, stalling, or lean conditions.")
    public String checkAnomalies(
            @ToolParam(description = "Vehicle identifier") String vehicleId,
            @ToolParam(description = "How many hours back to check (e.g., 1, 24, 168)") int hoursAgo) {
        log.info("[AI Tool] checkAnomalies called for vehicle: {}, hours: {}", vehicleId, hoursAgo);

        Map<String, String> maxs = queryByPid(String.format("""
                from(bucket: "%s")
                  |> range(start: -%dh)
                  |> filter(fn: (r) => r["vehicle_id"] == "%s")
                  |> max()
                """, bucket, hoursAgo, vehicleId));

        Map<String, String> mins = queryByPid(String.format("""
                from(bucket: "%s")
                  |> range(start: -%dh)
                  |> filter(fn: (r) => r["vehicle_id"] == "%s")
                  |> min()
                """, bucket, hoursAgo, vehicleId));

        if (maxs.isEmpty()) {
            return String.format("No data found for vehicle '%s' in the last %d hours.", vehicleId, hoursAgo);
        }

        List<String> anomalies = new ArrayList<>();
        evaluateAnomalyThresholds(maxs, mins, anomalies);

        if (anomalies.isEmpty()) {
            return String.format(
                    "✅ No anomalies detected for vehicle '%s' in the last %d hours."
                            + " All values within normal ranges.",
                    vehicleId, hoursAgo);
        }

        StringBuilder sb = new StringBuilder();
        sb.append(String.format("⚠️ Anomalies detected for %s (last %d hours):\n\n", vehicleId, hoursAgo));
        for (String anomaly : anomalies) {
            sb.append("  • ").append(anomaly).append("\n");
        }
        return sb.toString();
    }

    // ============================================================
    // Private helpers
    // ============================================================

    private String formatQueryResults(String flux, String title) {
        QueryApi queryApi = influxDBClient.getQueryApi();
        List<FluxTable> tables = queryApi.query(flux, org);

        List<String> results = tables.stream()
                .flatMap(table -> table.getRecords().stream())
                .map(record -> {
                    String metric = Objects.toString(record.getValueByKey("metric_name"),
                            Objects.toString(record.getMeasurement(), "unknown"));
                    String pid = Objects.toString(record.getValueByKey("pid"), "");
                    String unit = Objects.toString(record.getValueByKey("unit"), "");
                    Object value = record.getValue();
                    Instant time = record.getTime();
                    return String.format("%s (PID %s): %s %s @ %s", metric, pid, value, unit, time);
                })
                .toList();

        if (results.isEmpty()) {
            return title + ": No data found.";
        }

        // Limit to 50 most recent for context window efficiency
        List<String> limited = results.size() > 50
                ? results.subList(results.size() - 50, results.size())
                : results;

        return title + " (" + results.size() + " data points" +
                (results.size() > 50 ? ", showing last 50" : "") + "):\n" +
                String.join("\n", limited);
    }

    private Map<String, String> queryAsMap(String flux) {
        QueryApi queryApi = influxDBClient.getQueryApi();
        List<FluxTable> tables = queryApi.query(flux, org);

        return tables.stream()
                .flatMap(table -> table.getRecords().stream())
                .collect(Collectors.toMap(
                        record -> Objects.toString(record.getValueByKey("metric_name"),
                                Objects.toString(record.getMeasurement(), "unknown")),
                        record -> Objects.toString(record.getValue(), "N/A"),
                        (a, b) -> b
                ));
    }

    /**
     * Like {@link #queryAsMap} but keyed by the hex {@code pid} tag, the stable signal identifier
     * (FR-PROD-014). {@code metric_name} is the vehicle profile's display name and differs per
     * profile, so it is only a fallback for records that carry no {@code pid}.
     */
    private Map<String, String> queryByPid(String flux) {
        QueryApi queryApi = influxDBClient.getQueryApi();
        List<FluxTable> tables = queryApi.query(flux, org);

        return tables.stream()
                .flatMap(table -> table.getRecords().stream())
                .collect(Collectors.toMap(
                        record -> Objects.toString(record.getValueByKey("pid"),
                                Objects.toString(record.getValueByKey("metric_name"),
                                        Objects.toString(record.getMeasurement(), "unknown"))),
                        record -> Objects.toString(record.getValue(), "N/A"),
                        (a, b) -> b
                ));
    }

    private List<String> queryValues(String flux) {
        QueryApi queryApi = influxDBClient.getQueryApi();
        List<FluxTable> tables = queryApi.query(flux, org);

        return tables.stream()
                .flatMap(table -> table.getRecords().stream())
                .map(record -> Objects.toString(record.getValue(), ""))
                .filter(s -> !s.isBlank())
                .toList();
    }

    /** Hex Mode 01 PIDs the anomaly thresholds are defined on (FR-PROD-014). */
    static final String PID_COOLANT_TEMP = "05";
    static final String PID_FUEL_TRIM_SHORT_B1 = "06";
    static final String PID_FUEL_TRIM_LONG_B1 = "07";
    static final String PID_INTAKE_PRESSURE = "0B";
    static final String PID_ENGINE_RPM = "0C";
    static final String PID_O2_B1S1_VOLTAGE = "14";
    static final String PID_MODULE_VOLTAGE = "42";

    private void evaluateAnomalyThresholds(Map<String, String> maxs, Map<String, String> mins,
                                            List<String> anomalies) {
        checkThreshold(maxs, PID_COOLANT_TEMP, 105.0, ">",
                "Coolant temperature peaked at %.1f°C (safe limit: ~100°C)", anomalies);
        checkThreshold(mins, PID_MODULE_VOLTAGE, 11.5, "<",
                "Battery voltage dropped to %.1fV (threshold: 11.5V)", anomalies);
        checkThreshold(maxs, PID_ENGINE_RPM, 7000.0, ">",
                "Engine RPM peaked at %.0f (possible over-rev)", anomalies);
        checkThreshold(mins, PID_ENGINE_RPM, 600.0, "<",
                "Idle instability: RPM dropped to %.0f (below safe idle threshold of 600)", anomalies);
        checkThreshold(maxs, PID_FUEL_TRIM_LONG_B1, 10.0, ">",
                "Long-term fuel trim elevated at %.1f%% (threshold: ±10%%) — chronic lean/rich", anomalies);
        checkThreshold(maxs, PID_FUEL_TRIM_SHORT_B1, 15.0, ">",
                "Short-term fuel trim spiked to %.1f%% (threshold: ±15%%) — ECU compensating", anomalies);
        checkThreshold(mins, PID_O2_B1S1_VOLTAGE, 0.2, "<",
                "O2 sensor B1S1 voltage dropped to %.2fV (stuck lean — air leak or MAF issue)", anomalies);
        checkThreshold(maxs, PID_INTAKE_PRESSURE, 50.0, ">",
                "Intake pressure peaked at %.0f kPa at idle (vacuum leak — normal: 25-35 kPa)", anomalies);
    }

    private void checkThreshold(Map<String, String> values, String metric, double threshold,
                                 String operator, String messageFormat, List<String> anomalies) {
        String valueStr = values.get(metric);
        if (valueStr != null) {
            try {
                double value = Double.parseDouble(valueStr);
                boolean triggered = operator.equals(">") ? value > threshold : value < threshold;
                if (triggered) {
                    anomalies.add(String.format(messageFormat, value));
                }
            } catch (NumberFormatException ignored) {
            }
        }
    }
}
