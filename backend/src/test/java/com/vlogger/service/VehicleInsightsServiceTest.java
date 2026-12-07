package com.vlogger.service;

import com.vlogger.ai.tools.TelemetryTools;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.ai.chat.client.ChatClient;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/**
 * Unit tests for VehicleInsightsService — agentic LLM integration.
 * <p>
 * Task: G.1f (deferred from F.12)
 * Verifies: FR-701 (analyze telemetry patterns using LLM)
 * Verifies: FR-705 (natural language summaries of vehicle health)
 * Verifies: FR-706 (allow user to query vehicle data in natural language)
 * <p>
 * Tests the service layer that orchestrates LLM tool-calling.
 * Mocks ChatClient to avoid real LLM calls during unit testing.
 */
@ExtendWith(MockitoExtension.class)
class VehicleInsightsServiceTest {

    @Mock
    private ChatClient.Builder chatClientBuilder;

    @Mock
    private ChatClient chatClient;

    @Mock
    private ChatClient.ChatClientRequestSpec requestSpec;

    @Mock
    private ChatClient.CallResponseSpec callResponseSpec;

    @Mock
    private TelemetryTools telemetryTools;

    private VehicleInsightsService service;

    @BeforeEach
    void setUp() {
        // Chain the builder mocks
        when(chatClientBuilder.defaultSystem(anyString())).thenReturn(chatClientBuilder);
        when(chatClientBuilder.defaultTools(any())).thenReturn(chatClientBuilder);
        when(chatClientBuilder.build()).thenReturn(chatClient);

        service = new VehicleInsightsService(chatClientBuilder, telemetryTools);
    }

    @Test
    @DisplayName("askAboutVehicle returns LLM response for valid question")
    void askAboutVehicleReturnsResponse() {
        // Arrange
        String expectedResponse = "Your BMW M140i had a 25-minute trip with average RPM of 2800.";
        when(chatClient.prompt()).thenReturn(requestSpec);
        when(requestSpec.user(anyString())).thenReturn(requestSpec);
        when(requestSpec.call()).thenReturn(callResponseSpec);
        when(callResponseSpec.content()).thenReturn(expectedResponse);

        // Act
        String result = service.askAboutVehicle("bmw_m140i", "How was my last trip?");

        // Assert
        assertThat(result).isEqualTo(expectedResponse);
    }

    @Test
    @DisplayName("askAboutVehicle returns error message on LLM failure")
    void askAboutVehicleReturnsErrorOnFailure() {
        // Arrange
        when(chatClient.prompt()).thenReturn(requestSpec);
        when(requestSpec.user(anyString())).thenReturn(requestSpec);
        when(requestSpec.call()).thenThrow(new RuntimeException("API unavailable"));

        // Act
        String result = service.askAboutVehicle("bmw_m140i", "How is my car?");

        // Assert
        assertThat(result).contains("unable to analyze");
        assertThat(result).contains("API unavailable");
    }

    @Test
    @DisplayName("analyzeLastTrip delegates to askAboutVehicle with trip-focused prompt")
    void analyzeLastTripDelegatesToAsk() {
        // Arrange
        String expectedResponse = "Trip summary: 30min drive, max speed 120km/h, health score: 8/10";
        when(chatClient.prompt()).thenReturn(requestSpec);
        when(requestSpec.user(anyString())).thenReturn(requestSpec);
        when(requestSpec.call()).thenReturn(callResponseSpec);
        when(callResponseSpec.content()).thenReturn(expectedResponse);

        // Act
        String result = service.analyzeLastTrip("bmw_m140i");

        // Assert
        assertThat(result).isEqualTo(expectedResponse);
        verify(chatClient).prompt();
    }

    @Test
    @DisplayName("analyzeVehicleHealth delegates to askAboutVehicle with health-focused prompt")
    void analyzeVehicleHealthDelegatesToAsk() {
        // Arrange
        String expectedResponse = "Vehicle health: 9/10. All systems nominal.";
        when(chatClient.prompt()).thenReturn(requestSpec);
        when(requestSpec.user(anyString())).thenReturn(requestSpec);
        when(requestSpec.call()).thenReturn(callResponseSpec);
        when(callResponseSpec.content()).thenReturn(expectedResponse);

        // Act
        String result = service.analyzeVehicleHealth("bmw_m140i");

        // Assert
        assertThat(result).isEqualTo(expectedResponse);
        verify(chatClient).prompt();
    }

    @Test
    @DisplayName("each health analysis invokes the model independently, including after failure")
    void healthAnalysisDoesNotReusePriorResults() {
        when(chatClient.prompt()).thenReturn(requestSpec);
        when(requestSpec.user(anyString())).thenReturn(requestSpec);
        when(requestSpec.call()).thenReturn(callResponseSpec);
        when(callResponseSpec.content())
                .thenReturn("first synthetic assessment")
                .thenThrow(new IllegalStateException("Model offline"))
                .thenReturn("fresh synthetic assessment");

        assertThat(service.analyzeVehicleHealth("bmw_m140i")).isEqualTo("first synthetic assessment");
        assertThat(service.analyzeVehicleHealth("bmw_m140i")).contains("unable to analyze");
        assertThat(service.analyzeVehicleHealth("bmw_m140i")).isEqualTo("fresh synthetic assessment");

        verify(chatClient, times(3)).prompt();
        verify(requestSpec, times(3)).call();
        var prompts = org.mockito.ArgumentCaptor.forClass(String.class);
        verify(requestSpec, times(3)).user(prompts.capture());
        assertThat(prompts.getAllValues()).allSatisfy(prompt ->
                assertThat(prompt).doesNotContain("first synthetic assessment", "fresh synthetic assessment"));
    }

    @Test
    @DisplayName("service is constructed with system prompt and tools configured")
    void serviceConfiguredWithSystemPromptAndTools() {
        // Verify the builder was called with system prompt and tools during setUp
        verify(chatClientBuilder).defaultSystem(anyString());
        verify(chatClientBuilder).defaultTools(telemetryTools);
        verify(chatClientBuilder).build();
    }
}
