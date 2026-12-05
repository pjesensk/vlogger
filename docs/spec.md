# Production System Specification

**Status:** Approved repository-structure baseline; FR-PROD-007 to FR-PROD-011 (profile-driven simulator) are **approved for implementation** (T-PROD-110 to T-PROD-118); FR-PROD-012, FR-PROD-013 and NFR-PROD-008 (single Compose file and release pipeline, including a debug-signed pre-release APK) are **approved for implementation** (T-PROD-120 to T-PROD-128); FR-PROD-014 (single telemetry record schema, SimHub-only test data) is **approved for implementation** (T-PROD-130 to T-PROD-136); FR-PROD-015 and FR-PROD-016 (agentic implementation and verification of Jira Stories) are **approved for implementation** (T-PROC-009 to T-PROC-014); other interface implementation is pending design gates.

## Objective

Establish the production repository boundaries for the telemetry flow: isolated SimHub CAN simulators or a physical vehicle feed the Android frontend; the frontend acquires, displays, and persists readings locally; it synchronizes retained telemetry to the backend; the backend processes the data and serves the web dashboard.

## Product intake traceability

Business requirements are translated into approved, testable feature specifications before delivery work is decomposed in Jira. The canonical procedures are `agents/skills/po-business-requirement-to-spec.md` and `agents/skills/po-spec-to-jira-work-items.md`; current requirement artifacts are versioned under `docs/requirements/`. Jira work items must trace to approved specification IDs and must not treat unapproved transport, Android-target, CAN-profile, synchronization, or safety decisions as implemented facts.

### Requirement register

| Requirement | Feature specification | Status |
| --- | --- | --- |
| Req. 1 — Introduce the VLogger application for vehicle telemetry | `docs/requirements/requirements.md`, section `## Req. 1` (FR-R1-001 to 007, NFR-R1-001 to 005, AC-R1-001 to 008, one Feature and eight Stories) | Draft; Proxy PO approval pending. Existing code satisfies part of it; per-Story delivery status is in that section's "Jira work items" table and tasks are `T-R1-001` to `T-R1-008` in `docs/tasks.md`. |

## Functional requirements

| ID | Requirement |
| --- | --- |
| FR-PROD-001 | Each Lada and BMW simulator SHALL emit traffic only to its configured isolated CAN bus or endpoint and SHALL have no backend credential or backend publishing path. |
| FR-PROD-002 | The frontend SHALL remain the owner of acquisition, decoding, display, local persistence, and synchronization. |
| FR-PROD-003 | The frontend SHALL retain acquisition, display, and local recording when backend, model, or network connectivity is unavailable. |
| FR-PROD-004 | The backend SHALL retain dashboard and telemetry access if AI insight generation is unavailable. |
| FR-PROD-005 | The repository SHALL expose `frontend/`, flat `backend/`, `simhub/`, `agents/`, and `docs/` as its canonical top-level module boundaries. |
| FR-PROD-007 | SimHub SHALL provide one vehicle-agnostic simulator image. Starting it with a vehicle profile and a scenario file SHALL spawn a simulator for that vehicle; adding a vehicle SHALL require only new configuration files, with no code or image change. |
| FR-PROD-008 | A started simulator SHALL emit its configured signals continuously (CAN ECU frames on an isolated virtual bus) without any frontend action, and SHALL answer OBD-II requests from those signals through an ELM327-compatible bridge. |
| FR-PROD-009 | The ELM327 text protocol (AT commands, Mode 01/03/04/07 and extended Mode 22 requests, `>` prompt framing) exposed by a simulator SHALL be indistinguishable to the frontend parser from that of a physical adapter, so the frontend uses one acquisition path for both. |
| FR-PROD-010 | The frontend SHALL support a configurable adapter endpoint (BLE device or `host:port` TCP) behind the existing `BluetoothDatasource` interface. The embedded runtime simulator SHALL be removed from production code; test doubles remain under `frontend/test/`. |
| FR-PROD-011 | Vehicle PID decoding profiles SHALL have a single source of truth shared by the frontend decoder and the simulator encoder; a consistency test SHALL fail if a scenario value does not decode to the intended value through the profile formula. |
| FR-PROD-012 | The repository SHALL contain exactly one Compose file, `compose.yaml` at the repository root, that starts every runtime service (InfluxDB, OTEL Collector, backend, and one SimHub instance per shipped vehicle). Each module that ships an image SHALL own a `Containerfile` in its directory; no module SHALL contain its own Compose file. Each built service SHALL reference its published image name and version so the same file runs from released images without a local build. |
| FR-PROD-013 | Every push to `main` (a merged pull request) SHALL run the component quality gates, compute the next semantic version, build every module image in a matrix, publish it to the container registry, and create the `v<version>` Git tag and a GitHub Release that lists every published image by digest. A failed run SHALL publish no version tag and create no Git tag. The same Release SHALL carry the Android APK as an asset; while the release build is signed with the debug key, the Release SHALL be marked as a pre-release and say so. |
| FR-PROD-014 | Every telemetry record stored in the backend SHALL have the single schema written by the frontend uploader (`frontend/lib/data/datasources/influxdb_uploader.dart`): measurement `prometheus`; tags `vehicle_id`, `pid` (two-character upper-case hex Mode 01 PID), `metric_name` (the vehicle profile's PID `name`, verbatim), `unit` (the profile's PID `unit`, verbatim); one float field `gauge`; nanosecond timestamp. A physical ELM327 adapter and a SimHub simulator SHALL produce records that differ only in values and timestamps. The repository SHALL contain no hand-written telemetry data files. Functional and integration test data SHALL come only from a SimHub simulator read by the frontend acquisition path and written by the frontend uploader. Backend unit tests SHALL use in-code mocks that follow this schema. Backend analytics SHALL identify a signal by `pid`, not by `metric_name`. |
| FR-PROD-015 | A GitHub workflow `implement-story.yml` SHALL take a Jira Story key, resolve the Story in `docs/requirements/` through its `jira-sync-*` label, move the issue to In Progress, run one AWS Strands developer agent per open acceptance criterion, then a gate-fixing agent (at most five attempts) and a reviewer agent, and open a pull request to the default branch from an `agent/*` branch. Agents SHALL NOT change workflows, quality gates, `agents/`, specifications, architecture, or the requirement register, and SHALL NOT decide an open design gate; a criterion that depends on one is reported as blocked. Agent and check subprocesses SHALL run without secret environment variables. |
| FR-PROD-016 | A GitHub workflow `verify-story.yml` SHALL test an agent pull request in a job without Jira, LLM, or write credentials, re-running every allowlisted check recorded in `docs/verification/<story>.json` and the component quality gates. A separate credentialed job that never executes pull-request code SHALL tick the passed criteria in the register and the Jira issue, comment on the pull request and the issue, and move the issue forward only: Quality Gate when criteria remain blocked, Ready for Release when all pass. Done SHALL come only from the existing requirement sync after merge. |
| FR-PROD-006 | After an approved Jira-work-item documentation pull request is merged to the default branch, GitHub Actions SHALL synchronize the Feature and Stories of every requirement in `docs/requirements/` on the default branch (the merge commit is the approval), on merge and on manual dispatch, to Jira Cloud using environment-only credentials, verified hierarchy, dependencies, and read-back evidence. |

## Non-functional and safety requirements

| ID | Requirement |
| --- | --- |
| NFR-PROD-001 | A CAN profile SHALL version frame identifiers, layout, byte order, scaling, units, timing, unsupported-signal behavior, malformed-frame behavior, and source-loss behavior before implementation. |
| NFR-PROD-002 | Lada and BMW simulations SHALL run independently and concurrently without cross-talk. |
| NFR-PROD-003 | Synchronization SHALL be durable and idempotent after the frontend-to-backend contract is approved. |
| NFR-PROD-004 | Release evidence SHALL trace known CAN frames through frontend local storage and synchronization to dashboard data. |
| NFR-PROD-006 | Simulator behavior SHALL be deterministic for a given scenario and seed. Simulator output SHALL be labelled synthetic; no OEM frame-mapping equivalence is claimed. |
| NFR-PROD-007 | The simulator image SHALL run as a non-root user, contain no backend or LLM credentials, expose only its adapter port, and have no route configuration to the backend. |
| NFR-PROD-008 | Published images SHALL carry OCI version and source labels, an SBOM and build provenance attestation, and a keyless Sigstore signature. Release credentials SHALL be limited to the workflow's `GITHUB_TOKEN` and OIDC identity. In Compose, SimHub services SHALL be attached only to a network that no backend service joins, and SHALL have no environment variables. |
| NFR-PROD-005 | No ISO 26262 or ASIL claim is made by this specification. Driver-distraction, stale-value, and misleading-data risks require assessment before an on-road release. |

## Acceptance criteria

- AC-PROD-001: No active build, test, Compose, ignore, or root documentation reference uses the former `vlogger_app/` or `backend/vlogger-backend/` module paths.
- AC-PROD-002: The single `simhub/` image declares an isolated boundary whose only runtime output is the ELM327 TCP port; the Containerfile and the SimHub service definitions in the root `compose.yaml` contain no backend URL or credentials, and each vehicle directory under `simhub/vehicles/` holds only a `scenario.yaml` (enforced by `simhub/engine/tests/test_container.py`).
- AC-PROD-003: `./quality-gates.sh backend` resolves the flat `backend/` project and its Gradle wrapper.
- AC-PROD-004: Before CAN/frontend implementation begins, the Android target and CAN-to-Android bridge decision are recorded in `docs/plan.md` and approved.
- AC-PROD-005: A merged, approved requirement creates or reuses in Jira exactly one requirement issue, the Feature, and the uniquely labeled Stories documented for it (an unmerged draft is untouched), links the Feature to the requirement and parents every Story to the Feature, moves each item forward to its documented Delivery status, and verifies the result through Jira read-back.

- AC-PROD-006: `podman run` of the single simulator image with a profile and scenario mounted for BMW M140i, Lada Niva, and Chevrolet Lacetti each accepts an ELM327 TCP client and produces values that decode (through the frontend profile formulas) to the scenario's intended values; a fourth vehicle added only as config files works without any code change.
- AC-PROD-007: Two simulator containers run concurrently on different ports with no cross-talk (each reports only its own vehicle identity and values).
- AC-PROD-008: With the simulator running and the backend disabled, the frontend connects over TCP, polls, displays, and stores readings locally; loss of the simulator produces a clear disconnected state and retained records persist.
- AC-PROD-009: No `Simulator*` runtime class remains under `frontend/lib/`; `frontend/assets/vehicle_profiles/` remains the decoding profile source for both physical and simulated adapters.
- AC-PROD-010: Golden-frame tests cover unsupported PID (`NO DATA`), malformed request (`?`), and source loss (ECU stops emitting) for each shipped scenario.
- AC-PROD-011: `find . -name 'compose*.y*ml'` (excluding build output and `software-factory/`) returns only `./compose.yaml`; `podman compose config` (or `docker compose config`) validates it; `backend/Containerfile` and `simhub/Containerfile` exist and no `Dockerfile` remains in a product module.
- AC-PROD-012: `podman compose up --build` from the repository root starts InfluxDB, the OTEL Collector, the backend, and one SimHub instance per vehicle under `simhub/vehicles/` on its own localhost port; the SimHub isolation and hardening tests run against the root file and pass.
- AC-PROD-013: A push to `main` runs the gates, then produces `vX.Y.Z`, the `ghcr.io/<owner>/vlogger-backend:X.Y.Z` and `ghcr.io/<owner>/vlogger-simhub:X.Y.Z` images, and a GitHub Release with a manifest of image digests. The version tag is applied to the exact digest built from the gated commit, and `cosign verify` succeeds for each digest.
- AC-PROD-014: A run whose gates or image builds fail creates no Git tag and no version-tagged image. A pull request runs no publishing job.
- AC-PROD-015: The GitHub Release for `vX.Y.Z` is a pre-release, its notes state that the APK is debug-signed and not for distribution, and it attaches `vlogger-X.Y.Z.apk` with a SHA-256 checksum. The APK is built with the same version (`--build-name X.Y.Z`) and ships no `ADAPTER_SOURCE=tcp` simulator path (release builds ignore it).
- AC-PROD-016: No `*.lp` telemetry file or other hand-written telemetry data set exists outside build output, and no source, test or script refers to the measurement `obd_telemetry`. A frontend unit test pins the uploader line format exactly, including tag escaping of profile names such as `Engine RPM`. Backend anomaly thresholds are keyed by PID, and unit tests show they trigger on records that carry real profile names. An opt-in integration test reads a running SimHub simulator through the frontend TCP acquisition path, uploads to a local InfluxDB, and asserts that every stored record matches FR-PROD-014 and the vehicle profile (PID, name, unit). The backend verification scripts check data produced only by that test.
- AC-PROD-017: Running `implement-story.yml` for a Story moves its issue to In Progress, pushes `agent/<key>-<slug>`, and opens a pull request that lists each criterion as implemented or blocked with evidence, and `docs/verification/<story>.json`. A change to a file outside the agent allowlist fails the run and opens no pull request.
- AC-PROD-018: `verify-story.yml` ticks in `docs/requirements/` and in Jira only criteria whose recorded checks pass when re-run, never moves an issue backward, reports on the pull request and the issue, and fails the check when a gate fails, a path is out of policy, or the register changes in any way other than ticks and the Story status.

## Traceability

`docs/plan.md` defines the architecture for these requirements; `docs/tasks.md` lists the verification work. Product intake and derived feature specifications are maintained under `docs/requirements/`.