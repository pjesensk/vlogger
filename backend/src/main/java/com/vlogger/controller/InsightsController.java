package com.vlogger.controller;

import com.vlogger.model.TripSummary;
import com.vlogger.service.TelemetryQueryService;
import com.vlogger.service.VehicleInsightsService;
import jakarta.validation.constraints.NotBlank;
import org.springframework.http.CacheControl;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;
import java.util.Map;

/**
 * REST API controller for AI-powered vehicle insights and trip analysis.
 * <p>
 * Implements: FR-701 (analyze telemetry patterns using LLM)
 * Implements: FR-702 (detect anomalies in telemetry data)
 * Implements: FR-705 (natural language summaries of vehicle health)
 * Implements: FR-706 (allow user to query vehicle data in natural language)
 */
@RestController
@RequestMapping("/api/v1/insights")
public class InsightsController {

    private final VehicleInsightsService insightsService;
    private final TelemetryQueryService telemetryQueryService;

    public InsightsController(VehicleInsightsService insightsService,
                               TelemetryQueryService telemetryQueryService) {
        this.insightsService = insightsService;
        this.telemetryQueryService = telemetryQueryService;
    }

    /**
     * Get AI-powered health analysis for a vehicle (current state + recent trip context).
     * GET /api/v1/insights/{vehicleId}/health
     *
     * @param vehicleId Vehicle identifier
     * @return JSON health analysis from LLM
     */
    @GetMapping(value = "/{vehicleId}/health", produces = MediaType.APPLICATION_JSON_VALUE)
    public ResponseEntity<String> getHealthAnalysis(@PathVariable String vehicleId) {
        String analysis = insightsService.analyzeVehicleHealth(vehicleId);
        // Assessments are request-local: browsers and intermediaries must not retain them.
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(analysis);
    }

    /**
     * Get AI analysis of the most recent driving session/trip.
     * Answers: "Provide me the insights to my last car travel"
     * GET /api/v1/insights/{vehicleId}/last-trip
     *
     * @param vehicleId Vehicle identifier
     * @return JSON trip analysis from LLM
     */
    @GetMapping(value = "/{vehicleId}/last-trip", produces = MediaType.APPLICATION_JSON_VALUE)
    public ResponseEntity<String> getLastTripAnalysis(@PathVariable String vehicleId) {
        String analysis = insightsService.analyzeLastTrip(vehicleId);
        return ResponseEntity.ok(analysis);
    }

    /**
     * Get raw trip summary data (without LLM analysis) for a specific session.
     * GET /api/v1/insights/{vehicleId}/trips?limit=5
     *
     * @param vehicleId Vehicle identifier
     * @param limit     Maximum number of recent trips to return (default: 5)
     * @return List of trip summaries with statistics
     */
    @GetMapping("/{vehicleId}/trips")
    public ResponseEntity<List<TripSummary>> getRecentTrips(
            @PathVariable String vehicleId,
            @RequestParam(defaultValue = "5") int limit) {

        var sessions = telemetryQueryService.findRecentSessions(vehicleId, limit);
        List<TripSummary> trips = sessions.stream()
                .map(session -> telemetryQueryService.buildTripSummary(vehicleId, session))
                .toList();

        return ResponseEntity.ok(trips);
    }

    /**
     * Ask a natural-language question about a vehicle's telemetry.
     * The LLM receives full context (current readings, last trip stats, recent sessions).
     * <p>
     * Example questions:
     * - "Provide me insights to my last car travel"
     * - "Is my coolant temperature normal?"
     * - "Was there anything unusual on my last trip?"
     * - "How is my battery voltage trending?"
     * <p>
     * POST /api/v1/insights/{vehicleId}/ask
     *
     * @param vehicleId Vehicle identifier
     * @param request   Request body with "question" field
     * @return AI-generated answer
     */
    @PostMapping("/{vehicleId}/ask")
    public ResponseEntity<Map<String, String>> askQuestion(
            @PathVariable String vehicleId,
            @RequestBody QuestionRequest request) {

        String answer = insightsService.askAboutVehicle(vehicleId, request.question());
        return ResponseEntity.ok(Map.of(
                "vehicleId", vehicleId,
                "question", request.question(),
                "answer", answer
        ));
    }

    /**
     * Request body for ask endpoint.
     */
    public record QuestionRequest(@NotBlank String question) {
    }
}
