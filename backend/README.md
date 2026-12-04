# VLogger Backend

Spring Boot application with Spring AI providing telemetry storage, query APIs,
and LLM-powered vehicle health insights.

## Architecture

```mermaid
graph LR
    A[Flutter App<br/>Android] -->|OTLP/gRPC :4317| B[OTEL Collector]
    B -->|InfluxDB Line Protocol| C[InfluxDB 2.7]
    D[Spring Boot<br/>+ Spring AI] -->|Flux Queries :8086| C
    D -->|OpenAI-compatible API| E[LLM Provider<br/>OpenAI / Ollama]
```

## Quick Start

### Prerequisites
- Podman + podman-compose
- Java 25+ (for local dev without containers)

### Run with Podman Compose

```bash
# From the repository root (the only Compose file is ../compose.yaml)
cp .env.example .env
# Edit .env with your secrets (InfluxDB password and token, OpenAI key)

podman compose up -d --build
```

The image is built from `backend/Containerfile` with `VERSION` as a build argument. Released images are published as `ghcr.io/<owner>/vlogger-backend:X.Y.Z`.

### Run Spring Boot locally (dev mode)

```bash
# Start InfluxDB + OTEL Collector only (from the repository root)
podman compose up -d otel-collector influxdb

# Run Spring Boot
cd backend
./gradlew bootRun
```

### Test Data & Verify

There are no hand-written telemetry fixtures. SimHub is the only simulated data source: the frontend reads a SimHub vehicle over the ELM327 TCP transport and uploads it with `InfluxDbUploader`, exactly as it would for a physical adapter.

```bash
cd backend/test

# SimHub -> frontend -> InfluxDB, then verify-backend.sh (needs the stack and the Flutter SDK)
./simhub-e2e.sh bmw_m140i        # or lada_niva, chevrolet_lacetti

# Verify backend API for a vehicle (7 checks)
./verify-backend.sh http://localhost:8080 bmw_m140i

# Verify AI insights endpoint (requires LLM)
./verify-insights.sh http://localhost:8080 bmw_m140i
```

### Telemetry record schema

Every stored record, from a real ELM327 adapter or SimHub, has the single schema written by `influxdb_uploader.dart` (FR-PROD-014):

```
prometheus,vehicle_id=<id>,pid=<HEX>,metric_name=<profile name>,unit=<profile unit> gauge=<float> <ns>
```

Analytics key on the hex `pid` tag. `metric_name` is the vehicle profile's PID name (for example `Engine RPM`) and differs per profile.

## API Endpoints

### Telemetry
| Method | Path | Description |
|--------|------|-------------|
| GET | `/api/v1/telemetry/vehicles` | List known vehicles |
| GET | `/api/v1/telemetry/{id}/latest` | Latest readings per PID |
| GET | `/api/v1/telemetry/{id}/history` | Historical data query |
| GET | `/api/v1/telemetry/health` | Service health check |

**Query parameters for `/history`:**
- `start` — ISO 8601 timestamp (default: 1h ago)
- `end` — ISO 8601 timestamp (default: now)
- `pid` — PID code filter (optional, e.g., "0C" for RPM)

### AI Insights
| Method | Path | Description |
|--------|------|-------------|
| GET | `/api/v1/insights/{id}/health` | AI health analysis (current + recent trip context) |
| GET | `/api/v1/insights/{id}/last-trip` | AI analysis of most recent driving session |
| GET | `/api/v1/insights/{id}/trips?limit=5` | Raw trip summaries with PID statistics |
| POST | `/api/v1/insights/{id}/ask` | Ask natural-language question about vehicle |

**POST body for `/ask`:**
```json
{"question": "Provide me the insights to my last car travel"}
```

**Example questions supported:**
- "Provide me insights to my last car travel"
- "Is my coolant temperature normal?"
- "Was there anything unusual on my last trip?"
- "How is my battery voltage trending?"

### Actuator
| Method | Path | Description |
|--------|------|-------------|
| GET | `/actuator/health` | Application health |
| GET | `/actuator/info` | Application info |
| GET | `/actuator/metrics` | Spring metrics |

## Configuration

See `src/main/resources/application.yaml` for all config options.

Key environment variables:
- `INFLUXDB_URL` — InfluxDB connection URL
- `INFLUXDB_TOKEN` — InfluxDB auth token
- `INFLUXDB_ORG` — InfluxDB organization
- `INFLUXDB_BUCKET` — InfluxDB bucket name
- `SPRING_AI_OPENAI_BASE_URL` — LLM endpoint (OpenAI, Ollama, etc.)
- `SPRING_AI_OPENAI_API_KEY` — LLM API key

## Testing OTEL Pipeline

Send sample OTLP metrics:
```bash
curl -X POST http://localhost:4318/v1/metrics \
  -H "Content-Type: application/json" \
  -d '{"resourceMetrics":[{"resource":{"attributes":[{"key":"vehicle.id","value":{"stringValue":"test_car"}}]},"scopeMetrics":[{"metrics":[{"name":"engine_rpm","gauge":{"dataPoints":[{"asDouble":2500,"timeUnixNano":"1700000000000000000"}]}}]}]}]}'
```

## Tech Stack

- **Runtime**: Java 25, Spring Boot 3.4
- **AI**: Spring AI with OpenAI-compatible models
- **Database**: InfluxDB 2.7 (time-series)
- **Telemetry**: OpenTelemetry Collector (OTLP → InfluxDB)
- **Containers**: Podman Compose
- **Build**: Gradle (Kotlin DSL)
