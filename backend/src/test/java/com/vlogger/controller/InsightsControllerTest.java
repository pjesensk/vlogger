package com.vlogger.controller;

import com.vlogger.model.TripSummary;
import com.vlogger.service.TelemetryQueryService;
import com.vlogger.service.VehicleInsightsService;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;

import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.Mockito.when;

/**
 * Unit tests for InsightsController.
 */
@ExtendWith(MockitoExtension.class)
class InsightsControllerTest {

    @Mock
    private VehicleInsightsService insightsService;

    @Mock
    private TelemetryQueryService telemetryQueryService;

    @InjectMocks
    private InsightsController controller;

    private static final String VEHICLE_ID = "bmw_m140i";

    @Test
    @DisplayName("getHealthAnalysis should return LLM health analysis")
    void getHealthAnalysisReturnsAnalysis() {
        when(insightsService.analyzeVehicleHealth(VEHICLE_ID))
                .thenReturn("{\"status\":\"healthy\"}");

        ResponseEntity<String> response = controller.getHealthAnalysis(VEHICLE_ID);

        assertEquals(HttpStatus.OK, response.getStatusCode());
        assertEquals("{\"status\":\"healthy\"}", response.getBody());
    }

    @Test
    @DisplayName("health responses prohibit storage, including unavailable analysis")
    void healthResponsesAreNotStored() {
        when(insightsService.analyzeVehicleHealth(VEHICLE_ID))
                .thenReturn("{\"status\":\"healthy\"}", "I'm unable to analyze your vehicle data right now.");

        ResponseEntity<String> first = controller.getHealthAnalysis(VEHICLE_ID);
        ResponseEntity<String> second = controller.getHealthAnalysis(VEHICLE_ID);

        assertEquals("no-store", first.getHeaders().getCacheControl());
        assertEquals("no-store", second.getHeaders().getCacheControl());
        assertEquals("I'm unable to analyze your vehicle data right now.", second.getBody());
    }

    @Test
    @DisplayName("getLastTripAnalysis should return trip analysis from LLM")
    void getLastTripAnalysisReturnsAnalysis() {
        when(insightsService.analyzeLastTrip(VEHICLE_ID))
                .thenReturn("{\"trip\":\"normal\"}");

        ResponseEntity<String> response = controller.getLastTripAnalysis(VEHICLE_ID);

        assertEquals(HttpStatus.OK, response.getStatusCode());
        assertEquals("{\"trip\":\"normal\"}", response.getBody());
    }

    @Test
    @DisplayName("getRecentTrips should return list of trip summaries")
    void getRecentTripsReturnsSummaries() {
        Instant start = Instant.parse("2026-01-01T10:00:00Z");
        Instant end = Instant.parse("2026-01-01T10:30:00Z");
        var session = new TelemetryQueryService.SessionTimeRange(start, end);

        TripSummary trip = new TripSummary(
                "session_1", VEHICLE_ID, start, end,
                Duration.ofMinutes(30), 100, Map.of(), List.of());

        when(telemetryQueryService.findRecentSessions(VEHICLE_ID, 5))
                .thenReturn(List.of(session));
        when(telemetryQueryService.buildTripSummary(VEHICLE_ID, session))
                .thenReturn(trip);

        ResponseEntity<List<TripSummary>> response =
                controller.getRecentTrips(VEHICLE_ID, 5);

        assertEquals(HttpStatus.OK, response.getStatusCode());
        assertNotNull(response.getBody());
        assertEquals(1, response.getBody().size());
        assertEquals("session_1", response.getBody().getFirst().sessionId());
    }

    @Test
    @DisplayName("getRecentTrips should return empty list when no sessions")
    void getRecentTripsReturnsEmptyList() {
        when(telemetryQueryService.findRecentSessions(VEHICLE_ID, 3))
                .thenReturn(List.of());

        ResponseEntity<List<TripSummary>> response =
                controller.getRecentTrips(VEHICLE_ID, 3);

        assertEquals(HttpStatus.OK, response.getStatusCode());
        assertTrue(response.getBody().isEmpty());
    }

    @Test
    @DisplayName("askQuestion should return LLM answer with context")
    void askQuestionReturnsAnswer() {
        when(insightsService.askAboutVehicle(VEHICLE_ID, "How is my battery?"))
                .thenReturn("Your battery is in good condition.");

        var request = new InsightsController.QuestionRequest("How is my battery?");
        ResponseEntity<Map<String, String>> response =
                controller.askQuestion(VEHICLE_ID, request);

        assertEquals(HttpStatus.OK, response.getStatusCode());
        assertNotNull(response.getBody());
        assertEquals(VEHICLE_ID, response.getBody().get("vehicleId"));
        assertEquals("How is my battery?", response.getBody().get("question"));
        assertEquals("Your battery is in good condition.", response.getBody().get("answer"));
    }
}
