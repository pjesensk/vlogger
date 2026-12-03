package com.vlogger.controller;

import com.vlogger.model.TelemetryDataPoint;
import com.vlogger.model.VehicleSummary;
import com.vlogger.service.TelemetryQueryService;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.Map;

/**
 * REST API controller for telemetry data queries.
 * <p>
 * Implements: FR-605 (expose query API for historical data retrieval)
 * Implements: FR-603 (multi-vehicle data segregation)
 */
@RestController
@RequestMapping("/api/v1/telemetry")
public class TelemetryController {

    private final TelemetryQueryService queryService;

    public TelemetryController(TelemetryQueryService queryService) {
        this.queryService = queryService;
    }

    /**
     * List all known vehicles.
     * GET /api/v1/telemetry/vehicles
     */
    @GetMapping("/vehicles")
    public ResponseEntity<List<VehicleSummary>> listVehicles() {
        List<VehicleSummary> vehicles = queryService.listVehicles();
        return ResponseEntity.ok(vehicles);
    }

    /**
     * Get latest telemetry readings for a vehicle.
     * GET /api/v1/telemetry/{vehicleId}/latest
     */
    @GetMapping("/{vehicleId}/latest")
    public ResponseEntity<Map<String, TelemetryDataPoint>> getLatestReadings(
            @PathVariable String vehicleId) {
        Map<String, TelemetryDataPoint> readings = queryService.getLatestReadings(vehicleId);
        return ResponseEntity.ok(readings);
    }

    /**
     * Query historical telemetry data for a vehicle.
     * GET /api/v1/telemetry/{vehicleId}/history?start=...&end=...&pid=...
     *
     * @param vehicleId Vehicle identifier
     * @param start     Start time (ISO 8601). Defaults to 24 hours ago.
     * @param end       End time (ISO 8601). Defaults to now.
     * @param pid       Optional PID filter (e.g., "0C" for RPM)
     */
    @GetMapping("/{vehicleId}/history")
    public ResponseEntity<List<TelemetryDataPoint>> queryHistory(
            @PathVariable String vehicleId,
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) Instant start,
            @RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) Instant end,
            @RequestParam(required = false) String pid) {

        Instant startTime = start != null ? start : Instant.now().minus(24, ChronoUnit.HOURS);
        Instant endTime = end != null ? end : Instant.now();

        List<TelemetryDataPoint> data = queryService.getHistory(
                vehicleId, startTime, endTime, pid);
        return ResponseEntity.ok(data);
    }

    /**
     * Health check endpoint.
     * GET /api/v1/telemetry/health
     */
    @GetMapping("/health")
    public ResponseEntity<Map<String, String>> health() {
        return ResponseEntity.ok(Map.of(
                "status", "UP",
                "service", "vlogger-backend",
                "version", "0.1.0"
        ));
    }
}
