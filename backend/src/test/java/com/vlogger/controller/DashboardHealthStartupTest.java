package com.vlogger.controller;

import org.junit.jupiter.api.Test;

import java.nio.charset.StandardCharsets;
import java.util.concurrent.TimeUnit;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Runs the page-load health request checks for R2-S02-AC1 without external services. */
class DashboardHealthStartupTest {

    @Test
    void selectedVehicleStartsHealthAnalysisOnPageLoad() throws Exception {
        Process process = new ProcessBuilder("node", "src/test/js/dashboard-health-startup.cjs")
                .redirectErrorStream(true)
                .start();
        boolean finished = process.waitFor(30, TimeUnit.SECONDS);
        if (!finished) {
            process.destroyForcibly();
        }
        assertTrue(finished, "Dashboard startup checks must finish within 30 seconds");
        String output = new String(process.getInputStream().readAllBytes(), StandardCharsets.UTF_8);
        assertEquals(0, process.exitValue(), output);
    }
}
