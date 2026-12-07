# Req. 2 — Solution architecture: automatic vehicle-specific AI health check

**Status:** Approved
**Requirement:** [Req. 2 — Automatic vehicle-specific AI health check](../requirements/requirements.md#req-2--automatic-vehicle-specific-ai-health-check) (Jira `KAN-14`). [PR #4](https://github.com/pjesensk/vlogger/pull/4) merged into `main` on 2026-12-07 (`dc81923`, specification commit `fc8c8f74`). The merge is specification approval under the repository workflow; the named PR approver was not verified. This does not approve the architecture or resolve design gates.
**Architect:** Peter Butkovic (approved 2026-12-07)
**Created:** 2026-12-07 · **Last reviewed:** 2026-12-07
**Repositories:** this monorepo (`backend/`, `frontend/`, `simhub/`, `.github/`) · platform/GitOps repository: not available in this session (cluster statements are assumptions)

## 1. Change summary

Req. 2 replaces the dashboard's manual Health Check Quick Insight with a dedicated Vehicle Health Check widget in the existing Spring Boot web dashboard. On initial selection and every selected-vehicle change, the page requests a vehicle-scoped telemetry analysis and renders one explicit state: no vehicle, analysing, assessment, limited, insufficient data, or unavailable. The backend evolves the existing health-analysis endpoint from an unstructured model-text response to a validated, vehicle-bound result contract; it continues to query only stored telemetry for the requested vehicle and uses the model as an optional advisory consumer. `frontend/`, acquisition, local persistence, synchronization, the InfluxDB record schema, CAN transport, SimHub, Compose topology, and deployment topology are not changed. No health assessment is persisted, cached, trended, or confused with `GET /api/v1/telemetry/health`, which remains service health.

## 2. Requirement inventory

| ID | Summary | Kind |
| --- | --- | --- |
| FR-R2-001 | Remove Health Check from Quick Insights; retain all other actions | Functional |
| FR-R2-002 | Provide a dedicated Vehicle Health Check area, distinct from chat | Functional |
| FR-R2-003 | Analyse the initially selected vehicle without user action | Functional |
| FR-R2-004 | Analyse the newly selected vehicle on selection change | Functional |
| FR-R2-005 | Use and identify only the selected vehicle's stored telemetry | Functional |
| FR-R2-006 | Show analysing and never relabel an earlier result as current | Functional |
| FR-R2-007 | Show a readable assessment, findings, and recommendations when sufficient | Functional |
| FR-R2-008 | Make urgent follow-up distinct from monitoring or maintenance | Functional |
| FR-R2-009 | State insufficient data without healthy result or recommendations | Functional |
| FR-R2-010 | Mark partial evidence as limited and separate unavailable conclusions | Functional |
| FR-R2-011 | Show a non-diagnostic unavailable state on analysis failure | Functional |
| FR-R2-012 | Discard superseded outcomes irrespective of response order | Functional |
| FR-R2-013 | Use vehicle-telemetry-health wording, not service-health wording | Functional |
| FR-R2-014 | Keep chat, Quick Insights, selector, and telemetry usable | Functional |
| NFR-R2-001 | Informational only; no diagnosis, safety instruction, roadworthiness, ASIL, or ISO 26262 claim | Quality/safety |
| NFR-R2-002 | Never show unsupported reassurance, recommendations, or failed output as an assessment | Quality/safety |
| NFR-R2-003 | Reuse stored telemetry; do not change schema, profile, frontend, sync, or CAN | Constraint |
| NFR-R2-004 | Do not persist, cache, or trend assessments | Constraint |
| NFR-R2-005 | Do not expose internal exception text | Security/usability |
| NFR-R2-006 | Use schema-conformant in-code mocks or SimHub-through-frontend evidence | Verification |
| NFR-R2-007 | Keep dashboard and telemetry access available when AI is unavailable | Resilience |
| AC-R2-001 | Only the Health Check action is removed | Acceptance |
| AC-R2-002 | Dedicated widget appears separately from chat | Acceptance |
| AC-R2-003 | Initial selection triggers a request without interaction | Acceptance |
| AC-R2-004 | Switching vehicles triggers a new request | Acceptance |
| AC-R2-005 | Two-vehicle test proves input and displayed result isolation | Acceptance |
| AC-R2-006 | Analysing state clears prior results | Acceptance |
| AC-R2-007 | Sufficient evidence renders assessment, findings, and recommendations | Acceptance |
| AC-R2-008 | Higher-priority follow-up is distinguishable | Acceptance |
| AC-R2-009 | No usable data produces no healthy status or recommendations | Acceptance |
| AC-R2-010 | Limited outcome distinguishes findings from unavailable conclusions | Acceptance |
| AC-R2-011 | Model failure shows unavailable without blocking other controls | Acceptance |
| AC-R2-012 | Render only the current selection's outcome, regardless of completion order | Acceptance |
| AC-R2-013 | Widget copy refers to vehicle telemetry, not service health | Acceptance |
| EC-R2-001 | No vehicle means no request or assessment | Edge case |
| EC-R2-002 | Rapid changes discard superseded outcomes | Edge case |
| EC-R2-003 | Model failure or timeout shows unavailable | Edge case |
| EC-R2-004 | Telemetry read failure shows unavailable | Edge case |
| EC-R2-005 | Unrenderable model output shows unavailable | Edge case |
| EC-R2-006 | Sufficient evidence without anomalies may support a bounded favourable result | Edge case |
| EC-R2-007 | Chat about vehicle health does not affect the widget | Edge case |
| EC-R2-008 | Slow analysis leaves the dashboard usable while analysing | Edge case |
| DG-R2-001 | Result contract must distinguish vehicle, outcome, findings, priority, and state | Design gate (open) |
| DG-R2-002 | Define usable, sufficient, and incomplete telemetry | Design gate (open) |
| DG-R2-003 | Agree labels, priority scale, and informational notice wording | Design gate (open) |
| DG-R2-004 | Agree timeout and automatic-request load/cost policy | Design gate (open) |
| DG-R1-005 | Existing frontend-to-backend synchronization contract remains open and unchanged | Dependency/gate (open) |

Inventory total: 47 IDs (14 FR, 7 NFR, 13 AC, 8 EC, and 5 gates/dependencies).

## 3. Current-state baseline (evidence)

| Area | Exists today | Evidence |
| --- | --- | --- |
| Dashboard | Thymeleaf page at `/` has a vehicle selector, telemetry display, AI chat, and Quick Insights; Health Check sends a fixed question into chat | `backend/src/main/resources/templates/dashboard.html`, `DashboardController.java` |
| Selection | `DOMContentLoaded` and `updateVehicle()` load latest telemetry, but do not request health analysis | `dashboard.html` |
| Health endpoint | `GET /api/v1/insights/{vehicleId}/health` calls `analyzeVehicleHealth` and returns a JSON media type containing a raw `String` | `InsightsController.java`, `VehicleInsightsService.java` |
| AI and telemetry | The current health prompt asks for a 1–10 rating. The shared chat client registers `TelemetryTools`, including vehicle discovery and queries with model-supplied IDs; a vehicle ID in the prompt is not an isolation boundary. | `VehicleInsightsService.java`, `TelemetryTools.java`, `TelemetryQueryService.java` |
| Failure behavior | Generic insight failure can be returned as normal answer text containing an exception message | `VehicleInsightsService.askAboutVehicle` |
| Service health | `GET /api/v1/telemetry/health` returns backend status (`UP`, service, version); it is not a vehicle assessment | `TelemetryController.java` |
| Tests | Controller/service tests cover the current endpoint and dashboard model, but no rendered dashboard script, two-vehicle isolation, state, or race tests exist | `InsightsControllerTest.java`, `VehicleInsightsServiceTest.java`, `DashboardControllerTest.java` |
| Local deployment | Compose runs backend and InfluxDB on the backend network; SimHub is isolated and has no backend credentials | `compose.yaml`, `simhub/Containerfile` |

## 4. Architecture views

### 4.1 Context

```mermaid
flowchart LR
    U[Dashboard user] --> W[Web dashboard]
    W --> B[VLogger backend]
    B --> I[(InfluxDB stored telemetry)]
    B --> M[OpenAI-compatible model endpoint]
    F[Flutter frontend] -. existing upload path .-> I
    S[SimHub or physical adapter] --> F
    classDef changed fill:#fce5cd,stroke:#e69138,color:#000
    classDef unchanged fill:#d9ead3,stroke:#6aa84f,color:#000
    class W,B changed
    class I,M,F,S unchanged
```

The health widget is a backend-dashboard capability. It consumes only telemetry already stored for the selected vehicle. The Flutter application continues to acquire, display, and store telemetry independently when synchronization, backend, or model services are unavailable.

### 4.2 Containers

```mermaid
flowchart LR
    U[Browser] --> D[Spring Boot dashboard<br/>Thymeleaf and browser JavaScript]
    subgraph BackendNetwork[Compose backend network]
        D --> Q[Insights controller and service]
        Q --> T[Telemetry query and tools]
        T --> DB[(InfluxDB)]
        Q --> LLM[Model endpoint]
        OT[OTEL Collector] --> DB
    end
    APP[Flutter frontend] -. existing synchronization .-> DB
    SH[SimHub] --> APP
    classDef changed fill:#fce5cd,stroke:#e69138,color:#000
    classDef unchanged fill:#d9ead3,stroke:#6aa84f,color:#000
    class D,Q,T changed
    class DB,LLM,OT,APP,SH unchanged
```

| Element | Responsibility | Technology | New / changed / unchanged |
| --- | --- | --- | --- |
| Dashboard widget and page script | Trigger per selection, maintain request generation, render only matching state | Thymeleaf, browser JavaScript | Changed |
| Insights controller/service | Validate vehicle ID, classify telemetry sufficiency, invoke advisory analysis, return a typed result | Spring MVC, Spring AI | Changed |
| Telemetry query/tools | Query only requested vehicle records and derive telemetry-backed context | Java, InfluxDB client | Changed: explicit vehicle-isolation and sufficiency support |
| InfluxDB | Stored telemetry source | InfluxDB 2.7 | Unchanged |
| Model endpoint | Optional advisory analysis | OpenAI-compatible API | Unchanged |
| Flutter frontend and SimHub | Acquisition and optional existing upload path / test source | Flutter, Python | Unchanged |

### 4.3 Components and state ownership

```mermaid
flowchart LR
    SEL[vehicle-select change or initial load] --> ORCH[Health widget orchestrator]
    ORCH -->|generation and selected vehicle ID| API[GET health analysis]
    API --> CTRL[InsightsController]
    CTRL --> SVC[VehicleInsightsService]
    SVC --> SUF[Telemetry sufficiency classifier]
    SUF --> QUERY[Vehicle-scoped telemetry query]
    QUERY --> DB[(InfluxDB)]
    SVC -->|bounded sufficient evidence| MODEL[Tool-free model client]
    MODEL --> SVC
    SVC --> RES[Validated HealthAnalysisResponse]
    RES --> ORCH
    ORCH --> VIEW[Dedicated widget renderer]
```

| Module | Component | Responsibility | Status |
| --- | --- | --- | --- |
| `dashboard.html` | Health widget markup | Dedicated title, state region, selected-vehicle association, informational notice; no Health Check Quick Insight | Proposed |
| `dashboard.html` | Health widget orchestrator | Starts on initial selected vehicle and selection change; aborts prior browser request where supported; uses a monotonically increasing generation and current ID guard before rendering | Proposed |
| `InsightsController` | Health endpoint | Returns the proposed typed result and status mapping; never returns model exception text as assessment content | Changed |
| `VehicleInsightsService` | Analysis coordinator | Requests only vehicle-scoped telemetry, applies the approved sufficiency rules, invokes model only for analysable evidence, validates model output | Changed |
| `TelemetryQueryService` / `TelemetryTools` | Scoped data access | Enforces vehicle ID at the query boundary and supplies traceable readings/statistics/anomalies | Changed/verified |
| Result mapper/validator | Contract boundary | Converts known domain/model outcomes to one safe result state; rejects malformed model output as unavailable | Proposed |

The health service binds the validated path ID to a bounded, read-only evidence query. It supplies only selected-vehicle evidence to a dedicated model call without tools or shared chat history. The backend owns the response ID, evidence classification and priorities. The model proposes references to request-local evidence and approved finding/follow-up codes; the mapper rejects unknown references or unsupported combinations and renders approved text rather than raw model prose. Limited results can show deterministic observations and missing coverage without a model call or favourable overall status. A successful read with no usable observations skips the model and returns `insufficient_data`; a failed read is `unavailable`.

### 4.4 Deployment

```mermaid
flowchart LR
    subgraph Repo[This repository]
        PR[ci.yml pull request] --> G[quality-gates backend]
        MAIN[release.yml push to main] --> IMG[ghcr.io owner/vlogger-backend image]
        COMPOSE[compose.yaml] --> LOCAL[InfluxDB, OTEL Collector, backend, SimHub]
    end
    subgraph GitOps[Platform GitOps repository not available]
        MAN[Manifests and values assumption] --> CLUSTER[Kubernetes assumption]
    end
    IMG -. consumed by .-> MAN
```

| Environment | Unit | Source of truth | Secrets from | Evidence or assumption |
| --- | --- | --- | --- | --- |
| Local | `backend` service with InfluxDB in root `compose.yaml` | This repository | `.env`, not committed | Evidence |
| CI/release | backend quality gate and backend OCI image | `.github/workflows/ci.yml`, `release.yml` | GitHub-managed release credentials | Evidence |
| Cluster | backend image deployment, ingress, model and database configuration | Platform/GitOps repository | Platform secret store | Assumption: repository unavailable |

No deployment topology or image is added. The model endpoint configuration stays server-side; neither dashboard JavaScript, frontend, SimHub, nor images gain model or database credentials.

### 4.5 Dynamic views

**4.5.1 Initial selection and successful analysis (AC-R2-002, 003, 005–008)**

```mermaid
sequenceDiagram
    participant P as Dashboard page
    participant W as Health widget orchestrator
    participant C as InsightsController
    participant S as VehicleInsightsService
    participant Q as Vehicle-scoped query
    participant D as InfluxDB
    participant M as Model endpoint
    P->>W: initial selected vehicle V
    W->>W: Increment generation and render analysing for V
    W->>C: GET health for V
    C->>S: analyse V
    S->>Q: read telemetry for V only
    Q->>D: query tagged vehicle_id V
    D-->>Q: stored telemetry for V
    Q-->>S: evidence and sufficiency
    S->>M: advisory analysis grounded in evidence
    M-->>S: structured candidate
    S-->>C: assessment response with vehicleId V
    C-->>W: 200 assessment
    W->>W: verify generation and V still selected
    W-->>P: render assessment and informational notice
```

**4.5.2 Selection race and stale-response protection (AC-R2-004, 006, 012; EC-R2-002)**

```mermaid
sequenceDiagram
    participant U as User
    participant W as Health widget
    participant A as Request for vehicle A
    participant B as Request for vehicle B
    U->>W: select A
    W->>W: Set generation 1 and render analysing A
    W->>A: start request A
    U->>W: select B
    W->>W: Set generation 2, abort A if possible, render analysing B
    W->>B: start request B
    B-->>W: result B, generation 2
    W-->>U: render only result B
    A-->>W: late result A, generation 1
    W->>W: Discard because generation or vehicle does not match
```

**4.5.3 Insufficient, limited, unavailable, and timeout outcomes (AC-R2-009–011; EC-R2-003–005, 008)**

```mermaid
sequenceDiagram
    participant W as Health widget
    participant C as Health endpoint
    participant S as Analysis service
    W->>C: request selected vehicle V
    C->>S: analyse V
    alt no usable telemetry
        S-->>C: insufficient-data response, no recommendations
        C-->>W: 200 insufficient_data
        W-->>W: render insufficient data
    else partial telemetry
        S-->>C: limited response with findings and unavailable conclusions
        C-->>W: 200 limited
        W-->>W: render limited state
    else read, model, validation, or timeout failure
        S-->>C: unavailable result without internal detail
        C-->>W: unavailable response
        W-->>W: Render unavailable without blocking page controls
    end
```

## 5. Interface contracts

### 5.1 Dashboard health-analysis API

| Interface | Provider → consumer | Protocol / format | Version | Auth | Errors / retry | Owner | Status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Vehicle health analysis | `InsightsController` → dashboard page | `GET /api/v1/insights/{vehicleId}/health`, JSON | Existing `/api/v1`; response evolution required | Existing dashboard access model; no new browser credential | Browser does not auto-retry. Superseded request is aborted/discarded. Timeout policy is DG-R2-004. | Backend | Proposed; DG-R2-001/002/003/004 |
| Stored telemetry query | `TelemetryQueryService`/tools → InfluxDB | Existing InfluxDB query; `vehicle_id` filter | Existing schema | Server-side InfluxDB credential only | Read failure maps to `unavailable`, never an assessment | Backend | Existing transport; changed isolation verification |
| Advisory model call | `VehicleInsightsService` → model endpoint | Existing Spring AI/OpenAI-compatible call | Existing provider configuration | Server-side model credential only | Provider/model/validation failure maps to `unavailable` | Backend | Existing transport; changed output validation |

The proposed response shape is deliberately a gate, not an accepted wire-contract change:

```json
{
  "vehicleId": "bmw_m140i",
  "outcome": "assessment | limited | insufficient_data | unavailable",
  "assessment": {
    "overallStatus": "<DG-R2-003 vocabulary>",
    "findings": [{"text": "...", "evidence": ["..."]}],
    "recommendations": [{"priority": "<DG-R2-003 scale>", "text": "..."}],
    "unavailableConclusions": ["..."]
  },
  "message": "safe user-visible state message"
}
```

`vehicleId` and `outcome` are mandatory. `assessment` is absent for `insufficient_data` and `unavailable`; recommendations are absent for `insufficient_data`. Exact labels, minimum evidence, data window, timeout/status code, and model-output schema are not selected until the listed gates close. The frontend must treat an absent/unknown outcome or an invalid response as unavailable.

The widget owns only page-local state. On a real selection change (including clearing the selection), invalidate the prior generation and clear its result before rendering; no selection means no request. Check generation and current selection on every completion, including failures and deadlines, so A → B → A also rejects the first A. Reject a mismatched response ID as unavailable for the current request, never as an assessment. A client deadline settles the active generation once and ignores later completion; abort is best effort, not evidence that server work stopped. Use `Cache-Control: no-store` for assessment responses; do not log assessment bodies. Render widget content as text, not HTML or Markdown.

### 5.2 Non-contract boundaries

- `GET /api/v1/telemetry/health` is backend service health and is never called or labelled by this widget.
- The existing free-form chat API remains independent; a chat question about health neither replaces nor mutates the dedicated widget.
- No new frontend-to-backend ingestion API is introduced. DG-R1-005 remains open and untouched.

## 6. Quality attributes and failure behaviour

| NFR / EC | Tactic | Element | Planned verification |
| --- | --- | --- | --- |
| NFR-R2-001, FR-R2-013, AC-R2-013 | Dedicated wording and informational notice; prohibit diagnosis/safety language in result mapping | Widget and response validator | Rendering test and Proxy PO wording review |
| NFR-R2-002, FR-R2-005, AC-R2-005 | Apply vehicle filter at data query boundary; include returned vehicle ID; reject ungrounded/malformed response | Query service, response validator | Two-vehicle schema-conformant mock test and SimHub-sourced check |
| FR-R2-003/004/006/012, AC-R2-003/004/006/012, EC-R2-002 | Generation token plus current selected-ID equality check; abort is optimization only | Browser orchestrator | Script/browser test with reverse completion order |
| FR-R2-009/010, AC-R2-009/010 | Classify telemetry before analysis using approved rules; no recommendation in insufficient state | Analysis service | Unit/rendering tests once DG-R2-002 closes |
| FR-R2-011, NFR-R2-005/007, AC-R2-011, EC-R2-003–005 | Map read/provider/timeout/validation faults to safe unavailable state; preserve independent dashboard controls | Controller/service/widget | Fault injection and page regression test |
| EC-R2-001 | Suppress request where no vehicle is selectable; render no-vehicle state | Browser orchestrator | Empty vehicle-list test |
| EC-R2-006 | Favourable outcome only after sufficient, vehicle-scoped evidence | Service and response validator | Positive test with sufficient schema-conformant evidence |
| EC-R2-007, FR-R2-014 | Separate widget state and request path from chat and other insights | Dashboard page | Regression tests for chat/actions/selector/telemetry while widget is busy or failed |
| EC-R2-008, DG-R2-004 | Use a bounded server/client timeout only after policy approval; before then show analysing without blocking controls | API/client | Timeout boundary and load test after decision |
| NFR-R2-003/004/006 | No acquisition/schema/ingestion change and no assessment storage/cache; evidence uses accepted sources | Change review and tests | Diff review; SimHub-through-frontend procedure; schema-conformant in-code mocks |

**Operational proposal (DG-R2-004):** Keep health work behind a dedicated concurrency limit with no unbounded queue. Apply a backend deadline to reads and model work, aligned inside the client and verified platform deadlines; release capacity when the work actually ends. Reject excess work as unavailable, with no automatic retry. Reserve capacity for telemetry and user-driven chat; a shared provider outage can still prevent chat answers but must not disable its UI or telemetry. Track duration, outcomes, timeouts, rejected work and provider usage with low-cardinality metrics; exclude vehicle identifiers, telemetry and model payloads. Confirm budgets and provider cancellation behaviour under concurrent selections before rollout.

## 7. Architecture decision records

### ADR-req-2-001 — Typed vehicle-bound health result rather than free-form endpoint text

- **Status:** Proposed · **Gate:** DG-R2-001, DG-R2-003
- **Context:** The existing endpoint produces free text, which cannot reliably distinguish assessment, limited, insufficient-data, unavailable, vehicle identity, or recommendation priority.
- **Options:** 1. Keep raw Markdown/text and parse it in browser code — minimal endpoint change but ambiguous and unsafe on malformed output; 2. Return a typed JSON result owned by the backend — explicit state and validation but requires contract evolution; 3. Have the browser infer state from HTTP/text — duplicates business logic and cannot prove evidence boundaries.
- **Decision:** Pending DG-R2-001 and DG-R2-003. Recommend option 2 with mandatory `vehicleId` and `outcome`, and an allowlisted result mapper.
- **Consequences:** The controller and service tests become contract tests; dashboard rendering becomes deterministic. Existing raw-text callers require compatibility review or endpoint versioning before implementation.

### ADR-req-2-002 — Browser generation guard for selected-vehicle race safety

- **Status:** Proposed · **Gate:** none
- **Context:** Aborting a `fetch` cannot guarantee that an already-completing response will not run its completion handler. The page must never display A's result while B is selected.
- **Options:** 1. Rely only on `AbortController` — lower code volume but insufficient ordering guarantee; 2. Compare a monotonically increasing request generation and vehicle ID before every state update — deterministic and local; 3. Serialize all requests — prevents races but delays new selections and wastes user time.
- **Decision:** Recommend option 2; optionally abort prior requests as an efficiency optimization.
- **Consequences:** Every completion path, including error and timeout, must carry the captured generation/vehicle ID and be ignored when superseded. Tests must complete requests out of order.

### ADR-req-2-003 — Classify evidence before model invocation

- **Status:** Proposed · **Gate:** DG-R2-002
- **Context:** A model must not manufacture reassurance/recommendations from empty or inadequate telemetry.
- **Options:** 1. Always call the model and request caveats — model behaviour is non-deterministic; 2. Deterministically classify no usable data and insufficient/partial evidence before model invocation — safe and testable; 3. Return all raw telemetry to browser for classification — exposes storage/query semantics and duplicates backend policy.
- **Decision:** Pending the business definition in DG-R2-002. Recommend option 2.
- **Consequences:** The final policy must specify required signals, window, age, and the distinction between insufficient and limited. No acceptance test may encode invented thresholds before approval.

### ADR-req-2-004 — Bounded automatic analysis without assessment caching

- **Status:** Proposed · **Gate:** DG-R2-004
- **Context:** Automatic requests on page load and selection change can increase model cost/latency. The requirement explicitly excludes caching and requires a usable dashboard during a long request.
- **Options:** 1. Unbounded request per event — simple but resource risk; 2. Approved timeout plus client request cancellation/supersession and server concurrency/rate policy — bounded but needs product policy; 3. Cache prior assessment — conflicts with NFR-R2-004.
- **Decision:** Pending DG-R2-004. Recommend option 2; no cache is introduced.
- **Consequences:** The policy must set a timeout, repeated-selection/concurrency behavior, and observability/cost limits. A timeout maps to unavailable and never blocks the rest of the page.

## 8. Traceability matrix

| Requirement ID | Architecture element(s) | ADR | Planned verification | Candidate Story |
| --- | --- | --- | --- | --- |
| FR-R2-001, AC-R2-001 | Widget markup and retained non-health Quick Insights | — | Template/rendering and served-page test | R2-S01 |
| FR-R2-002, AC-R2-002 | Dedicated widget markup | — | Template/rendering and served-page test | R2-S01 |
| FR-R2-003, AC-R2-003 | Initial-load orchestrator | ADR-req-2-002 | Script/browser initial-load test | R2-S02 |
| FR-R2-004, AC-R2-004 | Selection-change orchestrator | ADR-req-2-002 | Script/browser selection test | R2-S02 |
| FR-R2-005, AC-R2-005 | Vehicle-scoped query and mandatory response vehicle ID | ADR-req-2-001, ADR-req-2-003 | Two-vehicle mock and SimHub-sourced evidence | R2-S03 |
| FR-R2-006, AC-R2-006 | Analysing state and guarded renderer | ADR-req-2-002 | Loading-state test | R2-S02 |
| FR-R2-007, AC-R2-007 | Typed assessment fields and renderer | ADR-req-2-001 | Successful-result rendering test | R2-S03 |
| FR-R2-008, AC-R2-008 | Priority field and display | ADR-req-2-001 | Multi-priority rendering test | R2-S03 |
| FR-R2-009, AC-R2-009 | Insufficient-data classifier/result | ADR-req-2-003 | Backend and rendering no-data tests | R2-S04 |
| FR-R2-010, AC-R2-010 | Limited classifier/result | ADR-req-2-003 | Partial-data backend/rendering tests | R2-S04 |
| FR-R2-011, AC-R2-011 | Safe unavailable mapper and independent page controls | ADR-req-2-001, ADR-req-2-004 | Model/read/validation fault injection | R2-S04 |
| FR-R2-012, AC-R2-012 | Generation and vehicle-ID guard | ADR-req-2-002 | Out-of-order completion test | R2-S02 |
| FR-R2-013, AC-R2-013 | Widget vocabulary and notice; service-health exclusion | ADR-req-2-001 | Rendering test and wording review | R2-S01 |
| FR-R2-014 | Independent dashboard controls | ADR-req-2-002 | Chat/actions/telemetry regression test | R2-S01, R2-S04 |
| NFR-R2-001 | Safe vocabulary, notice, output validation | ADR-req-2-001 | Wording review and negative-content tests | R2-S01, R2-S03 |
| NFR-R2-002 | Scoped evidence and safe result mapping | ADR-req-2-001, ADR-req-2-003 | Isolation/empty/failure tests | R2-S03, R2-S04 |
| NFR-R2-003 | Existing stored-data path only | — | Diff/architecture review | R2-S03 |
| NFR-R2-004 | No persistence/cache/trend component | ADR-req-2-004 | Code/repository review | R2-S03 |
| NFR-R2-005 | Sanitized unavailable mapping | ADR-req-2-001 | Exception-leak negative test | R2-S04 |
| NFR-R2-006 | Schema-conformant mocks and SimHub-through-frontend evidence | — | Repeatable procedure and evidence record | R2-S05 |
| NFR-R2-007 | Isolated optional model call | ADR-req-2-004 | AI-outage fault-injection test | R2-S04 |
| EC-R2-001 | No-selection widget state | ADR-req-2-002 | Empty-selector test | R2-S02 |
| EC-R2-002 | Supersession guard | ADR-req-2-002 | Reverse-order completion test | R2-S02 |
| EC-R2-003 | Unavailable mapper | ADR-req-2-001, ADR-req-2-004 | Provider error and timeout injection | R2-S04 |
| EC-R2-004 | Telemetry read error mapping | ADR-req-2-003 | Read fault differs from an empty successful read | R2-S04 |
| EC-R2-005 | Result validator | ADR-req-2-001 | Empty, malformed or unsupported model output renders unavailable | R2-S04 |
| EC-R2-006 | Sufficient-data assessment path | ADR-req-2-003 | Sufficient evidence test | R2-S03 |
| EC-R2-007 | Separate chat and widget state | — | Chat regression test | R2-S01 |
| EC-R2-008 | Timeout/load policy | ADR-req-2-004 | Policy-bound timeout/load test | R2-S04 |
| DG-R2-001 | Section 5.1 typed contract | ADR-req-2-001 | Architect/PO contract approval | R2-S03, R2-S04 blocker |
| DG-R2-002 | Sufficiency classifier | ADR-req-2-003 | PO-approved boundary test matrix | R2-S04 blocker |
| DG-R2-003 | Result vocabulary and notice | ADR-req-2-001 | UX/PO wording approval | R2-S01, R2-S03 blocker |
| DG-R2-004 | Timeout and load policy | ADR-req-2-004 | Architecture/business approval and load test | R2-S04 blocker |
| DG-R1-005 | Existing synchronization boundary | — | Architecture review; no interface change | Dependency |

Coverage: 47/47 inventory IDs have an architecture element or an explicit gate disposition. Verification is planned, not executed.

## 9. Delivery impact

| Repository / module | Change | Order | Depends on |
| --- | --- | --- | --- |
| `backend/src/main/resources/templates/dashboard.html` | Replace manual Health Check action with widget; add stateful, guarded orchestration | 1 | DG-R2-003 final wording |
| `backend/src/main/java/com/vlogger/controller` | Evolve health endpoint to typed safe result | 2 | DG-R2-001 |
| `backend/src/main/java/com/vlogger/service` and AI tools | Scoped evidence, sufficiency classification, output validation, safe failure mapping | 2 | DG-R2-001, DG-R2-002, DG-R2-004 |
| `backend/src/test` | Contract, isolation, state, race, fault-injection, and page tests | Alongside each change | Approved contract and test data constraints |
| `backend/test` and evidence documentation | SimHub-through-frontend verification procedure and executed evidence | Last | R2-S01–S04 |
| `frontend/`, `simhub/`, schema, Compose | No feature change | None | N/A |
| Platform/GitOps | Preview the versioned backend artifact and exercise the story-specific platform checks through `software-factory/verify`; no topology change proposed | Before backend story completion | Platform agents; confirm ingress deadlines, access controls, and model/data connectivity against actual configuration |

**Feedback for 2b (Scrum Master / Jira batch):** Preserve the proposed R2-S01 through R2-S05 split. Do not accept R2-S03 or R2-S04 until DG-R2-001 is approved; do not accept the state-boundary criteria until DG-R2-002 is approved; do not accept final labels/priorities until DG-R2-003 is approved; and do not close long-running behavior without DG-R2-004. R2-S05 evidence must distinguish executed SimHub-through-frontend checks from in-code schema-conformant mock tests.

**Feedback for the Proxy PO:** The Req-2 approval record still asks for a manually ticked Proxy PO checkbox, while the canonical skill and repository plan say the merged default-branch commit is approval. Reconcile this workflow/documentation inconsistency using PR approver and merge-date evidence; do not fabricate or backfill an approver in the requirement. DG-R2-002 and DG-R2-003 need business/UX decisions before their acceptance tests can be objectively verified.

## 10. Security, safety and risks

- **Trust boundaries (STRIDE):** Browser → backend: a client-controlled selected vehicle ID can attempt cross-vehicle access; apply existing authorization expectations and bind every query/result to the requested authorized vehicle. Backend → InfluxDB: query construction must parameterize/filter vehicle identity and avoid cross-vehicle aggregation. Backend → model: telemetry-derived context and model output are untrusted for presentation; minimize context to selected vehicle and validate/allowlist output before display.
- **Secrets:** InfluxDB and model credentials stay server-side in the existing backend runtime configuration. No credential is added to dashboard JavaScript, Flutter, container images, or SimHub. SimHub remains isolated and does not publish telemetry to the backend.
- **Safety statement:** The feature is informational telemetry analysis only. It is not a diagnosis, safety instruction, roadside/emergency instruction, or roadworthiness guarantee. No ISO 26262 compliance or ASIL is claimed.

| Risk | Likelihood | Impact | Mitigation |
| --- | --- | --- | --- |
| Late response is displayed for a different vehicle | Medium | High | Generation and selected-ID guard; reverse-order test |
| Model invents conclusions or emits malformed structure | Medium | High | Deterministic evidence classification; typed validator; unavailable fallback |
| Empty/partial data is presented as healthy | Medium | High | DG-R2-002 policy; insufficient/limited outcomes; negative tests |
| Automatic requests increase latency/cost | Medium | Medium | DG-R2-004 timeout/concurrency policy; cancellation/supersession; no cache |
| Internal error or telemetry detail leaks to user | Medium | Medium | Sanitized messages; do not render exception text; failure tests |
| Service health is mistaken for vehicle health | Low | High | Dedicated wording; never use `/api/v1/telemetry/health`; wording tests |
| Cross-vehicle data exposure | Low | High | Vehicle ID at query boundary; two-vehicle isolation tests; authorization review |
| Existing dashboard functions regress during analysis | Medium | Medium | Isolated widget state and regression tests |

## 11. Open questions

**Assumptions (A-R2-001 through A-R2-006):** The existing backend dashboard at `/` is the only UI in scope; widget placement is a UX decision. Telemetry-read failure is unavailable and internal errors remain private. Re-selecting the current vehicle is not a change; a switch back to an earlier vehicle starts a new analysis. Priority vocabulary remains open. Evidence uses the current frontend upload path until DG-R1-005 is resolved.

1. What exact telemetry signals, minimum observations/window, and maximum age define usable, sufficient, and incomplete data? — **Business Owner + Proxy PO**, required before R2-S04 acceptance (DG-R2-002).
2. What overall status labels, priority levels, and exact informational notice wording are approved? — **Proxy PO + UX owner**, required before R2-S01/R2-S03 acceptance (DG-R2-003).
3. What deadline, concurrency/rate limits, and repeat-selection handling meet the agreed product cost and latency constraints? — **Architect** proposes the technical policy; **Business Owner** confirms acceptable product trade-offs before R2-S04 acceptance (DG-R2-004).
4. Is the existing `/api/v1/insights/{vehicleId}/health` response consumed externally, such that typed evolution requires a versioned endpoint or compatibility adapter? — **Backend owner**, required before ADR-req-2-001 acceptance.
5. What authorization rule proves a dashboard caller may request the selected vehicle, if dashboard access becomes multi-user? — **Security/backend owner**, required before production exposure beyond the current access model.
6. What PR approver and merge evidence should replace the stale manual specification approval checkbox workflow? — **Process owner / Proxy PO**, needed before workflow documentation is corrected.

## 12. Approval record

- [x] Architect approves this solution architecture for decomposition and delivery
- Architect: Peter Butkovic · Date: 2026-12-07
- [x] Business Owner acknowledges the architecture and delivery impact
- Business Owner: Ramon Wartala · Date: 2026-12-07
- [x] Proxy PO accepts the specification feedback in section 9
- Proxy PO: Pavol Jesensky · Date: 2026-12-07
