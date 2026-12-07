package com.vlogger.controller;

import com.vlogger.model.VehicleSummary;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.thymeleaf.spring6.SpringTemplateEngine;
import org.thymeleaf.context.Context;
import org.thymeleaf.templateresolver.ClassLoaderTemplateResolver;

import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.regex.Pattern;

import static org.junit.jupiter.api.Assertions.assertEquals;

/**
 * Rendered-template regression coverage for R2-S01-AC1.
 */
class DashboardQuickInsightsTest {

    @Test
    @DisplayName("Quick Insights retains only the seven existing non-health actions")
    void quickInsightsRetainLabelsAndHandlers() {
        assertQuickInsights(List.of(new VehicleSummary("bmw_m140i", Instant.EPOCH)));
    }

    @Test
    @DisplayName("Quick Insights remains available without stored vehicle data")
    void quickInsightsRemainWithoutVehicles() {
        assertQuickInsights(List.of());
    }

    private void assertQuickInsights(List<VehicleSummary> vehicles) {
        ClassLoaderTemplateResolver resolver = new ClassLoaderTemplateResolver();
        resolver.setPrefix("templates/");
        resolver.setSuffix(".html");
        resolver.setTemplateMode("HTML");
        SpringTemplateEngine engine = new SpringTemplateEngine();
        engine.setTemplateResolver(resolver);
        Context context = new Context();
        context.setVariable("vehicles", vehicles);
        String html = engine.process("dashboard", context);

        var buttons = Pattern.compile(
                "<button\\b[^>]*class=\"quick-btn\"[^>]*onclick=\"([^\"]*)\"[^>]*>(.*?)</button>",
                Pattern.DOTALL).matcher(html);
        List<String> actions = new ArrayList<>();
        while (buttons.find()) {
            String label = buttons.group(2).replaceAll("<[^>]*>", "").trim();
            actions.add(label + ": " + buttons.group(1));
        }
        assertEquals(List.of(
                "Last Trip: askQuestion('Provide me insights to my last car travel')",
                "Anomalies: askQuestion('Are there any anomalies in my recent driving data?')",
                "Battery: askQuestion('How is my battery voltage trending?')",
                "Coolant: askQuestion('Is my coolant temperature normal?')",
                "Fuel: askQuestion('What is my fuel level and consumption pattern?')",
                "MIL/DTC: askQuestion('Is my check engine light on? What DTCs are stored?')",
                "Trip Stats: loadTrips()"), actions);
    }
}
