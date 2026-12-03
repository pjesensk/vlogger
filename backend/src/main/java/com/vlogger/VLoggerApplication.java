package com.vlogger;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;

/**
 * VLogger Backend Application.
 * <p>
 * Spring Boot application providing:
 * - Telemetry query API (InfluxDB)
 * - LLM-powered vehicle health insights (Spring AI)
 * - Custom dashboards (Thymeleaf + HTMX)
 */
@SpringBootApplication
public class VLoggerApplication {

    public static void main(String[] args) {
        SpringApplication.run(VLoggerApplication.class, args);
    }
}
