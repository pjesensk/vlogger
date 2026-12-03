package com.vlogger.controller;

import com.vlogger.model.VehicleSummary;
import com.vlogger.service.TelemetryQueryService;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.ui.ConcurrentModel;
import org.springframework.ui.Model;

import java.time.Instant;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.mockito.Mockito.when;

/**
 * Unit tests for DashboardController.
 */
@ExtendWith(MockitoExtension.class)
class DashboardControllerTest {

    @Mock
    private TelemetryQueryService telemetryQueryService;

    @InjectMocks
    private DashboardController controller;

    @Test
    @DisplayName("dashboard should return template name and add vehicles to model")
    void dashboardReturnsTemplateWithVehicles() {
        Instant now = Instant.now();
        List<VehicleSummary> vehicles = List.of(
                new VehicleSummary("bmw_m140i", now),
                new VehicleSummary("lada_niva", now));
        when(telemetryQueryService.listVehicles()).thenReturn(vehicles);

        Model model = new ConcurrentModel();
        String viewName = controller.dashboard(model);

        assertEquals("dashboard", viewName);
        assertNotNull(model.getAttribute("vehicles"));
        assertEquals(vehicles, model.getAttribute("vehicles"));
    }

    @Test
    @DisplayName("dashboard should handle empty vehicle list")
    void dashboardHandlesEmptyVehicleList() {
        when(telemetryQueryService.listVehicles()).thenReturn(List.of());

        Model model = new ConcurrentModel();
        String viewName = controller.dashboard(model);

        assertEquals("dashboard", viewName);
        assertEquals(List.of(), model.getAttribute("vehicles"));
    }
}
