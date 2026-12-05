# Agentic SDLC — requirement to Jira

This guide describes how a business requirement becomes a traceable Jira backlog in VLogger. Jira is the only tracker. The Markdown register under `docs/requirements/` is the reviewed source; Jira holds the working items.

## Flow

The diagram source is `docs/agentic-sdlc-flow.mmd`.

1. **Business requirement → specification.** A Proxy Product Owner (PO) uses the skill `agents/skills/po-business-requirement-to-spec.md` (Copilot entry: `.github/skills/po-business-requirement-to-spec/SKILL.md`). Output: a `## <Requirement ID> — <title>` section in `docs/requirements/requirements.md`, with `### Business requirement` and `### Specification` subsections.
2. **Specification approval.** Recorded when the Proxy PO merges the pull request of step 5 (approver = the merging GitHub user, date = merge date); for a hand-written change, tick `Proxy Product Owner approval for Jira work-item decomposition` and name the approver.
2a. **Specification → solution architecture.** The Architect runs the skill `agents/skills/architect-feature-to-architecture.md`. It has two Copilot entry points: the skill `/architect-feature-to-architecture` and the custom agent `architect` (`.github/agents/architect.agent.md`).

    Output: `docs/architecture/<requirement-id>.md`. It contains Mermaid views, interface contracts, ADRs, a traceability matrix, delivery impact, and risks, and ends with a named Architect approval. The architecture never edits the specification or the batch. Instead it adds "Feedback for 2b" (Story splits, blockers) and "Feedback for the Proxy PO". The session guide is in `docs/architecture/README.md`.
3. **Specification → Jira work items (2b).** The skill `agents/skills/po-spec-to-jira-work-items.md` adds a `### Jira work items` subsection: a batch table, one Feature, and independently deliverable Stories. It takes the architecture feedback as input.
4. **Batch approval.** Recorded by the same merge; for a hand-written change, tick `Proxy Product Owner approves this Jira batch for creation` and name the approver.
5. **Pull request.** The `draft` job opens a pull request from `requirement/<key>-<slug>` that changes `docs/requirements/`. The Jira ticket is the source of truth: the agent revises the section to match it, asks no questions, and records any reading of an ambiguous ticket as an assumption or design gate inside the section. The PR description lists what changed. Both approvals stay `_pending_` in the branch. **Reviewers do not tick or type anything:** they review the *Files changed* tab and either merge (approve) or close the PR (reject). In `requirement-to-jira.yml`, `validate` checks the structure of the register. The job `approval` applies only to PRs from other branches: a hand-written change must already carry both named approvals. `ci.yml` ignores PRs that change only documentation, agent skills or Markdown.
6. **Merge = approval and synchronization.** The `synchronize` job in `requirement-to-jira.yml` runs for the merged PR. For a `requirement/*` PR it first records both approvals in the changed sections that are still fully pending (`record_approval.py`): the approver is the GitHub user who merged the PR (`@login`), the date is the merge date, and the comment names the PR. A section that already carries a person's entries is left alone. It then runs `sync_jira_work_items.py --require-approved` for the changed sections, and only after that succeeded commits the approval record to the default branch with `[skip ci]`. Limits: the push needs a token that may write to the default branch (`GH_TOKEN`, or `GITHUB_TOKEN` when the branch is not protected). When the push is refused, the log says so; Jira is already synchronized and `docs/requirements/` can be committed by hand. The merge is the approval, so restrict who may merge to the Proxy Product Owner (branch protection or CODEOWNERS on `docs/requirements/`). **Retrigger:** do not re-run the failed `synchronize` run, because it checks out the old merge commit. Instead, in Actions open *Requirement to Jira*, choose *Run workflow*, set `action` to `sync`, and run it on the default branch. The `resync` job runs `sync_jira_work_items.py --require-approved` on the current default branch. It is idempotent and fails with a clear message while a section still has pending approvals, which is the case when the approval record was never committed.

7. **Implement a Story (3a).** Run the workflow `implement-story.yml` with a Jira Story key (skill `agents/skills/developer-story-to-implementation.md`, Copilot entry `.github/skills/developer-story-to-implementation/SKILL.md`, agent `.github/agents/developer.agent.md`). The script finds the Story in `docs/requirements/` through its `jira-sync-*` label, moves the issue to In Progress, runs one Strands developer agent per open acceptance criterion, then a gate fixer (at most five attempts) and a reviewer. It writes `docs/verification/<story-id>.json`, pushes `agent/<key>-<slug>`, opens a pull request to the default branch and dispatches step 8.
8. **Verify the pull request (3b).** `verify-story.yml` runs on that dispatch and on later pushes to an `agent/*` pull request. The `test` job has no secrets: it re-runs the allowlisted checks and the component quality gates, checks the changed paths, and checks that the register changed only by ticks and the Story's status. The `report` job has the Jira token and never runs pull-request code. It ticks the passed criteria in the register and in Jira, comments on the pull request and the issue, and moves the issue forward: **Quality Gate** when criteria remain blocked, **Ready for Release** when all pass. A person reviews and merges; **Done** comes from the requirement sync after merge.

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

A section with an unticked or unnamed approval is skipped (and fails with `--require-approved`). A ticked approval with no named approver fails the run.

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
| `JIRA_*`, `LLM_*` | Same names | Also used by `implement-story.yml`; `verify-story.yml` uses only `JIRA_*`, and only in its `report` job |

Never commit these values or print them in logs.

## Story implementation and verification (steps 3a and 3b)

Additional configuration: the repository setting *Actions → Allow GitHub Actions to create and approve pull requests* must be on. Optional: replace `GH_TOKEN` in `implement-story.yml` with a GitHub App token so that `ci.yml` also runs on agent pull requests; with `GITHUB_TOKEN`, GitHub starts no other workflow for the pull request, which is why `implement-story.yml` dispatches `verify-story.yml` itself. The workflows use the statuses Backlog, In Progress, Quality Gate, Ready for Release and Done.

Rules the scripts enforce:

- Agents write only under `frontend/`, `backend/`, `simhub/`, `docs/` (not `docs/requirements/`, `docs/architecture/`, `docs/spec.md`, `docs/plan.md`, `docs/tasks.md`) and `README.md`. They never edit `.github/`, `agents/`, `quality-gates.sh`, analysis or gate configuration, image definitions, or `AGENTS.md`.
- Agents report a criterion as `blocked`, with a reason, when it depends on an open design gate; they never settle a gate. Blocked criteria stay unticked and keep the issue in Quality Gate.
- Only the script ticks criteria, only for checks it re-ran successfully, and the verifier rejects any other register change.
- Every check is an allowlisted command without shell syntax (`flutter test|analyze`, `./gradlew test`, `python -m pytest`). Agent and check subprocesses run without secret environment variables.
- Jira moves are forward only and never skip validation of the Story's approvals.

Limits: an agent can write a weak test; the reviewer agent and the human pull-request review are the controls, and nothing merges automatically. Real Jira, LLM and GitHub runs can only be exercised on GitHub (T-PROC-013).

## Local checks

```bash
python3 .github/scripts/sync_jira_work_items.py --validate        # approvals and batch table; no Jira or LLM access
python3 -m unittest discover -s .github/scripts -p 'test_*.py'     # story automation; no network
python3 .github/scripts/implement_story.py --story VL-12 --resolve-only   # reads Jira only (needs JIRA_* variables)
```

## Limits

- The workflow does not edit or delete existing Jira items. Scope changes go back through the Proxy PO and a revised specification.
- Open design gates (Android target, CAN transport/profile, retention, synchronization, stale-value threshold) stay visible as blockers in the Stories; the process never settles them.
