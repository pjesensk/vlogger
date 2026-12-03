package com.vlogger.controller;

import com.vlogger.model.TelemetryDataPoint;
import com.vlogger.model.VehicleSummary;
import com.vlogger.service.TelemetryQueryService;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;

import java.time.Instant;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.when;

/**
 * Unit tests for TelemetryController.
 */
@ExtendWith(MockitoExtension.class)
class TelemetryControllerTest {

    @Mock
    private TelemetryQueryService queryService;

    @InjectMocks
    private TelemetryController controller;

    @Test
    @DisplayName("listVehicles should return OK with vehicle list")
    void listVehiclesReturnsOk() {
        Instant now = Instant.now();
        when(queryService.listVehicles()).thenReturn(
                List.of(new VehicleSummary("bmw_m140i", now)));

        ResponseEntity<List<VehicleSummary>> response = controller.listVehicles();

        assertEquals(HttpStatus.OK, response.getStatusCode());
        assertNotNull(response.getBody());
        assertEquals(1, response.getBody().size());
        assertEquals("bmw_m140i", response.getBody().getFirst().vehicleId());
    }

    @Test
    @DisplayName("getLatestReadings should return OK with readings map")
    void getLatestReadingsReturnsOk() {
        Instant now = Instant.now();
        TelemetryDataPoint dp = new TelemetryDataPoint(
                now, "bmw_m140i", "BMW M140i", "s1",
                "0C", "RPM", 3500, "rpm");
        when(queryService.getLatestReadings("bmw_m140i"))
                .thenReturn(Map.of("0C", dp));

        ResponseEntity<Map<String, TelemetryDataPoint>> response =
                controller.getLatestReadings("bmw_m140i");

        assertEquals(HttpStatus.OK, response.getStatusCode());
        assertNotNull(response.getBody());
        assertEquals(3500.0, response.getBody().get("0C").value());
    }

    @Test
    @DisplayName("queryHistory should use defaults when start/end are null")
    void queryHistoryUsesDefaults() {
        when(queryService.getHistory(eq("bmw_m140i"), any(), any(), eq(null)))
                .thenReturn(List.of());

        ResponseEntity<List<TelemetryDataPoint>> response =
                controller.queryHistory("bmw_m140i", null, null, null);

        assertEquals(HttpStatus.OK, response.getStatusCode());
        assertNotNull(response.getBody());
    }

    @Test
    @DisplayName("queryHistory should pass provided parameters")
    void queryHistoryPassesParams() {
        Instant start = Instant.parse("2026-01-01T00:00:00Z");
        Instant end = Instant.parse("2026-01-01T01:00:00Z");
        when(queryService.getHistory("bmw_m140i", start, end, "0C"))
                .thenReturn(List.of());

        ResponseEntity<List<TelemetryDataPoint>> response =
                controller.queryHistory("bmw_m140i", start, end, "0C");

        assertEquals(HttpStatus.OK, response.getStatusCode());
    }

    @Test
    @DisplayName("health should return UP status")
    void healthReturnsUp() {
        ResponseEntity<Map<String, String>> response = controller.health();

        assertEquals(HttpStatus.OK, response.getStatusCode());
        assertNotNull(response.getBody());
        assertEquals("UP", response.getBody().get("status"));
        assertEquals("vlogger-backend", response.getBody().get("service"));
    }
}
