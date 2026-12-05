---
name: architect-feature-to-architecture
description: Design a traceable VLogger solution architecture (context, container, deployment and sequence views in Mermaid, interface contracts, ADRs, risks, delivery impact) for an approved requirement specification. Use when acting as Architect before Jira decomposition.
argument-hint: '[requirement heading or ID, e.g. "Req. 1"]'
---

# VLogger: Feature to solution architecture

Use this skill when acting as the Architect for a requirement whose specification the Proxy Product Owner has approved.

1. Read [the canonical procedure](../../../agents/skills/architect-feature-to-architecture.md), [the template](../../../agents/skills/templates/solution-architecture-template.md), `AI_CONTEXT.md`, `AGENTS.md`, `docs/plan.md`, the requirement section in `docs/requirements/`, and the code the specification touches.
2. Stop if the specification is not merged to the default branch (the merge commit is the approval).
3. Build the requirement inventory (FR/NFR/AC/EC/DG) and a current-state baseline from file evidence. Ask the Architect one question at a time, recommending a default.
4. Write `docs/architecture/<requirement-id>.md` (for example `req-1.md`). It holds the context, container, component, deployment (local Compose and the GitOps/Kubernetes repository) and sequence views in Mermaid, the interface contracts, the quality attributes, the `ADR-<requirement-id>-NNN` records, the traceability matrix, the delivery impact, the security/safety/risk notes, and the open questions. Add a short link subsection to `docs/plan.md`.
5. Keep the CAN transport, Android target, CAN profile, and sync contract as `Proposed` or gated. Do not claim OEM mappings, ISO 26262 compliance, or an ASIL. Do not invent GitOps manifest contents.
6. Do not edit the specification, the Jira batch, or source/build files. Put changes in the "Feedback for 2b" and "Feedback for the Proxy PO" lists.
7. Present the coverage summary, ADRs, and open questions. Stop for the Architect's named approval, then hand off to `/po-spec-to-jira-work-items`.

## Example prompt

`/architect-feature-to-architecture Design the solution architecture for the approved requirement "Req. 1" in docs/requirements/. Write docs/architecture/req-1.md, do not change the specification or the Jira batch, and stop for my approval.`
