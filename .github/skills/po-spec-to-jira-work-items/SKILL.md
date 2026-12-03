---
name: po-spec-to-jira-work-items
description: Convert an approved VLogger feature specification into a full, sized, traceable Jira Feature and Story batch, then create it only after approval.
---

# VLogger: Specification to Jira work items

Use this skill when acting as Proxy Product Owner or Scrum Master to decompose an approved specification.

1. Read [the canonical procedure](../../../agents/skills/po-spec-to-jira-work-items.md), the approved specification, `AI_CONTEXT.md`, `AGENTS.md`, and current SDD records.
2. In draft mode, add a `### Jira work items` subsection to the requirement section in `docs/requirements/`: one Feature and independently reviewable Stories with complete descriptions, acceptance criteria, traceability, dependencies, verification evidence, story-point estimate, priority, and proposed labels.
3. Keep Jira configuration values as runtime placeholders until read-only schema discovery confirms issue types, field IDs, hierarchy, labels, and workflow transitions.
4. Stop for Proxy Product Owner approval of the complete batch. Never create or transition Jira issues before that approval.
5. In approved execution mode only, re-check duplicates and metadata; create the Feature then Stories; read every item back; record issue keys, URLs, hierarchy, fields, and verification outcome.

## Required output

- A complete greenfield delivery backlog, not implementation tasks disguised as stories.
- A schema-safe creation manifest and credential-safe read-only/create/verify commands.
- Explicit blockers for unapproved Android target, CAN transport/profile, retention, and synchronization decisions.

## Demo prompt

`/po-spec-to-jira-work-items Draft the complete Jira Feature and Story batch for the approved requirement section <requirement> in docs/requirements/. Do not contact or create anything in Jira.`