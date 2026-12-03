package com.vlogger.service;

import com.vlogger.ai.tools.TelemetryTools;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.ai.chat.client.ChatClient;
import org.springframework.stereotype.Service;

/**
 * Agentic LLM service for vehicle telemetry analysis.
 * <p>
 * Uses Spring AI's tool-calling (function calling) mechanism to let the LLM
 * autonomously decide which InfluxDB queries to execute based on the user's question.
 * The LLM has access to tools defined in {@link TelemetryTools} and can call them
 * in sequence to gather the data it needs before generating a response.
 * <p>
 * Architecture:
 * <pre>
 * User Question → LLM Agent → [tool call: findSessions] → InfluxDB
 *                            → [tool call: getStatistics] → InfluxDB
 *                            → [tool call: checkAnomalies] → InfluxDB
 *                            → Final synthesized answer to user
 * </pre>
 * <p>
 * Implements: FR-701 (analyze telemetry patterns using LLM)
 * Implements: FR-702 (detect anomalies in telemetry data)
 * Implements: FR-705 (natural language summaries of vehicle health)
 * Implements: FR-706 (allow user to query vehicle data in natural language)
 */
@Service
public class VehicleInsightsService {

    private static final Logger log = LoggerFactory.getLogger(VehicleInsightsService.class);

    private final ChatClient chatClient;
    private final TelemetryTools telemetryTools;

    private static final String SYSTEM_PROMPT = """
            You are an expert automotive telemetry analyst for the VLogger platform.
            You help vehicle owners understand their car's health and driving data.
            
            You have access to tools that query the vehicle telemetry database (InfluxDB).
            Use these tools to retrieve data BEFORE answering the user's question.
            
            Available tools:
            - listVehicles: Discover available vehicles
            - getLatestReadings: Get current sensor values for a vehicle
            - getHistoricalData: Query telemetry over a time range, optionally filtered by PID
            - getStatistics: Get min/max/mean aggregates for a vehicle over time
            - findSessions: Detect driving sessions/trips by finding gaps in data
            - checkAnomalies: Check for threshold violations (overheating, low voltage, over-rev,
              idle instability, fuel trim drift, lean O2 sensor, vacuum leaks)
            
            Strategy for answering questions:
            1. First, identify which vehicle the user is asking about
            2. Use findSessions to find relevant trip/session times
            3. Use getStatistics or getHistoricalData to get actual data for that period
            4. Use checkAnomalies to flag any issues
            5. Synthesize findings into a clear, actionable response
            
            PID reference:
            - 0C = Engine RPM
            - 0D = Vehicle Speed (km/h)
            - 05 = Coolant Temperature (°C)
            - 42 = Battery Voltage (V)
            - 0B = Intake Manifold Pressure / Boost (kPa)
            - 11 = Throttle Position (%)
            - 06 = Short-Term Fuel Trim Bank 1 (%)
            - 07 = Long-Term Fuel Trim Bank 1 (%)
            - 14 = O2 Sensor B1S1 Voltage (V)
            - 10 = MAF Air Flow Rate (g/s)
            
            Idle instability troubleshooting guide (use when RPM < 600 or fuel trims > 10%):
            - High LTFT (>10%) + High STFT (>15%) → chronic lean condition (vacuum leak, faulty MAF, or dirty injectors)
            - O2 B1S1 stuck below 0.2V → confirms lean mixture (not enough fuel or too much air)
            - MAP > 50 kPa at idle (speed = 0) → vacuum leak allowing unmetered air
            - Low MAF at idle (< 2 g/s) → possible MAF sensor failure or intake restriction
            - RPM hunting (large variance at idle) + elevated fuel trims → likely IAC valve fault or vacuum leak
            - Troubleshooting priority: 1) Check for vacuum leaks (MAP + fuel trims), 2) MAF sensor health,
              3) IAC valve, 4) O2 sensor response, 5) Injector flow
            
            When responding:
            - Be specific — reference actual values from the tool results
            - Explain automotive concepts in accessible, enthusiast-friendly terms
            - Flag anomalies clearly with ⚠️ markers
            - Provide actionable recommendations
            - If asked about a "trip" or "travel", use findSessions first to locate it
            - Format structured analysis with clear sections
            """;

    public VehicleInsightsService(ChatClient.Builder chatClientBuilder,
                                   TelemetryTools telemetryTools) {
        this.chatClient = chatClientBuilder
                .defaultSystem(SYSTEM_PROMPT)
                .defaultTools(telemetryTools)
                .build();
        this.telemetryTools = telemetryTools;
    }

    /**
     * Ask a natural-language question about vehicle telemetry.
     * The LLM agent will autonomously call tools to query InfluxDB and synthesize an answer.
     * <p>
     * Supports questions like:
     * - "Provide me the insights to my last car travel"
     * - "Is my coolant temperature normal?"
     * - "Was there anything unusual on my last trip?"
     * - "How is my battery voltage trending?"
     * - "Compare my last two trips"
     * <p>
     * Implements: FR-706
     *
     * @param vehicleId Vehicle identifier (provided as context)
     * @param question  User's natural-language question
     * @return AI-generated answer based on actual telemetry data
     */
    public String askAboutVehicle(String vehicleId, String question) {
        log.info("Processing agentic question for vehicle {}: {}", vehicleId, question);

        String userPrompt = String.format("""
                Vehicle ID: %s
                
                User's question: %s
                
                Use your tools to query the telemetry database and provide a comprehensive,
                data-driven answer. Always retrieve actual data before responding.
                """, vehicleId, question);

        try {
            String response = chatClient.prompt()
                    .user(userPrompt)
                    .call()
                    .content();

            log.info("Agentic analysis complete for vehicle: {}", vehicleId);
            return response;
        } catch (Exception e) {
            log.error("Agentic analysis failed for vehicle: {}", vehicleId, e);
            return "I'm unable to analyze your vehicle data right now. Error: " + e.getMessage();
        }
    }

    /**
     * Analyze the most recent trip for a vehicle.
     * Convenience method that wraps the agentic ask with a trip-focused question.
     * <p>
     * Implements: FR-701, FR-705
     */
    public String analyzeLastTrip(String vehicleId) {
        return askAboutVehicle(vehicleId,
                "Analyze my most recent driving session/trip in detail. " +
                "Find the session, get statistics for it, check for any anomalies, " +
                "and provide a comprehensive trip summary with a health score (1-10).");
    }

    /**
     * Analyze overall vehicle health.
     * <p>
     * Implements: FR-705
     */
    public String analyzeVehicleHealth(String vehicleId) {
        return askAboutVehicle(vehicleId,
                "Provide a comprehensive vehicle health assessment. " +
                "Check current readings, review recent sessions, look for anomalies, " +
                "and rate overall vehicle health on a 1-10 scale with recommendations.");
    }
}
