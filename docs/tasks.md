# Production Delivery Tasks

**Status:** Structural migration tasks completed; integration tasks blocked pending architecture decisions.

## Completed — repository migration

- [x] T-PROD-001: Move the Flutter module to `frontend/` and retarget active tooling — Verifies: FR-PROD-005, AC-PROD-001.
- [x] T-PROD-002: Flatten the Spring Boot project into `backend/` and retarget Compose and quality gates — Verifies: FR-PROD-005, AC-PROD-001, AC-PROD-003.
- [x] T-PROD-003: Move reusable workflow procedures to `agents/skills/` and maintain current production SDD records in `docs/` — Verifies: FR-PROD-005.
- [x] T-PROD-004: Establish isolated Lada and BMW simulator contract boundaries — Verifies: FR-PROD-001, AC-PROD-002.

## Blocked — interface design and implementation

- [ ] T-PROD-101: Record and approve Android Auto, AAOS, or dual-target decision — Verifies: AC-PROD-004.
- [ ] T-PROD-102: Prototype and approve the CAN-to-Android transport bridge on the selected target — Verifies: FR-PROD-002, NFR-PROD-001.
- [ ] T-PROD-103: Approve Lada and BMW CAN profiles and golden frames — Verifies: FR-PROD-001, NFR-PROD-001, NFR-PROD-002.
- [ ] T-PROD-104: Implement independent simulator containers and profile tests — Verifies: FR-PROD-001, NFR-PROD-002. *(Superseded by T-PROD-110 to T-PROD-118.)*
- [ ] T-PROD-105: Replace frontend runtime simulation with approved external CAN source adapter while retaining test doubles — Verifies: FR-PROD-002, FR-PROD-003. *(Superseded by T-PROD-116 to T-PROD-118.)*
- [ ] T-PROD-106: Approve and implement the durable frontend-to-backend synchronization contract — Verifies: FR-PROD-003, NFR-PROD-003.
- [ ] T-PROD-107: Run traced CAN-to-dashboard, safety, security, and release-provenance acceptance evidence — Verifies: FR-PROD-004, NFR-PROD-004, NFR-PROD-005.

## Profile-driven simulator (approved)

- [x] T-PROD-110: Scaffold `simhub/engine/` (Python package, `pyproject.toml`, pytest, ruff) and the profile loader plus formula parser/inverter — Verifies: FR-PROD-007, FR-PROD-011.
- [x] T-PROD-111: Scenario schema and loader (phases, noise, seed, DTCs, identity, overrides) with validation against the profile — Verifies: FR-PROD-007, FR-PROD-011, NFR-PROD-006.
- [x] T-PROD-112: Virtual ECU on a python-can virtual bus that emits signals from process start and answers OBD requests (Modes 01, 03, 04, 07, 22) — Verifies: FR-PROD-008, AC-PROD-010.
- [x] T-PROD-113: ELM327 bridge and TCP server (AT commands, framing, `NO DATA`, `?`, source loss) translating CAN to ASCII — Verifies: FR-PROD-009, AC-PROD-010.
- [x] T-PROD-114: Create `scenario.yaml` for BMW M140i, Lada Niva, and Chevrolet Lacetti from the existing Dart simulator behavior, plus golden-frame and consistency tests — Verifies: FR-PROD-011, AC-PROD-006, NFR-PROD-002.
- [x] T-PROD-115: `simhub/Containerfile` and `simhub/compose.yaml` (non-root, no credentials, one port, localhost bind); remove the per-vehicle `lada-simulator/` and `bmw-simulator/` folders; container and cross-talk tests — Verifies: FR-PROD-001, FR-PROD-007, NFR-PROD-007, AC-PROD-007.
- [x] T-PROD-116: Frontend `TcpElm327DatasourceImpl`; extract the framing/cleanup logic shared with the BLE datasource; adapter-source setting replacing `SIMULATOR_MODE`; dev-only cleartext permission — Verifies: FR-PROD-009, FR-PROD-010, AC-PROD-008.
- [x] T-PROD-117: Remove `simulator_elm327_datasource.dart` and `simulator_sensor_data.dart`; replace the hard-coded profile list with asset discovery; move or rewrite their tests as test doubles and TCP-datasource tests; keep coverage at or above 80% — Verifies: FR-PROD-010, AC-PROD-009.
- [x] T-PROD-118: Update `quality-gates.sh` (SimHub gate), README, `simhub/README.md`, and `AI_CONTEXT.md`; run `./quality-gates.sh` and record evidence — Verifies: all of the above.

## Single Compose file and release pipeline (approved; includes debug-signed pre-release APK)

- [x] T-PROD-120: Rename `backend/Dockerfile` to `backend/Containerfile`; add `VERSION` build arg, OCI labels, and non-root runtime user to it and to `simhub/Containerfile` — Verifies: FR-PROD-012, NFR-PROD-008, AC-PROD-011. Evidence: both images built with podman (`--build-arg VERSION=9.9.9`); OCI version label and UID 10001 confirmed.
- [x] T-PROD-121: Create root `compose.yaml` (InfluxDB, OTEL Collector, backend, one SimHub per vehicle, separate `backend`/`simhub` networks, registry/version-parameterized image names); move `.env.example` to the root; delete `backend/compose.yaml` and `simhub/compose.yaml` — Verifies: FR-PROD-012, AC-PROD-011, AC-PROD-012. Evidence: `podman compose config` renders; fails with a clear message when secrets are unset; all six services were started with podman, backend `/actuator/health` up and ATI answered on 35000/35001/35002 (manual check; no CI smoke test).
- [x] T-PROD-122: Retarget `simhub/engine/tests/test_container.py` to the root file for every SimHub service (hardening, localhost ports, unique ports, one service per vehicle, network isolation, no environment) — Verifies: AC-PROD-002, AC-PROD-012, NFR-PROD-007, NFR-PROD-008. Evidence: `test_container.py` 15 static tests plus the container test pass; `./quality-gates.sh simhub` 13/13 (also made the large-file scan skip `.venv`).
- [x] T-PROD-123: `.github/scripts/release_version.py` (semver from the latest tag plus conventional commits) — Verifies: FR-PROD-013. Evidence: no unit tests by decision; the `version` job of `release.yml` runs the script and fails the release on a bad result.
- [x] T-PROD-124: `.github/workflows/ci.yml` (PR and `workflow_call`): component gate matrix, image build matrix without push, Compose validation — Verifies: AC-PROD-014. Evidence: actionlint (rhysd/actionlint via podman) clean; the Flutter gate in CI is untested here (no SDK on this host).
- [x] T-PROD-125: `.github/workflows/release.yml` (push to `main`): version, candidate image matrix with SBOM and provenance, promote, cosign sign, tag and GitHub Release with digest manifest — Verifies: FR-PROD-013, NFR-PROD-008, AC-PROD-013, AC-PROD-014. Evidence: actionlint clean; the registry, cosign and release steps run only on GitHub and are untested here.
- [x] T-PROD-126: Update README, `backend/README.md`, `simhub/README.md`, backend test-script hints, and `AI_CONTEXT.md` for the root Compose file and release flow — Verifies: FR-PROD-012. Evidence: README, backend/README, simhub/README, backend test scripts and AI_CONTEXT updated.
- [x] T-PROD-128: Release workflow job that builds the Android APK (`flutter build apk --release --build-name X.Y.Z`), and attaches it with a SHA-256 checksum to the GitHub Release, marked pre-release because the build is debug-signed — Verifies: FR-PROD-013, AC-PROD-015. Evidence: workflow job `apk` passes actionlint; it has not run (no Flutter SDK here) and the APK stays debug-signed, so the Release is marked pre-release.
- [x] T-PROD-129: `release.yml` also runs on `workflow_dispatch` (main only) and every job has a `timeout-minutes` — Verifies: FR-PROD-013. Evidence: the earlier Release runs (47511344853, 47514194998, 47541953157, 47542479096, 47543764569) did not time out; they were cancelled manually within a minute. Workflow lint below.
- [x] T-PROD-127: Run `./quality-gates.sh simhub` and the Python unit tests; validate the Compose file and workflows with the tools available; record evidence — Verifies: all of the above. Evidence: see T-PROD-121 to T-PROD-125.

## Single telemetry record schema and SimHub-only test data (approved, implemented)

- [x] T-PROD-130: Record FR-PROD-014 and AC-PROD-016 in `docs/spec.md` and the approach in `docs/plan.md`; obtain approval — Verifies: FR-PROD-014. Evidence: approved by the user; spec, plan and tasks updated.
- [x] T-PROD-131: Frontend uploader contract test pinning the exact line format and tag escaping; fix the uploader doc comment — Verifies: FR-PROD-014, AC-PROD-016. Evidence: `influxdb_uploader_test.dart` has 4 new contract tests (exact line, v2 write URL/auth, escaping, non-2xx); `flutter test` passes; doc comment now describes the schema.
- [x] T-PROD-132: Key `TelemetryTools` anomaly thresholds on hex PID; update `TelemetryToolsTest`, `TelemetryQueryServiceTest` and `InfluxTestHelper` mocks to the schema (`prometheus`, hex PID, profile names) — Verifies: FR-PROD-014, AC-PROD-016. Evidence: `TelemetryTools` thresholds use PID constants and `queryByPid`; 2 new tests in `TelemetryToolsTest` (idle-instability by PID with real profile names; snake_case name without PID is not a threshold). Backend gate passed.
- [x] T-PROD-133: Delete `backend/test/test_telemetry_*.lp`, `load-test-data.sh` and `send-otlp-test.sh` — Verifies: FR-PROD-014, AC-PROD-016. Evidence: the three `.lp` files, `load-test-data.sh` and `send-otlp-test.sh` are deleted; no `*.lp` file and no `obd_telemetry` remain outside this document set.
- [x] T-PROD-134: Opt-in `frontend/test/integration/simhub_upload_test.dart` (SimHub → frontend → InfluxDB, schema and profile read-back assertions) and `backend/test/simhub-e2e.sh` driver — Verifies: FR-PROD-014, AC-PROD-016. Evidence: ran against a local Compose stack (InfluxDB 2.7, `simhub-bmw-m140i`): the test passed and the read-back showed 10 PIDs, all `prometheus`/`gauge` with profile `metric_name` and `unit`. The test is skipped when the environment is unset, so the Flutter gate is unaffected.
- [x] T-PROD-135: Adapt `verify-backend.sh` and `verify-insights.sh` to SimHub-produced data and profile names; update README, `backend/README.md` and `AI_CONTEXT.md` — Verifies: AC-PROD-016. Evidence: `verify-backend.sh bmw_m140i` passed 7/7 against the backend container on SimHub-sourced data; README, `backend/README.md` and `AI_CONTEXT.md` updated.
- [x] T-PROD-136: Run `./quality-gates.sh`, and the SimHub end-to-end procedure against the running stack; record evidence — Verifies: all of the above. Evidence: `./quality-gates.sh backend` and `./quality-gates.sh flutter` both passed (13 checks each). Not run: `simhub`/`all` gates (no SimHub file changed); `simhub-e2e.sh` itself was not run end to end (its two steps were run by hand with the same environment); `verify-insights.sh` (needs a real LLM). Used throwaway credentials in `/tmp`; repository `.env` untouched.

## Req. 1 — VLogger core telemetry application

Delivery tasks for `docs/requirements/requirements.md` Req. 1. Each task maps to one Jira Story (R1-S01 to R1-S08) under the Feature R1-FEATURE. Status is derived from code evidence recorded in the "Implementation baseline" of that document; nothing here is release acceptance, and the Req. 1 Proxy PO approval is still pending (T-PROC-003).

- [ ] T-R1-001 (R1-S01, In Progress): Reproducible build, versioned installable artifact, and recorded offline launch check on the approved target — Verifies: FR-R1-001, FR-R1-006, AC-R1-001. Blocked by DG-R1-001 for target acceptance.
- [x] T-R1-002 (R1-S02, Done): ELM327 source connection over BLE and TCP, init sequence, auto-reconnect, continuous polling, and connection-state UI — Verifies: FR-R1-002, FR-R1-003, AC-R1-002. Covered by `bluetooth_repository_impl_test.dart`, `tcp_elm327_datasource_impl_test.dart`, `full_obd_flow_test.dart`.
- [ ] T-R1-003 (R1-S03, In Progress): Show connection and no-data state on the telemetry screen, stop presenting prior values as current after source loss, mark invalid or incomplete data, and add golden-reading and fault-injection tests — Verifies: FR-R1-003, FR-R1-004, NFR-R1-001, AC-R1-003, AC-R1-004, AC-R1-006. Blocked by DG-R1-006 for the stale threshold.
- [ ] T-R1-004 (R1-S04, In Progress): Enforce the approved retention policy, mark sessions left `active` after process death as `interrupted`, and add an offline restart persistence test — Verifies: FR-R1-005, AC-R1-005. Blocked by DG-R1-004.
- [ ] T-R1-005 (R1-S05, In Progress): Mid-capture optional-service outage integration test with known pre/post-outage readings; review the development InfluxDB token default compiled into the client — Verifies: FR-R1-006, NFR-R1-004, AC-R1-008.
- [ ] T-R1-006 (R1-S06, In Progress): One versioned verification procedure and executed evidence record across launch, receipt, display, storage, restart, source loss/recovery, and optional-service loss — Verifies: NFR-R1-002, NFR-R1-003, NFR-R1-005. Blocked by DG-R1-003.
- [ ] T-R1-007 (R1-S07, To Do): End-user and support guidance for installation, connection, operation, recovery, and limitations — Verifies: FR-R1-007, AC-R1-007. Blocked by DG-R1-001.
- [ ] T-R1-008 (R1-S08, To Do): Release evidence checklist and Business Owner decision — Verifies: NFR-R1-003, NFR-R1-005, AC-R1-007. Blocked by DG-R1-001/004/006.

## Product intake and work decomposition

- [x] T-PROC-001: Establish reusable Proxy Product Owner procedures for Jira business requirement to specification and approved specification to Jira work-item drafting — Verifies: product requirement traceability process.
- [x] T-PROC-002: Record the first requirement input, derived draft specification, and Jira Feature/Story draft in the flat `docs/requirements/requirements.md` register — Verifies: T-PROC-001.
- [x] T-PROC-003: Obtain Proxy Product Owner approval for each requirement section in `docs/requirements/` and its Jira batch before live Jira creation — Verifies: requirement approval gate. Req. 1 approved 2026-12-04 (named approver recorded in the section).
- [x] T-PROC-004: Make Jira the single tracker: the sync creates the requirement issue, Feature, and Stories with the required links and applies each Delivery status; document it in `docs/agentic-sdlc.md` — Verifies: AC-PROD-005.
- [ ] T-PROC-005: Run the sync workflow once after merge and record the created Jira keys and the read-back outcome in the Req. 1 approval record — Verifies: AC-PROD-005.
- [x] T-PROC-006: Add the Architect step 2a: skill `architect-feature-to-architecture` (canonical and Copilot mirror), solution-architecture template, `architect` custom agent, `docs/architecture/README.md` architect guide with step-by-step prompts, and flow/guide updates — Verifies: product requirement traceability process.
- [ ] T-PROC-007: Run step 2a for Req. 1 and obtain the Architect approval of `docs/architecture/req-1.md` — Verifies: DG-R1-001 to DG-R1-006 visibility, AC-R1-001 to AC-R1-008 traceability.
- [x] T-PROC-008: Add unit tests for `sync_jira_work_items.py` (section parsing, approvals, batch table, plan/hierarchy validation, forward-only status with a fake Jira) and run them in the `validate` job of `requirement-to-jira.yml` — Verifies: FR-PROD-006, AC-PROD-005.
- [x] T-PROC-017: Fix manual requirement synchronization selection: `--requirement` matches the full Jira marker exactly (including multi-digit keys such as `KAN-14`), rejects blank, absent, or duplicate keys before Jira access, and leaves merge-triggered synchronization global. Add credential-free regression tests to the validation job — Verifies: FR-PROD-006. Evidence: regression suite covers `KAN-14` versus `KAN-4`, missing, duplicate, and blank selectors.
- [x] T-PROC-004: Add PR validation and merged-PR Jira synchronization automation with credential isolation, AWS Strands document-to-plan generation, schema validation, idempotency labels, hierarchy/dependency creation, and read-back verification — Verifies: FR-PROD-006, AC-PROD-005.
- [x] T-PROC-009: Record FR-PROD-015/016 and AC-PROD-017/018 in `docs/spec.md` and the approach in `docs/plan.md`; obtain approval — Verifies: FR-PROD-015, FR-PROD-016. Evidence: approved by the user.
- [x] T-PROC-010: Add `story_common.py`, `story_io.py`, `story_policy.py`, `story_agents.py`, `implement_story.py`, `verify_story.py` and check them by running the pipeline (no separate unit tests) — Verifies: FR-PROD-015, FR-PROD-016.
- [x] T-PROC-011: Add the skill `developer-story-to-implementation` (canonical and Copilot mirror) and the `developer` custom agent — Verifies: FR-PROD-015.
- [x] T-PROC-012: Add `.github/workflows/implement-story.yml` (3a) and `.github/workflows/story-status.yml` (3b), and extend `.github/workflows/ci.yml` with the `story` job — Verifies: FR-PROD-015, FR-PROD-016. Evidence: actionlint reports no findings.
- [ ] T-PROC-013: Run `implement-story.yml` on GitHub for one Story with `JIRA_*`, `LLM_*` secrets and the repository setting that lets Actions create pull requests, then record the pull request, the verification report, and the Jira transitions — Verifies: AC-PROD-017, AC-PROD-018.
- [x] T-PROC-015: Make the Story flow Jira key → Quality Gate and pull request → CI → Ready for Release → merge → Done, with a re-run updating the same pull request (`story_flow.py`, `story-status.yml`, `ci.yml` always concluding), and record it in `docs/agentic-sdlc.md` and `docs/agentic-sdlc-flow.mmd` — Verifies: FR-PROD-015, FR-PROD-016, AC-PROD-017, AC-PROD-018. Evidence: pending the GitHub run (T-PROC-013).
- [x] T-PROC-016: A re-run of `implement-story.yml` also feeds the findings of the pull-request description (criteria status, gates, agent review) to the developer, gate-fixer and reviewer agents, so a draft with a green CI is iterated (`story_io.pull_feedback`, `story_agents.previous_attempt`) — Verifies: FR-PROD-015, AC-PROD-017. Evidence: offline check of `pull_feedback` against the PR #2 description; real run pending (T-PROC-013).
- [x] T-PROD-131a: Release switch `artifact` (web default, apk): `release.yml` builds the Flutter web bundle (`frontend/tool/build_web.sh`, `nginx.conf`, `frontend/Containerfile` on unprivileged nginx) as the `vlogger-web` image; `apk` keeps the debug-signed APK. `ci.yml` job `web` proves the bundle and image build; `compose.yaml` service `web` (profile `web`). The frontend compiles for the web (drift WASM connection, `package:http`, no `dart:io` in the UI path) — Verifies: FR-PROD-013, AC-PROD-015. Evidence: web bundle built and rendered and Sessions screen opened in Firefox (Selenium); 265 Flutter tests pass; actionlint passes; the image build and the cluster deploy have not run (no Docker here).
- [ ] T-PROC-014: Decide whether to add the `GH_TOKEN` secret (GitHub App or personal access token) so that `ci.yml` starts on agent pull requests without the dispatch fallback — Verifies: FR-PROD-016.

- [x] T-PROC-018: Resolve and validate Jira Feature and Story dispatch scopes — Verifies: AC-PROD-019.
- [x] T-PROC-019: Implement all included Stories on one Feature branch with a consolidated manifest — Verifies: AC-PROD-019.
- [x] T-PROC-020: Verify the consolidated manifest and scoped register changes in CI — Verifies: AC-PROD-020.
- [x] T-PROC-021: Apply the shared PR lifecycle to the Feature and included Stories — Verifies: AC-PROD-020.
- [x] T-PROC-022: Add credential-free tests and run workflow validation and quality gates — Verifies: AC-PROD-019/020. Evidence: eight regression tests, register validation and actionlint passed. Full gates: 28/29 passed; the large-file scan flagged the pre-existing untracked slide deck and a binary in the local Python environment.
- [x] T-PROC-023: Document Feature dispatch and reruns — Verifies: FR-PROD-017.
- [ ] T-PROC-024: Verify a real Feature run on GitHub and Jira after deployment — Verifies: AC-PROD-019/020.
- [x] T-PROC-025: Prevent requirement synchronization from selecting Quality Gate or Ready for Release through Jira's shared status category; allow Ready for Release dispatch as a forward-only implementation recovery state and add offline regressions — Verifies: FR-PROD-006, FR-PROD-015, FR-PROD-017. Evidence: exact-status sync and lifecycle regression tests.
