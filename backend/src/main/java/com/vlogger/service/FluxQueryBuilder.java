package com.vlogger.service;

/**
 * Utility for building InfluxDB Flux queries with consistent patterns.
 * Eliminates duplicated query fragments across services.
 *
 * <p>Centralizes common Flux query patterns:
 * <ul>
 *   <li>Bucket source with time range</li>
 *   <li>Vehicle ID filter</li>
 *   <li>Measurement filter</li>
 *   <li>Field selection and aggregation</li>
 * </ul>
 */
public final class FluxQueryBuilder {

    /** Common Flux filter for vehicle_id tag. */
    public static final String VEHICLE_FILTER =
            "|> filter(fn: (r) => r[\"vehicle_id\"] == \"%s\")";

    /** Common Flux filter for measurement name. */
    public static final String MEASUREMENT_FILTER =
            "|> filter(fn: (r) => r[\"_measurement\"] == \"%s\")";

    /** Common Flux distinct vehicle_id extraction. */
    public static final String DISTINCT_VEHICLES =
            "|> keep(columns: [\"vehicle_id\"])\n"
            + "  |> distinct(column: \"vehicle_id\")";

    private final StringBuilder query;

    private FluxQueryBuilder() {
        this.query = new StringBuilder();
    }

    /** Start building a Flux query. */
    public static FluxQueryBuilder from(String bucket) {
        var builder = new FluxQueryBuilder();
        builder.query.append(String.format(
                "from(bucket: \"%s\")", bucket));
        return builder;
    }

    /** Add a time range filter. */
    public FluxQueryBuilder range(String start) {
        query.append(String.format("\n  |> range(start: %s)", start));
        return this;
    }

    /** Add a time range filter with stop. */
    public FluxQueryBuilder range(String start, String stop) {
        query.append(String.format(
                "\n  |> range(start: %s, stop: %s)", start, stop));
        return this;
    }

    /** Filter by vehicle_id tag. */
    public FluxQueryBuilder filterVehicle(String vehicleId) {
        query.append(String.format(
                "\n  " + VEHICLE_FILTER, vehicleId));
        return this;
    }

    /** Filter by measurement name. */
    public FluxQueryBuilder filterMeasurement(String measurement) {
        query.append(String.format(
                "\n  " + MEASUREMENT_FILTER, measurement));
        return this;
    }

    /** Filter by field name. */
    public FluxQueryBuilder filterField(String field) {
        query.append(String.format(
                "\n  |> filter(fn: (r) => r[\"_field\"] == \"%s\")", field));
        return this;
    }

    /** Add mean aggregation window. */
    public FluxQueryBuilder aggregateWindow(String every, String fn) {
        query.append(String.format(
                "\n  |> aggregateWindow(every: %s, fn: %s, createEmpty: false)",
                every, fn));
        return this;
    }

    /** Add last() function. */
    public FluxQueryBuilder last() {
        query.append("\n  |> last()");
        return this;
    }

    /** Add yield. */
    public FluxQueryBuilder yield(String name) {
        query.append(String.format("\n  |> yield(name: \"%s\")", name));
        return this;
    }

    /** Append arbitrary Flux line. */
    public FluxQueryBuilder append(String line) {
        query.append("\n  ").append(line);
        return this;
    }

    /** Build the final Flux query string. */
    public String build() {
        return query.toString();
    }

    /**
     * Build a standard vehicle telemetry query with common filters applied.
     *
     * @param bucket     InfluxDB bucket
     * @param timeRange  Flux duration (e.g., "-1h", "-24h")
     * @param vehicleId  Vehicle identifier
     * @return Flux query prefix with bucket, range, and vehicle filter
     */
    public static String vehicleQuery(
            String bucket, String timeRange, String vehicleId) {
        return FluxQueryBuilder.from(bucket)
                .range(timeRange)
                .filterVehicle(vehicleId)
                .build();
    }
}
