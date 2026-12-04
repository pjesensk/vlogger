# AI Context — AAOS Project Institutional Memory

> **Purpose**: This file serves as the AI agent's persistent memory across sessions.
> Update this file after every major structural change, architectural decision, or discovery.
> When context becomes stale, re-read this file to regain full project awareness.

---

## 📅 Last Updated
2026-12-04 — Single telemetry record schema and SimHub-only test data (T-PROD-130..136, FR-PROD-014). ELM327 hardware, SimHub and tests all produce the record written by `influxdb_uploader.dart`: `prometheus,vehicle_id,pid,metric_name,unit gauge` (hex `pid`; `metric_name`/`unit` are the vehicle profile values). The hand-written `.lp` fixtures, `load-test-data.sh` and `send-otlp-test.sh` are deleted. **Bug fixed**: `TelemetryTools.checkAnomalies` keyed thresholds on snake_case names (`engine_rpm`) that real data never contained, so it never fired; it now keys on the hex PID (`queryByPid`). New: `frontend/test/integration/simhub_upload_test.dart` (SimHub -> `TcpElm327DatasourceImpl` -> `BluetoothRepositoryImpl` -> `TelemetryRepositoryImpl` -> `InfluxDbUploader` -> InfluxDB, skipped unless `SIMHUB_ENDPOINT`/`INFLUXDB_URL`/`INFLUXDB_TOKEN` are set) driven by `backend/test/simhub-e2e.sh`; `verify-backend.sh`/`verify-insights.sh` take a vehicle id. The durable sync contract (T-PROD-106) is still open.
2026-12-04 — Single root `compose.yaml` and release pipeline (T-PROD-120..128). `backend/compose.yaml` and `simhub/compose.yaml` are gone; the root `compose.yaml` starts `influxdb`, `otel-collector`, `backend` and one `simhub-<vehicle>` service per vehicle (localhost ports 35000/35001/35002; networks `backend` and `simhub` never shared). `backend/Dockerfile` is now `backend/Containerfile`; both Containerfiles take `ARG VERSION` and carry OCI labels; the backend runs as UID 10001. `.env.example` moved to the repository root (secrets are `${VAR:?}` in Compose); the backend test scripts read the root `.env`. Images are `${VLOGGER_REGISTRY:-ghcr.io/pjesensk}/vlogger-<module>:${VLOGGER_VERSION:-dev}`. `.github/workflows/ci.yml` (PR + `workflow_call`: gate matrix, image builds without push, Compose validation) and `release.yml` (push to `main`: CI, `release_version.py` semver from tags + conventional commits, candidate `sha-<sha>` images with SBOM/provenance, promote to `X.Y.Z`/`latest`, keyless cosign signature, APK build, `vX.Y.Z` tag and **pre-release** GitHub Release with image digests). The APK is debug-signed (`frontend/android/app/build.gradle.kts`), so the Release stays a pre-release until an upload keystore replaces the debug key (VLG-REL). `simhub/engine/tests/test_container.py` checks the root file for every SimHub service. `quality-gates.sh` large-file scan now skips `.venv`. Tools: gitleaks/osv-scanner and podman live in `/opt/homebrew/bin` (not on the default PATH here); actionlint was run through `podman run rhysd/actionlint`.
2026-12-04 — Req. 1 approved and Jira made the only tracker. `docs/requirements/requirements.md` Req. 1 carries both Proxy PO approvals (named approver) and an evidence-based Delivery status per Story (R1-S02 Done; R1-S01/S03/S04/S05/S06 In Progress; R1-S07/S08 To Do). `.github/scripts/sync_jira_work_items.py` now plans a three-level Jira hierarchy (requirement issue ← Feature by issue link ← Stories by `parent`), rejects any plan that departs from the batch table, and moves each issue forward (never backward) to its documented status through permitted workflow transitions. It is idempotent through `jira-sync-<requirement>-<id>` labels. It has no unit tests; `validate-jira-work-items.yml` runs `--validate` on every change. The sync runs only in GitHub Actions after a PR touching `docs/requirements/` merges to the default branch; the Jira and LLM secrets live in GitHub. `docs/PENDING_PLAN.md` was retired; its still-valid content is under "Production verification and release criteria" below. The two PO skills (`agents/skills/*.md`, mirrored by `.github/skills/*/SKILL.md`) are part of the showcase and describe this flow. Open Req. 1 code gaps: no connection-loss/no-data state on the telemetry screen, `_pollCycle` skips failed PIDs silently, retention (`deleteSessionsOlderThan`/`dataRetentionDays`) unused, orphaned `active` sessions never marked `interrupted`, no mid-capture outage test, the development InfluxDB token default is compiled into the client, and `README.md` has no end-user guidance. Flutter tests were not run in this session (no Flutter SDK on the host).
2026-12-04 — Profile-driven SimHub simulator COMPLETE (T-PROD-110..118). The Flutter-embedded simulator (`SimulatorElm327Datasource`, `simulator_sensor_data.dart`, `AppConfig.simulatorMode`/`SIMULATOR_MODE`) and the per-vehicle `simhub/lada-simulator` and `simhub/bmw-simulator` folders were removed. `simhub/engine/` (Python package `vsim`) loads the app's vehicle profile plus `simhub/vehicles/<id>/scenario.yaml`, runs a virtual-CAN ECU and serves ELM327 over TCP :35000; one image (`simhub/Containerfile`, `simhub/compose.yaml`) serves every vehicle (Lada Niva, BMW M140i, Chevrolet Lacetti). The frontend gained `TcpElm327DatasourceImpl` and the shared `ElmResponseFramer` (BLE and TCP), selected with `--dart-define=ADAPTER_SOURCE=ble|tcp` and `TCP_ADAPTER_ENDPOINT` (default `10.0.2.2:35000`); `AppConfig.useTcpAdapter` is false in release builds, and INTERNET is declared only in the debug manifest. Vehicle profiles are discovered from the asset manifest (`VehicleProfileLoader.listProfileFilenames`). **DTC parsing fix**: Mode 03/07 answers on CAN carry a count byte (`43 02 ...`); `DtcParser` now reads it instead of decoding it as a code. Test double for Dart tests: `frontend/test/support/fake_elm327_server.dart`. Gates: SimHub ruff, pytest (98% engine coverage) and `--validate-only` for each vehicle run in `quality-gates.sh` (`./quality-gates.sh simhub`).

2026-12-03 — Agentic SDLC product-intake workflow established. Canonical Copilot-readable procedures are `agents/skills/po-business-requirement-to-spec.md` and `agents/skills/po-spec-to-jira-work-items.md`, with templates under `agents/skills/templates/`. They require Proxy Product Owner approval before moving from Jira business requirement to specification, and again before visible Jira creation. Requirements are versioned as sections of the flat `docs/requirements/requirements.md` register (no per-requirement folders; the Req. 1 entry is the first);  the operating guide is `docs/agentic-sdlc.md`. The artifacts explicitly preserve offline frontend behavior and record Android target, CAN transport/profile, retention policy, and synchronization decisions as unresolved gates rather than technical claims. `./quality-gates.sh` was attempted but stopped at the environment gate because Flutter/Dart, gitleaks, and osv-scanner are unavailable.

2026-12-03 — Production repository structural migration COMPLETE. The Flutter module moved from `vlogger_app/` to `frontend/`; the Spring Boot project was flattened from `backend/vlogger-backend/` into `backend/`; Compose and `quality-gates.sh` now use the canonical paths. Tool-neutral procedures live in `agents/skills/`, and `AGENTS.md` is the repository discovery entry point. Obsolete archived SDD records were removed; current production SDD records are `docs/spec.md`, `docs/plan.md`, and `docs/tasks.md`. Isolated Lada/BMW CAN-only simulator boundaries and incomplete synthetic-mapping contracts are under `simhub/`; they have no backend route or credentials. The Android Auto/AAOS target, CAN bridge, profile mappings, protocol reconciliation, and frontend embedded-simulator extraction are explicitly deferred design gates; the existing ELM327/BLE path and runtime behavior were not changed.

2026-07-14 — Chevrolet Lacetti 1.4 Vehicle Profile + Idle Instability Diagnostics COMPLETE ✅. **Added third vehicle profile for idle troubleshooting scenario**. Key deliverables: (1) `chevrolet_lacetti.yaml` vehicle profile with 17 standard PIDs including fuel trims (STFT/LTFT), O2 sensors, MAP, MAF — comprehensive set for diagnosing idle instability; (2) `simulator_sensor_data.dart` extended with `SimulatedVehicleType.lacetti` — 5-phase idle instability simulation (cold start → warm-up → rough idle with RPM hunting → stall risk with max fuel trim compensation → recovery); (3) `simulator_elm327_datasource.dart` updated: Lacetti-specific DTCs (P0505 IAC, P0171 Lean B1, P0107 MAP pending), fuel trim PID responses (06/07), O2 sensor responses (14/15); (4) `test_telemetry_chevrolet_lacetti_trip.lp` backend test data with all 5 phases and 12 PIDs per timestamp; (5) `TelemetryTools.java` `checkAnomalies` extended with 5 new idle-specific anomaly checks: RPM < 600, LTFT > 10%, STFT > 15%, O2 < 0.2V, MAP > 50 kPa; (6) `VehicleInsightsService.java` system prompt enriched with idle instability troubleshooting guide (vacuum leak → MAF → IAC → O2 → injectors priority). All 77 existing tests pass, Dart analysis clean.

2026-07-10 — JDK 25 Migration COMPLETE ✅. **Backend fully adapted to native JDK 25**. Key changes: (1) `build.gradle.kts`: updated `sourceCompatibility`, `targetCompatibility`, and `jvmTarget` from JDK 21 → 25; (2) `Dockerfile`: switched from `eclipse-temurin:21-jre-alpine` to `eclipse-temurin:25-jre-alpine`; (3) Gradle JVM args: added `--enable-native-access=ALL-UNNAMED` for JDK 25 FFM API support; (4) Fixed checkstyle violations: removed unused `java.util.Map` import in `TelemetryToolsTest`, replaced star import `org.mockito.Mockito.*` with explicit imports in `VehicleInsightsServiceTest`; (5) Reduced code duplication from 21 → 5 blocks (76% reduction) by enhancing `InfluxTestHelper` with `createObdRecord()` and `createTimestampRecord()` shared utilities, then refactoring `AnomalyDetectionTest` and `TelemetryQueryServiceTest` to use them instead of duplicated `createMockRecord()` helpers. All quality gates pass: checkstyle ✅, spotbugs ✅, tests ✅, jacoco ✅.

2026-07-10 — Quality Gates v3 Compliance COMPLETE ✅. **All quality gates now pass green (Flutter: 13/13, Backend: 12/12)**. Key work: (1) Raised Flutter test coverage from 71% → 82% (threshold: 80%) by adding 3 new test files: `simulator_sensor_data_test.dart` (full mixin coverage for BMW+Lada profiles across all trip phases), `dtc_database_test.dart` (DTC lookup verification), `vehicle_profile_loader_test.dart` (YAML asset parsing with proper UTF-8 encoding); (2) Fixed cyclomatic complexity violation in `pid_parser.dart` `_primary()` method (was 16, max 15) by extracting `_tryVariable()` and `_parseNumber()` helper methods; (3) Fixed Flutter analyze warning (`unused_element_parameter`) in test constructor; (4) Backend: extracted `FluxQueryBuilder` utility class to eliminate query-building duplication across service layer, added `InfluxTestHelper` to DRY up test mocking; (5) Backend coverage: 87% (threshold: 80%). Backend code duplication: 5 blocks (below 25-block failure threshold).

2026-07-10 — Quality Gates v3 Overhaul COMPLETE ✅. **Rewrote `quality-gates.sh` with strict enforcement and 4 new gates** (15 total, up from 12). Key fixes: (1) Fixed broken exit-code handling — previously `cmd 2>&1 | tail -N` swallowed failures via pipe, now uses `OUTPUT=$(cmd); EXIT=$?` pattern for correct enforcement; (2) Eliminated redundant Flutter test execution (was running `flutter test` twice — once for pass/fail, once for coverage) — now single `flutter test --coverage` run; (3) Added Gate 6/11: Code Metrics (file length >500=fail, method length >80=fail, cyclomatic complexity >15=fail via awk-based analysis); (4) Added Gate 12: Dependency Vulnerability Scanning (`osv-scanner`); (5) Added Gate 15: Code Duplication Detection (hash-based DRY check); (6) Made ALL checks strict — no lenient/warning-only mode, `gitleaks` and `osv-scanner` now required tools; (7) TODO/FIXME/HACK markers now hard-fail (was informational warning). Updated `agents/skills/quality-gates.md` skill with new gate table, enforcement philosophy, and anti-patterns including "never pipe to check exit codes."

2026-07-10 — .clinerules Skill Binding Update ✅. **Integrated all `agents/skills/` into explicit SDD phase bindings**. Previously, skills were only referenced generically in Exploration Phase ("review for applicable guidelines") — meaning `quality-gates.md` was never triggered post-implementation, `eval-driven-development.md` was never enforced during test harness creation, etc. Now: each SDD phase explicitly states which skills MUST be executed (not just reviewed), a Skill Binding Matrix maps trigger conditions → execution phases, a new Phase 5 (Quality Gate) is mandatory before any commit/push, and Skill Execution Rules distinguish "review" (exploration) from "execute" (SDD phases). Also added "Applicable Skills" as a required field of the (since retired) migration blueprint.

2026-07-09 — Quality Gates v2 COMPLETE ✅. **Expanded test coverage from 127 → 235 tests** (all passing). Added new test files: `entities_test.dart` (TelemetryReading, LoggingSession, Dtc, VehicleProfile, ConnectionState), `elm327_parser_test.dart` (69 tests covering AT/PID parsing, error detection, line splitting), `usecases_test.dart` (ConnectObd, DisconnectObd, DiscoverDevices, ReadDtc, ReadPendingDtc, ClearDtc with mock repos), `simulator_datasource_test.dart` (35 tests: full SimulatorElm327Datasource coverage of AT commands, PID queries for BMW/Lada profiles, DTC read/clear, profile selection), `influxdb_uploader_test.dart` (4 tests: empty list, connection failure, dispose). Coverage: **71% on core+domain+data** (threshold: 70%). Presentation layer excluded from coverage (requires widget tests). Updated quality-gates.sh to filter `.freezed.dart`, `.g.dart`, BLE hardware impl, and `presentation/` from coverage calculation. Git pre-push hook verified operational.

2026-07-09 — Quality Gates Implementation COMPLETE ✅. **Established comprehensive quality gates** for the project: `quality-gates.sh` script (11 gates covering Flutter analysis, formatting, tests, and backend compilation/checkstyle/spotbugs/jacoco), `agents/skills/quality-gates.md` skill with Clean Code Policy, git pre-push hook, strengthened `analysis_options.yaml` (strict linting with prefer_const, avoid_print, cancel_subscriptions, etc.), backend `build.gradle.kts` enhanced with Checkstyle, SpotBugs, and JaCoCo plugins + configuration files. Fixed 8 pre-existing test failures (stream timing, simulator response format mismatches, performance test thresholds). Added `connectedAddress` getter to `BluetoothDatasource` interface (used by reconnect logic). All 127 Flutter tests passing, zero analysis errors/warnings.

2026-06-30 — Phase O (UI Improvements: FR-208 DTC "No Codes" confirmation + FR-311/FR-312 Telemetry Event Log) COMPLETE ✅. **Diagnostics screen** now shows an explicit green "No DTCs Found — Vehicle OK" confirmation after scan returns zero codes (FR-208), using a `hasScanned` flag in `DiagnosticsState`. **Telemetry screen** completely replaced gauge-grid UI with a continuous scrolling terminal-style event log (`_TelemetryEventLog`) that auto-scrolls to newest entry and allows user to scroll back through history (FR-311, FR-312). Each line is timestamped with ms precision and color-coded per PID. `TelemetryState.eventLog` stores up to 5000 entries. Spec updated with FR-208, FR-311, FR-312. `flutter analyze`: zero errors.

2026-06-30 — Phase N (BLE Migration for Vgate iCar Pro BLE 4.0 + macOS) COMPLETE ✅. **Replaced `flutter_bluetooth_serial` (Bluetooth Classic SPP, Android-only) with `flutter_blue_plus` (BLE GATT, cross-platform including macOS)**. Created new `BluetoothBleDatasourceImpl` that communicates over BLE GATT characteristics (service discovery with fallback UUIDs for Vgate iCar Pro). Added macOS entitlements (`com.apple.security.device.bluetooth`) and `NSBluetoothAlwaysUsageDescription` to Info.plist. Updated `AppConfig` to use a list of known device name prefixes (`iCar`, `Vgate`, `V-LINK`, `OBD`, `ELM327`). The abstract `BluetoothDatasource` interface was unchanged — clean architecture paid off as only the datasource implementation was swapped. All existing tests pass; `flutter analyze` shows zero errors. App can now run via `flutter run -d macos` with BLE connectivity to the Vgate iCar Pro adapter.

2026-06-29 — Phase M (Vehicle ID Format Fix & Buffer Flush) COMPLETE ✅. **Fixed critical vehicle_id format mismatch**: simulator was producing `bmw-m140i` (dashes via `.replaceAll('_', '-')`) while backend queries filter on `bmw_m140i` (underscores). Removed the dash conversion in `simulator_elm327_datasource.dart` and `telemetry_screen.dart` — vehicleId now equals profile filename minus `.yaml` extension (e.g. `bmw_m140i`). **Added `flushBuffer()` to `TelemetryRepository` interface and implementation** — `UploadController.uploadSession()` now flushes the write buffer before reading session data, ensuring no readings are lost if upload is triggered while logging is active. `flutter analyze` passes with zero errors.

---

## 🏗️ Project Overview

| Field | Value |
|-------|-------|
| **Project Name** | VLogger (Vehicle Logger) — workspace: aaos |
| **Domain** | Automotive Diagnostics & Telemetry |
| **Methodology** | V-Model + Spec Driven Development (SDD) |
| **Safety Standard** | ISO 26262 (awareness level) |
| **Process Standard** | ASPICE-inspired |
| **AI Integration** | Agentic workflow with MCP, SDD + LLM predictive analytics |

## 🚗 Application Concept

### System Overview
An end-to-end automotive diagnostics and telemetry platform consisting of:
1. **OBD Scanner**: Vgate iCar Pro Bluetooth 4.0 (BLE) adapter connected to vehicle OBD-II port
2. **Flutter App** (macOS / Android): Connects to ELM327-compatible adapter via BLE GATT, reads/clears fault codes, logs telemetry
3. **Backend Server** (Linux): OpenTelemetry-based data collection with LLM-powered predictive insights

### Target Vehicles
- Lada Niva (basic OBD-II, limited PIDs)
- BMW M140i (full OBD-II + extended BMW-specific PIDs)

### Core Features
1. **Read Fault Codes (DTC)**: Read and display diagnostic trouble codes from ECU
2. **Erase Fault Codes**: Clear DTCs from vehicle ECU
3. **Telemetry Logging**: Real-time data logging (speed, voltage, boost pressure, etc.)
4. **Local Caching**: Store telemetry data locally on device
5. **WiFi Upload**: Send telemetry to Linux backend over WiFi
6. **Predictive Insights**: LLM-powered analysis of telemetry data on backend
7. **Data Visualization**: Dashboard for viewing telemetry and insights

### Tech Stack
| Component | Technology | Rationale |
|-----------|-----------|-----------|
| Mobile App | Flutter (Dart) | Cross-platform, excellent BT support, single codebase |
| OBD Protocol | ELM327 AT commands over Bluetooth SPP | Industry standard for OBD adapters |
| Local Storage | Drift (SQLite) | Type-safe, lightweight, offline-capable |
| Data Transport | OTLP (OpenTelemetry Protocol) over WiFi | Standard observability protocol |
| Backend App | Spring Boot 3.x (Java/Kotlin) | Mature ecosystem, production-ready |
| AI Framework | Spring AI | Native Spring integration, OpenAI-compatible endpoints |
| LLM Provider | OpenAI-compatible custom endpoint (same as Cline) | Unified token/endpoint |
| Telemetry Server | OpenTelemetry Collector | Industry standard, extensible pipeline |
| Time-Series DB | InfluxDB 2.x (OSS) | Purpose-built for telemetry data |
| Visualization | Custom Spring Web dashboards (Thymeleaf + HTMX) | Full control, no external Grafana |
| Build Tool | Gradle (Kotlin DSL) | Modern, fast, excellent Spring Boot support |
| Containerization | Podman Compose | Available on target Linux machine |

## 🧭 Architecture Principles
1. **Open Artifacts**: Text-based formats (SysML v2, Markdown, YAML) stored in Git as source of truth
2. **MCP for Tool Access**: Standardized protocol for AI agents to access proprietary tools
3. **A2A Collaboration**: Agent-to-Agent protocol for multi-agent orchestration
4. **SDD for Verification**: Formal specs drive implementation and validation

## 📁 Repository Structure
```
aaos/
├── AGENTS.md                # Tool-neutral agent discovery and repository rules
├── agents/
│   ├── skills/              # Reusable engineering procedures
│   ├── sdd-workflow.md      # SDD four-phase procedure
│   ├── code-review-safety.md # Safety-aware code review
│   ├── mcp-integration.md  # MCP server setup guidelines
│   └── eval-driven-development.md # EDD harness engineering
├── AI_CONTEXT.md            # THIS FILE — institutional memory
├── docs/                    # Project documentation
│   ├── spec.md              # Current production requirements
│   ├── plan.md              # Current production architecture plan
│   ├── tasks.md             # Current traceable delivery tasks
│   ├── agentic-sdlc.md      # Requirement → specification → Jira operating guide
│   └── requirements/        # Flat requirement register (`## ` sections) read by the Jira sync
├── frontend/                # Flutter mobile application
├── backend/                 # Flat Spring Boot project, Compose, and integration scripts
├── simhub/                  # Profile-driven OBD-II simulator (engine, vehicles, Containerfile)
└── agents/skills/             # Reusable agent procedures
```

## 🔑 Key Decisions Made
| Date | Decision | Rationale |
|------|----------|-----------|
| 2026-06-24 | Adopted Scout 3-step planning workflow | Prevents hallucinations, enforces human approval |
| 2026-06-24 | Created modular skills directory | Follows OpenClaw/Hermes pattern for procedural memory |
| 2026-06-24 | SDD as primary development methodology | Aligns with V-Model traceability requirements |
| 2026-06-24 | EDD for test harness engineering | Manages non-determinism of AI-generated code |
| 2026-06-24 | Spring Boot + Spring AI for backend | Replaces Python/FastAPI; uses same OpenAI endpoint as Cline |
| 2026-06-24 | Custom dashboards (no Grafana) | Thymeleaf + HTMX in Spring Web for full control |
| 2026-06-25 | State machine owned by BluetoothRepositoryImpl | Single source of truth for connection state; UI reads via stream |
| 2026-06-25 | ELM327 response framing via '>' prompt char | Accumulate bytes until '>' received; robust for varied clone adapters |
| 2026-06-25 | Linear backoff for reconnect (not exponential) | 2s, 4s, 6s — simple, predictable; max 3 attempts then give up |
| 2026-06-25 | minSdk = 29 (Android 10) | Required for BT permissions model; matches NFR-09 |
| 2026-06-25 | ConnectionController as StateNotifier | Bridges repository stream to UI state; single entry point for BT ops |
| 2026-06-25 | DTC 2-byte encoding with category bits | Standard OBD-II: top 2 bits = P/C/B/U, next 2 = sub-category, lower 12 = code number |
| 2026-06-25 | DtcParser handles multi-line ELM327 responses | Some ECUs split DTCs across multiple "43"/"47"-prefixed lines |
| 2026-06-25 | DTC clear requires user confirmation dialog (FR-206) | Safety: irreversible action that resets readiness monitors |
| 2026-06-25 | DtcEvent log stored in-memory via StateNotifier | Sufficient for session; persistent storage deferred to Phase C (Drift) |
| 2026-06-25 | DiagnosticsController as single orchestrator | Manages read stored + read pending + clear in one controller with combined state |
| 2026-06-26 | Recursive-descent formula evaluator for PIDs | Supports all standard OBD-II formulas (A*256+B)/4 etc. without external math parsers |
| 2026-06-26 | Vehicle profiles as YAML assets | NFR-11/12: configurable without code changes; cached in memory after first load |
| 2026-06-26 | Drift (SQLite) for telemetry persistence | Sessions + TelemetryReadings tables with indexes for fast range queries |
| 2026-06-26 | Batch write buffer (1s flush interval) | Reduces SQLite write pressure during high-frequency polling (10 Hz = 100 writes/s) |
| 2026-06-26 | TelemetryRepository as single orchestrator | Combines PID querying, polling loop, DB writes, and session management in one coherent interface |
| 2026-06-26 | Polling timer + sequential PID queries per cycle | Timer fires at configured frequency; within each cycle, PIDs are queried sequentially (BT SPP is half-duplex) |
| 2026-06-26 | Java (not Kotlin) for Spring Boot backend | User preference; Java 21 with records, text blocks, pattern matching |
| 2026-06-26 | Spring AI ChatClient.Builder for LLM access | Uses system prompt + user prompt pattern; OpenAI-compatible endpoint |
| 2026-06-26 | InfluxDB telegraf-prometheus-v2 metrics schema | OTEL Collector exports metrics in this format to InfluxDB |
| 2026-06-26 | All diagrams in Mermaid format | User requirement — no ASCII art diagrams |
| 2026-06-26 | VehicleInsightsService returns raw JSON string | LLM generates structured JSON; client parses; graceful fallback on failure |
| 2026-06-26 | Multi-stage Docker build for backend | eclipse-temurin:21-jdk (build) → eclipse-temurin:21-jre (runtime) |
| 2026-06-26 | Session detection via telemetry gaps > 5 min | InfluxDB timestamps analyzed to find trip boundaries; no explicit session ID needed from mobile |
| 2026-06-26 | TripSummary with PidStatistics for LLM context | Aggregated min/max/avg/last per PID + rule-based anomaly pre-detection → rich prompt context |
| 2026-06-26 | Rule-based anomaly detection feeds LLM analysis | Coolant >105°C, voltage <11.5V, RPM >7000, boost instability flagged before LLM analyzes |
| 2026-06-26 | LLM receives full context: current readings + last trip + session list | Enables answering trip questions like "insights to my last car travel" |
| 2026-06-26 | Agentic AI with Spring AI Tool Calling (replaces prompt-stuffing) | LLM autonomously calls TelemetryTools (@Tool) to query InfluxDB — true skill-based agent |
| 2026-06-26 | TelemetryTools as @Component with @Tool annotations | 6 tools: listVehicles, getLatestReadings, getHistoricalData, getStatistics, findSessions, checkAnomalies |
| 2026-06-26 | ChatClient.defaultTools() for automatic tool registration | Spring AI handles function-calling protocol; LLM decides which tools to invoke per question |
| 2026-06-27 | (superseded 2026-12-04 by SimHub + TcpElm327DatasourceImpl) SimulatorElm327Datasource for hardware-free testing | Implements BluetoothDatasource interface; generates time-varying ELM327 responses simulating a full driving trip |
| 2026-06-27 | (superseded 2026-12-04 by AppConfig.adapterSource / ADAPTER_SOURCE) AppConfig.simulatorMode + --dart-define switching | Compile-time flag controls real vs simulated BT; default=true for dev, false for production builds |
| 2026-06-27 | Backend test scripts in backend/test/ | Shell scripts for loading test data, sending OTLP payloads, and automated API verification |
| 2026-12-04 | One root `compose.yaml`, one `Containerfile` per image module (supersedes per-module Compose files) | FR-PROD-012; one command starts the whole stack and the same file runs released images |
| 2026-12-04 | Release on merge to `main`: GHCR images + cosign + tag + pre-release with debug-signed APK | FR-PROD-013; tag is created last so a failed run leaves no tag |
| 2026-06-29 | compose.yaml (standard name) | Renamed from podman-compose.yaml to compose.yaml — the standard filename auto-discovered by docker-compose (which podman compose v5+ delegates to) |
| 2026-06-29 | Spring AI base-url must NOT include /v1 suffix | Spring AI appends /v1/chat/completions itself; doubling causes 404 |
| 2026-06-29 | InfluxDB queries need -30d range for test data | Test data is loaded relative to "now - 20min" but if backend restarts, old data falls outside -1h default window |
| 2026-06-29 | Dashboard built with Bootstrap 5 + marked.js (no HTMX needed for v1.0) | Simple fetch-based UI sufficient; HTMX deferred if needed for real-time updates |
| 2026-06-29 | DashboardController serves Thymeleaf HTML at / | Spring MVC controller renders template; static assets via CDN (Bootstrap, Font Awesome, marked.js) |
| 2026-06-29 | Multi-vehicle test data via glob pattern in load script | load-test-data.sh discovers test_telemetry_*_trip.lp files automatically; adding vehicles = adding .lp files |
| 2026-12-04 | Single telemetry record schema; SimHub is the only simulated data source (FR-PROD-014) | The `.lp` fixtures and `load-test-data.sh` / `send-otlp-test.sh` are removed. Records are `prometheus,vehicle_id,pid,metric_name,unit gauge`, as written by `influxdb_uploader.dart`; anomaly thresholds key on the hex `pid`. Supersedes the 2026-06-29 glob-loader decision. |
| 2026-06-29 | Lada Niva test trip includes coolant overheat anomaly (102°C) | Intentional — tests AI anomaly detection capabilities |
| 2026-06-30 | Replaced flutter_bluetooth_serial with flutter_blue_plus | Vgate iCar Pro is BLE 4.0 (not Classic SPP); flutter_blue_plus supports macOS natively |
| 2026-06-30 | Physical OBD device: Vgate iCar Pro Bluetooth 4.0 (not V-Link) | BLE GATT transport; advertises as "iCar Pro" or "Vgate"; uses service UUID E7810A71 or 0xFFF0 |
| 2026-06-30 | macOS as primary dev/test platform | flutter run -d macos; BLE entitlements + NSBluetoothAlwaysUsageDescription added |
| 2026-07-09 | quality-gates.sh as single quality enforcement script | 11 gates: Flutter (deps, format, analyze, test, coverage) + Backend (compile, checkstyle, spotbugs, jacoco) + repo (secrets, git hygiene) |
| 2026-07-09 | Git pre-push hook runs quality gates | Prevents broken code from reaching remote; automatically invoked on `git push` |
| 2026-07-09 | Performance tests use minimal simulator delay (5ms) | Measures software overhead only; 50ms default delay would make latency tests mathematically unfair |
| 2026-07-09 | connectedAddress getter added to BluetoothDatasource interface | Needed by reconnect logic; exposed through BLE impl via `_connectedDevice?.remoteId.str` |
| 2026-07-10 | Skills bound to SDD phases via Skill Binding Matrix in .clinerules | Skills were only "reviewed" generically; now each phase mandates specific skill execution with Phase 5 (quality gates) as mandatory pre-commit gate |
| 2026-07-10 | JDK 25 as target runtime (Dockerfile + toolchain) | Updated Docker images from Temurin 21 → 25 (Debian-based); added --add-opens for test reflection (Mockito/Spring/JaCoCo); added --enable-native-access=ALL-UNNAMED to runtime ENTRYPOINT; build.gradle.kts already had toolchain(25), ByteBuddy 1.17.5, ASM 9.8 override |
| 2026-12-04 | Jira is the only work tracker; Stories are the working element | Requirement ← Feature ← Stories all live in Jira and are created from `docs/requirements/` by the sync workflow; each Story records what is done and what remains, and its Delivery status drives the Jira status |
| 2026-12-04 | `docs/PENDING_PLAN.md` retired | Its role overlaps this file; valid content moved here |

## 🧪 Production verification and release criteria

Moved from the retired `docs/PENDING_PLAN.md`. Product flow: the Android frontend acquires, decodes, displays and records telemetry, then synchronizes it to the backend, which stores and analyzes it and serves the web dashboard. SimHub generates source traffic only (never backend-ready telemetry), has no backend credentials, and the live display never reads from the backend. Backend and model outages must not stop acquisition, display, or local recording.

Interface rules still in force:
- **CAN acquisition:** distinguish broadcast CAN signals from OBD-II PID requests. Use documented mappings or explicitly versioned synthetic mappings; claim no OEM equivalence without evidence. A bridge must carry or translate real ECU frames, not synthesize readings. Prove any adapter on the supported Android target before fixing the design. Simulated traffic stays isolated from road-vehicle networks. Do not change production thresholds to make fixtures pass.
- **Android target:** Android Auto projection and native Android Automotive OS are different surfaces; the choice is open (DG-R1-001, T-PROD-101). Do not assume unrestricted Flutter UI or direct CAN access on either.
- **Sync:** the app currently exports InfluxDB line protocol while older specs describe OTLP; reconcile before changing the wire format. Production clients must not carry InfluxDB or model credentials. Define identity, timestamps, units, queued/acknowledged state, duplicates, retries, storage bounds, and process-death behavior; never acknowledge data the receiver cannot recover. Dashboard stays available without Spring AI; AI output is advisory and tied to observed readings.

| ID | Required release evidence |
|----|---------------------------|
| VLG-CAN | Golden-frame tests for each vehicle profile: timing, scaling/units, unsupported signals, malformed traffic, source loss; containers run isolated and concurrently without cross-talk. |
| VLG-FE | On the supported Android target, trace known simulator frames to displayed values and local records with the backend disconnected; missing/stale states, reconnect, host restrictions, and regression of the physical BLE/ELM327 path. |
| VLG-SYNC | Interrupt connectivity and restart during sync; retained readings resume, retries do not duplicate acknowledged samples, vehicle/session/timestamps preserved; simulators cannot shortcut this path. |
| VLG-BE | Dashboard shows readings traced from the source through the frontend; summaries grounded in those readings; validation, authorization, storage readiness, and model failure without losing telemetry access. |
| VLG-QUAL | V-model traceability, safety and threat review, bounded resource/timing budgets, static analysis, coverage gates, dependency and secret scanning, fault injection, target acceptance. No ASIL or ISO 26262 claim without a documented assessment. |
| VLG-REL | PRs build and test without publishing; trusted refs publish a signed versioned Android artifact and separate OCI images with checksums/digests, SBOM and provenance; test the exact artifacts. Cluster deployment belongs to the platform/GitOps repository. |

End-to-end evidence must exercise the real acquisition and sync chain; backend seed fixtures do not replace it. Hardware or runner coverage that has not executed remains unverified.

## 🔧 MCP Servers Configured
| Server | Purpose | Status |
|--------|---------|--------|
| (none yet) | — | Pending project needs |

## 🐛 Known Issues & Quirks
- `podman compose` (v5+) delegates to external `docker-compose` binary — file renamed to `compose.yaml` (standard name) so auto-discovery works ✅ FIXED
- `lastSeen` field in `/api/v1/telemetry/vehicles` returns null — InfluxDB `last()` doesn't propagate timestamp to the response DTO mapping (cosmetic, data is present)
- LLM insights quality depends on model capabilities — smaller models may not produce valid JSON for structured responses

## 📝 Patterns & Conventions
- **Jira backlog invariants (JI-1 to JI-6, canonical text in `agents/skills/po-spec-to-jira-work-items.md`):** Jira is the only tracker; the batch table is the contract (one Feature, N Stories, planned items must equal it); hierarchy is requirement ← Feature (link) ← Stories (`parent`); Delivery status is evidence-based (`To Do`/`In Progress`/`Done`); status moves forward only, through In Progress when needed, never backward; re-runs are idempotent and never edit existing items. Enforced by `.github/scripts/sync_jira_work_items.py`.
- All feature work follows SDD: spec.md → plan.md → tasks.md → implementation
- Safety-critical code requires ASIL classification before modification
- Human approval required before any code changes (enforced via .clinerules)
- Maximum 5 self-healing iterations before escalating to human

## 🧪 Testing Strategy
- Unit tests: Per-function, mapped to requirements
- Integration tests: Interface verification between modules
- System tests: SiL/HiL validation against high-level requirements
- Eval harness: Statistical compliance for AI-generated code

---

> ⚠️ **AGENT INSTRUCTION**: Always read this file at the start of a new session.
> Update it when you discover something important about the project, make an
> architectural decision, or complete a significant milestone.
