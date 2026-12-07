---
name: po-spec-to-jira-work-items
description: Convert an approved VLogger feature specification into a full, sized, traceable Jira Feature and Story batch, then create it only after approval.
---

# VLogger: Specification to Jira work items

Use this skill when acting as Proxy Product Owner or Scrum Master to decompose an approved specification.

1. Read [the canonical procedure](../../../agents/skills/po-spec-to-jira-work-items.md), the approved specification, `AI_CONTEXT.md`, `AGENTS.md`, and current SDD records.
2. In draft mode, add a `### Jira work items` subsection to the requirement section in `docs/requirements/`: a batch table (`ID | Type | Summary | Points | Priority | Delivery status | Dependencies / blockers`) with one Feature and independently reviewable Stories, each with a `To Do`/`In Progress`/`Done` Delivery status backed by repository evidence, complete descriptions, acceptance criteria, traceability, dependencies, verification evidence, story-point estimate, priority, and proposed labels.
3. Keep Jira configuration values as runtime placeholders until read-only schema discovery confirms issue types, field IDs, hierarchy, labels, and workflow transitions.
4. Stop for Proxy Product Owner approval of the complete batch. Never create or transition Jira issues before that approval.
5. Jira is the only tracker: requirement issue ← Feature (issue link) ← Stories (`parent`). In approved execution mode only (normally the `sync` job in `requirement-to-jira.yml` after merge), re-check duplicates and metadata; create the requirement, the Feature, then Stories; apply each Delivery status; read every item back; record issue keys, URLs, hierarchy, fields, and verification outcome.

## Mandatory invariants (full text in the canonical procedure, JI-1 to JI-6)

- JI-1 Jira is the only tracker.
- JI-2 The batch table is the contract: exactly one Feature row plus one Story row per Story; the planned items equal the table exactly or the plan is rejected.
- JI-3 Requirement ← Feature (issue link) ← Stories (`parent`); nothing else.
- JI-4 Every row has an evidence-based Delivery status: `To Do`, `In Progress`, or `Done`.
- JI-5 Status moves forward only using exact status transitions, never Jira categories that group `In Progress`, `Quality Gate` and `Ready for Release`. A newly created issue in a verification status fails sync. A `Ready for Release` issue can be dispatched for recovery implementation, but implementation/CI never move it backward; no permitted transition fails the run.
- JI-6 Re-runs are idempotent and never edit, delete, or re-parent existing items.

Do not bypass these by hand-creating or transitioning issues; fix the batch table instead.

## Required output

- A complete greenfield delivery backlog, not implementation tasks disguised as stories.
- A schema-safe creation manifest and credential-safe read-only/create/verify commands.
- Explicit blockers for unapproved Android target, CAN transport/profile, retention, and synchronization decisions.

## Example prompt

`/po-spec-to-jira-work-items Draft the complete Jira Feature and Story batch for the approved requirement section <requirement> in docs/requirements/. Do not contact or create anything in Jira.`