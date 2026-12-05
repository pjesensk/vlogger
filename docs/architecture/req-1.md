# Req. 1 — Solution architecture: VLogger core vehicle telemetry application

**Status:** Approved
**Requirement:** `docs/requirements/requirements.md`, section `## Req. 1 — Introduce the VLogger application for vehicle telemetry predictive insights` (Jira `KAN-4`; specification approved by merge commit `0a3837a`, 2026-12-05, Proxy Product Owner approval per the merge-commit rule; the approval checkbox in the file is still unticked)
**Architect:** Pavol Jesensky (approved 2026-12-05)
**Created:** 2026-12-05 · **Last reviewed:** 2026-12-05
**Repositories:** this monorepo (`frontend/`, `backend/`, `simhub/`, `.github/`) · platform/GitOps repository: not available in this session (cluster statements are assumptions)

## 1. Change summary

Req. 1 makes the existing Flutter app a complete, offline-capable core: it launches without any optional service, connects to an approved telemetry source (ELM327 over BLE or over TCP to the SimHub simulator), shows current values and explicit capture states, and keeps readings in the local Drift store across restarts. The change is mostly in `frontend/` (state model for current versus unavailable data, retention, interrupted-session recovery, and the no-data and connection UI on the telemetry screen) and in verification (`simhub/` and `frontend/test/`). Synchronization and backend analytics are optional consumers and are not changed by this architecture. `backend/` and the `simhub/` engine and image are untouched by the core path; `.github/` changes only for repeatable verification and release evidence. The Android surface, the source transport choice beyond the simulator path, the retention policy, and the stale-value threshold stay open gates (DG-R1-001, DG-R1-002, DG-R1-004, DG-R1-006).

## 1a. Document and diagram set (step 2a, code-verified)

This solution architecture is a set of flat files in this folder (`req-1-*`). Start here, then follow the links:

| Document | Content |
| --- | --- |
| `req-1-diagram-index.md` | index of all 25 diagrams, conventions, render check |
| `req-1-context.mmd`, `req-1-use-cases.mmd`, `req-1-components.mmd`, `req-1-deployment.mmd` | C4-style context, use cases, components, deployment |
| `req-1-classes-domain.mmd`, `req-1-classes-data.mmd`, `req-1-classes-proposed.mmd` | UML class views (existing and proposed) |
| `req-1-er.mmd`, `req-1-data-model.md` | Drift schema, InfluxDB record, invariants |
| `req-1-state-connection.mmd`, `req-1-state-capture.mmd`, `req-1-state-session.mmd` | state machines |
| `req-1-seq-*.mmd` (7 files) | sequences: startup, connect, capture, source loss, restart, outage, upload |
| `req-1-activity-polling.mmd`, `req-1-activity-stop.mmd` | activities |
| `req-1-dfd-0.mmd`, `req-1-dfd-1.mmd`, `req-1-dfd-2-lineage.mmd`, `req-1-data-flow.md` | data flow levels 0–2, data dictionary, lineage, privacy |
| `req-1-quality-scenarios.md` | quality attribute scenarios with response measures |
| `req-1-threat-model.mmd`, `req-1-threat-model.md` | trust boundaries, STRIDE, release blockers |
| `req-1-findings.md` | 15 code findings with evidence and the list of corrections to this file |
| `req-1-delivery.mmd` | gates and Stories dependency view (feedback only) |

**Corrections to this file** (from `req-1-findings.md`): the reconnect rows describe three attempts, but the code makes one attempt (F-03); the Drift timestamp is stored at second precision (F-02); a stop during a poll cycle can block later cycles in the same run (F-01, new). Sections 4.5.2 and 6 are read with these corrections until the Architect revises them.

## 2. Requirement inventory

| ID | Summary | Kind |
| --- | --- | --- |
| FR-R1-001 | Build, install, launch, and show the main telemetry screen without optional services | Functional |
| FR-R1-002 | Connect to the approved telemetry source and continuously process configured telemetry | Functional |
| FR-R1-003 | Clearly communicate connection, disconnection, source-error, capture, no-data, invalid, and recovery states | Functional |
| FR-R1-004 | Refresh values on valid telemetry; flag unavailable, invalid, incomplete, or non-current values; never present them as current | Functional |
| FR-R1-005 | Store captured telemetry locally and keep it after close and reopen under the retention policy | Functional |
| FR-R1-006 | Acquisition, display, and local persistence continue when sync, backend, analytics, network, or model services are unavailable | Functional |
| FR-R1-007 | Ship user-facing install, connection, operation, and recovery instructions and accepted known limitations | Functional |
| NFR-R1-001 | Invalid, incomplete, unavailable, interrupted, and recovered input does not crash the application | Quality |
| NFR-R1-002 | A repeatable procedure with an approved source or simulator verifies the core workflows | Quality |
| NFR-R1-003 | Release evidence identifies environment, app version, source/profile version, checks, result, limitations, approver | Quality |
| NFR-R1-004 | Frontend owns acquisition, display, storage, and sync; SimHub publishes only to its isolated endpoint and holds no backend credentials | Quality |
| NFR-R1-005 | Environment, source/profile, retention policy, and optional-service configuration are recorded with the evidence | Quality |
| AC-R1-001 | Build, install, and launch in the supported environment with optional services unavailable; main screen accessible | Acceptance |
| AC-R1-002 | With an approved source, configured telemetry is received continuously and the connected/capturing state is visible | Acceptance |
| AC-R1-003 | Disconnect, error, or no valid data shows a clear indication and unavailable data is not shown as current | Acceptance |
| AC-R1-004 | Known valid readings refresh the matching values and can be traced to the input | Acceptance |
| AC-R1-005 | Readings stored locally while backend and sync are unavailable remain after close and reopen | Acceptance |
| AC-R1-006 | Invalid, incomplete, interrupted, then recovered input: no crash, clear feedback, retained data, current only on valid input | Acceptance |
| AC-R1-007 | Installation, connection, operation, recovery, limitations, and executed evidence are available; Business Owner accepts limitations | Acceptance |
| AC-R1-008 | Optional services become unreachable mid-capture; a later distinct reading appears as current and is retrievable after restart | Acceptance |
| EC-R1-001 | Backend, sync, analytics, network, or model unavailable: launch, capture, display, and persistence continue | Edge case |
| EC-R1-002 | Malformed or incomplete telemetry: stay usable and mark data invalid, incomplete, or unavailable | Edge case |
| EC-R1-003 | Source lost during capture: clear state change, retained records, testable recovery | Edge case |
| EC-R1-004 | Restart after capture: retained data accessible within the retention policy | Edge case |
| EC-R1-005 | Prior value exists but current input is unavailable: prior value not shown as current | Edge case |
| DG-R1-001 | Supported Android surface and device/deployment criteria | Design gate (Open) |
| DG-R1-002 | CAN-to-Android transport and approved source (ELM327 paths only; Android-native/raw CAN not selected) | Design gate (Partially resolved) |
| DG-R1-003 | Versioned CAN/simulator profile and approved golden readings | Design gate (Open) |
| DG-R1-004 | Retention policy: duration, capacity, deletion, retrieval | Design gate (Open) |
| DG-R1-005 | Synchronization contract (optional to core) | Design gate (Open) |
| DG-R1-006 | Stale-value presentation and threshold | Design gate (Open) |
| DG-R1-007 | Scope of "predictive insights" in the title: this requirement or a separate one | Design gate (Open) |

Inventory total: 32 IDs (7 FR, 5 NFR, 8 AC, 5 EC, 7 DG).

## 3. Current-state baseline (evidence)

| Area | Exists today | Evidence |
| --- | --- | --- |
| App start | `main.dart` opens `HomeScreen`; no backend call on start | `frontend/lib/main.dart`, `frontend/test/widget_test.dart` |
| Source transport (BLE) | `BluetoothBleDatasourceImpl` implements `BluetoothDatasource` over `flutter_blue_plus` | `frontend/lib/data/datasources/bluetooth_ble_datasource_impl.dart` |
| Source transport (TCP) | `TcpElm327DatasourceImpl` for `host:port`; selected by `ADAPTER_SOURCE=tcp`; ignored in release builds | `frontend/lib/data/datasources/tcp_elm327_datasource_impl.dart`, `frontend/lib/core/config/app_config.dart` |
| Shared ELM327 framing | `ElmResponseFramer` (`>` prompt framing) and `Elm327Parser` | `frontend/lib/core/utils/elm_response_framer.dart`, `frontend/lib/core/utils/elm327_parser.dart` |
| Connection state machine | `BluetoothRepositoryImpl`: scanning, connecting, initializing, connected, reconnecting, disconnected; linear-backoff reconnect (3 attempts); one command in flight | `frontend/lib/data/repositories/bluetooth_repository_impl.dart` |
| Polling | `TelemetryRepositoryImpl`: timer-driven sequential PID queries at 1–10 Hz; failed PIDs are skipped silently in `_pollCycle` | `frontend/lib/data/repositories/telemetry_repository_impl.dart` |
| Live state | `TelemetryController` keeps `latestReadings` and an event log capped at 5000 entries; no timestamp-based staleness | `frontend/lib/presentation/providers/telemetry_providers.dart` |
| Telemetry screen | Event log, empty state, error banner; no connection-loss or no-data indication | `frontend/lib/presentation/screens/telemetry/telemetry_screen.dart` (no reference to the connection state) |
| Connection screen | Shows connection state and errors | `frontend/lib/presentation/screens/connection/connection_screen.dart` |
| Local store | Drift `vlogger.sqlite`: `Sessions`, `TelemetryReadings`, `DtcEvents`; 1 s batch flush; sessions history screen | `frontend/lib/data/datasources/local_db/app_database.dart`, `frontend/lib/presentation/screens/sessions/sessions_screen.dart` |
| Retention | `deleteSessionsOlderThan` and `AppConfig.dataRetentionDays` (365) exist but are not called from application code | `app_database.dart`, `app_config.dart` (grep: no callers) |
| Interrupted sessions | `interrupted` status is read and displayed; nothing writes it; a session left `active` after process death is never closed | `telemetry_repository_impl.dart`, `sessions_screen.dart` |
| Upload | Manual only, from the telemetry screen (`UploadController.uploadSession`); writes line protocol directly to InfluxDB (`POST /api/v2/write`), not to the backend | `frontend/lib/presentation/providers/telemetry_providers.dart`, `frontend/lib/presentation/screens/telemetry/telemetry_screen.dart`, `frontend/lib/data/datasources/influxdb_uploader.dart` |
| Release permissions | `INTERNET` is declared only in the `debug` and `profile` manifests; the `main` manifest has Bluetooth and location permissions only. A release APK therefore cannot reach InfluxDB, so manual upload cannot work in release builds | `frontend/android/app/src/main/AndroidManifest.xml`, `frontend/android/app/src/debug/AndroidManifest.xml`, `frontend/android/app/src/profile/AndroidManifest.xml` |
| Upload credentials | `AppConfig.influxDbToken` has a development default compiled into the client | `frontend/lib/core/config/app_config.dart` |
| Backend | Spring Boot dashboard and analytics reading InfluxDB; `VehicleInsightsService` and `TelemetryTools.checkAnomalies` | `backend/src/main/java/com/vlogger/`, `backend/Containerfile` |
| OTEL Collector | Configured with OTLP receivers and an InfluxDB exporter; no frontend OTLP path in the telemetry flow | `backend/config/otel-collector.yaml`, `compose.yaml` |
| SimHub | One vehicle-agnostic image; ELM327 over TCP :35000 from a profile and a scenario; non-root; read-only; no backend route | `simhub/Containerfile`, `simhub/engine/src/vsim/`, `simhub/engine/tests/test_container.py` |
| Compose | `backend` and `simhub` networks never shared; SimHub published on `127.0.0.1:35000/35001/35002` | `compose.yaml` |
| Release | `release.yml` builds `ghcr.io/<owner>/vlogger-backend` and `vlogger-simhub` images (digests, SBOM, cosign) and a debug-signed APK pre-release | `.github/workflows/release.yml`, `docs/plan.md` |
| Tests | Frontend unit and integration tests with an in-process fake ELM327 server; SimHub engine suite; `quality-gates.sh`. Flutter tests were not run in the Req. 1 baseline session. | `frontend/test/`, `frontend/test/support/fake_elm327_server.dart`, `quality-gates.sh` |

## 4. Architecture views

### 4.1 Context

```mermaid
flowchart LR
    U[Vehicle operator] --> APP[VLogger Flutter app]
    SUP[Support / Tester] -.->|guides and evidence| APP
    OBD[Physical ELM327 BLE adapter] -- ELM327 over BLE --> APP
    SH[SimHub simulator<br/>synthetic ECU] -- ELM327 over TCP --> APP
    APP -- optional upload, manual --> BE[VLogger backend and InfluxDB]
    BE --> LLM[(OpenAI-compatible model endpoint)]
    JIRA[(Jira Cloud)] -.- REQ[Requirement pipeline]
    subgraph TRUST1[Trust boundary: vehicle and adapter]
        OBD
        SH
    end
    subgraph TRUST2[Trust boundary: device]
        APP
    end
    subgraph TRUST3[Trust boundary: backend network]
        BE
        LLM
    end
    classDef changed fill:#fce5cd,stroke:#e69138,color:#000
    classDef unchanged fill:#d9ead3,stroke:#6aa84f,color:#000
    class APP changed
    class OBD,SH,BE,LLM unchanged
```

The device is the trust boundary that matters for the core path. Only the device needs to work when everything beyond it is down.

### 4.2 Containers

```mermaid
flowchart LR
    subgraph Device[Android device or development host]
        APP[Flutter app<br/>Drift store vlogger.sqlite<br/>changed]
    end
    subgraph SimHubNet[Compose network simhub]
        SH1[simhub-lada-niva :35000]
        SH2[simhub-bmw-m140i :35000]
        SH3[simhub-chevrolet-lacetti :35000]
    end
    subgraph BackendNet[Compose network backend]
        INF[(InfluxDB 2.7)]
        OT[OTEL Collector<br/>unchanged]
        BE[backend image<br/>Spring Boot<br/>unchanged]
        BE --> INF
        OT --> INF
    end
    SH1 -- TCP ELM327 host port 35000 --> APP
    SH2 -- TCP ELM327 host port 35001 --> APP
    SH3 -- TCP ELM327 host port 35002 --> APP
    APP -- HTTP line protocol, manual upload --> INF
    classDef changed fill:#fce5cd,stroke:#e69138,color:#000
    classDef unchanged fill:#d9ead3,stroke:#6aa84f,color:#000
    class APP changed
    class OT,BE,INF,SH1,SH2,SH3 unchanged
```

| Element | Responsibility | Technology | New / changed / unchanged |
| --- | --- | --- | --- |
| Flutter app (`frontend/`) | Acquisition, decoding, state model, display, local persistence, manual upload | Flutter, Dart, Drift (SQLite), `flutter_blue_plus` | Changed: state model, retention, recovery, screen states |
| SimHub simulator (`simhub/`) | Synthetic ECU on a virtual CAN bus; ELM327 bridge over TCP | Python `vsim` engine, `python:3.12-slim` | Unchanged (verification source) |
| InfluxDB 2.7 | Time-series store for the backend and for manual upload | InfluxDB | Unchanged |
| OTEL Collector | Configured OTLP-to-InfluxDB pipeline; not on the frontend path | `otel/opentelemetry-collector-contrib:0.104.0` | Unchanged |
| Backend | Dashboard, analytics, optional AI insights | Spring Boot (JDK 25) | Unchanged for Req. 1 |
| Physical ELM327 BLE adapter | Physical source (existing path) | BLE GATT | Unchanged (physical source, not in CI) |
| Model endpoint | Optional advisory analytics | OpenAI-compatible endpoint | Unchanged, optional |

### 4.3 Components (changed modules only)

| Module | Component | Responsibility | Status (existing / proposed) |
| --- | --- | --- | --- |
| `frontend/lib/presentation/providers` | `TelemetryController` and `TelemetryState` | Holds latest readings plus a per-PID `lastValidAt` timestamp; derives `current`, `stale`, `invalid`, `noData` per PID and a capture state | Existing class, proposed state fields |
| `frontend/lib/presentation/providers` | `CaptureStatus` (state derivation) | Pure function from connection state, last valid time, and threshold to the user-visible state; no I/O | Proposed |
| `frontend/lib/data/repositories` | `TelemetryRepositoryImpl._pollCycle` | Reports per-PID failure (`invalid` or `noData`) to the controller instead of skipping silently | Existing method, proposed behaviour |
| `frontend/lib/data/repositories` | `TelemetryRepositoryImpl` startup recovery | On start, marks sessions left `active` as `interrupted`, using the latest stored reading timestamp | Proposed |
| `frontend/lib/data/datasources/local_db` | `AppDatabase.deleteSessionsOlderThan` | Applies the retention policy at startup and after each session stop; the policy values come from DG-R1-004 | Existing method, proposed caller |
| `frontend/lib/core/config` | `AppConfig.dataRetentionDays` | Retention input; value is a placeholder until DG-R1-004 closes | Existing constant |
| `frontend/lib/presentation/screens/telemetry` | `TelemetryScreen` status header | Shows connection, capture, and freshness, and dims or hides values that are not current | Existing screen, proposed header |
| `frontend/test` | Fault and golden-reading tests | Use `fake_elm327_server.dart` and `simhub` golden frames | Existing helper, proposed tests |
| `simhub/` | No change | Used as-is as the approved synthetic source | Existing |

### 4.4 Deployment

```mermaid
flowchart LR
    subgraph REPO[This repository]
        CI[ci.yml<br/>PR: gates and image builds, no push] --> REL[release.yml<br/>push to main]
        REL --> IMG[ghcr.io/owner/vlogger-backend:X.Y.Z<br/>ghcr.io/owner/vlogger-simhub:X.Y.Z]
        REL --> APK[vlogger-X.Y.Z.apk<br/>debug-signed pre-release]
    end
    subgraph LOCAL[Local development]
        CF[compose.yaml at repository root] --> SVC[influxdb, otel-collector, backend, simhub x3]
    end
    subgraph GITOPS[Platform / GitOps repository: not available]
        HELM[Helm chart and values<br/>assumption] --> NS[Namespace<br/>assumption]
        TF[Terraform modules<br/>assumption] --> K8S[Kubernetes cluster<br/>assumption]
    end
    IMG -. consumed by .-> HELM
```

| Environment | Unit | Source of truth | Secrets from | Evidence or assumption |
| --- | --- | --- | --- | --- |
| Local | root `compose.yaml` (`${VAR:?}` for secrets) | this repository | `.env` (git-ignored, `backend/.env` present) | Evidence (`compose.yaml`) |
| Build | `frontend/android/app/build.gradle.kts` debug-signed APK | this repository | none | Evidence (`docs/plan.md`) |
| Cluster | Helm chart, namespace, ingress, secret store | GitOps repository | secret store | Assumption: not readable in this session |

This repository produces versioned images and the APK. Cluster deployment belongs to the GitOps repository (VLG-REL). The Android app is not deployed to a cluster.

### 4.5 Dynamic views

**4.5.1 Launch without optional services (AC-R1-001, EC-R1-001)**

```mermaid
sequenceDiagram
    participant U as Operator
    participant M as main.dart
    participant H as HomeScreen
    participant D as Local Drift store
    participant B as Backend / InfluxDB
    U->>M: start app
    M->>D: open vlogger.sqlite (local)
    M->>H: show main telemetry screen
    Note over B: unreachable, not contacted at start
    H-->>U: idle state, capture inactive, no values shown
```

**4.5.2 Source connection and source loss (AC-R1-002, AC-R1-003, EC-R1-003)**

```mermaid
sequenceDiagram
    participant A as Adapter or SimHub
    participant R as BluetoothRepositoryImpl
    participant P as TelemetryRepositoryImpl
    participant C as TelemetryController
    participant S as Telemetry screen
    participant D as Local store
    R->>A: ATZ, ATE0, ATL0, ATS0, ATSP0
    A-->>R: OK
    R-->>C: connected
    loop polling at 1 to 10 Hz
        P->>A: 010C
        A-->>P: 41 0C ... >
        P->>C: reading (lastValidAt = now)
        C->>S: current value
        P->>D: batch write, 1 s flush
    end
    A--xR: source lost or timeout
    R-->>C: reconnecting (attempt 1 of 3)
    C->>S: connection state, values marked not current
    alt reconnect fails
        R-->>C: disconnected
        C->>S: source lost, retained records kept
    else reconnect succeeds
        R-->>C: connected
        C->>S: capturing again after valid input
    end
```

**4.5.3 Restart and recovery (AC-R1-005, EC-R1-004; empty local store case)**

```mermaid
sequenceDiagram
    participant U as Operator
    participant APP as App startup
    participant D as Local Drift store
    participant H as Sessions screen
    U->>APP: start app after process death or close
    APP->>D: list sessions
    alt store is empty
        D-->>APP: no sessions
        APP-->>H: empty history, no error
    else sessions exist
        D-->>APP: sessions, some with status active
        APP->>D: mark active sessions as interrupted, endTime from last reading
        APP->>D: delete sessions older than retention policy (DG-R1-004)
        APP-->>H: history with interrupted status
    end
    U->>H: open a session
    H->>D: read readings
    D-->>H: readings, unchanged by restart
```

**4.5.4 Mid-capture optional-service outage (AC-R1-008, EC-R1-001)**

```mermaid
sequenceDiagram
    participant A as SimHub
    participant F as Frontend
    participant D as Local store
    participant B as Backend / InfluxDB
    participant U as Operator
    F->>B: reachable at start (test fixture)
    A->>F: known readings before outage
    F->>D: persist readings
    B--xF: outage (optional service stops)
    A->>F: known distinct reading after outage
    F->>U: value shown as current
    F->>D: persist reading (no sync attempted on the capture path)
    U->>F: restart app
    F->>D: read readings
    D-->>U: pre- and post-outage readings retrievable
```

**4.5.5 Manual upload, optional and off the capture path (DG-R1-005)**

```mermaid
sequenceDiagram
    participant U as Operator
    participant T as Telemetry screen
    participant D as Local store
    participant UP as InfluxDbUploader
    participant I as InfluxDB
    U->>T: Upload session
    T->>D: flush write buffer, read session readings
    T->>UP: uploadReadings(vehicleId, readings)
    UP->>I: POST /api/v2/write precision ns
    alt success
        I-->>UP: 2xx
        UP-->>T: true
    else unavailable
        I--xUP: connection refused
        UP-->>T: false, readings remain in the local store
    end
```

This flow is the current implementation. The target sync contract is gated (DG-R1-005, ADR-req-1-006); see section 5.

## 5. Interface contracts

| Interface | Provider → consumer | Protocol / format | Version | Auth | Errors / retry | Owner | Status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| IF-R1-01 Physical adapter over BLE | ELM327 BLE adapter → app (`BluetoothBleDatasourceImpl`) | BLE GATT, ELM327 ASCII, `>` prompt framing | Existing (ELM327 text, Vgate iCar Pro BLE 4.0) | OS BLE pairing (assumption; not specified in repository) | 10 s response timeout (`elmResponseTimeoutMs`); up to 3 retries per command (`obdCommandMaxRetries`); reconnect up to 3 times (`btMaxReconnectAttempts`) with linear backoff (2 s × attempt); then `disconnected` | Frontend (Developer) | Existing; acceptance gated by DG-R1-001/002/003 |
| IF-R1-02 Simulator over TCP | SimHub `simhub-<vehicle>` :35000 (host :35000/35001/35002) → app (`TcpElm327DatasourceImpl`) | TCP, ELM327 ASCII, `\r`-terminated commands, `>`-framed responses | Existing (`vsim` engine, profile and scenario v1) | None; plaintext, unauthenticated | Same retry and reconnect rules as IF-R1-01; `NO DATA` and `UNABLE TO CONNECT` for source loss | SimHub (Tester) | Existing; simulator-only path, debug and profile builds only (`AppConfig.useTcpAdapter`); acceptance gated by DG-R1-003 |
| IF-R1-03 Adapter source selection | Build configuration → app | `--dart-define=ADAPTER_SOURCE=ble\|tcp`, `TCP_ADAPTER_ENDPOINT` | Existing | Build-time | Invalid value falls back to `ble` | Frontend | Existing |
| IF-R1-04 Vehicle profile assets | `frontend/assets/vehicle_profiles/*.yaml` → frontend decoder and SimHub engine (read-only mount) | YAML: PID, name, unit, formula, range | Existing | Not applicable (bundled asset) | Missing or malformed profile is rejected at load (`VehicleProfileLoader`) | Shared: Architect and domain owner (DG-R1-003) | Existing; versioning gated by DG-R1-003 |
| IF-R1-05 Local store | Application → Drift `vlogger.sqlite` (`Sessions`, `TelemetryReadings`, `DtcEvents`) | SQLite via Drift, schema version 1 | Existing (schema 1; retention and interrupted-status changes need no schema change; assumption to verify) | Device file access (app sandbox) | Write error: data stays in the in-memory buffer and is re-queued for the next flush | Frontend | Existing |
| IF-R1-06 Live state (internal) | `TelemetryRepositoryImpl` → `TelemetryController` → screens | Dart stream of `PidReading`, plus proposed per-PID `lastValidAt`, `CaptureStatus` | Proposed (v1, internal) | In process | Stale or missing reading produces `noData` or `stale`, not an error | Frontend | Proposed |
| IF-R1-07 Manual upload | App → InfluxDB HTTP `POST /api/v2/write?precision=ns` | Line protocol `prometheus,vehicle_id,pid,metric_name,unit gauge` (FR-PROD-014) | Existing | `Authorization: Token` from `AppConfig.influxDbToken` (development default compiled in) | Best-effort; returns `false`; readings stay local; no retry queue | Frontend, with Architect for DG-R1-005 | Gate DG-R1-005 (sync contract); the current token-in-client behaviour is a release limitation and is not approved |
| IF-R1-08 Backend and analytics | Backend → InfluxDB (`InfluxDbConfig`, Flux); backend → model endpoint | HTTP, Flux, OpenAI-compatible chat | Existing | Token and API key from `.env` or GitHub or cluster secrets (never in the app) | Analytics optional; dashboard works when the model fails (FR-PROD-004) | Backend | Existing, optional; not on the core path |
| IF-R1-09 Sync contract (durable, idempotent, acknowledged) | App → backend ingestion | Not defined | Not defined | Not defined | Not defined | Architect | Gate DG-R1-005; not selected; Req. 1 does not depend on it |
| IF-R1-10 OTLP OTEL path | Collector :4317/:4318 → InfluxDB | OTLP, InfluxDB exporter | Existing (`backend/config/otel-collector.yaml`) | Collector token from `.env` | Collector `memory_limiter` and `batch` | Backend | Existing; not used by the app telemetry flow (plan.md: OTLP documentation is historical) |

## 6. Quality attributes and failure behaviour

| NFR / EC | Tactic | Element | Planned verification |
| --- | --- | --- | --- |
| FR-R1-001, EC-R1-001 (offline launch) | No network call on start; app opens from local state | `main.dart`, `HomeScreen` | AC-R1-001 smoke test with optional services stopped (T-R1-001) |
| FR-R1-006, AC-R1-005, EC-R1-001 (offline capture) | Capture and store are local; upload only from a user action (`UploadController`); no sync call in polling | `TelemetryRepositoryImpl`, `AppDatabase` | Dashboard-independent integration test, optional outage (T-R1-005) |
| FR-R1-003, FR-R1-004, EC-R1-005, AC-R1-003 (stale and unavailable values) | Per-PID `lastValidAt`; `CaptureStatus` derivation; prior value is shown as stale, never as current; threshold is a parameter | `TelemetryController`, `CaptureStatus` (proposed) | Fault-injection and golden-reading tests (T-R1-003); threshold value gated by DG-R1-006 |
| FR-R1-002, AC-R1-002 (continuous processing) | Polling at configured rate; sequential PID queries; one command in flight | `TelemetryRepositoryImpl`, `BluetoothRepositoryImpl` | Existing tests (`bluetooth_repository_impl_test.dart`, `tcp_elm327_datasource_impl_test.dart`, `full_obd_flow_test.dart`) |
| EC-R1-002, NFR-R1-001 (malformed input) | Parser and framer reject bad frames; `_pollCycle` records a per-PID failure instead of skipping it silently | `Elm327Parser`, `ElmResponseFramer`, `PidParser`, `TelemetryRepositoryImpl._pollCycle` | Parser and framer unit tests; new malformed-frame test (T-R1-003) |
| EC-R1-003, AC-R1-006 (source loss and recovery) | Reconnect with bounded attempts; state is pushed to the UI; recovered input resumes current only after valid data | `BluetoothRepositoryImpl._attemptReconnect`, `TelemetryController` | Fault-injection test with a stopped SimHub container (T-R1-003, T-R1-006) |
| EC-R1-004, FR-R1-005 (restart) | Drift persistence; startup recovery of `active` sessions (proposed); retention pruning (proposed, DG-R1-004) | `AppDatabase`, `TelemetryRepositoryImpl` (proposed startup step) | Restart test (T-R1-004) |
| NFR-R1-002, NFR-R1-003 (repeatable evidence) | Versioned procedure and evidence record | `docs/verification/` (proposed), SimHub profiles and scenarios | Executed evidence record (T-R1-006) |
| NFR-R1-004 (ownership) | Simulator has no backend route or credentials; frontend owns sync | `simhub/Containerfile`, `compose.yaml` (`simhub` network), `test_container.py` | Container isolation test (existing), configuration review |
| NFR-R1-005 (recorded configuration) | Evidence record captures profile version, `ADAPTER_SOURCE`, retention value, and optional-service state | Verification record (proposed) | Release checklist (T-R1-008) |
| Observability | `[OBD-CMD]` log lines; state stream; no telemetry export from the app | `BluetoothRepositoryImpl`, `TelemetryController` | Log review in verification record |
| Resource bounds | Event log capped at 5000 entries; 1 s batch flush; buffer re-queued on error | `TelemetryState.maxLogEntries`, `TelemetryRepositoryImpl` | Performance test `pid_query_latency_test.dart` |

## 7. Architecture decision records

### ADR-req-1-001 — Derive capture and freshness state in the frontend from connection state and last valid reading time

- **Status:** Proposed · **Gate:** DG-R1-006 (threshold only)
- **Context:** AC-R1-003 and EC-R1-005 require that unavailable values are never shown as current. Today the controller keeps `latestReadings` forever and `_pollCycle` drops failures silently, so the last value stays on screen after loss.
- **Options:** 1. Mark values stale only in the UI widget — simple, but the logic is not testable and each screen repeats it. 2. Derive a per-PID state (`current`, `stale`, `invalid`, `noData`) and a capture state (`notConnected`, `connecting`, `awaitingData`, `capturing`, `sourceLost`) in one pure function in the frontend state layer, with the stale threshold as a parameter — testable with golden readings and fault injection; chosen option. 3. Derive freshness in the backend from InfluxDB — rejected: the live display would depend on the backend, which violates FR-R1-006.
- **Decision:** Option 2, with the threshold value pending DG-R1-006.
- **Consequences:** `TelemetryState` gains `lastValidAt` per PID. Screens read derived values only. A threshold is a build-time parameter until the Proxy PO and UX owner decide it.

### ADR-req-1-002 — Enforce retention locally at startup and after session stop

- **Status:** Proposed · **Gate:** DG-R1-004
- **Context:** `AppConfig.dataRetentionDays` (365) and `AppDatabase.deleteSessionsOlderThan` exist, but nothing calls them. EC-R1-004 and AC-R1-005 require retained data within an agreed policy.
- **Options:** 1. Enforce at startup only — simple, but a long-running app never prunes. 2. Enforce at startup and after each session stops — bounded growth with no background job; chosen option. 3. Background scheduler — rejected for Req. 1: more platform risk on Android and no requirement for it.
- **Decision:** Option 2 once DG-R1-004 sets duration, capacity, and deletion behaviour. Until then, no pruning runs and the limitation is recorded.
- **Consequences:** Pruning must delete `TelemetryReadings` before `Sessions` (already done by `deleteSession`). Capacity-based limits are not in the design and need a new decision if DG-R1-004 requires them.

### ADR-req-1-003 — Recover orphaned sessions as `interrupted` at startup

- **Status:** Proposed · **Gate:** none
- **Context:** A session left `active` after process death keeps that status forever. The `interrupted` status is already defined and displayed (`LoggingSession`, `sessions_screen.dart`) but never written.
- **Options:** 1. Leave as `active` — misleading history. 2. At startup, mark every `active` session as `interrupted`, with `endTime` set to its last reading time; chosen option. 3. Keep a heartbeat table — more accurate, but it adds a write path and a schema change for no stated requirement.
- **Decision:** Option 2.
- **Consequences:** The startup step runs before the first screen is shown and must not block the core path. Readings already stored are kept (AC-R1-005).

### ADR-req-1-004 — Android surface (Android Auto, Android Automotive OS, or both) is not selected

- **Status:** Proposed · **Gate:** DG-R1-001
- **Context:** The specification leaves the surface open. The plan states that Android Auto projection and AAOS are different surfaces and that Flutter UI and direct CAN access are not assumed on either.
- **Options:** 1. Phone app (current Flutter target) with BLE adapter — existing evidence, but not an in-vehicle surface. 2. Android Auto projection — restricted UI, must be validated. 3. AAOS — native platform, must be validated.
- **Decision:** Pending DG-R1-001. This design targets the existing Flutter Android app as the implementation baseline and does not claim the surface is approved.
- **Consequences:** Target acceptance (AC-R1-001 on the supported target, T-R1-001) and end-user guidance (T-R1-007) stay blocked. No code change is implied by this ADR.

### ADR-req-1-005 — Source transport: ELM327 text behind `BluetoothDatasource`; Android-native or raw CAN not selected

- **Status:** Proposed · **Gate:** DG-R1-002, DG-R1-003
- **Context:** Req. 1 requires an approved source. The plan's approved simulator path is ELM327 over TCP in front of a virtual-CAN ECU. The physical BLE ELM327 adapter path exists. Raw CAN or Android-native CAN access is not selected.
- **Options:** 1. Keep ELM327 text over BLE and TCP behind the existing interface (chosen; code exists and the plan records it as approved for the simulator). 2. Add a raw CAN adapter path — requires a new transport and a safety-aware review. 3. Android-native CAN access — not assumed available (plan.md).
- **Decision:** Option 1 is the working baseline for Req. 1 acceptance. The source is approved only for the ELM327 paths; no other source may proceed (DG-R1-002). Golden readings for acceptance wait for DG-R1-003.
- **Consequences:** No new transport in Req. 1. OEM frame-mapping equivalence is not claimed. SimHub output is synthetic.

### ADR-req-1-006 — Keep upload manual and off the capture path; the target sync contract is gated

- **Status:** Proposed · **Gate:** DG-R1-005
- **Context:** Current upload writes line protocol directly from the app to InfluxDB with a token compiled into the client, which conflicts with the production rule that clients carry no InfluxDB credentials. Req. 1 needs capture to continue with the backend unavailable (AC-R1-008).
- **Options:** 1. Keep manual direct write (current) — works, but the credential placement is a release limitation. 2. Route sync through a backend ingestion API with per-device identity and acknowledgements — the target described in the plan; needs its own review and is not selected. 3. Remove upload from Req. 1 scope — reduces risk but conflicts with the existing manual feature.
- **Decision:** Pending DG-R1-005. Req. 1 depends only on option 1 being off the capture path. Option 2 is recorded as the target.
- **Consequences:** The development token default is a release limitation to be accepted or fixed before release (T-R1-005). No durable sync is claimed.

### ADR-req-1-007 — Predictive insights are an optional backend consumer, not part of the core path

- **Status:** Proposed · **Gate:** DG-R1-007
- **Context:** The title of `KAN-4` names predictive insights; the specification reads this conservatively as optional backend analytics. The backend already has `VehicleInsightsService`, `TelemetryTools.checkAnomalies`, and `backend/test/verify-insights.sh`.
- **Options:** 1. Include insights in Req. 1 — would require model dependency and acceptance criteria not in the specification. 2. Exclude insights from Req. 1 and keep the backend as an optional consumer (chosen). 3. Create a separate requirement for insights later.
- **Decision:** Option 2 is the working assumption. Option 3 applies if the Business Owner so decides.
- **Consequences:** No insight claim in release notes. FR-R1-006 holds whether or not the backend and model run.

### ADR-req-1-008 — Verify the core path with a versioned SimHub-driven procedure and app-level fault injection

- **Status:** Proposed · **Gate:** DG-R1-003 for golden values
- **Context:** NFR-R1-002 needs a repeatable procedure. Existing tests cover the parsers, the datasources, and SimHub engine behaviour, but no app-level fault test and no restart test.
- **Options:** 1. Manual test script only — cheap, not repeatable. 2. Flutter integration tests against `fake_elm327_server.dart` plus a versioned, scripted SimHub run for the release evidence (chosen). 3. Hardware-only evidence — cannot run in CI; kept as optional target evidence.
- **Decision:** Option 2. Hardware evidence is added later.
- **Consequences:** No Flutter SDK was on the PATH in the authoring session, so Flutter test results are unverified here until `./quality-gates.sh` runs.

## 8. Traceability matrix

| Requirement ID | Architecture element(s) | ADR | Planned verification | Candidate Story |
| --- | --- | --- | --- | --- |
| FR-R1-001 | `main.dart`, `HomeScreen`, build artifact | 004 | Launch smoke test, target launch record | R1-S01 |
| FR-R1-002 | IF-R1-01, IF-R1-02, `BluetoothRepositoryImpl`, `TelemetryRepositoryImpl` polling | 005 | Source functional test (existing tests; target test pending) | R1-S02 |
| FR-R1-003 | `TelemetryController` capture state, `CaptureStatus`, `TelemetryScreen` status header, `ConnectionScreen` | 001 | Fault-injection and UI state tests | R1-S03 |
| FR-R1-004 | `TelemetryController` per-PID state, `lastValidAt` | 001 | Golden-reading and stale-value tests | R1-S03 |
| FR-R1-005 | `AppDatabase`, `TelemetryRepositoryImpl` storage, startup recovery, retention | 002, 003 | Offline persistence and restart test | R1-S04 |
| FR-R1-006 | Local-only capture and storage path; upload off the capture path; IF-R1-07 gated | 006 | Outage integration test, optional-service loss | R1-S05 |
| FR-R1-007 | Operator and support documentation (not in repository yet) | none | Support review against R1-S06 evidence | R1-S07 |
| NFR-R1-001 | Parser and framer, `_pollCycle` failure recording, state derivation | 001 | Malformed-input and fault tests | R1-S03 |
| NFR-R1-002 | SimHub profiles and scenarios, fake ELM327 server, procedure | 008 | Versioned procedure and executed record | R1-S06 |
| NFR-R1-003 | Verification record (proposed) | 008 | Evidence record review | R1-S06, R1-S08 |
| NFR-R1-004 | `simhub/Containerfile`, `compose.yaml` network split, `AppConfig` upload boundary | 006 | `test_container.py`, configuration review | R1-S05 |
| NFR-R1-005 | Evidence record fields (profile version, `ADAPTER_SOURCE`, retention, optional services) | 008 | Release checklist | R1-S06, R1-S08 |
| AC-R1-001 | App launch with no network call | 004 | Offline launch procedure or smoke test | R1-S01 |
| AC-R1-002 | Source connection and capture state | 005 | Source or simulator functional test | R1-S02 |
| AC-R1-003 | Derived capture and stale state | 001 | Fault-injection test | R1-S03 |
| AC-R1-004 | Per-PID refresh from known input | 001 | Golden-reading display test | R1-S03 |
| AC-R1-005 | Drift store, retention, orphan recovery | 002, 003 | Offline persistence and restart test | R1-S04 |
| AC-R1-006 | Parser, framer, reconnect, derived state | 001 | Resilience and recovery test | R1-S03, R1-S06 |
| AC-R1-007 | Documentation and release checklist | none | Release checklist | R1-S07, R1-S08 |
| AC-R1-008 | Local capture path with upload off capture path | 006 | Outage integration test with known readings | R1-S05 |
| EC-R1-001 | Local-only launch, capture, and store | 004, 006 | Outage test | R1-S05 |
| EC-R1-002 | Parser, framer, state derivation | 001 | Malformed-frame test | R1-S03 |
| EC-R1-003 | Reconnect, `sourceLost` state | 001, 005 | Fault injection with SimHub stop | R1-S02, R1-S03 |
| EC-R1-004 | Drift persistence, retention, orphan recovery | 002, 003 | Restart test | R1-S04 |
| EC-R1-005 | Stale state derivation | 001 | Stale-value test | R1-S03 |
| DG-R1-001 | ADR-req-1-004; target for launch and guidance | 004 | Target acceptance | R1-S01, R1-S07, R1-S08 |
| DG-R1-002 | ADR-req-1-005 (ELM327 only) | 005 | Source acceptance | R1-S02 |
| DG-R1-003 | IF-R1-02 profile and golden readings | 005, 008 | Golden-reading approval | R1-S06 |
| DG-R1-004 | ADR-req-1-002 retention | 002 | Retention test | R1-S04, R1-S08 |
| DG-R1-005 | IF-R1-07, IF-R1-09; ADR-req-1-006 | 006 | Sync out of scope for Req. 1 acceptance | R1-S05 (boundary only) |
| DG-R1-006 | ADR-req-1-001 threshold parameter | 001 | Threshold approval | R1-S03, R1-S08 |
| DG-R1-007 | ADR-req-1-007 | 007 | Business Owner scope decision | R1-S08 |

Coverage: 32 of 32 inventory IDs (7 FR, 5 NFR, 8 AC, 5 EC, 7 DG) appear in this matrix.

## 9. Delivery impact

| Repository / module | Change | Order | Depends on |
| --- | --- | --- | --- |
| `frontend/` (`presentation/providers`) | `lastValidAt` per PID; `CaptureStatus` derivation; stale and no-data state | 1 | DG-R1-006 for threshold value (default may be parameterised) |
| `frontend/` (`data/repositories`) | `_pollCycle` records per-PID failures; startup orphan recovery | 1 | none |
| `frontend/` (`presentation/screens/telemetry`) | Status header with connection, capture, freshness | 2 | state derivation |
| `frontend/` (`data/datasources/local_db`, `core/config`) | Retention caller; retention values | 2 | DG-R1-004 |
| `frontend/test/` | Golden-reading, malformed-frame, fault-injection, restart and outage tests | 1 (in parallel with the changes they cover) | `fake_elm327_server.dart` |
| `simhub/` | No change; used as the synthetic source for the procedure | none | DG-R1-003 for golden values |
| `backend/` | No change for Req. 1 | none | none |
| `.github/` | Quality-gate run and evidence capture (CI already runs gates; Flutter run to confirm) | 3 | none |
| Documentation (`README.md`, `docs/verification/`) | End-user and support guidance; evidence record | 4 | DG-R1-001, R1-S06 evidence |
| GitOps repository | None: this repository produces artifacts only | none | not available |

**Feedback for 2b (Scrum Master / Jira batch):** this architecture does not edit the batch.
- R1-S04 mixes an ungated increment (orphan-session recovery, ADR-req-1-003) with a gated one (retention, ADR-req-1-002, DG-R1-004). The Story may need its remaining scope stated so the first part can be evidenced as done.
- R1-S03 mixes the derived state model (threshold value gated by DG-R1-006) with the fault-injection tests. Consider an explicit dependency of the tests on the state model.
- R1-S05 (AC-R1-008) asserts retrieval after restart, so it depends on the restart behaviour in R1-S04.
- `docs/tasks.md` lists blockers DG-R1-001, 003, 004 and 006 on Stories; DG-R1-002, DG-R1-005 and DG-R1-007 are not listed as blockers there. Check whether they should be.

**Feedback for the Proxy PO:**
- The specification status line in `docs/requirements/requirements.md` (Specification section) reads "Draft … needs Proxy Product Owner approval again" and the approval checkbox is unticked with the approver "_pending_". Approval was taken from merge commit `0a3837a` per the repository rule. Please record the approver name and date in the section so the status matches.
- FR-R1-002 and AC-R1-002 depend on an approved telemetry source, but DG-R1-002 and DG-R1-003 are open. The specification should state which source (the ELM327 BLE or TCP simulator path) counts for acceptance, or accept that Req. 1 cannot close until the gates are decided.
- The specification does not state whether a development InfluxDB token in the client is acceptable for release. The repository rule says production clients carry no InfluxDB credentials. This needs a Business Owner decision (DG-R1-005 or a new gate).
- The specification has no acceptance criterion for the stale-value threshold value. DG-R1-006 leaves it open; AC-R1-003 cannot be tested without it.
- The Architect could not find a retention value. DG-R1-004 is open, and `AppConfig.dataRetentionDays` is a placeholder of 365 days.

## 10. Security, safety and risks

- **Trust boundaries (STRIDE):**
  - Adapter or SimHub → app: spoofing of readings (a plain TCP socket has no authentication); tampering in transit; denial of service by flooding. Control: TCP path only in debug and profile builds (`AppConfig.useTcpAdapter`); BLE pairing by the OS; the frontend validates each response with the parser and framer and marks invalid frames.
  - App → InfluxDB: information disclosure of the token compiled into the client; spoofing of the endpoint through `INFLUXDB_URL`. Control: the token must move to the sync design (DG-R1-005), not stay in the client; the release build must not ship the development default.
  - App local store: tampering or disclosure on a lost device. Control: app sandbox; retention limits; no secrets stored in the database.
  - SimHub → backend: none by design. Control: the `simhub` network is never shared with `backend`, SimHub has no route to the backend network (`compose.yaml`, `simhub/engine/tests/test_container.py`).
- **Secrets:** The app holds only `INFLUXDB_TOKEN` through `AppConfig` with a development default (limitation). The backend reads its token and model key from `.env` (git-ignored; `backend/.gitignore`) or from the cluster secret store (assumption for the GitOps repository). SimHub holds none. The repository rule is that production images contain no credentials; confirm against the Containerfiles during review.
- **Safety statement:** No ASIL or ISO 26262 compliance is claimed. Stale and misleading values are a driver-distraction risk (NFR-PROD-005). Evidence for on-road use needs an approved assessment before release. No OEM frame-mapping equivalence is claimed; SimHub output is labelled synthetic.

| Risk | Likelihood | Impact | Mitigation |
| --- | --- | --- | --- |
| Last value shown as current after source loss (misleading data) | High (today's code keeps values) | High | ADR-req-1-001; fault-injection test; DG-R1-006 threshold |
| Retention never enforced; storage grows without bound | High (today) | Medium | ADR-req-1-002; DG-R1-004 decision |
| Orphaned `active` sessions after process death | Medium | Low | ADR-req-1-003 |
| Development InfluxDB token compiled into the client and shipped | High (current code) | High | Decision on DG-R1-005; do not ship the default in release; token rotation |
| Target surface not decided; acceptance cannot close | High | High | DG-R1-001; no release claim until decided |
| No approved source profile; golden readings not approved | High | Medium | DG-R1-002/003; synthetic labels; no OEM claim |
| Flutter tests not run in recorded sessions; unverified behaviour | Medium | Medium | Run `./quality-gates.sh` (requires Flutter SDK) |
| Silent PID failure hides degraded capture | High (today) | Medium | `_pollCycle` records failures (proposed) |
| TCP simulator path reaching a release build | Low | High | `useTcpAdapter` requires non-release; `INTERNET` is declared only in debug and profile manifests (evidence above) |
| Manual upload cannot work in the release APK (no `INTERNET` permission) | High (current code) | Medium | Record as a known limitation or decide in DG-R1-005; do not add `INTERNET` without the sync decision |

## 11. Open questions

1. Which Android surface is in scope: phone app, Android Auto, AAOS, or a combination? — Business Owner and Architect; needed by step 5 (approval) and R1-S01 target acceptance.
2. Retention policy: duration, capacity, deletion, and retrieval behaviour? — Business Owner; needed by R1-S04.
3. Stale-value threshold and the presentation of a stale value? — Proxy PO and UX owner; needed by R1-S03.
4. Is the development InfluxDB token in the client acceptable for the first release, or must upload be removed from release scope? — Business Owner with Architect; needed by R1-S05 and R1-S08.
5. Is predictive insights part of Req. 1 or a separate requirement (DG-R1-007)? — Business Owner and Proxy PO; needed by R1-S08.
6. Are the ELM327 BLE and TCP paths the approved source for acceptance, and which profile versions and golden readings are approved? — Architect and domain owner; needed by R1-S02 acceptance and R1-S06.
7. Is the platform (GitOps) repository going to be added to the workspace so cluster statements can be checked? — Architect; needed by step 5 (only if a deployment is part of this requirement; the current scope is a device app).
8. Manual upload needs the `INTERNET` permission, which release builds lack. Is upload in the release APK expected, or is it a development-only feature for Req. 1? — Business Owner and Architect; needed by R1-S05 and R1-S08.
9. Does the Flutter test suite pass on the supported toolchain? — Developer; needed before R1-S03 and R1-S06 evidence.

## 12. Approval record

- [x] Architect approves this solution architecture for decomposition and delivery
- Architect: Pavol Jesensky · Date: 2026-12-05
- [x] Proxy PO accepts the specification feedback (section 9 lists feedback)
- Proxy PO: Peter Butkovic · Date: 2026-12-05
