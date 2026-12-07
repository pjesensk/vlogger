package com.vlogger.controller;

import org.junit.jupiter.api.Test;

import java.nio.charset.StandardCharsets;
import java.util.concurrent.TimeUnit;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;

/** Executes the dashboard's real JavaScript with isolated DOM and network doubles (R2-S01-AC4). */
class DashboardInteractionTest {

    @Test
    void chatAndQuickInsightsRemainIndependentOfHealthSection() throws Exception {
        Process process = new ProcessBuilder("node", "src/test/js/dashboard-interactions.cjs")
                .redirectErrorStream(true)
                .start();
        boolean finished = process.waitFor(30, TimeUnit.SECONDS);
        if (!finished) {
            process.destroyForcibly();
        }
        assertTrue(finished, "Dashboard interaction checks must finish within 30 seconds");
        String output = new String(process.getInputStream().readAllBytes(), StandardCharsets.UTF_8);
        assertEquals(0, process.exitValue(), output);
    }
}
