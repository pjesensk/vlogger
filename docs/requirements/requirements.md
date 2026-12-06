# VLogger product requirements

Single register of product requirements for this repository. Each `## Req. <n>` section is one requirement and holds its business input, derived specification, and proposed Jira Feature/Story batch. Add new requirements as new `##` sections; the sync automation discovers requirements from this file and does not depend on their names.

## Req. 1 — Introduce the VLogger application for vehicle telemetry predictive insights

**Jira requirement:** KAN-4

### Business requirement

**Source:** Jira `KAN-4` — "[Req. 1] Introduce the VLogger application for vehicle telemetry predictive insights" (ticket summary, description and Business Owner comments are the source of truth; no Business Owner comments were recorded).
**Owner:** Business Owner
**Status:** Intake baseline

#### Statement

As a Business Owner, I want to introduce the VLogger application for collecting and presenting vehicle telemetry, so that the application's core functionality can be continuously verified and it is available for end-user use.

The VLogger application shall enable end users to acquire relevant vehicle telemetry, view it during operation, and retain captured data locally. The application must remain usable for its core capture and display functions even when optional dependent services, such as synchronization or backend analytics, are unavailable.

#### Supplied acceptance criteria

1. Application availability. The VLogger application can be built, installed, and launched in the supported end-user environment.
   - A user can access the main telemetry screen without requiring unavailable optional services.
2. Telemetry acquisition. The application can connect to the approved vehicle telemetry/CAN data source.
   - The application continuously receives and processes the configured telemetry data while a connection is available.
   - Connection, disconnection, and data-source errors are clearly communicated to the user.
3. Telemetry display. The user can view the currently received telemetry values in the application.
   - Displayed values are refreshed as new telemetry is received.
   - When no telemetry is available, the application shows an understandable no-data or connection-status indication rather than misleading values.
4. Local data persistence. Captured telemetry is stored locally on the device.
   - Previously stored telemetry remains available after the application is closed and reopened, subject to the agreed retention policy.
   - Capture and local persistence continue when backend or synchronization services are unavailable.
5. Resilience and basic usability. A temporary loss of connectivity to optional external services does not prevent telemetry capture, display, or local storage.
   - The application handles invalid, incomplete, or unavailable telemetry input without crashing.
   - The user receives clear feedback about the current capture and connection state.
6. Continuous verification readiness. The application can be exercised repeatedly using an approved telemetry source or simulator.
   - Core workflows (application launch, telemetry reception, live display, local storage, and recovery after connection loss) are documented and verifiable.
   - Core functionality has automated and/or repeatable validation evidence appropriate to the delivery stage.
7. End-user release readiness. The application meets the agreed supported-device and deployment requirements.
   - User-facing instructions for installation, connection, and basic operation are available.
   - Known limitations, if any, are documented and accepted by the Business Owner before release.

### Specification

**Status:** Draft. Revised to match Jira `KAN-4`; it needs Proxy Product Owner approval again. Unresolved design gates remain open and this status does not approve them.  
**Source:** Jira `KAN-4` (Business requirement section above; source ID `req-1`) · **Owner:** Proxy Product Owner · **Business sponsor:** Business Owner · **Created:** 2026-12-03 · **Last reviewed:** 2026-12-04

#### Product outcome

Deliver a usable VLogger application that acquires configured vehicle telemetry from an approved source, shows whether capture and values are current, and keeps captured readings locally. Launch, capture, display, and local storage keep working when synchronization, backend analytics (including any predictive-insights service), network, or model services are unavailable.

**Success measure:** the approved environment has repeatable evidence for launch, source connection, live values, source loss and recovery, local persistence across restart, and optional-service loss.

#### Predictive insights (ticket title)

The `KAN-4` title says "for vehicle telemetry predictive insights". The description and acceptance criteria do not define any predictive-insight capability. They name backend analytics only as an optional dependent service. This specification takes the most conservative reading:
- Predictive insights are an optional consumer of telemetry that the frontend has captured. They are not part of the core capture, display, and local-persistence path, and this requirement does not deliver or accept them.
- The repository already has backend insight components (`VehicleInsightsService`, `TelemetryTools.checkAnomalies`, `verify-insights.sh`). They count as evidence only, not as accepted scope.
- Whether predictive insights belong in this requirement or in a separate one is open as DG-R1-007.

#### Stakeholders and user stories

| Role | Need |
| --- | --- |
| Vehicle operator | Connect to a source, see current values and capture state, and never mistake unavailable data for live telemetry. |
| Support | Install, recover, and explain limitations from published instructions and evidence. |
| Tester | Repeat the core workflow and fault states from a versioned source or simulator procedure. |
| Proxy Product Owner | Approve scope, retention, deployment, limitations, and release evidence. |
| Business Owner | Accept known limitations before release and decide the scope of predictive insights (DG-R1-007). |

- As an operator, I want the telemetry screen to work without the backend so I can use the core workflow during an outage.
- As an operator, I want clear connection, capture, no-data, invalid-data, and recovery feedback so I can trust the values on screen.
- As an operator, I want local readings kept through a restart so losing an optional service does not lose captured data.
- As support or test personnel, I want repeatable procedures and release information so I can verify and support the workflow.

#### Scope

- Build, install, and launch, with the main telemetry screen available without optional services.
- Connection to the approved vehicle telemetry/CAN source, continuous processing of configured telemetry, and source and capture state.
- Display of current values, plus safe no-data, invalid, incomplete, disconnected, and recovery states.
- Local persistence and recovery after restart under the agreed retention policy.
- Repeatable automated and/or procedural evidence, end-user and support guidance, and release-readiness information including accepted known limitations.

#### Out of scope

- This specification does not select the Android surface, distribution channel, source transport, or signal profile. Delivery implements only the approved path and produces an installable artifact for that target.
- Unapproved profiles and OEM mapping claims. A development simulator is not treated as an approved source without evidence.
- Durable synchronization, backend analytics, and delivery of predictive insights or the telemetry analyzer, unless DG-R1-007 changes this.
- ISO 26262 compliance, ASIL assignment, and on-road safety claims.

#### Functional requirements

| ID | Requirement | Source trace | Owner |
| --- | --- | --- | --- |
| FR-R1-001 | The application SHALL build, install, launch, and provide its main telemetry screen in the supported end-user environment without unavailable optional services. | AC 1 | Developer / DevOps |
| FR-R1-002 | The application SHALL connect to the approved vehicle telemetry/CAN data source and continuously receive and process configured telemetry while a connection is available. | AC 2 | Developer / Architect |
| FR-R1-003 | The application SHALL clearly communicate connection, disconnection, data-source-error, capture, no-data, invalid-data, and recovery states. | AC 2, 3, 5 | Developer / Tester |
| FR-R1-004 | The application SHALL refresh displayed values as valid telemetry is received and SHALL identify unavailable, invalid, incomplete, or non-current values; it SHALL NOT present them as current. | AC 3, 5 | Developer / Tester |
| FR-R1-005 | The application SHALL store captured telemetry locally on the device and keep it available after the application is closed and reopened, under the agreed retention policy. | AC 4 | Developer |
| FR-R1-006 | Acquisition, display, and local persistence SHALL continue when synchronization, backend analytics (including predictive insights), network, or model services are unavailable. | AC 1, 4, 5 | Developer / Tester |
| FR-R1-007 | The release SHALL provide user-facing installation, connection, basic operation, and recovery instructions, and known limitations accepted by the Business Owner. | AC 7 | Support / DevOps |

#### Non-functional and safety requirements

| ID | Requirement | Source trace | Owner |
| --- | --- | --- | --- |
| NFR-R1-001 | Invalid, incomplete, unavailable, interrupted, and recovered input SHALL NOT crash the application. | AC 5 | Developer / Tester |
| NFR-R1-002 | A repeatable procedure using an approved source or simulator SHALL verify launch, reception, live display, local persistence, restart recovery, source loss, and recovery after connection loss. | AC 6 | Tester |
| NFR-R1-003 | Release evidence SHALL identify environment, application version, source/profile version, checks, result, limitations, and approver. | AC 6, 7 | Tester / Support |
| NFR-R1-004 | The frontend owns acquisition, display, local persistence, and synchronization. SimHub only publishes to its isolated CAN endpoint and has no backend credentials and no direct path to the backend. | Existing FR-PROD-001/002 | Architect / DevOps |
| NFR-R1-005 | The environment, source/profile, retention policy, and optional-service configuration SHALL be recorded with the acceptance evidence. | AC 1, 4, 6, 7 | Tester / Proxy PO |

#### User-visible states and data boundaries

| State | Required behavior |
| --- | --- |
| Not connected | Show capture as inactive. Do not show unavailable readings as current. |
| Connecting | Show connection progress. Optional-service status does not block it. |
| Connected / awaiting data | Show an understandable no-data state, not made-up values. |
| Capturing current data | Refresh the relevant values and show capture as active. |
| Invalid or incomplete data | Stay usable. Mark the current value invalid or unavailable. Keep earlier local data where applicable. |
| Source lost or error | Show the condition, stop showing values as current, keep retained records, and allow documented recovery. |
| Recovered | Return to current/capturing only after valid input resumes. |

Local storage holds captured telemetry and retrieval metadata under the retention policy. Synchronization, analytics, and predictive insights are optional consumers and never prerequisites for the local core path. A telemetry source never bypasses the frontend to publish directly to backend services.

#### Acceptance criteria

| ID | Given | When | Then | Planned evidence |
| --- | --- | --- | --- | --- |
| AC-R1-001 | Supported build/install environment; optional services unavailable | The app is built, installed, and launched | The main telemetry screen is accessible, shows an understandable state, and does not depend on optional services | Versioned launch procedure / smoke test |
| AC-R1-002 | Approved target, transport, and source/profile; source available | The user connects | Configured telemetry is continuously received and processed, and the connected/capturing state is visible | Source/simulator functional test |
| AC-R1-003 | The source disconnects, reports an error, or has no valid data | The state changes | A clear disconnected, error, or no-data indication appears, and unavailable data is not shown as current | Fault-injection test |
| AC-R1-004 | Valid known readings arrive | A reading is processed | The matching displayed values refresh and can be traced to known input | Golden-reading display test |
| AC-R1-005 | Local capture active; backend and sync unavailable | Readings arrive, then the app is closed and reopened | The readings are still available locally under the agreed retention policy | Offline persistence/restart test |
| AC-R1-006 | Invalid, incomplete, interrupted, then recovered input | The app processes each condition | No crash; feedback is clear; retained data stays; current display resumes only on valid input | Resilience/recovery test |
| AC-R1-007 | Release candidate and an agreed supported-device/deployment decision | The guidance is followed | Installation, connection, operation, recovery, limitations, and executed evidence are available, and Business Owner acceptance of limitations is recorded | Release checklist |
| AC-R1-008 | Known valid source sequence; optional services reachable at first | Optional services become unreachable during capture while the local source path stays up | A distinct reading received after the outage appears as current and can be retrieved locally after restart | Outage integration test with known pre/post-outage values |

#### Edge cases and prohibited outcomes

| ID | Condition | Required behavior |
| --- | --- | --- |
| EC-R1-001 | Backend, synchronization, analytics/predictive insights, network, or model unavailable | Launch, capture, display, and local persistence continue. |
| EC-R1-002 | Malformed or incomplete telemetry | Stay usable and mark the data as invalid, incomplete, or unavailable. |
| EC-R1-003 | Source lost during capture | Show a clear state change, keep retained records, and keep recovery testable. |
| EC-R1-004 | Restart after capture | Retained data is accessible within the retention policy. |
| EC-R1-005 | A prior value exists but current input is unavailable | The prior value is not shown as current. |

#### Design gates and decision log

| ID | Decision / question | Status | Accountable role | Effect if unresolved |
| --- | --- | --- | --- | --- |
| DG-R1-001 | Supported Android surface and supported-device/deployment criteria | Open | Architect + Business Owner | Environment and release acceptance cannot close. |
| DG-R1-002 | CAN-to-Android transport and approved source | Partially resolved. The approved simulator path is ELM327 text over TCP in front of a virtual-CAN ECU (`docs/plan.md`, "Profile-driven simulator architecture"). The physical BLE ELM327 adapter path exists. Android-native/raw CAN access is not selected. | Architect | Source acceptance is limited to the ELM327 paths. No other source can proceed. |
| DG-R1-003 | Versioned CAN/simulator profile and golden readings | Open. Synthetic scenarios exist for three vehicles under `simhub/vehicles/` (labelled synthetic, no OEM claim). Versioning and approval of golden readings are pending. | Architect + domain owner | Source correctness cannot be accepted. |
| DG-R1-004 | Agreed retention policy: duration, capacity, deletion and retrieval behavior | Open | Business Owner | Restart persistence can be shown, but retention acceptance cannot close. |
| DG-R1-005 | Synchronization contract | Open; optional to core | Architect | Sync is out of scope and cannot block FR-R1-001 to 006. |
| DG-R1-006 | Stale-value presentation and threshold | Open | Proxy PO + UX owner | The current/unavailable distinction needs release approval. |
| DG-R1-007 | Scope of "predictive insights" named in the `KAN-4` title: part of this requirement, or a separate requirement for an optional backend analytics consumer | Open | Business Owner + Proxy PO | Predictive insights stay out of scope and cannot be claimed as delivered. Core capture/display/persistence acceptance is not affected. |

#### Assumptions and known limitations

- Existing Flutter, ELM327/BLE, SimHub simulator, and Drift code is evidence only. It does not approve the final target or external CAN source.
- The "predictive insights" wording in the ticket title refers to optional backend analytics that this requirement does not deliver (conservative reading; see DG-R1-007).
- SimHub contracts are incomplete design records, not OEM mapping claims.
- The device list, service levels, retention limits, and cadence stay open on purpose until they are approved.
- No safety certification or ASIL claim is made.

#### Implementation baseline (code evidence, 2026-12-04)

The repository already contains part of this capability. The table records what the code satisfies today. It is evidence for planning, **not** acceptance. Frontend tests were not run when this baseline was written (no Flutter SDK on the authoring host). SimHub engine tests were run: 212 passed, 1 skipped because no container runtime was available. `./quality-gates.sh` remains the authoritative run.

| AC | Baseline | Evidence | Remaining gap |
| --- | --- | --- | --- |
| AC-R1-001 | Partial | `frontend/lib/main.dart` starts `HomeScreen` with no backend call; `frontend/test/widget_test.dart` | No versioned build/install/launch procedure or installable-artifact evidence; Android surface undecided (DG-R1-001) |
| AC-R1-002 | Satisfied | `bluetooth_repository_impl.dart` (scan, connect, ELM327 init, reconnect), `bluetooth_ble_datasource_impl.dart`, `tcp_elm327_datasource_impl.dart`, `telemetry_repository_impl.dart` polling at 1–10 Hz; `connection_screen.dart` shows connection state and errors | Acceptance on an approved target/profile (DG-R1-001/003) |
| AC-R1-003 | Partial | `connection_screen.dart` shows disconnected/reconnecting; `telemetry_screen.dart` has an empty state and an error banner | The telemetry screen does not show connection loss or no-data; `_pollCycle` skips failed PIDs silently; last values stay on screen after loss |
| AC-R1-004 | Partial | `TelemetryController` appends each reading to the event log and `latestReadings` | No golden-reading display test; no stale/non-current marking (DG-R1-006) |
| AC-R1-005 | Partial | Drift file database `vlogger.sqlite`, 1 s batch flush, sessions history screen | Retention not enforced (`deleteSessionsOlderThan` and `AppConfig.dataRetentionDays` unused, DG-R1-004); sessions left `active` after process death are never marked `interrupted`; no restart test |
| AC-R1-006 | Partial | Parser/framer tests, `NO DATA` handling in `full_obd_flow_test.dart`, SimHub malformed/unsupported/source-loss golden frames | No app-level fault-injection test proving display state and recovery |
| AC-R1-007 | Not started | `README.md` is a developer quick start only | End-user install/connection/operation/recovery guide, limitations, release checklist |
| AC-R1-008 | Not started | Upload runs only from the manual sync action (`UploadController`), never on the capture path | Outage integration test with known pre/post-outage readings |

Known limitation recorded for release review: `AppConfig.influxDbToken` has a development default compiled into the client. This conflicts with the stated intent that production clients carry no InfluxDB credentials. It is outside the core capture path and is tracked with synchronization (DG-R1-005).

#### Traceability and planned verification

| Source criterion | Coverage | Evidence / accountable role |
| --- | --- | --- |
| 1 | FR-R1-001/006, NFR-R1-005, AC-R1-001, EC-R1-001 | Offline launch evidence: Tester/DevOps |
| 2 | FR-R1-002/003, AC-R1-002/003, EC-R1-003 | Connection/loss/recovery evidence: Tester |
| 3 | FR-R1-003/004, AC-R1-003/004, EC-R1-005 | Known-reading/no-data evidence: Tester |
| 4 | FR-R1-005/006, AC-R1-005, EC-R1-004, DG-R1-004 | Offline persistence/restart evidence: Tester |
| 5 | FR-R1-003/004/006, NFR-R1-001, AC-R1-006, AC-R1-008 | Fault evidence: Tester |
| 6 | NFR-R1-002/003/005, AC-R1-001 to 006, AC-R1-008 | Versioned verification record: Tester |
| 7 | FR-R1-007, NFR-R1-003/005, AC-R1-007, DG-R1-001 | Support docs/release checklist: Support/Proxy PO |
| Ticket title (predictive insights) | DG-R1-007, FR-R1-006, EC-R1-001 | Business Owner scope decision; core independence evidence: Tester |
| Production constraint | NFR-R1-004 | SimHub endpoint/configuration review and integration evidence: Architect/DevOps |

#### Approval record

Approval accepts the scope, gates, assumptions, and planned evidence for Jira decomposition. It does not approve unresolved architecture gates or certify a release.

- [ ] Proxy Product Owner approval for Jira work-item decomposition
- Approver name: _pending_ · Date: _pending_ · Decision/comments: _pending_

### Jira work items

**Status:** Draft. Pending Proxy Product Owner approval. The synchronization workflow creates the items after this document is approved and merged to the default branch.  
**Source:** the Specification section above (Jira `KAN-4`) · **Tracker:** Jira only. The requirement, its Feature, and its Stories all live in Jira. This document is the reviewed source the synchronization reads.

#### Batch summary and sizing

The capability is one Feature with eight independently reviewable Stories (**34 proposed story points**). Estimates, labels, priority names, issue types, hierarchy, and custom fields must be confirmed in the target Jira project before creation. Architecture decisions remain blockers, not made-up implementation work. Predictive insights (DG-R1-007) get no Story until the Business Owner decides their scope.

| ID | Type | Summary | Points | Priority | Delivery status | Dependencies / blockers |
| --- | --- | --- | ---: | --- | --- | --- |
| R1-FEATURE | Feature equivalent | VLogger core vehicle telemetry application | — | High | In Progress | Release gates DG-R1-001/002/003/004/006; scope gate DG-R1-007 |
| R1-S01 | Story | Launch VLogger without optional services | 3 | High | In Progress | DG-R1-001 for supported-target acceptance |
| R1-S02 | Story | Establish approved source connection and capture state | 8 | High | Done | R1-S01, DG-R1-001/002/003 |
| R1-S03 | Story | Present current telemetry and safe no-data states | 5 | High | In Progress | R1-S02, DG-R1-006 |
| R1-S04 | Story | Persist captured telemetry locally and recover after restart | 5 | High | In Progress | R1-S02 for source integration, DG-R1-004 |
| R1-S05 | Story | Make core telemetry independent of optional services | 3 | High | In Progress | R1-S01 to S04 |
| R1-S06 | Story | Automate/document repeatable core-workflow verification | 5 | Medium | In Progress | R1-S01 to S05, DG-R1-003 |
| R1-S07 | Story | Publish end-user and support operating guidance | 2 | Medium | To Do | R1-S06, DG-R1-001 |
| R1-S08 | Story | Assemble release evidence and Business Owner decision | 3 | High | To Do | R1-S06/S07, DG-R1-001/004/006/007 |

The **Delivery status** column follows the code baseline in the Specification ("Implementation baseline"). It is based on evidence, not on an acceptance decision. Stories are the working element: each one records what is done and what remains. `sync_jira_work_items.py` reads this column (`To Do`, `In Progress`, `Done`) and moves each issue forward to that status through the project's permitted workflow transitions. It never moves an issue backward. On every run it reuses items it already created (matched by idempotency label) and creates only the missing ones. It never edits a reused item's text.

#### Jira field mapping manifest

| Field | Proposed value | Creation rule |
| --- | --- | --- |
| Project | `<JIRA_PROJECT_KEY>` (requirement issue `KAN-4`) | Confirm the target project. |
| Types | `<FEATURE_TYPE>`, `<STORY_TYPE>` | Confirm create metadata; use project equivalents if needed. |
| Parent | `parent` field: each Story → `R1-FEATURE` | The plan is rejected if a Story has another parent or the create metadata has no `parent` field. |
| Priority | High/Medium | Map only to confirmed Jira values. |
| Estimate | Story points above | Confirm the field ID and scale; record it if unavailable. |
| Labels | `vlogger`, `req-1`, `telemetry`, `agentic-sdlc` | Use only project-permitted labels. |
| Requirement issue | `KAN-4` (source ID `req-1`) | Every item carries the idempotency label `jira-sync-req-1-<source-id>`. |
| Component, fix version, assignee | No proposed override | Use project defaults unless required. Role ownership in this draft is not an account ID. |
| Status | Delivery status column | Applied after creation through workflow transitions, forward only. A missing permitted transition fails the run instead of being skipped. |
| Relationships | Requirement `KAN-4` ← `R1-FEATURE` (issue link); `R1-FEATURE` ← eight Stories (`parent`); story dependencies above as issue links | The synchronization rejects a plan that departs from this hierarchy. Open design gates stay in descriptions unless approved Jira decision items back them. |

#### R1-FEATURE — VLogger core vehicle telemetry application

**Priority:** High · **Labels:** proposed `vlogger`, `req-1`, `telemetry`, `agentic-sdlc`  
**Delivery status:** In Progress. R1-S02 is done; the other Stories are in progress or to do, as listed in the batch table.

**Description:** Deliver the core path for end users: a main screen that is available offline, acquisition from the approved source, safe presentation of current and unavailable data, local persistence through restart, resilience to optional-service loss, repeatable verification, and release guidance. The predictive insights named in the `KAN-4` title are an optional backend consumer that this Feature does not deliver (DG-R1-007).

**Scope and traceability:** FR-R1-001 to 007; NFR-R1-001 to 005; AC-R1-001 to 008. Excludes the target/transport/profile/sync choices, backend analytics and predictive insights, and safety certification claims.

**Acceptance criteria**
- [ ] Executed child-story evidence covers AC-R1-001 through AC-R1-008, and the Business Owner release decision is recorded.
- [ ] Frontend ownership and offline behavior are preserved.
- [ ] Open gates, including DG-R1-007, are visible Jira blockers, not hidden assumptions.

#### Stories

##### R1-S01 — Launch VLogger without optional services

**Points:** 3 · **Priority:** High · **Labels:** proposed `frontend`, `availability`, `offline`  
**Traceability:** FR-R1-001/006; AC-R1-001; EC-R1-001.  
**Delivery status:** In Progress. Already in code: `main.dart` launches `HomeScreen` with no optional-service call (`widget_test.dart`). Remaining: reproducible build and install instructions, a versioned installable artifact, and a recorded launch check on the supported target.

**Description:** Provide reproducible build instructions, an installable package, and the initial telemetry screen from a clean checkout. The user can reach this screen without credentials for optional services.

**Acceptance criteria**
- [ ] Given a clean checkout and documented build prerequisites, the build produces a versioned installable artifact that installs on the supported target and opens the telemetry screen with optional services unavailable.
- [x] The user sees understandable state feedback, not a blocked or crashed app.

**Verification:** versioned offline launch procedure or automated smoke test, recording environment, app version, and result. **Owner:** Developer/DevOps. **Gate:** DG-R1-001 for supported-target acceptance.

##### R1-S02 — Establish approved source connection and capture state

**Points:** 8 · **Priority:** High · **Labels:** proposed `frontend`, `acquisition`, `telemetry-source`  
**Traceability:** FR-R1-002/003/006; NFR-R1-004; AC-R1-002/003; EC-R1-003.  
**Delivery status:** Done (implementation). Satisfied by the BLE and TCP ELM327 datasources, the connection state machine with auto-reconnect, the polling loop, and `connection_screen.dart`. Covered by `bluetooth_repository_impl_test.dart`, `tcp_elm327_datasource_impl_test.dart`, and `full_obd_flow_test.dart`. Acceptance on an approved target/profile stays under DG-R1-001/002/003. Showing connection loss on the telemetry screen is tracked in R1-S03.

**Description:** Connect the frontend to the approved vehicle telemetry/CAN source and show the connecting, connected, capturing, source-loss, and source-error states.

**Acceptance criteria**
- [x] Given an approved target, transport, and source profile, configured telemetry is continuously processed while available.
- [x] Connection, capture, disconnect, and source-error states are clear.
- [x] Backend/synchronization loss does not block source capture.

**Verification:** approved-source connection/loss/recovery test. **Owner:** Developer/Tester. **Dependencies:** R1-S01. **Blockers:** DG-R1-001/002/003.

##### R1-S03 — Present current telemetry and safe no-data states

**Points:** 5 · **Priority:** High · **Labels:** proposed `frontend`, `ux`, `telemetry-display`  
**Traceability:** FR-R1-003/004; NFR-R1-001; AC-R1-003/004/006; EC-R1-002/005.  
**Delivery status:** In Progress. Already in code: event-log display of readings, an empty state, and an error banner. Remaining: a connection/no-data indication on the telemetry screen; prior values must stop being shown as current after source loss (`_pollCycle` currently skips failures silently); marking of invalid or incomplete data; golden-reading and fault-injection tests.

**Description:** Display valid current values and keep unavailable, invalid, incomplete, or stale values from appearing current.

**Acceptance criteria**
- [ ] Known valid readings refresh the corresponding displayed values.
- [ ] No valid data, a disconnect, or invalid or incomplete input shows an understandable state and no misleading current value.
- [ ] Input faults do not crash the app; recovered input becomes current only after valid data resumes.

**Verification:** golden-reading display and fault-injection tests. **Owner:** Developer/Tester. **Dependencies:** R1-S02. **Blocker:** DG-R1-006.

##### R1-S04 — Persist captured telemetry locally and recover after restart

**Points:** 5 · **Priority:** High · **Labels:** proposed `frontend`, `persistence`, `offline`  
**Traceability:** FR-R1-005/006; AC-R1-005; EC-R1-004.  
**Delivery status:** In Progress. Already in code: the Drift file database, 1 s batch flush, and the sessions history screen, with no dependency on the backend. Remaining: enforce the agreed retention policy (`deleteSessionsOlderThan` and `dataRetentionDays` are unused), mark sessions left `active` after process death as `interrupted`, and add a restart test.

**Description:** Keep valid captured readings locally and retrieve them after the application is closed and reopened, independently of backend and sync.

**Acceptance criteria**
- [x] With optional services unavailable, valid readings are stored locally.
- [ ] After restart, readings are available under the agreed retention policy.
- [x] Optional-service loss does not interrupt local persistence.

**Verification:** offline persistence/restart test together with the retention policy decision. **Owner:** Developer/Tester. **Dependency:** R1-S02 for source integration. **Blocker:** DG-R1-004.

##### R1-S05 — Make core telemetry independent of optional services

**Points:** 3 · **Priority:** High · **Labels:** proposed `resilience`, `offline`, `integration`  
**Traceability:** FR-R1-006; NFR-R1-001/004; AC-R1-001/005/006/008; EC-R1-001.  
**Delivery status:** In Progress. Already in code: upload runs only from the manual sync action, never on the startup, capture, or storage path. The SimHub image has no backend credentials or route (`simhub/engine/tests/test_container.py`). Remaining: the mid-capture outage integration test (AC-R1-008) and a review of the development InfluxDB token default compiled into the client.

**Description:** Keep optional clients (synchronization, backend analytics, predictive insights) and their configuration off the core startup, capture, rendering, and storage paths. Validate the integrated workflow with optional endpoints unavailable, without disconnecting the approved source.

**Acceptance criteria**
- [ ] With optional services already down, the app launches; when they become unreachable during capture, a known new reading appears live and can be retrieved after restart.
- [x] No simulator has backend credentials or a direct backend publish path.

**Verification:** dependency-failure tests and configuration review. **Owner:** Developer/Tester/DevOps. **Dependencies:** R1-S01 to S04.

##### R1-S06 — Automate/document repeatable core-workflow verification

**Points:** 5 · **Priority:** Medium · **Labels:** proposed `test`, `simhub`, `verification`  
**Traceability:** NFR-R1-002/003/005; AC-R1-001 to 006 and AC-R1-008.  
**Delivery status:** In Progress. Already in code: frontend unit and integration tests against an in-process fake ELM327 server, the SimHub engine suite (golden frames, source loss, cross-talk), and `quality-gates.sh`. Remaining: one versioned procedure covering launch, restart, source loss and recovery, and optional-service loss, plus an executed evidence record.

**Description:** Provide a repeatable automated and/or procedural test suite that uses an approved source or simulator.

**Acceptance criteria**
- [ ] The procedure covers launch, reception, live display, storage, restart, source loss, recovery after connection loss, and optional-service loss.
- [ ] The evidence records environment, app version, source/profile, checks, results, and limitations.

**Verification:** committed procedure/suite and an executed record. **Owner:** Tester. **Dependencies:** R1-S01 to S05. **Blocker:** DG-R1-003.

##### R1-S07 — Publish end-user and support operating guidance

**Points:** 2 · **Priority:** Medium · **Labels:** proposed `documentation`, `support`, `release`  
**Traceability:** FR-R1-007; NFR-R1-003; AC-R1-007.  
**Delivery status:** To Do. `README.md` is a developer quick start only. There is no end-user guidance yet for installation, connection, operation, recovery, or limitations.

**Description:** Publish guidance for supported installation, connection, basic operation, recovery, and limitations.

**Acceptance criteria**
- [ ] The guidance names the environment and gives the steps for installation, source connection, basic operation, and recovery.
- [ ] Limitations and open gates, including DG-R1-007, are visible and the guidance makes no unsupported claims.

**Verification:** support review against the R1-S06 evidence. **Owner:** Support/DevOps. **Dependencies:** R1-S06. **Blocker:** DG-R1-001.

##### R1-S08 — Assemble release evidence and Business Owner decision

**Points:** 3 · **Priority:** High · **Labels:** proposed `release`, `acceptance`, `traceability`  
**Traceability:** NFR-R1-003/005; AC-R1-007.  
**Delivery status:** To Do. Depends on the R1-S06 and R1-S07 evidence.

**Description:** Assemble traceable evidence and get the Business Owner's decision on the release candidate, including acceptance of known limitations before release.

**Acceptance criteria**
- [ ] The checklist links each AC to executed evidence with a pass, fail, or blocked verdict. A documented limitation does not turn a failed or unexecuted mandatory criterion into a pass.
- [ ] The supported environment, retention, stale-value treatment, predictive-insights scope decision, limitations, and Business Owner decision are recorded.

**Verification:** signed release-readiness record. **Owner:** Proxy PO/Support/Tester. **Dependencies:** R1-S06/S07. **Blockers:** DG-R1-001/004/006/007.

#### Safe Jira execution

Run only after approval. Use credentials from the environment and do not echo tokens:

```bash
: "${JIRA_URL:?}" "${JIRA_EMAIL:?}" "${JIRA_TOKEN:?}" "${JIRA_PROJECT_KEY:?}"
curl -fsS -u "$JIRA_EMAIL:$JIRA_TOKEN" \
  "$JIRA_URL/rest/api/3/issue/createmeta?projectKeys=$JIRA_PROJECT_KEY&expand=projects.issuetypes.fields" | jq .
jq -n --arg jql "project = $JIRA_PROJECT_KEY AND (labels = req-1 OR text ~ \"Req. 1\" OR issue in linkedIssues(KAN-4)) AND statusCategory != Done" \
  '{jql:$jql,fields:["summary","issuetype","status","labels"],maxResults:50}' |
  curl -fsS -u "$JIRA_EMAIL:$JIRA_TOKEN" -H 'Content-Type: application/json' --data @- \
  "$JIRA_URL/rest/api/3/search/jql" | jq .
```

Create the confirmed Feature first and link it to `KAN-4`. Then create the Stories in table order, using `jq`-generated JSON. Read every issue back and record key/URL, type, description, labels, priority, estimate, parent, links, and status. If execution is interrupted, repeat the duplicate search and reconcile the created items before any retry. Do not drop unsupported mandatory fields; report them for a human to resolve.

#### Approval record

- [ ] Proxy Product Owner approves this Jira batch for creation.
- Approver: _pending_ · Date: _pending_ · Jira schema checked: by the workflow at run time · Creation/verification evidence: the workflow log after merge
