package com.vlogger.controller;

import com.vlogger.model.VehicleSummary;
import org.junit.jupiter.api.Test;
import org.thymeleaf.context.Context;
import org.thymeleaf.spring6.SpringTemplateEngine;
import org.thymeleaf.templateresolver.ClassLoaderTemplateResolver;

import java.time.Instant;
import java.util.List;
import java.util.regex.Pattern;

import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * Rendered-template coverage for the dedicated section in R2-S01-AC2.
 */
class DashboardHealthSectionTest {

    @Test
    void healthSectionIsLabeledAndSeparateFromChat() {
        assertHealthSection(List.of(new VehicleSummary("bmw_m140i", Instant.EPOCH)));
    }

    @Test
    void healthSectionExistsWithoutVehicleData() {
        assertHealthSection(List.of());
    }

    private void assertHealthSection(List<VehicleSummary> vehicles) {
        ClassLoaderTemplateResolver resolver = new ClassLoaderTemplateResolver();
        resolver.setPrefix("templates/");
        resolver.setSuffix(".html");
        resolver.setTemplateMode("HTML");
        SpringTemplateEngine engine = new SpringTemplateEngine();
        engine.setTemplateResolver(resolver);
        Context context = new Context();
        context.setVariable("vehicles", vehicles);
        String html = engine.process("dashboard", context);

        var section = Pattern.compile(
                "<section\\b[^>]*id=\"vehicle-health-check\"[^>]*"
                        + "aria-labelledby=\"vehicle-health-check-title\"[^>]*>(.*?)</section>",
                Pattern.DOTALL).matcher(html);
        assertTrue(section.find(), "A dedicated, accessible health section must be rendered");
        assertTrue(Pattern.compile(
                "<h2\\b[^>]*id=\"vehicle-health-check-title\"[^>]*>\\s*Vehicle Health Check\\s*</h2>")
                .matcher(section.group(1)).find(), "The section must have a visible heading");
        assertFalse(section.group(1).contains("ai-response"));
        int chatCard = html.indexOf("<div class=\"vl-card vl-card--insight mb-4\">");
        assertTrue(chatCard >= section.end(), "The health section must end before the chat card begins");
        assertTrue(html.indexOf("id=\"ai-response\"", chatCard) > chatCard,
                "The independent chat response area must remain present");
        assertFalse(section.find(), "Render only one dedicated health section");
    }
}
