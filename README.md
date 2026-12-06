# VLogger (Vehicle Logger) 🚗📊

An end-to-end automotive diagnostics and telemetry platform for OBD-II vehicles.

## Overview

VLogger connects to your vehicle's OBD-II port via an ELM327 Bluetooth adapter, reads diagnostic trouble codes (DTCs), logs real-time telemetry data, and provides AI-powered insights through a backend analytics platform.

```mermaid
graph LR
    V[Vehicle<br/>OBD-II Port] <-->|ELM327<br/>Bluetooth SPP| M[Flutter Mobile App]
    M -->|WiFi / OTLP| B[Spring AI Backend]
    M ---|Local SQLite<br/>offline storage| DB[(Drift DB)]
    B --- IDB[(InfluxDB)]
    B --- LLM[LLM<br/>AI Insights]
```

## Features

### Mobile App (Flutter/Android)
- **Bluetooth Connection**: Discover and connect to ELM327 adapters with auto-reconnect
- **Diagnostics**: Read stored (Mode 03) and pending (Mode 07) DTCs, clear codes (Mode 04)
- **Telemetry Logging**: Real-time data at 1-10 Hz (RPM, speed, coolant, throttle, boost, etc.)
- **Vehicle Profiles**: YAML-based configuration for different vehicles (Lada Niva, BMW M140i)
- **Local Storage**: Drift (SQLite) persistence with session management
- **SimHub simulator**: A containerised, profile-driven ELM327-over-TCP simulator (`simhub/`) for development and testing without hardware

### Backend (Spring Boot + Spring AI)
- **OTEL Collector**: Receives telemetry via OpenTelemetry Protocol (OTLP)
- **InfluxDB**: Time-series storage with configurable retention
- **REST API**: Query vehicles, telemetry data, sessions, and statistics
- **AI Insights**: Agentic LLM with tool-calling for natural language vehicle analysis
- **Anomaly Detection**: Rule-based + AI-powered detection of unusual readings

## Quick Start

### Prerequisites
- Flutter SDK 3.x + Android SDK (API 29+)
- Podman + Podman Compose (for backend)
- Java 21 (for backend development)
- ELM327 Bluetooth adapter (for real vehicle testing)

### Mobile App (Development Mode)

```bash
cd frontend

# Install dependencies
flutter pub get

# Run with a real BLE ELM327 adapter (default)
flutter run

# Run against the SimHub simulator (no hardware needed; see simhub/README.md)
podman compose up --build simhub-lada-niva   # from the repository root (or docker compose)
flutter run --dart-define=ADAPTER_SOURCE=tcp
# TCP_ADAPTER_ENDPOINT defaults to 10.0.2.2:35000 (Android emulator -> host)
```

### Backend

```bash
# From the repository root: copy the environment file and edit your secrets
cp .env.example .env
# Edit .env with INFLUXDB_PASSWORD, INFLUXDB_TOKEN, OPENAI_API_KEY and other settings

# Start every service (InfluxDB, OTEL Collector, backend, one SimHub per vehicle)
podman compose up -d --build        # or: docker compose up -d --build

# Produce test data: the frontend reads a SimHub vehicle and uploads it to InfluxDB.
# SimHub is the only simulated data source (needs the Flutter SDK).
./backend/test/simhub-e2e.sh bmw_m140i    # or lada_niva, chevrolet_lacetti

# Verify the stored data through the backend API
./backend/test/verify-backend.sh http://localhost:8080 bmw_m140i

# Test LLM insights (requires valid API key)
./backend/test/verify-insights.sh
```

`compose.yaml` at the repository root is the only Compose file. Each module that ships an image owns a `Containerfile` (`backend/`, `simhub/`).

### Releases

Every merge to `main` runs the quality gates, then publishes `ghcr.io/<owner>/vlogger-backend`, `ghcr.io/<owner>/vlogger-simhub` and, when the Release is run with `artifact = web` (the default), `ghcr.io/<owner>/vlogger-web` (version tag, `latest`, SBOM, provenance, keyless cosign signature) and creates the `vX.Y.Z` tag and a GitHub Release (`.github/workflows/release.yml`). The version comes from the latest tag and conventional commits (`feat:` minor, `type!:` or `BREAKING CHANGE` major, otherwise patch). The Release is a **pre-release**. The frontend artifact is chosen by the `artifact` input of **Actions > Release > Run workflow** on `main`: `web` (default) publishes the Flutter web demo as the `vlogger-web` image for the cluster and demonstrations; `apk` builds the debug-signed `vlogger-X.Y.Z.apk` for testing on Android (slow). A push to `main` always releases the `web` artifact. To run released images: `VLOGGER_VERSION=X.Y.Z podman compose up --no-build`. To try the web demo locally: `cd frontend && tool/build_web.sh && podman compose --profile web up --build web` and open http://localhost:8081. The web demo has no Bluetooth or TCP adapter and stores its data in the browser; use the APK for the vehicle.

### Running Tests

```bash
# Flutter unit tests
cd vlogger_app
flutter test

# Flutter integration tests (in-process fake ELM327 server; the SimHub test skips itself)
flutter test test/integration/

# Flutter performance tests
flutter test test/performance/

# Backend Java tests
cd backend
./gradlew test
```

## Project Structure

```mermaid
graph TD
    subgraph "Repository Root (aaos/)"
        subgraph "frontend/ — Flutter Mobile"
            CORE[core/<br/>utils, constants, config]
            DATA[data/<br/>repositories, datasources, DB]
            DOMAIN[domain/<br/>entities, usecases, interfaces]
            PRES[presentation/<br/>screens, providers]
            ASSETS[assets/vehicle_profiles/]
            TESTS[test/<br/>unit, integration, performance]
        end
        subgraph "backend/ — Linux Services"
            CONFIG[config/<br/>OTEL Collector]
            BTEST[test/<br/>integration scripts]
            subgraph "vlogger-backend/ — Spring Boot"
                CTRL[controller/]
                SVC[service/]
                MODEL[model/]
                AI[ai/tools/]
            end
        end
        DOCS[docs/<br/>spec, plan, tasks]
    end
```

## Architecture

The project follows **Clean Architecture** (mobile) and **V-Model** development methodology:

```mermaid
graph TB
    subgraph "Mobile App"
        P[Presentation Layer<br/>Riverpod + Flutter Screens]
        D[Domain Layer<br/>Entities + Use Cases]
        DA[Data Layer<br/>Repositories + Datasources]
    end
    P --> D
    DA --> D
    DA --> BT[Bluetooth SPP]
    DA --> SQL[(SQLite / Drift)]

    subgraph "Backend"
        REST[REST Controllers]
        SVCS[Services<br/>Query + Insights]
        TOOLS[@Tool Skills<br/>TelemetryTools]
        INFLUX[(InfluxDB)]
        OTEL[OTEL Collector]
    end
    REST --> SVCS
    SVCS --> TOOLS
    TOOLS --> INFLUX
    OTEL --> INFLUX
```

See [`docs/spec.md`](docs/spec.md) for the current production system specification, [`docs/plan.md`](docs/plan.md) for architecture and design gates, and [`docs/tasks.md`](docs/tasks.md) for delivery and verification work.

## Vehicle Profiles

Vehicle-specific PID configurations are stored as YAML:

```yaml
# assets/vehicle_profiles/bmw_m140i.yaml
name: BMW M140i
year: 2018
protocol: ISO 15765-4 (CAN 11/500)
pids:
  - id: "0C"
    name: Engine RPM
    formula: "(A*256+B)/4"
    unit: rpm
    min: 0
    max: 7000
```

## API Endpoints

### Telemetry
| Method | Path | Description |
|--------|------|-------------|
| GET | `/api/telemetry/vehicles` | List all vehicles with data |
| GET | `/api/telemetry/latest/{vehicleId}` | Latest readings for vehicle |
| GET | `/api/telemetry/history/{vehicleId}` | Historical data (with time range) |
| GET | `/api/telemetry/sessions/{vehicleId}` | List driving sessions |

### AI Insights
| Method | Path | Description |
|--------|------|-------------|
| POST | `/api/insights/ask` | Natural language question about vehicle |
| GET | `/api/insights/last-trip/{vehicleId}` | AI analysis of last trip |
| GET | `/api/insights/health/{vehicleId}` | Vehicle health assessment |
| GET | `/api/insights/trips/{vehicleId}` | Trip summaries with insights |

## Development

### Adding a New Vehicle Profile

1. Create `frontend/assets/vehicle_profiles/<vehicle>.yaml`
2. Define supported PIDs with formulas and units
3. Add asset reference in `pubspec.yaml`
4. Add `simhub/vehicles/<vehicle>/scenario.yaml` and test against SimHub first

### SimHub Simulator

`simhub/` is a single vehicle-agnostic container image. A vehicle profile (`frontend/assets/vehicle_profiles/`) plus a scenario (`simhub/vehicles/<id>/scenario.yaml`) drive a virtual-CAN ECU that the app reaches through an ELM327 bridge on TCP port 35000. Select it at build time with `--dart-define=ADAPTER_SOURCE=tcp` and optionally `--dart-define=TCP_ADAPTER_ENDPOINT=host:port`. The TCP source is development-only and ignored in release builds. See `simhub/README.md`.

## Testing

| Category | Location | Framework |
|----------|----------|-----------|
| Unit (Flutter) | `frontend/test/core/`, `test/data/` | flutter_test + mockito |
| Integration (Flutter) | `frontend/test/integration/` | flutter_test + fake ELM327 TCP server |
| Performance (Flutter) | `frontend/test/performance/` | flutter_test + stopwatch |
| Unit (Backend) | `backend/src/test/` | JUnit 5 + Mockito |
| Unit + story (SimHub) | `simhub/engine/tests/` | pytest + ruff |
| Integration (Backend) | `backend/test/*.sh` | Shell scripts + curl |
| Hardware | `docs/plan.md` | Target-specific hardware verification is pending approved Android/CAN design gates |