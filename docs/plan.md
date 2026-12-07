# Production Architecture Plan

**Status:** Repository migration complete. CAN and Android integration remain blocked on product decisions. The profile-driven simulator design below is **approved and in implementation**.

## Architecture decision

The production flow is:

```mermaid
flowchart LR
    L[Lada SimHub simulator] --> LC[Isolated Lada CAN endpoint]
    B[BMW SimHub simulator] --> BC[Isolated BMW CAN endpoint]
    V[Physical vehicle] --> A[Vehicle adapter]
    LC --> F[Android frontend]
    BC --> F
    A --> F
    F --> D[Display and local Drift storage]
    D --> S[Authenticated frontend synchronization]
    S --> BE[Backend and web dashboard]
```

The simulator endpoints are alternatives, not one shared vehicle network. The frontend remains the only component allowed to synchronize captured telemetry. Backend deployment is outside this repository; this repository produces versioned application and OCI artifacts.

## Module design

| Module | Design responsibility |
| --- | --- |
| `frontend/` | Existing Flutter acquisition and ELM327 parser, local persistence, presentation, and sync ownership. Embedded runtime simulator removal is a later behavior change. |
| `backend/` | Flat Spring Boot project, its `Containerfile`, InfluxDB integration, analytics, and web dashboard. |
| `simhub/` | One vehicle-agnostic simulator engine and image (`vlogger-simhub`) plus per-vehicle `vehicles/<id>/scenario.yaml` configuration, replacing the hard-coded per-vehicle folders. See "Profile-driven simulator architecture". |
| `agents/` | Tool-neutral workflow procedures under `agents/skills/`. Current product requirements and SDD records are maintained under `docs/`. |

## Mandatory design gates

1. **Android surface:** decide Android Auto projection, Android Automotive OS, or both; validate UI, adapter access, distribution, and Flutter constraints on that target.
2. **CAN bridge:** validate virtual CAN plus an ELM327-compatible bridge versus a raw CAN adapter. A bridge must translate actual CAN ECU request/response traffic, not create an independent telemetry source.
3. **CAN profile:** approve versioned synthetic or evidenced mappings for both simulators, including diagnostic request/response versus broadcast-frame behavior.
4. **Sync contract:** reconcile current InfluxDB line-protocol export with historical OTLP documentation, then define authenticated versioned ingestion, identity, acknowledgement, deduplication, retry, and recovery behavior.

## Verification approach

- Structural: path-reference scan, Gradle wrapper execution from `backend/`, and Flutter package discovery from `frontend/`.
- CAN: golden frames, malformed traffic, unsupported signals, source-loss, independent-container, and cross-talk tests after profile approval.
- Frontend: hardware/target proof that known frames produce displayed values and local records while backend access is disabled.
- End-to-end: prove a traced reading arrives at the dashboard only through the frontend synchronization path.
- Process: preserve business requirement → approved feature specification → Jira Feature/Story → implementation/test evidence traceability using `docs/agentic-sdlc.md` and the PO skills. Jira creation follows Proxy Product Owner approval and Jira schema discovery.
- Jira automation: a pull-request validation workflow has no Jira or LLM credentials. The `sync` job runs on a push to the default branch that changes `docs/requirements/` (the merge) or on manual dispatch. Every `## ` section there is a requirement; the merge commit is the approval, so the current register is synchronized without approval checks. A manual dispatch may pass one complete Jira requirement key, such as `KAN-14`, to synchronize only its exactly matching marker; no key synchronizes the complete register. The executor rejects an empty, absent, or duplicate selector before Jira or LLM access. An AWS Strands agent reads the approved Markdown and current Jira schema to produce the requirement/Feature/Story, parent, dependency, and field plan at runtime through an OpenAI-compatible endpoint. The deterministic executor validates that plan against Jira create metadata and the batch table (one requirement, one Feature linked to it, every Story parented to the Feature) before any write, uses document/source-ID labels for idempotency, applies each documented Delivery status forward only through permitted exact-status transitions, and reads items back. A newly created issue in Quality Gate or Ready for Release is rejected as an invalid Jira create/default workflow state rather than being treated as In Progress through the shared Jira status category. Jira is the only tracker. See `docs/agentic-sdlc.md`.

## Profile-driven simulator architecture (approved)

Decision for design gate 2 (CAN bridge): **ELM327 over TCP in front of a virtual-CAN ECU**, the same arrangement as a Wi-Fi OBD dongle. The physical Vgate adapter is ELM327 text over BLE; the simulator is ELM327 text over TCP. Above the `BluetoothDatasource` interface the two are identical. A BLE-peripheral transport may be added later as another transport and is out of scope. This choice is a communication-protocol change and needs safety-aware review.

```mermaid
flowchart LR
    PR[Vehicle profile YAML<br/>PIDs and formulas] --> ENC[Signal encoder]
    SC[Scenario YAML<br/>phases, values, DTCs, identity] --> SIG[Signal generator]
    SIG --> ENC
    ENC --> ECU[Virtual ECU<br/>periodic frames and OBD responder]
    ECU -- CAN frames, python-can virtual bus --> BR[ELM327 bridge]
    BR -- ELM327 ASCII over TCP :35000 --> FE[Frontend TCP datasource]
    BLE[Physical Vgate adapter] -- ELM327 ASCII over BLE --> FE2[Frontend BLE datasource]
    FE --> IF[BluetoothDatasource interface]
    FE2 --> IF
```

### Inputs and generic engine

| Input | Owner | Content |
| --- | --- | --- |
| Vehicle profile (`frontend/assets/vehicle_profiles/*.yaml`) | Shared; single source of truth | PIDs, names, units, decode formulas, ranges. Required by the frontend decoder for physical and simulated adapters alike. Flutter can only bundle assets inside `frontend/`, so the file stays there and the simulator reads it read-only (volume mount, or a build-context copy in tests). |
| Scenario (`simhub/vehicles/<id>/scenario.yaml`) | SimHub | Adapter identity and `ATZ`/`ATRV`/`ATDP` strings, supported-PID set, phases (duration, per-PID base value and noise), DTC stored/pending lists, seed, per-PID overrides such as `no_data`. Labelled synthetic. |
| Runtime config (env/CLI) | Operator | `--profile`, `--scenario`, `--port`, `--can-channel`, `--seed`. No backend settings exist. |

The engine contains no vehicle names. Given a profile and a scenario it:

1. Derives each PID's byte length from the variables used in its formula (`A`, `A,B`) and inverts the formula numerically (linear probe on A/B) to encode a physical value to raw bytes. PIDs with nonlinear formulas (for example `A%128`) take an explicit raw override in the scenario.
2. Runs the ECU model on a virtual CAN bus (python-can `virtual` interface; Linux `vcan` is optional), emitting each configured signal periodically from the moment the process starts, whether or not a client is connected (FR-PROD-008).
3. Answers OBD-II requests (Mode 01, 03, 04, 07, and Mode 22 for extended PIDs) as ISO 15765-4 style responses on the bus. The bridge translates CAN responses to ELM327 text and never produces values itself.
4. Implements ELM327 behavior: AT commands (echo, linefeeds, spaces, headers, protocol, `ATZ`, `ATRV`, `ATDP`), response formatting, `NO DATA`, `?`, and `>` prompt framing.
5. Advances scenario phases by elapsed time rather than by query count, so output is deterministic per seed and independent of client polling rate.
6. Handles source loss: if the ECU stops emitting, the bridge answers `NO DATA` or `UNABLE TO CONNECT` like a real adapter.

### Packaging

- One image, `vlogger-simhub`, built from `simhub/Containerfile` (python slim base, non-root, no credentials, one exposed port).
- The root `compose.yaml` runs one SimHub instance per vehicle from the same image, each with its own port and mounted profile and scenario. Adding a vehicle means adding a profile, a scenario, and one compose entry.
- The per-vehicle `simhub/lada-simulator/` and `simhub/bmw-simulator/` folders are replaced by `simhub/vehicles/<id>/scenario.yaml`. Their incomplete `can-profile.yaml` records are folded into the engine README as an explicit synthetic-mapping statement.

### Frontend changes

- Add `TcpElm327DatasourceImpl implements BluetoothDatasource`: `connect('host:port')`, `\r`-terminated commands, `>`-framed responses. The framing and echo/cleanup code shared with `BluetoothBleDatasourceImpl` is extracted so both use identical handling.
- Replace the compile-time `SIMULATOR_MODE` switch with an adapter-source setting (BLE or TCP endpoint). `discoverDevices()` for TCP returns the configured endpoint.
- Remove `simulator_elm327_datasource.dart` and `simulator_sensor_data.dart`. Move reusable test doubles to `frontend/test/`. Replace the hard-coded profile list with discovery from the asset manifest.
- Add the Android cleartext/INTERNET permission for the TCP endpoint. Because it is unauthenticated plaintext, it is restricted to a debug/dev build configuration and documented as a simulator-only path.
- Backend, sync, and local persistence are untouched.

### Verification for this change

- Engine unit tests: formula inversion round-trip against the frontend formulas, phase timing, DTC encoding, ELM327 command handling.
- Golden-frame tests per shipped scenario, including unsupported PID, malformed request, and source loss.
- Profile/scenario consistency test: every scenario PID exists in its profile and decodes within `[min, max]`.
- Container tests: build the image, run two instances concurrently on different ports, assert no cross-talk and that startup alone produces CAN frames before any client connects.
- Frontend: TCP datasource unit tests against an in-process fake server; the existing full-flow integration test is rewritten to talk to a real simulator process or a test double.
- Quality gates: a SimHub gate (ruff, pytest with coverage) is added to `quality-gates.sh` without weakening existing gates. Frontend coverage must stay at or above 80% after the embedded simulator is removed.

### Risks

- Removing `SimulatorElm327Datasource` drops the zero-setup development mode. Mitigation: `compose.yaml` and a one-line run command are documented in the README.
- Nonlinear formulas cannot be inverted generically. Mitigation: explicit raw overrides plus the consistency test.
- Virtual CAN is a test-side interface and says nothing about Android CAN access (design gates 1 and 3 remain open). The synthetic mapping is not OEM evidence.
- Port exposure: bind to localhost by default and document it.

## Req. 1 delivery plan

Req. 1 (`docs/requirements/requirements.md`) is delivered as one Feature with eight Stories. It reuses the existing frontend and the approved ELM327-over-TCP simulator path; it introduces no new module, transport, or wire contract.

- **Done in code:** source connection over BLE and TCP, ELM327 initialization, auto-reconnect, polling, connection-state UI (R1-S02).
- **Frontend gaps to close:** telemetry-screen connection and no-data state, no stale value presented as current, retention enforcement, interrupted-session recovery after process death (R1-S03, R1-S04).
- **Verification gaps:** optional-service outage integration test, one versioned core-workflow procedure with an evidence record (R1-S05, R1-S06).
- **Documentation and release:** end-user guidance, limitations, release checklist (R1-S07, R1-S08).

Design gates DG-R1-001 (Android surface), DG-R1-004 (retention) and DG-R1-006 (stale-value threshold) remain open and block acceptance, not code-level work. Synchronization stays optional to the core path (DG-R1-005). Jira synchronization creates missing issues and moves each one forward (never backward) to the Delivery status in the Req. 1 batch table through permitted workflow transitions (JI-5).

## Req. 1 solution architecture

Solution architecture for Req. 1: `docs/architecture/req-1.md` (Approved by Pavol Jesensky, 2026-12-05).

- ADRs (all Proposed, none accepted yet): ADR-req-1-001 stale and capture state derivation; ADR-req-1-002 retention enforcement; ADR-req-1-003 orphaned session recovery; ADR-req-1-004 Android surface; ADR-req-1-005 source transport; ADR-req-1-006 manual upload and sync contract; ADR-req-1-007 predictive insights scope; ADR-req-1-008 verification approach.
- Open gates: DG-R1-001 (Android surface), DG-R1-002 (source transport), DG-R1-003 (simulator profile and golden readings), DG-R1-004 (retention), DG-R1-005 (synchronization contract), DG-R1-006 (stale threshold), DG-R1-007 (predictive insights scope).

## Req. 2 solution architecture

[Approved solution architecture for Req. 2](architecture/req-2.md) — approved by Peter Butkovic on 2026-12-07; acknowledged by Business Owner Ramon Wartala and Proxy PO Pavol Jesensky.

- Proposed ADRs: ADR-req-2-001 (typed result), ADR-req-2-002 (selection guard), ADR-req-2-003 (evidence classification), ADR-req-2-004 (bounded requests).
- Open gates: DG-R2-001 (contract), DG-R2-002 (sufficiency), DG-R2-003 (wording), DG-R2-004 (timeout and load), DG-R1-005 (unchanged synchronization dependency).

## Single Compose file and release pipeline (approved)

Covers FR-PROD-012, FR-PROD-013, NFR-PROD-008 and AC-PROD-011 to AC-PROD-015. This repository builds and publishes versioned artifacts. Cluster manifests stay in the platform/GitOps repository (VLG-REL). The root Compose file is the local reference for the same set of services and images.

### Layout

| Path | Role |
| --- | --- |
| `compose.yaml` (root, the only Compose file) | `influxdb`, `otel-collector`, `backend`, and `simhub-lada-niva`, `simhub-bmw-m140i`, `simhub-chevrolet-lacetti` (shared `x-simhub` anchor, one image, localhost ports 35000/35001/35002). Built services declare both `build:` and `image: ${VLOGGER_REGISTRY:-ghcr.io/pjesensk}/vlogger-<module>:${VLOGGER_VERSION:-dev}`, so `up --build` works locally and `up --no-build` with `VLOGGER_VERSION=X.Y.Z` runs released images. |
| `.env.example` (root, moved from `backend/`) | Interpolation variables for the root Compose file. Required secrets use `${VAR:?}` so the stack fails at once when they are unset. |
| `backend/Containerfile` (renamed from `Dockerfile`) | Same multi-stage JDK 25 build. Adds `ARG VERSION`, OCI labels, and a non-root runtime user. |
| `simhub/Containerfile` | Unchanged behavior. Adds `ARG VERSION` and OCI labels. |
| `backend/compose.yaml`, `simhub/compose.yaml` | Removed. |

Networks: `backend` (influxdb, otel-collector, backend) and `simhub` (SimHub instances only). No service joins both. SimHub keeps its existing hardening: UID 10001, read-only root filesystem, all capabilities dropped, `no-new-privileges`, read-only mounts, and no environment. `simhub/engine/tests/test_container.py` asserts these rules against the root file for every SimHub service. It also asserts one SimHub service per vehicle directory and a unique localhost port for each.

### Workflows

```mermaid
flowchart LR
    PR[pull_request] --> CI[ci.yml: component gates matrix<br/>+ image build matrix, no push]
    M[push to main] --> G[ci.yml via workflow_call]
    G --> V[version: next semver from tags<br/>+ conventional commits]
    V --> B[images matrix: build + push<br/>candidate tag sha-&lt;sha&gt;, SBOM, provenance]
    B --> P[promote matrix: tag digest X.Y.Z + latest,<br/>cosign keyless sign]
    V --> A[apk: flutter build apk, version X.Y.Z]
    P --> R[release: git tag vX.Y.Z + pre-release GitHub Release<br/>with image digest manifest, compose.yaml, APK + SHA-256]
    A --> R
```

- **`ci.yml`** (`pull_request`, `workflow_call`): matrix `./quality-gates.sh <flutter|backend|simhub>` with Flutter, Temurin 25, Python 3.12, gitleaks and osv-scanner installed. A second matrix builds each Containerfile without pushing. It also runs `docker compose config` on the root file. It holds no secrets and has only `contents: read`.
- **`release.yml`** (`push` to `main`, or `workflow_dispatch` on `main` to retry a failed or cancelled run or to release after a push that `paths-ignore` skipped; serialized by `concurrency: release`; every job has a `timeout-minutes`; on any other ref the `ci` job is skipped and so is every later job): calls `ci.yml`, then runs the jobs in the diagram. Permissions are granted per job: `packages: write` for image jobs, `id-token: write` for signing, and `contents: write` only for the tag/release job. The registry is GHCR, authenticated with `GITHUB_TOKEN`. The image matrix is a single list `{name, context, containerfile}`; adding a module that ships an image means adding one entry.
- **Versioning** (`.github/scripts/release_version.py`, run by the `version` job; it has no separate unit tests): find the latest `vX.Y.Z` tag (if none, the base is `0.1.0`, which matches the module versions). Commits since that tag decide the bump: `BREAKING CHANGE` or `type!:` gives major, `feat` gives minor, anything else gives patch. The version is injected as the `VERSION` build arg and the OCI label. The Git tag is created last, so a failed run leaves no tag and no version-tagged image. Only `sha-<sha>` candidate tags remain.

### Out of scope / risks

- **Web demo artifact (default):** `release.yml` takes the `artifact` input (`web` or `apk`; a push is `web`). The `version` job turns it into the image matrix, so `candidates` and `promote` publish and sign `vlogger-web` next to backend and simhub, and the `apk` job runs only for `apk`. The image (`frontend/Containerfile`, unprivileged nginx on port 8080, `/healthz`) copies a bundle that `frontend/tool/build_web.sh` builds beforehand, so the image build takes seconds. The frontend compiles for the web through a conditional import of the Drift connection (`connection/native.dart`, `connection/web.dart`; SQLite in WebAssembly, `sqlite3.wasm` and `drift_worker.js` downloaded at the locked versions by `tool/fetch_web_assets.sh`), `package:http` instead of `dart:io` `HttpClient`, and no `dart:io` `Platform` in the BLE data source. `ci.yml` job `web` builds the bundle and the image on every code change. Limits: a browser has no TCP socket and BLE needs Web Bluetooth, so the web demo cannot read an adapter or SimHub; it shows the app, stores data in the browser and can upload to InfluxDB (CORS must allow the origin). A browser-capable transport for SimHub is a separate proposal.
- **Android APK (approved):** the release build is still signed with the debug key (`frontend/android/app/build.gradle.kts`). The pipeline therefore publishes the APK only as an asset of a GitHub Release marked **pre-release**, whose notes say it is debug-signed and not for distribution. Replacing the debug key with a secret-backed upload keystore (VLG-REL) is a follow-up and must remove the pre-release marking.
- The Flutter gate has not run on this host (no SDK). If it fails in CI, releases are blocked until it is fixed. The gates are not weakened.
- The pipeline does not start the Compose stack. Running `compose.yaml` is a manual check by the developer; end-to-end telemetry (VLG-BE) remains open.
- Cluster deployment, Helm/Kustomize manifests, and image promotion between environments belong to the platform/GitOps repository.

## Single telemetry record schema and SimHub-only test data (approved, implemented)

Covers FR-PROD-014 and AC-PROD-016. Today the backend receives telemetry in several record shapes:

| Source | Measurement | `pid` | `metric_name` | Field | Timestamps |
| --- | --- | --- | --- | --- | --- |
| Frontend uploader (physical adapter or SimHub) | `prometheus` | hex (`0C`) | profile name (`Engine RPM`) | `gauge` | capture time |
| `backend/test/test_telemetry_bmw_trip.lp`, `..._lada_niva_trip.lp` | `prometheus` | hex | snake_case (`engine_rpm`) | `gauge` | placeholders, rebased at load |
| `backend/test/test_telemetry_chevrolet_lacetti_trip.lp` | `obd_telemetry` | name (`rpm`) | none | `value` | fixed July 2025 |
| `backend/test/send-otlp-test.sh` (OTLP via collector) | collector-derived | hex | snake_case | collector-derived | now |
| Backend unit tests (`TelemetryQueryServiceTest`, `InfluxTestHelper`) | `obd_telemetry` | hex | short names | `value` | now |

`TelemetryTools.checkAnomalies` matches thresholds against the snake_case names used by the fixtures. As a result, its checks never fire on data from a real adapter or from SimHub. `TelemetryQueryService.detectAnomalies` already keys on PID.

### Decision

- **The record schema is the uploader's output.** It is defined in FR-PROD-014. Physical and simulated adapters share one acquisition and upload path (FR-PROD-009), so their records already match.
- **No hand-written telemetry data.** The three `.lp` files, `load-test-data.sh` and `send-otlp-test.sh` are deleted. The OTLP script pushed a fourth shape that the app never produces. The collector stays in Compose and is not changed by this plan.
- **SimHub is the only simulated data source.** Data reaches InfluxDB the way it does from a car: SimHub ELM327 TCP → frontend datasource and repositories → local Drift store → `InfluxDbUploader` → InfluxDB. SimHub itself still never connects to the backend.
- **Backend unit tests use mocks.** Mocks are built in test code and follow the schema: measurement `prometheus`, hex `pid`, real profile names.
- **Analytics key on PID.** `TelemetryTools` thresholds use `0C`, `05`, `42`, `06`, `07`, `14` and `0B`. `metric_name` is used only for display.

### Changes

| Area | Change |
| --- | --- |
| `frontend/test/data/datasources/influxdb_uploader_test.dart` | Add a contract test. It captures the request body from an in-process HTTP server and asserts the exact line for a profile-named reading, including escaping of spaces, commas and `=`. Fix the uploader doc comment, which still points at the deleted fixture. |
| `frontend/test/integration/simhub_upload_test.dart` (new; opt-in through the environment, no tag needed) | Runs only when `SIMHUB_ENDPOINT`, `INFLUXDB_URL` and `INFLUXDB_TOKEN` are set; otherwise it is skipped, so `flutter test` and the gates are unchanged. Wiring: `TcpElm327DatasourceImpl` → `BluetoothRepositoryImpl` → `TelemetryRepositoryImpl` (in-memory Drift). Loads the profile with `VehicleProfileLoader`, polls for a fixed time, stops the session and uploads with `InfluxDbUploader`. Reads the data back through the InfluxDB query API and asserts that every record matches the schema and that each `(pid, metric_name, unit)` is in the profile. |
| `backend/test/simhub-e2e.sh` (new) | Driver for one vehicle (default `bmw_m140i`; it maps the vehicle to its SimHub port 35000/35001/35002). It runs that test, then `verify-backend.sh`. It assumes the Compose stack is already running. |
| `backend/test/verify-backend.sh`, `verify-insights.sh` | Take the vehicle as an argument. Check the profile names (`Engine RPM`, `Coolant Temperature`) instead of snake_case. Check that the data is SimHub output, and say so in their prerequisites. |
| `TelemetryTools` | Thresholds keyed by PID; the map key is `pid` (falling back to `metric_name` only when no `pid` tag exists). Output keeps the profile name for readability. |
| `TelemetryToolsTest`, `TelemetryQueryServiceTest`, `InfluxTestHelper` | Mocks use the schema: `prometheus`, hex PID, profile names. Add tests that pin the PID-based thresholds, including one where a real profile name such as `Engine RPM` triggers an RPM anomaly. |
| README, `backend/README.md`, `AI_CONTEXT.md` | Replace the "load test data" steps with the SimHub end-to-end procedure. |

### Verification

- `./quality-gates.sh backend` and `./quality-gates.sh flutter`, with no change to any threshold. The Flutter gate cannot run on this host because no SDK is installed; that is recorded as a limitation.
- A repository grep shows no `*.lp` files and no `obd_telemetry`.
- The SimHub end-to-end test is run manually against `podman compose up -d --build`, and its evidence is recorded in `docs/tasks.md`. CI does not start the stack (see the release-pipeline risks).

### Out of scope / risks

- This plan documents the record that the client writes today. It is **not** the durable, idempotent synchronization contract. T-PROD-106 / NFR-PROD-003 and DG-R1-005 stay open, and a later contract may replace this schema through its own review.
- `metric_name` and `unit` come from the profile text. Renaming a PID in a profile changes stored tags, so analytics must not depend on them.
- The end-to-end test needs a running stack and is not part of the gates. A regression in the uploader schema is caught by the frontend contract unit test instead.
- Deleting the fixtures removes the one-command sample-data load. Mitigation: `simhub-e2e.sh` gives a one-command replacement on a running stack.

## Risk controls

CAN and Android transport are communication-protocol changes and require safety-aware review. No source implementation will be selected from this plan until both design gates are approved. Existing physical BLE/ELM327 behavior is preserved by this structural migration.

## Agentic implementation and verification of Jira Stories (steps 3a and 3b)

Covers FR-PROD-015, FR-PROD-016, AC-PROD-017 and AC-PROD-018. The guide is `docs/agentic-sdlc.md`.

- **3a, `implement-story.yml` (`workflow_dispatch`, input `story_key`).** `implement_story.py` reads the Jira issue first and refuses a Done or closed issue. It finds the Story through its `jira-sync-<requirement>-<story>` label in the register on the default branch (merged, therefore approved), moves the issue to In Progress only when that is forward, and runs Strands agents with sandboxed file and check tools: one developer per open criterion, a gate fixer, and a reviewer. A Ready for Release issue is accepted for recovery from a bad sync/default status, but remains in that Jira state through implementation. The script, not an agent, writes `docs/verification/<story>.json`, commits and pushes. A re-run with the same key finds the open pull request (branch `agent/<key>-*` and `Jira-Issue: <key>` in the body), continues on its branch after merging the default branch into it, hands the failed CI jobs and the findings of the pull-request description (`story_io.pull_feedback`: the `## Acceptance criteria`, `## Quality gates` and `## Agent review` sections) to the developer agents, the gate fixer and the reviewer, and updates the same pull request. The findings are read even when CI is green, because a draft with a green CI can still have blocked criteria or review concerns; the reviewer must state for each earlier finding whether it is resolved. The issue moves to Quality Gate only when every criterion is implemented, the gates pass, the review approves and the pull request is published, and only if that is a forward transition; otherwise the pull request is a draft and the issue stays at its current Jira state.
- **CI and status, `ci.yml` and `story-status.yml`.** `ci.yml` always concludes on a pull request (a `changes` job gates the build jobs instead of a `paths-ignore` filter) and has a secret-free `story` job for `agent/*` branches that runs the trusted scripts from the default branch (`verify_story.py test`) on the branch checkout: it re-runs each allowlisted check, checks the changed paths against the allowlist, and checks that the register changed only by ticks, the Story's Delivery status and its batch row. When CI completes, `story-status.yml` (`workflow_run`) runs `verify_story.py ci-result`: Quality Gate to Ready for Release when CI passed on the current head of the non-draft pull request of that key; a failure changes nothing. If Jira is already Ready for Release, CI still runs but the status handler deliberately makes no transition or write. On merge (a `push` to the default branch; GitHub restricts `pull_request_target` on public repositories) `verify_story.py merged --sha` moves the issue to Done. Both jobs hold the Jira token, check out only the default branch and never run pull-request code. Without a `GH_TOKEN` secret, `implement-story.yml` dispatches `ci.yml` itself because `GITHUB_TOKEN` pushes start no workflow.
- **Trust boundaries.** Agents write only under `frontend/`, `backend/`, `simhub/`, `docs/` (not the register, architecture, spec, plan or tasks) and `README.md`. Agent and check subprocesses run with `clean_env`. Every check is an allowlisted command without shell syntax. Acceptance criteria stay in `docs/requirements/`; ids are positional (`<story>-AC<n>`).
- **Risks.** An LLM can write tests that pass without proving a criterion; the reviewer agent and the human pull-request review are the controls, and nothing is merged automatically. Criteria that depend on open design gates stay blocked and make the pull request a draft and keep the issue in In Progress.

### Feature dispatch extension (approved)

- Keep `story_key` as the only dispatch input. Detect Story or Feature from Jira issue type. For Features, page through `parent = <key>`, validate the entire child set and Jira status before writes, and resolve each `jira-sync-*` label to a unique item in the same approved requirement. Jira supplies the child set; do not infer missing Jira children from the register.
- Reuse the Feature branch and PR on reruns. Run the existing developer loop per child on the shared branch, with one combined gate/review pass. Record child criteria in `docs/verification/<feature-id>.json`; the Feature has no separate developer work or automatic checklist ticks. A blocked child keeps the combined PR draft.
- CI validates each child's criteria and the combined register diff, keeping the legacy Story manifest format. Feature PRs record only acceptance ticks in the register so requirement sync cannot independently close Jira issues. Credentialed status handlers read the manifest as data at the PR head and compare its issue mapping with Jira before transitions. A scope change requires a new PR. Transition the children first and the Feature last at each stage; Jira writes are sequential, not transactional. Keep the existing CI and optional GitOps checks and leave standalone Story behavior intact.
