# Agentic SDLC — requirement to Jira

This guide describes how a business requirement becomes a traceable Jira backlog in VLogger. Jira is the only tracker. The Markdown register under `docs/requirements/` is the reviewed source; Jira holds the working items.

## Flow

The diagram source is `docs/agentic-sdlc-flow.mmd`.

1. **Business requirement → specification.** A Proxy Product Owner (PO) uses the skill `agents/skills/po-business-requirement-to-spec.md` (Copilot entry: `.github/skills/po-business-requirement-to-spec/SKILL.md`). Output: a `## <Requirement ID> — <title>` section in `docs/requirements/requirements.md`, with `### Business requirement` and `### Specification` subsections.
2. **Specification approval.** The Proxy PO ticks `Proxy Product Owner approval for Jira work-item decomposition` and names the approver.
2a. **Specification → solution architecture.** The Architect runs the skill `agents/skills/architect-feature-to-architecture.md`. It has two Copilot entry points: the skill `/architect-feature-to-architecture` and the custom agent `architect` (`.github/agents/architect.agent.md`).

    Output: `docs/architecture/<requirement-id>.md`. It contains Mermaid views, interface contracts, ADRs, a traceability matrix, delivery impact, and risks, and ends with a named Architect approval. The architecture never edits the specification or the batch. Instead it adds "Feedback for 2b" (Story splits, blockers) and "Feedback for the Proxy PO". The session guide is in `docs/architecture/README.md`.
3. **Specification → Jira work items (2b).** The skill `agents/skills/po-spec-to-jira-work-items.md` adds a `### Jira work items` subsection: a batch table, one Feature, and independently deliverable Stories. It takes the architecture feedback as input.
4. **Batch approval.** The Proxy PO ticks `Proxy Product Owner approves this Jira batch for creation` and names the approver.
5. **Pull request.** A PR changes `docs/requirements/`. `validate-jira-work-items.yml` runs `sync_jira_work_items.py --validate` (approvals and batch table). The script has no unit tests yet.
6. **Merge to the default branch.** `sync-requirements-jira.yml` runs `sync_jira_work_items.py`.

## Mandatory invariants

JI-1 to JI-6 in `agents/skills/po-spec-to-jira-work-items.md` are the rules of this process: Jira is the only tracker; the batch table is the contract; the hierarchy is requirement ← Feature ← Stories; Delivery status is evidence-based; status moves forward only; re-runs are idempotent and non-destructive. The script enforces them; it has no unit tests yet (see `AI_CONTEXT.md`).

## What the synchronization does

For every section with both approvals ticked and named, it:

1. Reads Jira create metadata and link types (read-only).
2. Asks the planning agent for a JSON plan, then validates the plan strictly. It never trusts the agent's output.
3. Creates, in order: the requirement issue, the Feature, then the Stories.
4. Links the Feature to the requirement issue, and gives every Story the Feature as `parent`.
5. Applies each `Delivery status` from the batch table, forward only (`To Do` → `In Progress` → `Done`) through permitted workflow transitions.
6. Reads every issue back to check its idempotency label.

Re-running is safe. Each issue carries the label `jira-sync-<requirement>-<item>`; existing items are reused and never edited, and missing ones are created.

A section with an unticked or unnamed approval is skipped. A ticked approval with no named approver fails the run.

## Batch table contract

```text
| ID | Type | Summary | Points | Priority | Delivery status | Dependencies / blockers |
```

- Exactly one row whose `Type` starts with `Feature`; one `Story` row per Story.
- `Delivery status` is `To Do`, `In Progress`, or `Done`. Set it from repository evidence, and put the evidence in the Story's own `Delivery status` line.
- Stories are the working element: each says what is already done and what remains.

## Configuration (GitHub)

| Name | Kind | Purpose |
| --- | --- | --- |
| `JIRA_URL`, `JIRA_EMAIL`, `JIRA_TOKEN` | Secrets | Jira Cloud REST access (HTTPS, Basic authentication) |
| `JIRA_PROJECT_KEY` | Variable | Target project |
| `LLM_URL`, `LLM_TOKEN` | Secrets | OpenAI-compatible endpoint for the planning agent |
| `LLM_MODEL` | Variable | Model identifier |

Never commit these values or print them in logs.

## Local checks

```bash
python3 .github/scripts/sync_jira_work_items.py --validate        # approvals and batch table; no Jira or LLM access
```

## Limits

- The workflow does not edit or delete existing Jira items. Scope changes go back through the Proxy PO and a revised specification.
- Open design gates (Android target, CAN transport/profile, retention, synchronization, stale-value threshold) stay visible as blockers in the Stories; the process never settles them.
