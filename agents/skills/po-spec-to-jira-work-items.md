---
name: po-spec-to-jira-work-items
description: Turn an approved VLogger feature specification into a sized, traceable Jira Feature and Stories, then create them only after approval.
trigger: When a Proxy Product Owner or Scrum Master asks to create, draft, split, or size Jira work from an approved specification.
version: 1.1
---

# Skill: PO Specification to Jira Work Items

## Purpose

Create Jira work items that preserve the approved specification as the delivery contract. Drafting is separate from creation: visible Jira changes require explicit Proxy Product Owner approval.

## Inputs

- An approved requirement section (business requirement and specification) in `docs/requirements/`.
- Jira project key and Jira REST credentials from the user environment (`JIRA_URL`, `JIRA_EMAIL`, `JIRA_TOKEN`). For Jira Cloud, use HTTPS Basic authentication with the email and API token. Never store or print credentials.

## Output contract

Add a `### Jira work items` subsection to the same requirement section in `docs/requirements/`. It is a reviewable batch, not a Jira export: it must contain a Feature and every required independently deliverable Story, along with summary, full description, priority, estimate, labels, links, parent relation, dependency order, blockers, traceability, acceptance criteria, and verification evidence. Proposed values remain explicitly proposed until Jira schema discovery confirms them.

## Discovery before drafting

1. Read the approved specification, `AI_CONTEXT.md`, `AGENTS.md`, current SDD records, and relevant source files.
2. Query Jira read-only to determine the project’s issue types, create metadata/required fields, workflows and transitions, hierarchy mechanism, permitted labels/components/fix versions, estimation field, priorities, and one or two comparable Feature and Story items. Use the backlog language.
3. Confirm the supported parent/child mechanism before drafting: Epic link, `parent`, or an issue link. Do not assume a field name or issue type.
4. Check for open duplicates by source Jira key, requirement ID, and comparable summary.

## Drafting procedure

1. Validate that every specification AC is testable. Return unresolved contradictions to the Proxy Product Owner instead of silently deciding them.
2. Create one Feature (or the project’s equivalent) for the customer capability. Create Stories only for independently reviewable, user-valuable increments. Include a release/readiness Story when the specification requires operational evidence.
3. Keep a Story deliverable in one focused merge request where practical. Split cross-module or approval-gated work into ordered stories; do not create placeholder technical tasks as stories. An architecture decision is a blocker or separately typed decision record, never a fabricated implementation Story.
4. For each item, include: objective, scope, exclusions, requirement/AC traceability, acceptance criteria, dependencies/blockers, verification evidence, confirmed repository references, proposed priority, estimate, labels, and ownership.
5. Mark unresolved Android target, CAN transport, CAN profile, and synchronization contract choices as blocked design-gate work. Never invent a selected protocol, OEM mapping, ASIL, or release claim.
6. Produce a sizing rationale, a creation-order table, a field-mapping manifest, complete Jira bodies using `templates/jira-work-item-draft-template.md`, and exact credential-safe discovery, duplicate-check, create, and verification commands.
7. Stop for explicit Proxy Product Owner approval. A draft-only request ends here.

## Creation and verification

After approval only:

1. Re-run duplicate and project-metadata checks.
2. Create the parent Feature first, then Stories in dependency order through Jira REST with `curl` and JSON constructed by `jq`.
3. Apply only confirmed issue types, fields, labels, and hierarchy relations. Do not silently omit a required relation or field.
4. Read every created item back and verify summary, type, description, labels, parent relation, dependency links, and status. Report URLs and any manual follow-up.

## Rules

- Do not create tickets before approval.
- Do not put credentials, tokens, or personal data in repository files, Jira descriptions, logs, or commands.
- Do not claim that planned verification has executed.
- Keep the specification immutable from the delivery agent’s perspective; scope changes return to the Proxy Product Owner and specification review.

## Completion checklist

- [ ] Jira project schema and existing conventions were inspected.
- [ ] All Stories map to specification IDs and are independently verifiable.
- [ ] Each proposed field is identified as confirmed, optional, or unresolved.
- [ ] Blockers and dependencies are explicit.
- [ ] Full draft was approved before creation.
- [ ] Created items were read back and relations verified.