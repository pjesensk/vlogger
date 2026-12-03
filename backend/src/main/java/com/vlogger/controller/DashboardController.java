package com.vlogger.controller;

import com.vlogger.service.TelemetryQueryService;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;

/**
 * Web dashboard controller serving the Thymeleaf-based UI.
 * Provides vehicle telemetry visualization and LLM-powered Q&A interface.
 */
@Controller
public class DashboardController {

    private final TelemetryQueryService telemetryQueryService;

    public DashboardController(TelemetryQueryService telemetryQueryService) {
        this.telemetryQueryService = telemetryQueryService;
    }

    @GetMapping("/")
    public String dashboard(Model model) {
        var vehicles = telemetryQueryService.listVehicles();
        model.addAttribute("vehicles", vehicles);
        return "dashboard";
    }
}
