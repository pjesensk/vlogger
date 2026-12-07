package com.vlogger.controller;

import org.junit.jupiter.api.Test;

import java.nio.charset.StandardCharsets;
import java.util.concurrent.TimeUnit;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Executes loading-state checks for R2-S02-AC3 with local DOM/network doubles. */
class DashboardHealthLoadingTest {

    @Test
    void pendingAnalysisReplacesAnyPriorAssessment() throws Exception {
        Process process = new ProcessBuilder("node", "src/test/js/dashboard-health-loading.cjs")
                .redirectErrorStream(true)
                .start();
        boolean finished = process.waitFor(30, TimeUnit.SECONDS);
        if (!finished) {
            process.destroyForcibly();
        }
        assertTrue(finished, "Dashboard loading checks must finish within 30 seconds");
        String output = new String(process.getInputStream().readAllBytes(), StandardCharsets.UTF_8);
        assertEquals(0, process.exitValue(), output);
    }
}
