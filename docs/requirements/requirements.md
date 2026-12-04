# VLogger product requirements

Single register of product requirements for this repository. Each `## Req. <n>` section is one requirement and holds its business input, derived specification, and proposed Jira Feature/Story batch. Add new requirements as new `##` sections; the sync automation discovers requirements from this file and does not depend on their names.

## Req. 1 — Introduce the VLogger application for vehicle telemetry

### Business requirement


**Source:** Business requirement supplied for Jira intake; Jira key and URL are assigned when the item is created.
**Owner:** Business Owner
**Status:** Intake baseline

#### Statement

As a Business Owner, I want to introduce the VLogger application for collecting and presenting vehicle telemetry, so that the application’s core functionality can be continuously verified and it is available for end-user use.

The application shall acquire relevant vehicle telemetry, show it during operation, and retain captured data locally. Core capture and display remain usable when optional dependencies, including synchronization and backend analytics, are unavailable.

#### Supplied acceptance criteria

1. The application can be built, installed, launched, and opened to its main telemetry screen without unavailable optional services.
2. It connects to the approved telemetry/CAN source, continuously processes configured telemetry while connected, and communicates connection, disconnection, and source errors clearly.
3. Current values refresh as telemetry arrives; unavailable telemetry has an understandable no-data or connection indication.
4. Captured telemetry persists locally across restart according to the agreed retention policy; capture and persistence continue without backend or synchronization.
5. Invalid, incomplete, unavailable input and temporary optional-service loss do not crash or block core capture, display, and storage; the user sees current capture/connection state.
6. Approved telemetry source or simulator workflows repeatedly verify launch, receipt, display, local storage, and connection-loss recovery, with appropriate automated or repeatable evidence.
7. Supported-device/deployment requirements, end-user installation/connection/operation instructions, and accepted known limitations are available before release.

### Specification


**Status:** Approved for Jira decomposition (2026-12-04) — unresolved design gates remain open and are not approved by this status.  
**Source:** the Business requirement section above; tracked in Jira as the requirement issue created by the synchronization (source ID `req-1`) · **Owner:** Proxy Product Owner · **Business sponsor:** Business Owner · **Created/last reviewed:** 2026-12-03

#### Product outcome

Deliver a usable VLogger application that acquires configured vehicle telemetry from an approved source, communicates whether capture and values are current, and retains captured readings locally. Launch, capture, display, and local storage remain usable when synchronization, backend analytics, network, or model services are unavailable.

**Success measure:** the approved environment has repeatable evidence for launch, source connection, live values, source loss/recovery, local persistence across restart, and optional-service loss.

#### Stakeholders and user stories

| Role | Need |
| --- | --- |
| Vehicle operator | Connect to a source, see current values/capture state, and never mistake unavailable data for live telemetry. |
| Support | Install, recover, and explain limitations from published instructions and evidence. |
| Tester | Repeat the core workflow and fault states from a versioned source/simulator procedure. |
| Proxy Product Owner | Approve scope, retention, deployment, limitations, and release evidence. |

- As an operator, I want the telemetry screen without backend availability so I can use the core workflow during an outage.
- As an operator, I want clear connection, capture, no-data, invalid-data, and recovery feedback so I can trust displayed values.
- As an operator, I want local readings retained through restart so optional-service loss does not lose capture.
- As support or test personnel, I want repeatable procedures and release information so I can verify and assist the supported workflow.

#### Scope

- Build/install/launch and main-screen availability without optional services.
- Approved-source connection, continuous configured-telemetry processing, and source/capture state.
- Current-value display; safe no-data, invalid, incomplete, disconnected, and recovery states.
- Local persistence and restart recovery under the approved retention policy.
- Repeatable automated and/or procedural evidence, end-user/support guidance, and release-readiness information.

#### Out of scope

- This specification does not select the Android surface, distribution channel, source transport, or signal profile. Delivery includes implementing only the approved path and producing an installable artifact for that target.
- Unapproved profiles or OEM mapping claims; treating a development simulator as an approved source without evidence.
- Durable synchronization, backend analytics, and telemetry-analyzer delivery.
- ISO 26262 compliance, ASIL assignment, or on-road safety claims.

#### Functional requirements

| ID | Requirement | Source trace | Owner |
| --- | --- | --- | --- |
| FR-R1-001 | The application SHALL build, install, launch, and provide its main telemetry screen in the approved environment without optional services. | AC 1 | Developer / DevOps |
| FR-R1-002 | The application SHALL connect to an approved telemetry source and continuously process configured telemetry while it is available. | AC 2 | Developer / Architect |
| FR-R1-003 | The application SHALL clearly communicate connection, disconnection, source-error, capture, no-data, invalid-data, and recovery states. | AC 2, 3, 5 | Developer / Tester |
| FR-R1-004 | The application SHALL refresh values from valid received telemetry and identify unavailable, invalid, incomplete, or non-current values; it SHALL NOT present them as current. | AC 3, 5 | Developer / Tester |
| FR-R1-005 | The application SHALL persist captured telemetry locally and make it available after restart under the approved retention policy. | AC 4 | Developer |
| FR-R1-006 | Acquisition, display, and local persistence SHALL continue when synchronization, backend analytics, network, or model services are unavailable. | AC 1, 4, 5 | Developer / Tester |
| FR-R1-007 | The release SHALL provide end-user installation, connection, operation, recovery instructions, and accepted limitations. | AC 7 | Support / DevOps |

#### Non-functional and safety requirements

| ID | Requirement | Source trace | Owner |
| --- | --- | --- | --- |
| NFR-R1-001 | Invalid, incomplete, unavailable, interrupted, and recovered input SHALL not crash the application. | AC 5 | Developer / Tester |
| NFR-R1-002 | A repeatable source/simulator procedure SHALL verify launch, receipt, display, local persistence, restart recovery, source loss, and recovery. | AC 6 | Tester |
| NFR-R1-003 | Release evidence SHALL identify environment, application version, source/profile version, checks, result, limitations, and approver. | AC 6, 7 | Tester / Support |
| NFR-R1-004 | Frontend owns acquisition, display, local persistence, and synchronization. SimHub only publishes to its isolated CAN endpoint and has no backend credentials/direct backend path. | Existing FR-PROD-001/002 | Architect / DevOps |
| NFR-R1-005 | The environment, source/profile, retention policy, and optional-service configuration SHALL be recorded with acceptance evidence. | AC 1, 4, 6, 7 | Tester / Proxy PO |

#### User-visible states and data boundaries

| State | Required behavior |
| --- | --- |
| Not connected | Show capture inactive; do not show unavailable readings as current. |
| Connecting | Show connection progress; optional-service status does not block it. |
| Connected / awaiting data | Show understandable no-data state, not fabricated values. |
| Capturing current data | Refresh relevant values and show capture active. |
| Invalid or incomplete data | Remain usable; mark current value invalid/unavailable; retain prior local data where applicable. |
| Source lost or error | Show condition, stop representing values as current, preserve retained records, and permit documented recovery. |
| Recovered | Return to current/capturing only after valid input resumes. |

Local storage contains captured telemetry and retrieval metadata under the retention policy. Synchronization/analytics are optional consumers, never prerequisites for the local core path. A telemetry source never bypasses frontend ownership to publish directly to backend services.

#### Acceptance criteria

| ID | Given | When | Then | Planned evidence |
| --- | --- | --- | --- | --- |
| AC-R1-001 | Approved build/install environment; optional services unavailable | App is built, installed, launched | Main screen is accessible with understandable state and no optional-service dependency | Versioned launch procedure / smoke test |
| AC-R1-002 | Approved target, transport, source/profile; source available | User connects | Configured telemetry is continuously processed and connected/capturing state is visible | Source/simulator functional test |
| AC-R1-003 | Source disconnects, errors, or has no valid data | State changes | Clear disconnected/error/no-data indication appears; unavailable data is not current | Fault-injection test |
| AC-R1-004 | Valid known readings arrive | Reading is processed | Corresponding values refresh and are attributable to known input | Golden-reading display test |
| AC-R1-005 | Local capture active; backend/sync unavailable | Readings arrive, then app restarts | Readings remain locally available under approved retention | Offline persistence/restart test |
| AC-R1-006 | Invalid, incomplete, interrupted, then recovered input | App processes each condition | No crash; feedback is clear; retained data remains; current display resumes only on valid input | Resilience/recovery test |
| AC-R1-007 | Release candidate and environment decision | Guidance is followed | Installation, operation, recovery, limitations, and executed evidence are available; Business Owner acceptance is recorded | Release checklist |
| AC-R1-008 | Known valid source sequence and optional services initially reachable | Optional services are made unreachable during capture without interrupting the local source path | A distinct post-outage reading appears as current and is retrievable locally after restart | Outage integration test with known pre/post-outage values |

#### Edge cases and prohibited outcomes

| ID | Condition | Required behavior |
| --- | --- | --- |
| EC-R1-001 | Backend, synchronization, network, or model unavailable | Launch, capture, display, and local persistence continue. |
| EC-R1-002 | Malformed/incomplete telemetry | Remain usable and identify data as invalid, incomplete, or unavailable. |
| EC-R1-003 | Source lost during capture | Clear state change, retained records persist, recovery is testable. |
| EC-R1-004 | Restart after capture | Retained data is accessible within the retention policy. |
| EC-R1-005 | Prior value exists but current input unavailable | Prior value is not represented as current. |

#### Design gates and decision log

| ID | Decision / question | Status | Accountable role | Effect if unresolved |
| --- | --- | --- | --- | --- |
| DG-R1-001 | Supported Android surface and device/deployment criteria | Open | Architect + Business Owner | Environment/release acceptance cannot close. |
| DG-R1-002 | CAN-to-Android transport and approved source | Partially resolved — ELM327 text over TCP in front of a virtual-CAN ECU is the approved simulator path (`docs/plan.md`, "Profile-driven simulator architecture"); the physical BLE ELM327 adapter path exists. Android-native/raw CAN access is not selected. | Architect | Source acceptance is limited to the ELM327 paths; any other source cannot proceed. |
| DG-R1-003 | Versioned CAN/simulator profile and golden readings | Open — synthetic scenarios exist for three vehicles under `simhub/vehicles/` (labelled synthetic, no OEM claim); versioning and approval of golden readings are pending. | Architect + domain owner | Source correctness cannot be accepted. |
| DG-R1-004 | Retention duration, capacity, deletion/retrieval behavior | Open | Business Owner | Restart can be shown, retention acceptance cannot close. |
| DG-R1-005 | Synchronization contract | Open; optional to core | Architect | Sync is out of scope and cannot block FR-R1-001 to 006. |
| DG-R1-006 | Stale-value presentation and threshold | Open | Proxy PO + UX owner | Current/unavailable distinction needs release approval. |

#### Assumptions and known limitations

- Existing Flutter, ELM327/BLE, embedded-simulator, and Drift code is evidence only, not approval of final target or external CAN source.
- SimHub contracts are incomplete design records, not OEM mapping claims.
- Device list, service levels, retention limits, and cadence are intentionally open until approved.
- No safety certification or ASIL claim is made.

#### Implementation baseline (code evidence, 2026-12-04)

The repository already contains part of this capability. The table records what the code satisfies today; it is evidence for planning, **not** acceptance. Frontend tests were not executed when this baseline was written (no Flutter SDK on the authoring host); SimHub engine tests were (212 passed, 1 skipped for lack of a container runtime). `./quality-gates.sh` remains the authoritative run.

| AC | Baseline | Evidence | Remaining gap |
| --- | --- | --- | --- |
| AC-R1-001 | Partial | `frontend/lib/main.dart` starts `HomeScreen` with no backend call; `frontend/test/widget_test.dart` | No versioned build/install/launch procedure or installable-artifact evidence; Android surface undecided (DG-R1-001) |
| AC-R1-002 | Satisfied | `bluetooth_repository_impl.dart` (scan, connect, ELM327 init, reconnect), `bluetooth_ble_datasource_impl.dart`, `tcp_elm327_datasource_impl.dart`, `telemetry_repository_impl.dart` polling at 1–10 Hz; `connection_screen.dart` shows connection state and errors | Acceptance on an approved target/profile (DG-R1-001/003) |
| AC-R1-003 | Partial | `connection_screen.dart` shows disconnected/reconnecting; `telemetry_screen.dart` has an empty state and error banner | Telemetry screen does not show connection loss or no-data; `_pollCycle` skips failed PIDs silently; last values stay on screen after loss |
| AC-R1-004 | Partial | `TelemetryController` appends each reading to the event log and `latestReadings` | No golden-reading display test; no stale/non-current marking (DG-R1-006) |
| AC-R1-005 | Partial | Drift file database `vlogger.sqlite`, 1 s batch flush, sessions history screen | Retention not enforced (`deleteSessionsOlderThan` and `AppConfig.dataRetentionDays` unused, DG-R1-004); sessions left `active` after process death are never marked `interrupted`; no restart test |
| AC-R1-006 | Partial | Parser/framer tests, `NO DATA` handling in `full_obd_flow_test.dart`, SimHub malformed/unsupported/source-loss golden frames | No app-level fault-injection test proving display state and recovery |
| AC-R1-007 | Not started | `README.md` is a developer quick start only | End-user install/connection/operation/recovery guide, limitations, release checklist |
| AC-R1-008 | Not started | Upload runs only from the manual sync action (`UploadController`), never on the capture path | Outage integration test with known pre/post-outage readings |

Known limitation recorded for release review: `AppConfig.influxDbToken` carries a development default compiled into the client, which conflicts with the stated intent that production clients carry no InfluxDB credentials. It is outside the core capture path and is tracked with synchronization (DG-R1-005).

#### Traceability and planned verification

| Source criterion | Coverage | Evidence / accountable role |
| --- | --- | --- |
| 1 | FR-R1-001/006, NFR-R1-005, AC-R1-001, EC-R1-001 | Offline launch evidence — Tester/DevOps |
| 2 | FR-R1-002/003, AC-R1-002/003, EC-R1-003 | Connection/loss/recovery evidence — Tester |
| 3 | FR-R1-003/004, AC-R1-003/004, EC-R1-005 | Known-reading/no-data evidence — Tester |
| 4 | FR-R1-005/006, AC-R1-005, EC-R1-004 | Offline persistence/restart evidence — Tester |
| 5 | FR-R1-003/004/006, NFR-R1-001, AC-R1-006, AC-R1-008 | Fault evidence — Tester |
| 6 | NFR-R1-002/003/005, AC-R1-001 to 006, AC-R1-008 | Versioned verification record — Tester |
| 7 | FR-R1-007, NFR-R1-003/005, AC-R1-007 | Support docs/release checklist — Support/Proxy PO |
| Production constraint | NFR-R1-004 | SimHub endpoint/configuration review and integration evidence — Architect/DevOps |

#### Approval record

Approval accepts scope, gates, assumptions, and planned evidence for Jira decomposition; it does not approve unresolved architecture gates or certify a release.

- [x] Proxy Product Owner approval for Jira work-item decomposition
- Approver name: Pavol Jesensky · Date: 2026-12-04 · Decision/comments: Approved in the delivery session; stories already satisfied by code are recorded as Done, the rest as In Progress or To Do.

### Jira work items


**Status:** Approved for creation (2026-12-04); created by the synchronization workflow when this document is merged to the default branch.  
**Source:** the Specification section above · **Tracker:** Jira only. The requirement, its Feature, and its Stories all live in Jira; this document is the reviewed source the synchronization reads.

#### Batch summary and sizing

This greenfield capability is one Feature with eight independently reviewable Stories (**34 proposed story points**). Estimates, labels, priority names, issue types, hierarchy, and custom fields must be confirmed in the target Jira project before creation. Architecture decisions remain blockers, not fabricated implementation work.

| ID | Type | Summary | Points | Priority | Delivery status | Dependencies / blockers |
| --- | --- | --- | ---: | --- | --- | --- |
| R1-FEATURE | Feature equivalent | VLogger core vehicle telemetry application | — | High | In Progress | Release gates DG-R1-001/002/003/004/006 |
| R1-S01 | Story | Launch VLogger without optional services | 3 | High | In Progress | DG-R1-001 for supported-target acceptance |
| R1-S02 | Story | Establish approved source connection and capture state | 8 | High | Done | R1-S01, DG-R1-001/002/003 |
| R1-S03 | Story | Present current telemetry and safe no-data states | 5 | High | In Progress | R1-S02, DG-R1-006 |
| R1-S04 | Story | Persist captured telemetry locally and recover after restart | 5 | High | In Progress | R1-S02 for source integration, DG-R1-004 |
| R1-S05 | Story | Make core telemetry independent of optional services | 3 | High | In Progress | R1-S01 to S04 |
| R1-S06 | Story | Automate/document repeatable core-workflow verification | 5 | Medium | In Progress | R1-S01 to S05, DG-R1-003 |
| R1-S07 | Story | Publish end-user and support operating guidance | 2 | Medium | To Do | R1-S06, DG-R1-001 |
| R1-S08 | Story | Assemble release evidence and Business Owner decision | 3 | High | To Do | R1-S06/S07, DG-R1-001/004/006 |

**Delivery status** reflects the code baseline in the Specification section ("Implementation baseline"); it is evidence-based, not an acceptance decision. Stories are the working element: each one records what was done and what remains. `sync_jira_work_items.py` reads this column (`To Do`, `In Progress`, `Done`), moves each created issue forward to that status through the project's permitted workflow transitions, and never moves an issue backward. On every run the synchronization reuses items it already created (matched by idempotency label), creates only the missing ones, and applies the forward-only status rule to all of them; it never edits a reused item's text or moves it backward. Later status changes are made in Jira by the delivery team.

#### Jira field mapping manifest

| Field | Proposed value | Creation rule |
| --- | --- | --- |
| Project | `<JIRA_PROJECT_KEY>` | Confirm target project. |
| Types | `<FEATURE_TYPE>`, `<STORY_TYPE>` | Confirm create metadata; use project equivalents if needed. |
| Parent | `parent` field: each Story → `R1-FEATURE` | The plan is rejected if a Story has another parent or the create metadata has no `parent` field. |
| Priority | High/Medium | Map only to confirmed Jira values. |
| Estimate | Story points above | Confirm field ID and scale; record if unavailable. |
| Labels | `vlogger`, `req-1`, `telemetry`, `agentic-sdlc` | Use only project-permitted labels. |
| Requirement issue | Source ID `req-1`, summary from the section heading, description from the Business requirement | Created first by the synchronization; every item carries the idempotency label `jira-sync-req-1-<source-id>`. |
| Component, fix version, assignee | No proposed override | Use project defaults unless required; role ownership in this draft is not an account ID. |
| Status | Delivery status column | Applied after creation by workflow transitions (forward only). A missing permitted transition fails the run rather than being skipped. |
| Relationships | Requirement ← `R1-FEATURE` (issue link); `R1-FEATURE` ← eight Stories (`parent`); story dependencies above as issue links | The synchronization rejects a plan that departs from this hierarchy. Open design gates stay in descriptions unless backed by approved Jira decision items. |

#### R1-FEATURE — VLogger core vehicle telemetry application

**Priority:** High · **Labels:** proposed `vlogger`, `req-1`, `telemetry`, `agentic-sdlc`

**Description:** Deliver the end-user core path: available main screen, approved-source acquisition, safe current/unavailable-data presentation, local persistence through restart, optional-service resilience, repeatable verification, and release guidance.

**Scope and traceability:** FR-R1-001 to 007; NFR-R1-001 to 005; AC-R1-001 to 008. Excludes target/transport/profile/sync selection, backend analytics, and safety certification claims.

**Acceptance criteria**
- [ ] Executed child-story evidence covers AC-R1-001 through AC-R1-008 and the Business Owner release decision is recorded.
- [ ] Frontend ownership and offline behavior are preserved.
- [ ] Open gates are visible Jira blockers, not hidden assumptions.

#### Stories

##### R1-S01 — Launch VLogger without optional services

**Points:** 3 · **Priority:** High · **Labels:** proposed `frontend`, `availability`, `offline`  
**Traceability:** FR-R1-001/006; AC-R1-001; EC-R1-001.  
**Delivery status:** In Progress. Already in code: `main.dart` launches `HomeScreen` with no optional-service call (`widget_test.dart`). Remaining: reproducible build/install instructions, a versioned installable artifact, and a recorded launch check on the approved target.

**Description:** Bootstrap the app module, reproducible build instructions, installable package, and initial telemetry screen from a clean checkout. The user can reach this screen without credentials for optional services.

**Acceptance criteria**
- [ ] Given a clean checkout and documented build prerequisites, the build produces a versioned installable artifact. On the approved target it installs and opens the telemetry screen with optional services unavailable.
- [ ] The user sees understandable state feedback, not a blocked or crashed app.

**Verification:** versioned offline launch procedure or automated smoke test; record environment, app version, and result. **Owner:** Developer/DevOps. **Gate:** DG-R1-001 for supported-target acceptance.

##### R1-S02 — Establish approved source connection and capture state

**Points:** 8 · **Priority:** High · **Labels:** proposed `frontend`, `acquisition`, `telemetry-source`  
**Traceability:** FR-R1-002/003/006; NFR-R1-004; AC-R1-002/003; EC-R1-003.  
**Delivery status:** Done (implementation). Satisfied by the BLE and TCP ELM327 datasources, the connection state machine with auto-reconnect, the polling loop, and `connection_screen.dart`; covered by `bluetooth_repository_impl_test.dart`, `tcp_elm327_datasource_impl_test.dart`, and `full_obd_flow_test.dart`. Acceptance on an approved target/profile stays under DG-R1-001/002/003. Showing connection loss on the telemetry screen is tracked in R1-S03.

**Description:** Connect the frontend to the approved source and communicate connecting, connected, capturing, source-loss, and source-error state.

**Acceptance criteria**
- [x] Given approved target, transport, and source profile, configured telemetry is continuously processed while available.
- [x] Connection, capture, disconnect, and source-error states are clear.
- [x] Backend/synchronization loss does not block source capture.

**Verification:** approved-source connection/loss/recovery test. **Owner:** Developer/Tester. **Dependencies:** R1-S01. **Blockers:** DG-R1-001/002/003.

##### R1-S03 — Present current telemetry and safe no-data states

**Points:** 5 · **Priority:** High · **Labels:** proposed `frontend`, `ux`, `telemetry-display`  
**Traceability:** FR-R1-003/004; NFR-R1-001; AC-R1-003/004/006; EC-R1-002/005.  
**Delivery status:** In Progress. Already in code: event-log display of readings, empty state, error banner. Remaining: connection/no-data indication on the telemetry screen, stop presenting prior values as current after source loss (`_pollCycle` currently skips failures silently), invalid/incomplete-data marking, and golden-reading and fault-injection tests.

**Description:** Display valid current values and prevent unavailable, invalid, incomplete, or stale values appearing current.

**Acceptance criteria**
- [ ] Known valid readings refresh the corresponding displayed values.
- [ ] No valid data, disconnect, invalid, or incomplete input shows an understandable state and no misleading current value.
- [ ] Input faults do not crash; recovered input becomes current only after valid data resumes.

**Verification:** golden-reading display and fault-injection tests. **Owner:** Developer/Tester. **Dependencies:** R1-S02; **blocker:** DG-R1-006.

##### R1-S04 — Persist captured telemetry locally and recover after restart

**Points:** 5 · **Priority:** High · **Labels:** proposed `frontend`, `persistence`, `offline`  
**Traceability:** FR-R1-005/006; AC-R1-005; EC-R1-004.  
**Delivery status:** In Progress. Already in code: Drift file database, 1 s batch flush, and the sessions history screen, with no dependency on the backend. Remaining: enforce the approved retention policy (`deleteSessionsOlderThan` and `dataRetentionDays` are unused), mark sessions left `active` after process death as `interrupted`, and add a restart test.

**Description:** Retain valid captured readings locally and retrieve them after restart independently of backend/sync.

**Acceptance criteria**
- [x] With optional services unavailable, valid readings are stored locally.
- [ ] After restart, readings are available under the approved retention policy.
- [x] Optional-service loss does not interrupt local persistence.

**Verification:** offline persistence/restart test with policy decision. **Owner:** Developer/Tester. **Dependency:** R1-S02 for source integration. **Blocker:** DG-R1-004.

##### R1-S05 — Make core telemetry independent of optional services

**Points:** 3 · **Priority:** High · **Labels:** proposed `resilience`, `offline`, `integration`  
**Traceability:** FR-R1-006; NFR-R1-001/004; AC-R1-001/005/006/008; EC-R1-001.  
**Delivery status:** In Progress. Already in code: upload runs only from the manual sync action, never on the startup, capture, or storage path; the SimHub image has no backend credentials or route (`simhub/engine/tests/test_container.py`). Remaining: the mid-capture outage integration test (AC-R1-008) and review of the development InfluxDB token default compiled into the client.

**Description:** Keep optional clients and configuration off the core startup, capture, rendering, and storage paths. Validate the integrated workflow with optional endpoints unavailable without disconnecting the approved source.

**Acceptance criteria**
- [ ] With optional services already down, the app launches; when they become unreachable mid-capture, a known new reading appears live and is retrievable after restart.
- [x] No simulator has backend credentials or a direct backend publish path.

**Verification:** dependency-failure tests and configuration review. **Owner:** Developer/Tester/DevOps. **Dependencies:** R1-S01 to S04.

##### R1-S06 — Automate and document repeatable core-workflow verification

**Points:** 5 · **Priority:** Medium · **Labels:** proposed `test`, `simhub`, `verification`  
**Traceability:** NFR-R1-002/003/005; AC-R1-001 to 006 and AC-R1-008.  
**Delivery status:** In Progress. Already in code: frontend unit/integration tests against an in-process fake ELM327 server, the SimHub engine suite (golden frames, source loss, cross-talk), and `quality-gates.sh`. Remaining: one versioned procedure covering launch, restart, source loss/recovery, and optional-service loss, plus an executed evidence record.

**Description:** Provide a repeatable automated and/or procedural test suite using an approved source or simulator.

**Acceptance criteria**
- [ ] Procedure covers launch, receipt, display, storage, restart, source loss, recovery, and optional-service loss.
- [ ] Evidence records environment, app version, source/profile, checks, results, and limitations.

**Verification:** committed procedure/suite and executed record. **Owner:** Tester. **Dependencies:** R1-S01 to S05; **blocker:** DG-R1-003.

##### R1-S07 — Publish end-user and support operating guidance

**Points:** 2 · **Priority:** Medium · **Labels:** proposed `documentation`, `support`, `release`  
**Traceability:** FR-R1-007; NFR-R1-003; AC-R1-007.  
**Delivery status:** To Do. `README.md` is a developer quick start only; end-user install, connection, operation, recovery, and limitation guidance does not exist yet.

**Description:** Publish supported installation, connection, operation, recovery, and limitation guidance.

**Acceptance criteria**
- [ ] Guidance identifies environment and steps for installation, source connection, operation, and recovery.
- [ ] Limitations/open gates are visible and make no unsupported claims.

**Verification:** support review against R1-S06 evidence. **Owner:** Support/DevOps. **Dependencies:** R1-S06; **blocker:** DG-R1-001.

##### R1-S08 — Assemble release evidence and Business Owner decision

**Points:** 3 · **Priority:** High · **Labels:** proposed `release`, `acceptance`, `traceability`  
**Traceability:** NFR-R1-003/005; AC-R1-007.  
**Delivery status:** To Do. Depends on R1-S06 and R1-S07 evidence.

**Description:** Assemble traceable evidence and obtain the Business Owner release-candidate decision.

**Acceptance criteria**
- [ ] Checklist links each AC to executed evidence with a pass, fail, or blocked verdict. A documented limitation does not turn a failed or unexecuted mandatory criterion into a pass.
- [ ] Environment, retention, stale-value treatment, limitations, and Business Owner decision are recorded.

**Verification:** signed release-readiness record. **Owner:** Proxy PO/Support/Tester. **Dependencies:** R1-S06/S07; **blockers:** DG-R1-001/004/006.

#### Safe Jira execution

After approval only, use environment credentials and do not echo tokens:

```bash
: "${JIRA_URL:?}" "${JIRA_EMAIL:?}" "${JIRA_TOKEN:?}" "${JIRA_PROJECT_KEY:?}"
curl -fsS -u "$JIRA_EMAIL:$JIRA_TOKEN" \
  "$JIRA_URL/rest/api/3/issue/createmeta?projectKeys=$JIRA_PROJECT_KEY&expand=projects.issuetypes.fields" | jq .
jq -n --arg jql "project = $JIRA_PROJECT_KEY AND text ~ \"Req. 1\" AND statusCategory != Done" \
  '{jql:$jql,fields:["summary","issuetype","status","labels"],maxResults:50}' |
  curl -fsS -u "$JIRA_EMAIL:$JIRA_TOKEN" -H 'Content-Type: application/json' --data @- \
  "$JIRA_URL/rest/api/3/search/jql" | jq .
```

Create the confirmed Feature first, then Stories in table order with `jq`-generated JSON; read every issue back and record key/URL, type, description, labels, priority, estimate, parent, links, and status. If execution is interrupted, repeat the duplicate search and reconcile created items before any retry. Do not omit unsupported mandatory fields—report them for human resolution.

#### Approval record

- [x] Proxy Product Owner approves this Jira batch for creation.
- Approver: Pavol Jesensky · Date: 2026-12-04 · Jira schema checked: by the workflow at run time · Creation/verification evidence: the workflow log after merge (issue keys and read-back); not yet executed
