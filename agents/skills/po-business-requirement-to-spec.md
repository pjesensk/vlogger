---
name: po-business-requirement-to-spec
description: Translate a Jira business requirement into an approved, testable VLogger feature specification.
trigger: When a Proxy Product Owner asks to turn a Jira requirement, feature request, or business need into a specification.
version: 1.1
---

# Skill: PO Business Requirement to Specification

## Purpose

Create a product specification that is a reviewable contract between the Proxy Product Owner and delivery roles. The specification describes **what** must be delivered and how it will be accepted; it does not select an unapproved technical design.

## Inputs

- Jira key and URL, or a pasted business requirement.
- Relevant repository context and existing requirements.
- Product Owner answers for unresolved business decisions.

## Output contract

Add one `## <Requirement ID> — <title>` section to the flat register `docs/requirements/requirements.md` (or another Markdown file directly in `docs/requirements/`). Do not create a folder or file per requirement and do not assume any particular requirement exists. The section holds, as `###` subsections, the immutable `Business requirement` input and the `Specification`. The specification must include scope, exclusions, stakeholders, requirements, measurable acceptance criteria, state/failure behavior, data boundaries, verification evidence, decision gates, assumptions, limitations, and a dated approval record. It is not a technical design or an authorization to create Jira items.

## Required discovery

Before drafting, read `AI_CONTEXT.md`, `AGENTS.md`, `docs/spec.md`, `docs/plan.md`, `docs/tasks.md`, and applicable skills. Inspect existing implementation only to ground statements in evidence.

Record the source requirement verbatim or link to its immutable Jira key. Identify duplicate or conflicting requirements before creating a new specification.

## Procedure

1. **Extract the business contract.** Identify the owner, users, desired outcome, in-scope capabilities, supplied acceptance criteria, constraints, dependencies, assumptions, exclusions, required evidence, and release decision.
2. **Resolve gaps one at a time.** Ask one question at a time and recommend a safe default. Do not ask questions answerable from repository evidence.
3. **Protect approved boundaries.** Do not claim OEM mappings, ISO 26262 compliance, an ASIL, a supported Android surface, a CAN transport, or a synchronization contract unless approved evidence exists. Record unresolved items as design gates, blockers, or limitations.
4. **Write the specification.** Start from `templates/po-feature-spec-template.md`. Assign stable, unique IDs to functional requirements (`FR-...`), non-functional requirements (`NFR-...`), acceptance criteria (`AC-...`), edge cases (`EC-...`), and design gates (`DG-...`). Every acceptance criterion must have a clear precondition, action, observable result, owner, and planned evidence.
5. **Define boundaries and behavior.** State user-visible lifecycle states; what is retained locally; what is explicitly optional; behavior for stale, invalid, incomplete, unavailable, and recovered data; and what must never occur. Do not invent telemetry cadence, retention duration, supported device, or protocol values: use a gate where the business has not decided.
6. **Establish traceability.** Map each source acceptance criterion to specification IDs. Map every FR/NFR to planned verification evidence and a responsible delivery role. Do not mark planned or unexecuted evidence as passed.
7. **Review for product completeness.** Check empty states, invalid/incomplete input, temporary dependency loss, restart/recovery, user feedback, retention, deployment instructions, privacy/security ownership, known limitations, and operational ownership.
8. **Present a draft and stop.** Show the full specification, a coverage summary, decision log, and open questions. The Proxy Product Owner must explicitly approve it before it is marked Approved or passed to Jira work-item decomposition.

## VLogger safeguards

- Frontend acquisition, display, and local persistence must remain usable if synchronization, backend, network, or model services are unavailable.
- SimHub publishes only to its isolated configured CAN endpoint. It has no backend credentials and never sends telemetry directly to the backend.
- CAN transport, Android target, and frontend-to-backend synchronization are explicit design gates. A product requirement may require them without selecting an implementation.
- State whether telemetry values are current, unavailable, invalid, incomplete, or stale; never represent unavailable data as current.

## Output

Save the specification as the `### Specification` subsection of the requirement section in `docs/requirements/`; the `## ` heading is the requirement identity used by the Jira synchronization. Update the current production SDD records when the requirement changes production scope. Hand the approved specification to `po-spec-to-jira-work-items`.

## Completion checklist

- [ ] Source requirement and owner are recorded.
- [ ] User stories, scope, exclusions, assumptions, dependencies, and limitations are explicit.
- [ ] FR, NFR, AC, and edge-case IDs are unique and traceable.
- [ ] Every AC is measurable and has planned evidence.
- [ ] Lifecycle states, data boundaries, recovery behavior, and prohibited misleading behavior are explicit.
- [ ] Unapproved interfaces and safety claims are recorded as gates, not invented designs.
- [ ] Proxy Product Owner approval is recorded before Jira work-item creation.