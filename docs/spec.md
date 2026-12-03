# Production System Specification

**Status:** Approved repository-structure baseline; interface implementation is pending design gates.

## Objective

Establish the production repository boundaries for the telemetry flow: isolated SimHub CAN simulators or a physical vehicle feed the Android frontend; the frontend acquires, displays, and persists readings locally; it synchronizes retained telemetry to the backend; the backend processes the data and serves the web dashboard.

## Product intake traceability

Business requirements are translated into approved, testable feature specifications before delivery work is decomposed in Jira. The canonical procedures are `agents/skills/po-business-requirement-to-spec.md` and `agents/skills/po-spec-to-jira-work-items.md`; current requirement artifacts are versioned under `docs/requirements/`. Jira work items must trace to approved specification IDs and must not treat unapproved transport, Android-target, CAN-profile, synchronization, or safety decisions as implemented facts.

## Functional requirements

| ID | Requirement |
| --- | --- |
| FR-PROD-001 | Each Lada and BMW simulator SHALL emit traffic only to its configured isolated CAN bus or endpoint and SHALL have no backend credential or backend publishing path. |
| FR-PROD-002 | The frontend SHALL remain the owner of acquisition, decoding, display, local persistence, and synchronization. |
| FR-PROD-003 | The frontend SHALL retain acquisition, display, and local recording when backend, model, or network connectivity is unavailable. |
| FR-PROD-004 | The backend SHALL retain dashboard and telemetry access if AI insight generation is unavailable. |
| FR-PROD-005 | The repository SHALL expose `frontend/`, flat `backend/`, `simhub/`, `agents/`, and `docs/` as its canonical top-level module boundaries. |
| FR-PROD-006 | After an approved Jira-work-item documentation pull request is merged to the default branch, GitHub Actions SHALL synchronize the Feature and Stories of every fully approved requirement in `docs/requirements/` to Jira Cloud using environment-only credentials, verified hierarchy, dependencies, and read-back evidence. |

## Non-functional and safety requirements

| ID | Requirement |
| --- | --- |
| NFR-PROD-001 | A CAN profile SHALL version frame identifiers, layout, byte order, scaling, units, timing, unsupported-signal behavior, malformed-frame behavior, and source-loss behavior before implementation. |
| NFR-PROD-002 | Lada and BMW simulations SHALL run independently and concurrently without cross-talk. |
| NFR-PROD-003 | Synchronization SHALL be durable and idempotent after the frontend-to-backend contract is approved. |
| NFR-PROD-004 | Release evidence SHALL trace known CAN frames through frontend local storage and synchronization to dashboard data. |
| NFR-PROD-005 | No ISO 26262 or ASIL claim is made by this specification. Driver-distraction, stale-value, and misleading-data risks require assessment before an on-road release. |

## Acceptance criteria

- AC-PROD-001: No active build, test, Compose, ignore, or root documentation reference uses the former `vlogger_app/` or `backend/vlogger-backend/` module paths.
- AC-PROD-002: `simhub/lada-simulator/` and `simhub/bmw-simulator/` each declare an isolated CAN-only boundary and contain no backend configuration.
- AC-PROD-003: `./quality-gates.sh backend` resolves the flat `backend/` project and its Gradle wrapper.
- AC-PROD-004: Before CAN/frontend implementation begins, the Android target and CAN-to-Android bridge decision are recorded in `docs/plan.md` and approved.
- AC-PROD-005: A merged, approved requirement creates or reuses exactly the Feature and uniquely labeled Stories documented for it (any other requirement or draft is untouched), establishes supported hierarchy/dependency links, and verifies them through Jira read-back.

## Traceability

`docs/plan.md` defines the architecture for these requirements; `docs/tasks.md` lists the verification work. Product intake and derived feature specifications are maintained under `docs/requirements/`.