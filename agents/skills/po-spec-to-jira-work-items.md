---
name: po-spec-to-jira-work-items
description: Turn an approved VLogger feature specification into a sized, traceable Jira Feature and Stories, then create them only after approval.
trigger: When a Proxy Product Owner or Scrum Master asks to create, draft, split, or size Jira work from an approved specification.
version: 1.3
---

# Skill: PO Specification to Jira Work Items

## Purpose

Create Jira work items that preserve the approved specification as the delivery contract. Drafting is separate from creation: visible Jira changes require explicit Proxy Product Owner approval.

## Inputs

- An approved requirement section (business requirement and specification) in `docs/requirements/`.
- Jira project key and Jira REST credentials from the user environment (`JIRA_URL`, `JIRA_EMAIL`, `JIRA_TOKEN`). For Jira Cloud, use HTTPS Basic authentication with the email and API token. Never store or print credentials.

## Output contract

Add a `### Jira work items` subsection to the same requirement section in `docs/requirements/`. It is a reviewable batch, not a Jira export: it must contain a Feature and every required independently deliverable Story, along with a batch table (`ID | Type | Summary | Points | Priority | Delivery status | Dependencies / blockers`, one `Feature` row and one `Story` row per Story; the synchronization reads this table), summary, full description, priority, estimate, labels, links, parent relation, dependency order, blockers, traceability, acceptance criteria, and verification evidence. Proposed values remain explicitly proposed until Jira schema discovery confirms them.

## Jira backlog invariants (mandatory)

These rules apply to every agent, human, and script that drafts or creates Jira work from a requirement. They are enforced by `.github/scripts/sync_jira_work_items.py` (`backlog_items`, `validate_plan`, `validate_hierarchy`, `apply_status`). A change to one of them must change the skill and the script together.

- **JI-1 Single tracker.** Jira is the only tracker. The requirement, its Feature, and its Stories all live in Jira; no second tracker or shadow backlog exists.
- **JI-2 Batch table is the contract.** The `### Jira work items` batch table (`ID | Type | Summary | Points | Priority | Delivery status | Dependencies / blockers`) lists exactly one `Feature` row and one `Story` row per Story. The set of Features and Stories to create must equal the table exactly: nothing missing, nothing extra, no invented items. A plan that differs is rejected before any Jira write.
- **JI-3 Fixed hierarchy.** One requirement issue; the Feature is linked to it by an issue link; every Story has the Feature as its `parent`. The requirement and the Feature have no parent. A Story with another parent, or a Feature with no requirement link, rejects the plan.
- **JI-4 Evidence-based delivery status.** Every row has a `Delivery status` of exactly `To Do`, `In Progress`, or `Done`. Set it from repository evidence: `Done` only when nothing remains and the evidence is cited in the Story; `In Progress` when part is in code and the remainder is listed; `To Do` otherwise. Stories are the working element and always state what is done and what remains.
- **JI-5 Forward-only status.** The synchronization moves each issue forward to its documented status through permitted exact-status workflow transitions, never by Jira status category (which can group `In Progress`, `Quality Gate`, and `Ready for Release`). A newly created item in `Quality Gate` or `Ready for Release` is a Jira workflow configuration error and fails the run because those states require implementation and CI evidence. Existing items are never moved backward. A `Ready for Release` item may be dispatched for recovery implementation, but implementation/CI does not move its Jira status backward. It fails the run, rather than skipping, when no permitted transition exists.
- **JI-6 Idempotent and non-destructive.** Every item carries the label `jira-sync-<requirement>-<id>`. A re-run reuses existing items and creates only the missing ones; it never edits, deletes, or re-parents an existing item. Scope changes go back to the Proxy Product Owner as a revised specification.

## Discovery before drafting

1. Read the approved specification, `AI_CONTEXT.md`, `AGENTS.md`, current SDD records, and relevant source files.
2. Query Jira read-only to determine the project’s issue types, create metadata/required fields, workflows and transitions, hierarchy mechanism, permitted labels/components/fix versions, estimation field, priorities, and one or two comparable Feature and Story items. Use the backlog language.
3. Confirm the supported parent/child mechanism before drafting: Epic link, `parent`, or an issue link. Do not assume a field name or issue type.
4. Check for open duplicates by source Jira key, requirement ID, and comparable summary.

## Drafting procedure

1. Validate that every specification AC is testable. Return unresolved contradictions to the Proxy Product Owner instead of silently deciding them.
2. Create one Feature (or the project’s equivalent) for the customer capability. Create Stories only for independently reviewable, user-valuable increments. Include a release/readiness Story when the specification requires operational evidence.
3. Keep a Story deliverable in one focused merge request where practical. Split cross-module or approval-gated work into ordered stories; do not create placeholder technical tasks as stories. An architecture decision is a blocker or separately typed decision record, never a fabricated implementation Story.
4. For each item, include: a `Delivery status` line stating what is already in code (with file/test evidence) and what remains, objective, scope, exclusions, requirement/AC traceability, acceptance criteria, dependencies/blockers, verification evidence, confirmed repository references, proposed priority, estimate, labels, and ownership.
   - Acceptance criteria are the developer's `**Acceptance criteria**` list. Add a `**Platform acceptance criteria**` list only for
     behaviour that is specific to this Story and that the platform's end-to-end pipeline proves on a deployed preview (an endpoint
     answers, a value is returned, a page or route serves). The developer agents never read that list, and the pipeline ticks each
     platform item after a successful run.
   - Do not write the generic gates into either list: "deploys on Argo CD", "the preview is healthy", "the functional tests pass".
     They apply to every Story that changes the backend and belong to the Definition of Done in `AGENTS.md`; the pipeline records
     them on the ticket itself. A Story with no backend-observable behaviour has no platform list.
   - Never put a criterion that needs a device, a person or a design decision in either list: it is an open gate.
5. Mark unresolved Android target, CAN transport, CAN profile, and synchronization contract choices as blocked design-gate work. Never invent a selected protocol, OEM mapping, ASIL, or release claim.
6. Produce a sizing rationale, a creation-order table, a field-mapping manifest, complete Jira bodies using `templates/jira-work-item-draft-template.md`, and exact credential-safe discovery, duplicate-check, create, and verification commands.
7. Stop for explicit Proxy Product Owner approval. A draft-only request ends here.

## Creation and verification

After approval only:

1. Re-run duplicate and project-metadata checks.
2. Create the requirement issue, then the Feature (linked to it), then the Stories (children of the Feature) in dependency order. Normally the `sync` job in the GitHub workflow `requirement-to-jira.yml` does this after an approved requirements pull request merges, using repository secrets; manual creation is a fallback through Jira REST with `curl` and JSON constructed by `jq`.
3. Apply only confirmed issue types, fields, labels, and hierarchy relations. Do not silently omit a required relation or field.
4. Read every created item back and verify summary, type, description, labels, parent relation, requirement link, dependency links, and that status matches the `Delivery status` column. Report URLs and any manual follow-up.

## Rules

- Never bypass JI-1 to JI-6 by creating, re-parenting, or transitioning issues by hand; if the script rejects a plan, fix the batch table or the specification instead.
- Do not create tickets before approval.
- Do not put credentials, tokens, or personal data in repository files, Jira descriptions, logs, or commands.
- Do not claim that planned verification has executed.
- Keep the specification immutable from the delivery agent’s perspective; scope changes return to the Proxy Product Owner and specification review.

## Completion checklist

- [ ] JI-1 to JI-6 hold: batch table matches the planned items exactly, hierarchy is requirement ← Feature ← Stories, every Delivery status is evidence-based, and status moves are forward-only.
- [ ] Jira project schema and existing conventions were inspected.
- [ ] All Stories map to specification IDs and are independently verifiable.
- [ ] Each proposed field is identified as confirmed, optional, or unresolved.
- [ ] Blockers and dependencies are explicit.
- [ ] Full draft was approved before creation.
- [ ] Created items were read back and relations verified.