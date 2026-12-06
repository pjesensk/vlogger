# Repository Agent Guide

## Repository layout

- `frontend/` — Flutter Android client. It owns acquisition, display, local persistence, and synchronization.
- `backend/` — Spring Boot dashboard and analytics service plus local Compose support.
- `simhub/` — independently built vehicle CAN simulator projects. Simulators publish only to their configured isolated CAN endpoint; they never access backend services.
- `docs/` — current product requirements, architecture, interfaces, and delivery tasks.
- `agents/skills/` — reusable, tool-neutral engineering procedures. Copilot-discoverable mirrors live in `.github/skills/<name>/SKILL.md`; the Architect custom agent is `.github/agents/architect.agent.md`.

## Required workflow

1. Read `AI_CONTEXT.md`, relevant files, and `agents/skills/` before planning a change.
2. Update `docs/spec.md`, `docs/plan.md`, and `docs/tasks.md` for a production feature before implementation.
3. Obtain human approval for the plan before modifying source or build files.
4. Run `./quality-gates.sh` after implementation. Do not weaken gates to obtain a pass.

## Product intake and Jira work

- Use `agents/skills/po-business-requirement-to-spec.md` to turn a Jira business requirement into a testable specification; Proxy Product Owner approval is required before decomposition.
- Use `agents/skills/architect-feature-to-architecture.md` (step 2a) to turn an approved specification into `docs/architecture/<requirement-id>.md`: Mermaid views, interface contracts, ADRs, a traceability matrix, delivery impact, and risks. It never edits the specification or the Jira batch, and it stops for a named Architect approval. Session guide: `docs/architecture/README.md`.
- Use `agents/skills/po-spec-to-jira-work-items.md` to draft and, only after approval, create traceable Jira Feature and Story items.
- Jira is the only tracker, and these invariants are mandatory (full text: JI-1 to JI-6 in `agents/skills/po-spec-to-jira-work-items.md`):
  - The batch table is the contract. It has exactly one Feature row plus one Story row per Story, and planned items must equal it exactly.
  - The hierarchy is requirement ← Feature (issue link) ← Stories (`parent`).
  - Each Story has an evidence-based Delivery status (`To Do`, `In Progress`, `Done`).
  - Status moves forward only and never backward.
  - Re-runs are idempotent and never edit, delete, or re-parent existing items.
  - Never bypass them by creating or transitioning Jira issues by hand.
- Product requirements live as `## ` sections in Markdown files directly under `docs/requirements/` (no per-requirement folders; automation discovers them generically); the workflow guide is `docs/agentic-sdlc.md`.

## Definition of Done

A Story is done when all of these hold:

1. Every developer acceptance criterion is implemented with a test that fails if the behaviour is removed, and `./quality-gates.sh`
   passes for each changed component (the Developer agent and `ci.yml` check this).
2. For a Story that changes the backend, the GitOps pipeline reports `software-factory/verify` as `success` on the pull request
   head: the devops agent's deployment change is deployed on Argo CD as a preview and is healthy, and the functional tests
   written by the tests agent pass against it. The Developer agent neither writes the deployment nor the functional tests; the
   platform's agents do. A Story without backend behaviour needs no preview.
3. The pull request is merged. Jira follows by itself: Quality Gate, Ready for Release (CI and the verification passed), Done.

The pipeline records criterion 2 on the Jira ticket as platform acceptance criteria. Only behaviour specific to a Story is written
into its `**Platform acceptance criteria**` list when it is drafted.

## Safety and interface rules

- Do not claim OEM frame mappings, ISO 26262 compliance, or an ASIL without supporting evidence and an approved assessment.
- CAN transport, Android target, and frontend-to-backend synchronization contracts require explicit review before implementation.
- Simulator containers must not contain backend credentials or publish telemetry directly to the backend.
- The frontend must continue capture, display, and local storage when synchronization, backend, or model services are unavailable.