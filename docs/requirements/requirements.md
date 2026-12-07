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

## Req. 2 — Automatic vehicle-specific AI health check

**Jira requirement:** KAN-14

### Business requirement

**Source:** Jira `KAN-14` — "Req-2 — Automatic vehicle-specific AI health check". The ticket summary, description and Business Owner comments are the source of truth. No Business Owner comments were recorded.
**Owner:** Business Owner
**Status:** Intake baseline

#### Summary

As a Business Owner, I want the dashboard to automatically show an AI-powered, vehicle-specific health assessment when a vehicle is selected, so that drivers can quickly understand potential concerns in their recorded telemetry and see prioritized recommendations without manually starting a Health Check.

#### Business description

Vehicle owners need an immediate, vehicle-specific assessment of recorded telemetry whenever they select a vehicle in the dashboard. The current Health Check Quick Insight requires a manual click and presents the result in the general AI chat area, making the vehicle's health state less visible and requiring an unnecessary interaction.

Replace that action with a dedicated Vehicle Health Check widget or section. When a user selects a vehicle, the dashboard automatically requests an AI-assisted health assessment using only stored telemetry associated with that selected vehicle. The widget clearly communicates that analysis is in progress, then presents a readable health assessment and prioritized, actionable recommendations.

The capability is an informational analysis of recorded telemetry. It does not diagnose a vehicle, replace a qualified technician, provide safety-critical advice, or represent operational health of backend services.

#### Scope (as supplied)

- Remove the Health Check button from the dashboard's Quick Insights section.
- Add a dedicated dashboard widget or section for the selected vehicle's health assessment.
- Automatically start a health-check analysis:
  - when the dashboard has an initially selected vehicle, and
  - whenever the user changes the selected vehicle.
- Use the selected vehicle identifier when retrieving stored telemetry and generating the assessment.
- Show a visible loading state while analysis is running.
- Show a readable assessment after a successful analysis, including:
  - a clear overall health status or assessment;
  - telemetry-backed findings where data permits; and
  - prioritized immediate recommendations.
- Provide clear empty-data, incomplete-data, and analysis-unavailable states.
- Preserve the general AI question-and-answer capability and the other Quick Insight actions.

#### Out of scope (as supplied)

- Diagnosing faults, guaranteeing vehicle roadworthiness, or providing emergency/safety-critical instructions.
- Changing frontend acquisition, local persistence, synchronization, InfluxDB record schema, vehicle-profile definitions, or CAN transport.
- Introducing a new telemetry ingestion contract.
- Changing vehicle selection behavior beyond initiating the health analysis.
- Replacing the existing free-form AI chat experience.
- Adding cross-vehicle comparison or fleet-level health analysis.
- Presenting /api/v1/telemetry/health service-health information as vehicle health.
- Persisting, caching, or historically trending health assessments unless separately specified.

#### Supplied acceptance criteria

1. Removal of the manual action. Given the dashboard is displayed, when a user views the Quick Insights actions, then no Health Check action is available there, while the unrelated Quick Insight actions remain available.
2. Dedicated health presentation. Given the dashboard has a selected vehicle, when the page is rendered, then it contains a dedicated, clearly labeled Vehicle Health Check widget or section distinct from the general AI chat response area.
3. Automatic analysis on initial selection. Given the dashboard loads with a selected vehicle, when the initial vehicle selection is available, then the dashboard automatically starts a health assessment for that vehicle without requiring a Quick Insight click, typed question, or other user action.
4. Automatic analysis after vehicle change. Given the user changes the selected vehicle, when the new selection is made, then the dashboard starts a health assessment for the newly selected vehicle and updates the health widget for that selection.
5. Selected-vehicle isolation. Given stored telemetry exists for two or more vehicles, when a health assessment is requested for one selected vehicle, then the analysis uses telemetry for that vehicle only and the displayed result identifies or is associated with the selected vehicle.
6. Loading feedback. Given a health assessment request is in progress, when the user views the health widget, then it visibly communicates that vehicle telemetry is being analyzed and does not present a prior vehicle's result as the current selected vehicle's assessment.
7. Readable successful assessment. Given sufficient stored telemetry and a successful AI analysis, when the analysis completes, then the health widget presents a readable overall health assessment and immediate recommendations, with findings expressed in user-understandable language.
8. Prioritized recommendations. Given the analysis identifies anomalies or concerns, when the assessment is displayed, then recommendations are prioritized so the user can distinguish more urgent follow-up from lower-priority monitoring or maintenance suggestions.
9. No stored telemetry. Given the selected vehicle has no stored telemetry usable for analysis, when the automatic health check runs, then the widget states that a health assessment cannot yet be produced because there is insufficient vehicle data; it does not show a healthy result or fabricate recommendations.
10. Incomplete telemetry. Given the selected vehicle has partial or insufficient telemetry for a complete assessment, when the automatic health check runs, then the widget clearly identifies the assessment as limited or incomplete and distinguishes available findings from unavailable conclusions.
11. AI-analysis failure or unavailability. Given telemetry remains accessible but the AI analysis service, model provider, or health-analysis request is unavailable or fails, when the automatic health check runs, then the widget shows a clear non-diagnostic unavailable/error state; the dashboard's telemetry display, vehicle selector, general AI chat UI, and non-health Quick Insights remain usable.
12. Rapid selection changes. Given a user selects another vehicle before a prior health assessment completes, when earlier and later requests complete in any order, then the health widget displays only the outcome associated with the currently selected vehicle.
13. Health terminology boundary. Given the widget presents an assessment, when a user reads its title, status, or error messages, then it is clearly described as vehicle telemetry health analysis and is not conflated with application, backend, database, or service health.

### Specification

**Status:** Draft. Needs Proxy Product Owner approval. Unresolved design gates remain open and this status does not approve them.  
**Source:** Jira `KAN-14` (Business requirement section above; source ID `req-2`) · **Owner:** Proxy Product Owner · **Business sponsor:** Business Owner · **Created:** 2026-12-05 · **Last reviewed:** 2026-12-05

#### Product outcome

When a user selects a vehicle on the web dashboard, a dedicated Vehicle Health Check widget starts an AI-assisted analysis of that vehicle's stored telemetry. It shows that the analysis is running, then shows an overall assessment, telemetry-backed findings, and prioritized recommendations. It also shows distinct, honest states when there is no data, only partial data, or the analysis is unavailable. The result is informational. It is never a diagnosis, a safety instruction, or a statement about the health of the application or its backend services.

**Success measure:** for each vehicle that has stored telemetry, the dashboard shows an assessment for the selected vehicle only, with no click. A vehicle with no, partial, or unanalysable telemetry never shows a healthy result or made-up recommendations. The telemetry table, vehicle selector, AI chat and the other Quick Insights stay usable throughout.

#### Stakeholders and user stories

| Role | Need |
| --- | --- |
| Vehicle owner / driver | See at once, on selecting a vehicle, what concerns exist in the recorded telemetry and what to follow up first, without extra clicks. |
| Business Owner | Replace the manual Health Check with an automatic, vehicle-specific, clearly bounded assessment. |
| Proxy Product Owner | Approve scope, gates, wording boundaries and evidence. |
| Tester | Verify isolation, state handling and race behavior with repeatable, schema-conformant data. |
| Support | Explain the limits of the assessment and its unavailable states. |

- As a driver, I want the dashboard to analyse my selected vehicle's recorded telemetry automatically so that I do not have to start a Health Check.
- As a driver, I want recommendations ranked by urgency so that I know what to follow up first.
- As a driver, I want a clear message when the data is missing, partial, or the analysis is unavailable so that I am never told the vehicle is healthy without evidence.
- As a Business Owner, I want the widget to say it is an informational telemetry analysis so that it is not mistaken for a diagnosis or for service health.

#### Scope

- Remove the Health Check action from the dashboard's Quick Insights section. The other Quick Insight actions stay.
- A dedicated, clearly labeled Vehicle Health Check widget or section, distinct from the general AI chat response area.
- Automatic start of a health analysis for the initially selected vehicle and for every change of the selected vehicle, using the selected vehicle identifier and only that vehicle's stored telemetry.
- A visible loading state, and a result bound to the vehicle it was requested for.
- A readable successful assessment: an overall status or assessment, telemetry-backed findings where the data permits, and prioritized immediate recommendations.
- Distinct no-data, incomplete-data and analysis-unavailable states.
- Preservation of the general AI question-and-answer capability and the other Quick Insight actions.

#### Out of scope

- Diagnosing faults, guaranteeing roadworthiness, or giving emergency or safety-critical instructions.
- Changes to frontend acquisition, local persistence, synchronization, the InfluxDB record schema (FR-PROD-014), vehicle-profile definitions, or CAN transport.
- A new telemetry ingestion contract.
- Changes to vehicle selection behavior beyond starting the health analysis.
- Replacing the free-form AI chat.
- Cross-vehicle comparison and fleet-level health analysis.
- Presenting `/api/v1/telemetry/health` (service health) as vehicle health.
- Persisting, caching, or historically trending health assessments.
- ISO 26262 compliance, an ASIL, and on-road safety claims.

#### Functional requirements

| ID | Requirement | Source trace | Owner |
| --- | --- | --- | --- |
| FR-R2-001 | The dashboard SHALL NOT offer a Health Check action in its Quick Insights section, and SHALL keep the other Quick Insight actions available. | AC 1 | Developer |
| FR-R2-002 | The dashboard SHALL contain a dedicated, clearly labeled Vehicle Health Check widget or section that is distinct from the general AI chat response area. | AC 2 | Developer / UX |
| FR-R2-003 | When the dashboard has an initially selected vehicle, it SHALL start a health analysis for that vehicle automatically, with no Quick Insight click, typed question or other user action. | AC 3 | Developer |
| FR-R2-004 | When the user changes the selected vehicle, the dashboard SHALL start a health analysis for the newly selected vehicle and update the widget for that selection. | AC 4 | Developer |
| FR-R2-005 | A health analysis SHALL use the selected vehicle identifier and only stored telemetry associated with that vehicle. The displayed result SHALL identify, or be associated with, the selected vehicle. | AC 5 | Developer / Architect |
| FR-R2-006 | While an analysis is in progress, the widget SHALL visibly state that vehicle telemetry is being analysed and SHALL NOT present a prior vehicle's result as the current selection's assessment. | AC 6 | Developer |
| FR-R2-007 | For sufficient stored telemetry and a successful analysis, the widget SHALL present a readable overall health assessment, telemetry-backed findings where the data permits, and immediate recommendations, in user-understandable language. | AC 7 | Developer |
| FR-R2-008 | When the analysis identifies anomalies or concerns, the widget SHALL prioritise the recommendations so that more urgent follow-up is distinguishable from lower-priority monitoring or maintenance suggestions. | AC 8 | Developer / UX |
| FR-R2-009 | When the selected vehicle has no stored telemetry usable for analysis, the widget SHALL state that an assessment cannot yet be produced because vehicle data is insufficient, and SHALL NOT show a healthy result or recommendations. | AC 9 | Developer |
| FR-R2-010 | When the telemetry is partial or insufficient for a complete assessment, the widget SHALL identify the assessment as limited or incomplete and distinguish available findings from unavailable conclusions. | AC 10 | Developer |
| FR-R2-011 | When telemetry is accessible but the AI analysis service, model provider or health-analysis request is unavailable or fails, the widget SHALL show a clear, non-diagnostic unavailable or error state. | AC 11 | Developer |
| FR-R2-012 | When the user selects another vehicle before an earlier analysis completes, the widget SHALL display only the outcome that belongs to the currently selected vehicle, whatever the order in which the requests complete. | AC 12 | Developer |
| FR-R2-013 | The widget title, status and error messages SHALL describe the result as vehicle telemetry health analysis and SHALL NOT be conflated with application, backend, database or service health. | AC 13 | Developer / UX |
| FR-R2-014 | The general AI question-and-answer capability, the other Quick Insight actions, the vehicle selector and the telemetry display SHALL remain usable while the health analysis is loading, unavailable or failed. | AC 1, 11; Scope (preserve) | Developer / Tester |

#### Non-functional and safety requirements

| ID | Requirement | Source trace | Owner |
| --- | --- | --- | --- |
| NFR-R2-001 | The assessment SHALL be informational only. It SHALL NOT diagnose a fault, guarantee roadworthiness, replace a qualified technician, or give emergency or safety-critical instructions, and the widget SHALL say so. No ISO 26262 or ASIL claim is made. | Business description; Out of scope; AC 11, 13 | Proxy PO / Developer |
| NFR-R2-002 | The widget SHALL NOT show a healthy or reassuring result, or any recommendation, that is not backed by stored telemetry of the selected vehicle. A failed, empty or unanalysable request SHALL NOT be displayed as an assessment. | AC 9, 10, 11 | Developer / Tester |
| NFR-R2-003 | The capability SHALL use telemetry as the backend already stores it. It SHALL NOT change the InfluxDB record schema, the vehicle profiles, the frontend, the synchronization path, or CAN transport, and SHALL NOT introduce a new ingestion contract. | Out of scope | Architect |
| NFR-R2-004 | Assessments SHALL NOT be persisted, cached, or trended. Each automatic trigger is an independent analysis. | Out of scope | Architect |
| NFR-R2-005 | User-visible unavailable and error messages SHALL be understandable and SHALL NOT expose internal exception text. | AC 11 (conservative reading, assumption A-R2-004) | Developer |
| NFR-R2-006 | Verification data SHALL follow the single telemetry schema (FR-PROD-014): SimHub data read by the frontend and written by its uploader for integration evidence, and in-code mocks that follow the schema for unit tests. No hand-written telemetry data files. | Repository constraint (FR-PROD-014) | Tester |
| NFR-R2-007 | The dashboard and telemetry access SHALL remain available when the AI service is unavailable. | Existing FR-PROD-004 | Developer / Tester |

#### User-visible states and data boundaries

| State | Required behavior |
| --- | --- |
| No vehicle selected | No analysis starts. The widget shows that no vehicle is selected. It shows no assessment. |
| Analysing | The widget states that the selected vehicle's telemetry is being analysed. No earlier vehicle's result is shown as current. |
| Assessment | The widget shows the selected vehicle, the overall assessment, telemetry-backed findings, prioritised recommendations, and the informational, non-diagnostic notice. |
| Limited / incomplete | The widget marks the assessment as limited or incomplete. It separates available findings from conclusions that cannot be drawn. |
| Insufficient data | The widget states that an assessment cannot yet be produced because there is insufficient vehicle data. It shows no healthy status and no recommendations. |
| Analysis unavailable | The widget shows a clear, non-diagnostic unavailable or error state. The rest of the dashboard stays usable. |

Only stored telemetry of the selected vehicle is analysed. The result is shown to the user and is not retained. The AI analysis is an optional consumer of stored telemetry. Telemetry reaches the backend only through the frontend synchronization path, which is still open (DG-R1-005). This requirement does not change that path. Unavailable data is never presented as current or healthy.

#### Acceptance criteria

The ACs below correspond one to one with the supplied criteria (AC-R2-00n is source criterion n).

| ID | Given | When | Then | Owner | Planned evidence |
| --- | --- | --- | --- | --- | --- |
| AC-R2-001 | The dashboard is displayed | The user views the Quick Insights actions | No Health Check action is available there, and the other Quick Insight actions (Last Trip, Anomalies, Battery, Coolant, Fuel, MIL/DTC, Trip Stats) remain available | Developer | Template/rendering test; platform check of the served page |
| AC-R2-002 | The dashboard has a selected vehicle | The page is rendered | A dedicated, clearly labeled Vehicle Health Check widget or section exists, distinct from the AI chat response area | Developer | Template/rendering test; platform check of the served page |
| AC-R2-003 | The dashboard loads with a selected vehicle | The initial selection is available | A health assessment request for that vehicle starts with no click, typed question or other action | Developer | Browser-level or script-level test of the page load |
| AC-R2-004 | The dashboard shows vehicle A | The user selects vehicle B | A health assessment request for vehicle B starts and the widget updates for B | Developer | Browser-level or script-level test |
| AC-R2-005 | Stored telemetry exists for two or more vehicles | An assessment is requested for one vehicle | Only that vehicle's telemetry is used, and the result identifies or is associated with that vehicle | Developer / Tester | Backend test with two-vehicle mock data; SimHub-sourced two-vehicle check; platform check |
| AC-R2-006 | A request is in progress | The user views the widget | It states that vehicle telemetry is being analysed and shows no prior vehicle's result as the current assessment | Developer | Browser-level or script-level test |
| AC-R2-007 | Sufficient telemetry and a successful AI analysis | The analysis completes | The widget shows a readable overall assessment, user-understandable findings, and immediate recommendations | Developer / Tester | Rendering test with a successful result; SimHub-sourced check |
| AC-R2-008 | The analysis identifies anomalies or concerns | The assessment is displayed | The recommendations are prioritised and an urgent follow-up is distinguishable from lower-priority monitoring or maintenance | Developer / Tester | Rendering test with a multi-priority result; SimHub-sourced anomaly check |
| AC-R2-009 | The selected vehicle has no stored telemetry usable for analysis | The automatic health check runs | The widget states that an assessment cannot yet be produced because vehicle data is insufficient, and shows no healthy result and no recommendations | Developer / Tester | Backend and rendering tests; platform check |
| AC-R2-010 | The telemetry is partial or insufficient for a complete assessment | The automatic health check runs | The widget marks the assessment as limited or incomplete and separates available findings from unavailable conclusions | Developer / Tester | Backend and rendering tests with partial mock data |
| AC-R2-011 | Telemetry is accessible but the AI service, model provider or request is unavailable or fails | The automatic health check runs | The widget shows a clear, non-diagnostic unavailable or error state. The telemetry display, vehicle selector, AI chat and non-health Quick Insights remain usable | Developer / Tester | Fault-injection test (model failure) |
| AC-R2-012 | The user selects another vehicle before an earlier analysis completes | Earlier and later requests complete in either order | Only the outcome of the currently selected vehicle is displayed | Developer / Tester | Out-of-order completion test |
| AC-R2-013 | The widget presents an assessment or an error | The user reads its title, status and messages | It is described as vehicle telemetry health analysis and not as application, backend, database or service health | Developer / Proxy PO | Wording review and rendering test |

#### Edge cases and failure states

| ID | Condition | Required behavior |
| --- | --- | --- |
| EC-R2-001 | The dashboard has no selectable vehicle | No analysis starts. The widget shows the no-vehicle-selected state and never shows an assessment. |
| EC-R2-002 | Rapid selection changes, or a later request completes before an earlier one | Only the outcome of the currently selected vehicle is displayed. A superseded outcome is discarded. |
| EC-R2-003 | The AI service or model provider fails, times out, or answers with an error | The widget shows the unavailable state. The failure text is never shown as an assessment. |
| EC-R2-004 | The stored telemetry cannot be read | The widget shows the unavailable state. It never shows a healthy result (assumption A-R2-003). |
| EC-R2-005 | The AI response cannot be presented as a readable assessment | The widget shows the unavailable state, not a partial or made-up assessment. |
| EC-R2-006 | The analysis finds no anomalies in sufficient telemetry | The widget may show a favourable assessment, labelled as an informational telemetry analysis, with recommendations only where the data supports them. |
| EC-R2-007 | The user asks the same vehicle's health in the AI chat | The chat behaves as today and the widget is not affected. |
| EC-R2-008 | The analysis takes a long time | The widget keeps showing the analysing state. The rest of the dashboard stays usable. The time limit is open (DG-R2-004). |

#### Dependencies and design gates

| ID | Decision or dependency | Status | Owner | Effect if unresolved |
| --- | --- | --- | --- | --- |
| DG-R2-001 | Contract between the backend and the dashboard for the health assessment: how overall status, findings, priority, selected vehicle, and the outcomes success, limited, insufficient data and unavailable are carried so that they are distinguishable. | Open. No design is selected by this specification. | Architect | Stories R2-S03 and R2-S04 cannot be accepted. |
| DG-R2-002 | Definition of "usable", "sufficient" and "incomplete" telemetry: the minimum signals, the data window and whether the age of the data counts. | Open | Business Owner + Proxy PO | The boundary between AC-R2-009, AC-R2-010 and AC-R2-007 cannot be tested. R2-S04 cannot be accepted. |
| DG-R2-003 | Presentation vocabulary: the overall status labels or scale, the priority levels, and the exact wording of the non-diagnostic notice. | Open | Proxy PO + UX owner | AC-R2-007, AC-R2-008 and AC-R2-013 have no agreed wording to verify. |
| DG-R2-004 | Time limit after which a running analysis is shown as unavailable, and the load and cost policy for an automatic AI request on every selection (rate limiting, repeated selections). | Open | Architect + Business Owner | EC-R2-008 cannot be closed. Automatic requests may put unbounded load on the model provider. Caching remains out of scope. |
| DG-R1-005 | Frontend-to-backend synchronization contract (from Req. 1). | Open; not changed by this requirement | Architect | Real telemetry reaches the dashboard only through the existing manual upload. Evidence uses SimHub-sourced data (NFR-R2-006). |

#### Assumptions and known limitations

- **A-R2-001.** The dashboard in scope is the existing backend web dashboard (`backend/src/main/resources/templates/dashboard.html`, served at `/`). The Flutter frontend is not changed.
- **A-R2-002.** The ticket says "widget or section" and does not fix a position. The placement is a UX decision within this scope. The widget remains distinct from the AI chat response area.
- **A-R2-003.** The ticket does not say what happens when the stored telemetry itself cannot be read. The conservative reading is the unavailable state, never a healthy result.
- **A-R2-004.** The ticket asks for a "clear non-diagnostic unavailable/error state". The conservative reading is that no internal exception text is shown to the user.
- **A-R2-005.** The ticket requires an automatic start on the initial selection and on a change of the selection. Re-selecting the already selected vehicle is not a change, and this specification adds no requirement for it.
- **A-R2-006.** The ticket does not define the order or granularity of "prioritized" recommendations. The number of levels is left to DG-R2-003.
- The AI output is advisory and depends on the model. Smaller models may not produce well-structured output (`AI_CONTEXT.md`, Known Issues). Isolation and the unavailable states must therefore be enforced by the product and tested, not assumed from the model.
- The assessment is not stored, so each visit and each selection triggers a new AI request (DG-R2-004).
- No safety certification or ASIL claim is made.

#### Implementation baseline (code evidence, 2026-12-05)

The repository already contains part of the supporting capability. The table is evidence for planning, **not** acceptance. No tests were run while writing this baseline.

| Area | Baseline | Evidence | Remaining gap |
| --- | --- | --- | --- |
| Manual Health Check action | Present; must be removed | `dashboard.html` Quick Insights section: `askQuestion('How is my vehicle health overall?')` shows the answer in the general AI response area | Removal and the dedicated widget (AC-R2-001, 002) |
| Selection and initial load | Partial | `vehicle-select` with `updateVehicle()` and a `DOMContentLoaded` handler call `loadLatest()` only | No health request on initial selection or on change (AC-R2-003, 004) |
| Health analysis endpoint | Partial | `GET /api/v1/insights/{vehicleId}/health` (`InsightsController.getHealthAnalysis`); `VehicleInsightsService.analyzeVehicleHealth` asks for a 1-10 rating with recommendations; `InsightsControllerTest`, `VehicleInsightsServiceTest` | It returns free text with no structure for status, priority or vehicle. Prioritisation, the limited and insufficient-data outcomes and the loading binding are not defined (DG-R2-001/002/003). |
| Failure handling | Gap | `VehicleInsightsService.askAboutVehicle` catches every exception and returns the text "I'm unable to analyze your vehicle data right now. Error: <exception message>" as a normal answer | A failure is indistinguishable from an assessment and exposes the exception text (AC-R2-011, NFR-R2-002, NFR-R2-005) |
| Vehicle isolation | Partial | The vehicle identifier is passed in the prompt, and the AI uses `TelemetryTools` to query InfluxDB | No test proves that only the selected vehicle's telemetry is used (AC-R2-005) |
| Service health endpoint | Present, must not be presented as vehicle health | `GET /api/v1/telemetry/health` (`TelemetryController`) | Wording boundary (AC-R2-013) |
| Dashboard tests | Minimal | `DashboardControllerTest` checks the template name and the vehicles in the model | No test of the page content or script behavior |

#### Traceability and planned verification

| Source criterion | Specification IDs | Evidence / accountable role |
| --- | --- | --- |
| 1 | FR-R2-001, FR-R2-014, AC-R2-001 | Rendering test and platform check: Developer |
| 2 | FR-R2-002, AC-R2-002 | Rendering test and platform check: Developer/UX |
| 3 | FR-R2-003, AC-R2-003 | Page-load test: Developer |
| 4 | FR-R2-004, AC-R2-004 | Selection-change test: Developer |
| 5 | FR-R2-005, NFR-R2-006, AC-R2-005 | Two-vehicle isolation test and SimHub-sourced check: Developer/Tester |
| 6 | FR-R2-006, AC-R2-006 | Loading-state test: Developer |
| 7 | FR-R2-007, DG-R2-001, DG-R2-003, AC-R2-007 | Successful-result rendering test: Developer/Tester |
| 8 | FR-R2-008, DG-R2-003, AC-R2-008 | Priority rendering test: Developer/Tester |
| 9 | FR-R2-009, NFR-R2-002, DG-R2-002, EC-R2-001, AC-R2-009 | Insufficient-data tests and platform check: Developer/Tester |
| 10 | FR-R2-010, NFR-R2-002, DG-R2-002, AC-R2-010 | Limited-assessment tests: Developer/Tester |
| 11 | FR-R2-011, FR-R2-014, NFR-R2-002, NFR-R2-005, NFR-R2-007, EC-R2-003/004/005, AC-R2-011 | Fault-injection test: Developer/Tester |
| 12 | FR-R2-012, EC-R2-002, AC-R2-012 | Out-of-order completion test: Developer/Tester |
| 13 | FR-R2-013, NFR-R2-001, DG-R2-003, AC-R2-013 | Wording review: Proxy PO/Developer |
| Business description (informational only) | NFR-R2-001, NFR-R2-003, NFR-R2-004 | Review of widget wording and of the scope boundary: Proxy PO/Architect |
| Scope (preserve chat and other Quick Insights) | FR-R2-014, EC-R2-007 | Regression tests: Developer/Tester |

#### Approval record

Approval accepts the scope, gates, assumptions and planned evidence for Jira decomposition. It does not approve unresolved design gates or certify a release.

- [ ] Proxy Product Owner approval for Jira work-item decomposition
- Approver name: _pending_ · Date: _pending_ · Decision/comments: _pending_

### Jira work items

**Status:** Draft. Pending Proxy Product Owner approval. The synchronization workflow creates the items after this document is approved and merged to the default branch.  
**Source:** the Specification section above (Jira `KAN-14`) · **Tracker:** Jira only. The requirement, its Feature, and its Stories all live in Jira. This document is the reviewed source the synchronization reads.

#### Batch summary and sizing

The capability is one Feature with five independently reviewable Stories (**21 proposed story points**). Estimates, labels, priority names, issue types, hierarchy and custom fields must be confirmed in the target Jira project before creation. The open design gates (DG-R2-001 to DG-R2-004) are blockers on the Stories they affect and get no placeholder implementation Story.

| ID | Type | Summary | Points | Priority | Delivery status | Dependencies / blockers |
| --- | --- | --- | ---: | --- | --- | --- |
| R2-FEATURE | Feature equivalent | Automatic vehicle-specific AI health check | — | High | In Progress | Gates DG-R2-001/002/003/004 |
| R2-S01 | Story | Replace the Health Check Quick Insight with a Vehicle Health Check widget | 3 | High | To Do | DG-R2-003 for wording |
| R2-S02 | Story | Start the health analysis automatically and bind the result to the selected vehicle | 5 | High | To Do | R2-S01 |
| R2-S03 | Story | Present a readable, vehicle-specific assessment with prioritized recommendations | 5 | High | In Progress | R2-S01, R2-S02, DG-R2-001, DG-R2-003 |
| R2-S04 | Story | Show insufficient-data, limited and analysis-unavailable states | 5 | High | To Do | R2-S02, R2-S03, DG-R2-001, DG-R2-002, DG-R2-004 |
| R2-S05 | Story | Verify the automatic health check with SimHub-sourced data and record the evidence | 3 | Medium | To Do | R2-S01 to S04 |

The **Delivery status** column follows the code baseline in the Specification ("Implementation baseline"). It is based on evidence, not on an acceptance decision. Stories are the working element: each one records what is done and what remains. `sync_jira_work_items.py` reads this column (`To Do`, `In Progress`, `Done`) and moves each issue forward to that status through the project's permitted workflow transitions. It never moves an issue backward. On every run it reuses items it already created (matched by idempotency label) and creates only the missing ones. It never edits a reused item's text.

#### Jira field mapping manifest

| Field | Proposed value | Creation rule |
| --- | --- | --- |
| Project | `<JIRA_PROJECT_KEY>` (requirement issue `KAN-14`) | Confirm the target project. |
| Types | `<FEATURE_TYPE>`, `<STORY_TYPE>` | Confirm create metadata; use project equivalents if needed. |
| Parent | `parent` field: each Story → `R2-FEATURE` | The plan is rejected if a Story has another parent or the create metadata has no `parent` field. |
| Priority | High/Medium | Map only to confirmed Jira values. |
| Estimate | Story points above | Confirm the field ID and scale; record it if unavailable. |
| Labels | `vlogger`, `req-2`, `dashboard`, `ai-health` | Use only project-permitted labels. |
| Requirement issue | `KAN-14` (source ID `req-2`) | Every item carries the idempotency label `jira-sync-req-2-<source-id>`. |
| Component, fix version, assignee | No proposed override | Use project defaults unless required. Role ownership in this draft is not an account ID. |
| Status | Delivery status column | Applied after creation through workflow transitions, forward only. A missing permitted transition fails the run instead of being skipped. |
| Relationships | Requirement `KAN-14` ← `R2-FEATURE` (issue link); `R2-FEATURE` ← five Stories (`parent`); story dependencies above as issue links | The synchronization rejects a plan that departs from this hierarchy. Open design gates stay in descriptions unless approved Jira decision items back them. |

#### R2-FEATURE — Automatic vehicle-specific AI health check

**Priority:** High · **Labels:** proposed `vlogger`, `req-2`, `dashboard`, `ai-health`  
**Delivery status:** In Progress. R2-S03 is in progress because a health analysis endpoint exists (`GET /api/v1/insights/{vehicleId}/health`). The dedicated widget, the automatic trigger and the distinct states are not in code. The other Stories are to do, as listed in the batch table.

**Description:** Replace the manual Health Check Quick Insight on the web dashboard with a dedicated Vehicle Health Check widget. It starts an AI-assisted analysis of the selected vehicle's stored telemetry by itself, on the initial selection and on every change. It shows the analysis in progress, a readable assessment with prioritised recommendations, and distinct insufficient-data, limited and unavailable states. The result is informational, is not a diagnosis, and is not service health. The AI chat and the other Quick Insights are preserved.

**Scope and traceability:** FR-R2-001 to 014; NFR-R2-001 to 007; AC-R2-001 to 013; EC-R2-001 to 008. Excludes diagnosis and safety instructions, changes to acquisition, persistence, synchronization, the record schema and CAN transport, cross-vehicle analysis, and persistence or caching of assessments.

**Acceptance criteria**
- [ ] Executed child-story evidence covers AC-R2-001 through AC-R2-013.
- [ ] The widget never shows a healthy result or recommendations that the selected vehicle's stored telemetry does not support.
- [ ] Open gates DG-R2-001 to DG-R2-004 are visible Jira blockers, not hidden assumptions.

#### Stories

##### R2-S01 — Replace the Health Check Quick Insight with a Vehicle Health Check widget

**Points:** 3 · **Priority:** High · **Labels:** proposed `dashboard`, `ux`, `ai-health`  
**Traceability:** FR-R2-001/002/013/014; NFR-R2-001; AC-R2-001/002/013.  
**Delivery status:** To Do. The Health Check button is still present in the Quick Insights section (`dashboard.html`, `askQuestion('How is my vehicle health overall?')`) and no dedicated widget exists. `DashboardControllerTest` checks only the template name and the vehicles in the model.

**Description:** Remove the Health Check action from Quick Insights, keep the other actions, and add a dedicated Vehicle Health Check widget or section, labeled as a vehicle telemetry health analysis. It is distinct from the AI chat response area and carries the informational, non-diagnostic notice. The empty chat hint no longer sends the user to a Health Check button for this purpose.

**Acceptance criteria**
- [ ] The Quick Insights section has no Health Check action, and the Last Trip, Anomalies, Battery, Coolant, Fuel, MIL/DTC and Trip Stats actions remain and behave as before.
- [ ] The page contains a dedicated, clearly labeled Vehicle Health Check widget or section that is separate from the AI chat response area.
- [ ] The widget title, status and notice describe a vehicle telemetry health analysis that is informational and not a diagnosis, and none of them refers to application, backend, database or service health.
- [ ] The AI chat and the other Quick Insights still work.

**Platform acceptance criteria**
- [ ] The dashboard page served at `/` has no Health Check Quick Insight action and contains a section labeled Vehicle Health Check.

**Verification:** rendering or template test that fails if the button returns or the widget is removed; wording review by the Proxy PO. **Owner:** Developer/UX. **Gate:** DG-R2-003 for the final wording.

##### R2-S02 — Start the health analysis automatically and bind the result to the selected vehicle

**Points:** 5 · **Priority:** High · **Labels:** proposed `dashboard`, `ai-health`, `selection`  
**Traceability:** FR-R2-003/004/006/012; EC-R2-001/002; AC-R2-003/004/006/012.  
**Delivery status:** To Do. The vehicle selector calls `updateVehicle()`, and the page load calls `loadLatest()`, only for the latest readings. Nothing starts a health request, and no loading state or race handling exists for one.

**Description:** Start a health analysis for the initially selected vehicle when the page loads and for every change of the selected vehicle, with no user action. Show the analysing state, never show a prior vehicle's result as the current one, and apply only the outcome that belongs to the currently selected vehicle when requests finish in any order. With no selectable vehicle, start nothing and show the no-vehicle state.

**Acceptance criteria**
- [ ] When the dashboard loads with a selected vehicle, a health request for that vehicle starts with no click, typed question or other action.
- [ ] When the user selects another vehicle, a health request for the new vehicle starts and the widget updates for it.
- [ ] While a request runs, the widget states that vehicle telemetry is being analysed and shows no earlier vehicle's result as the current assessment.
- [ ] When requests for different vehicles finish in either order, only the outcome of the currently selected vehicle is displayed.
- [ ] With no selectable vehicle, no request starts and the widget shows that no vehicle is selected.

**Verification:** script-level or browser-level tests for initial load, change, loading state and out-of-order completion. **Owner:** Developer/Tester. **Dependency:** R2-S01.

##### R2-S03 — Present a readable, vehicle-specific assessment with prioritized recommendations

**Points:** 5 · **Priority:** High · **Labels:** proposed `dashboard`, `backend`, `ai-health`  
**Traceability:** FR-R2-005/007/008; NFR-R2-001/002/003/004/006; AC-R2-005/007/008.  
**Delivery status:** In Progress. Already in code: `GET /api/v1/insights/{vehicleId}/health` and `VehicleInsightsService.analyzeVehicleHealth`, which asks for a health rating with recommendations. The AI tools query InfluxDB for the vehicle named in the prompt. They are covered by `InsightsControllerTest` and `VehicleInsightsServiceTest`. Remaining: a result that carries an overall status, telemetry-backed findings, prioritised recommendations and the vehicle it belongs to in a form the widget can show (DG-R2-001, DG-R2-003); a test that only the selected vehicle's telemetry is used; and the readable presentation in the widget.

**Description:** For a vehicle with sufficient stored telemetry and a successful analysis, show in the widget the selected vehicle, a readable overall assessment, telemetry-backed findings and immediate recommendations. Prioritise the recommendations so urgent follow-up is distinct from monitoring or maintenance. Use only that vehicle's stored telemetry and keep the language free of diagnosis or safety instructions. No new ingestion contract, schema change, persistence or caching.

**Acceptance criteria**
- [ ] With stored telemetry for two or more vehicles, the analysis for one vehicle uses only that vehicle's telemetry, and the displayed result identifies or is associated with that vehicle.
- [ ] A successful analysis of sufficient telemetry shows a readable overall assessment and immediate recommendations in user-understandable language.
- [ ] When the analysis identifies concerns, the recommendations are prioritised so urgent follow-up is distinguishable from lower-priority monitoring or maintenance.
- [ ] The assessment contains no diagnosis, roadworthiness guarantee, or emergency or safety-critical instruction.
- [ ] The result is not persisted, cached or trended.

**Platform acceptance criteria**
- [ ] A health-analysis request for a vehicle identifier returns a response that identifies that same vehicle identifier.

**Verification:** backend tests with two-vehicle mock data that follow the telemetry schema (FR-PROD-014); rendering test with a multi-priority result; wording review. **Owner:** Developer/Tester. **Dependencies:** R2-S01, R2-S02. **Blockers:** DG-R2-001, DG-R2-003.

##### R2-S04 — Show insufficient-data, limited and analysis-unavailable states

**Points:** 5 · **Priority:** High · **Labels:** proposed `dashboard`, `resilience`, `ai-health`  
**Traceability:** FR-R2-009/010/011/014; NFR-R2-002/005/007; EC-R2-003/004/005/008; AC-R2-009/010/011.  
**Delivery status:** To Do. `VehicleInsightsService.askAboutVehicle` returns "I'm unable to analyze your vehicle data right now. Error: <exception message>" as a normal answer, so a failure is indistinguishable from an assessment and exposes the exception text. There is no insufficient-data or limited-assessment outcome.

**Description:** Give the widget three distinct, honest states: insufficient data (nothing usable, so no healthy result and no recommendations), limited or incomplete (available findings separated from unavailable conclusions), and analysis unavailable (AI service, model provider or request failed, or the result cannot be shown as an assessment). A failure is never shown as an assessment, and no internal error text is shown. The vehicle selector, telemetry display, AI chat and non-health Quick Insights stay usable in every state.

**Acceptance criteria**
- [ ] A vehicle with no usable stored telemetry shows that an assessment cannot yet be produced because vehicle data is insufficient, with no healthy status and no recommendations.
- [ ] A vehicle with partial telemetry shows the assessment as limited or incomplete and separates available findings from unavailable conclusions.
- [ ] When the AI service, model provider or request fails or is unavailable, the widget shows a clear, non-diagnostic unavailable state, and the failure text is never shown as an assessment.
- [ ] The unavailable state shows no internal exception text.
- [ ] In each of these states the telemetry display, vehicle selector, AI chat and non-health Quick Insights remain usable.

**Platform acceptance criteria**
- [ ] A health-analysis request for a vehicle identifier with no stored telemetry returns an insufficient-data outcome that is distinguishable from a successful assessment and contains no recommendations.

**Verification:** backend tests for the three outcomes; rendering tests for each state; fault-injection test of a model failure. **Owner:** Developer/Tester. **Dependencies:** R2-S02, R2-S03. **Blockers:** DG-R2-001, DG-R2-002, DG-R2-004.

##### R2-S05 — Verify the automatic health check with SimHub-sourced data and record the evidence

**Points:** 3 · **Priority:** Medium · **Labels:** proposed `test`, `simhub`, `verification`  
**Traceability:** NFR-R2-006; AC-R2-001 to 013.  
**Delivery status:** To Do. `backend/test/simhub-e2e.sh`, `verify-backend.sh` and `verify-insights.sh` exist for the SimHub-to-InfluxDB path. There is no procedure or evidence record for the automatic health check.

**Description:** Provide one repeatable procedure that exercises the automatic health check end to end on data produced by SimHub through the frontend acquisition and upload path, for at least two vehicles, and record the executed result. Cover isolation, the three non-success states, rapid selection changes, and the preserved dashboard functions. Record the known limitations.

**Acceptance criteria**
- [ ] A committed, versioned procedure covers the automatic start on the initial selection and on a change, two-vehicle isolation, insufficient-data, limited and unavailable states, and a rapid selection change.
- [ ] The test data comes only from a SimHub simulator through the frontend path, or from in-code mocks that follow the telemetry schema, with no hand-written telemetry files.
- [ ] An executed evidence record states the environment, application version, vehicles, checks, results and known limitations, and does not report an unexecuted check as passed.

**Verification:** committed procedure and an executed record. **Owner:** Tester. **Dependencies:** R2-S01 to S04.

#### Safe Jira execution

The `sync` job of the GitHub workflow creates the items after this requirement is approved and merged. It reads the Jira schema at run time using repository secrets. No credential belongs in this file, and no issue is to be created or transitioned by hand (JI-1 to JI-6).

#### Approval record

- [ ] Proxy Product Owner approves this Jira batch for creation.
- Approver: _pending_ · Date: _pending_ · Jira schema checked: by the workflow at run time · Creation/verification evidence: the workflow log after merge
