package com.vlogger.model;

import java.time.Instant;

/**
 * Summary of a known vehicle in the system.
 * Implements: FR-603 (multi-vehicle data segregation)
 */
public record VehicleSummary(
        String vehicleId,
        Instant lastSeen
) {
}
