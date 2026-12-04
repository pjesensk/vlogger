---
name: po-business-requirement-to-spec
description: Convert a VLogger business requirement or Jira intake into a complete, testable feature specification and Proxy PO approval record.
---

# VLogger: Business requirement to specification

Use this skill when acting as the Proxy Product Owner for a new business requirement.

1. Read [the canonical procedure](../../../agents/skills/po-business-requirement-to-spec.md), `AI_CONTEXT.md`, `AGENTS.md`, and the current `docs/` SDD records.
2. Record the immutable source requirement as a `## <Requirement ID> — <title>` section in `docs/requirements/` (a `### Business requirement` subsection); never create a folder per requirement.
3. Create or revise the `### Specification` subsection of that section using the canonical template and procedure. Requirements and acceptance criteria must be stable, uniquely identified, observable, and traceable.
4. Do not select an Android target, CAN transport/profile, synchronization contract, OEM mapping, ASIL, or safety-compliance claim without approved evidence. Record each unresolved decision as a gate.
5. Present the entire specification, its open decisions, and the traceability coverage. Stop for explicit Proxy Product Owner approval.

## Required output

- A `### Business requirement` subsection with source, owner, and verbatim acceptance criteria.
- A `### Specification` subsection with scope, exclusions, FR/NFR/AC/edge-case IDs, lifecycle states, verification plan, decision gates, and an unambiguous approval record.
- No Jira item creation. After approval, invoke `/po-spec-to-jira-work-items`.

## Example prompt

`/po-business-requirement-to-spec Turn the requirement section named <requirement> in docs/requirements/ into a complete draft specification. Preserve unresolved architecture decisions as gates and do not create Jira issues.`