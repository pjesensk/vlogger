package com.vlogger.model;

import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;

/**
 * Represents a summarized trip/session with aggregated telemetry statistics.
 * Used to provide rich context to the LLM for trip-based analysis.
 * <p>
 * Implements: FR-701 (analyze telemetry patterns using LLM)
 * Implements: FR-706 (query vehicle data in natural language)
 */
public record TripSummary(
        String sessionId,
        String vehicleId,
        Instant startTime,
        Instant endTime,
        Duration duration,
        int totalDataPoints,
        Map<String, PidStatistics> pidStats,
        List<String> anomalies
) {
    /**
     * Statistics for a single PID within a trip.
     */
    public record PidStatistics(
            String pidCode,
            String metricName,
            String unit,
            double min,
            double max,
            double avg,
            double last,
            int sampleCount
    ) {
        public String toSummaryString() {
            return String.format("%s (%s): min=%.1f, max=%.1f, avg=%.1f, last=%.1f %s (%d samples)",
                    metricName, pidCode, min, max, avg, last, unit, sampleCount);
        }
    }
}
