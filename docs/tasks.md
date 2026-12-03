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
- [ ] T-PROD-104: Implement independent simulator containers and profile tests — Verifies: FR-PROD-001, NFR-PROD-002.
- [ ] T-PROD-105: Replace frontend runtime simulation with approved external CAN source adapter while retaining test doubles — Verifies: FR-PROD-002, FR-PROD-003.
- [ ] T-PROD-106: Approve and implement the durable frontend-to-backend synchronization contract — Verifies: FR-PROD-003, NFR-PROD-003.
- [ ] T-PROD-107: Run traced CAN-to-dashboard, safety, security, and release-provenance acceptance evidence — Verifies: FR-PROD-004, NFR-PROD-004, NFR-PROD-005.

## Product intake and work decomposition

- [x] T-PROC-001: Establish reusable Proxy Product Owner procedures for Jira business requirement to specification and approved specification to Jira work-item drafting — Verifies: product requirement traceability process.
- [x] T-PROC-002: Record the first requirement input, derived draft specification, and Jira Feature/Story draft in the flat `docs/requirements/requirements.md` register — Verifies: T-PROC-001.
- [ ] T-PROC-003: Obtain Proxy Product Owner approval for each requirement section in `docs/requirements/` and its Jira batch before live Jira creation — Verifies: requirement approval gate.
- [x] T-PROC-004: Add PR validation and merged-PR Jira synchronization automation with credential isolation, AWS Strands document-to-plan generation, schema validation, idempotency labels, hierarchy/dependency creation, and read-back verification — Verifies: FR-PROD-006, AC-PROD-005.