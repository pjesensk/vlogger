# Agentic SDLC — requirement to Jira

This guide describes how a business requirement becomes a traceable Jira backlog in VLogger. Jira is the only tracker. The Markdown register under `docs/requirements/` is the reviewed source; Jira holds the working items.

## Flow

The diagram source is `docs/agentic-sdlc-flow.mmd`.

1. **Business requirement → specification.** A Proxy Product Owner (PO) uses the skill `agents/skills/po-business-requirement-to-spec.md` (Copilot entry: `.github/skills/po-business-requirement-to-spec/SKILL.md`). Output: a `## <Requirement ID> — <title>` section in `docs/requirements/requirements.md`, with `### Business requirement` and `### Specification` subsections.
2. **Specification approval.** The merge of the pull request of step 5 into the default branch. The merge commit records who approved it and when.
2a. **Specification → solution architecture.** The Architect runs the skill `agents/skills/architect-feature-to-architecture.md`. It has two Copilot entry points: the skill `/architect-feature-to-architecture` and the custom agent `architect` (`.github/agents/architect.agent.md`).

    Output: `docs/architecture/<requirement-id>.md`. It contains Mermaid views, interface contracts, ADRs, a traceability matrix, delivery impact, and risks, and ends with a named Architect approval. The architecture never edits the specification or the batch. Instead it adds "Feedback for 2b" (Story splits, blockers) and "Feedback for the Proxy PO". The session guide is in `docs/architecture/README.md`.
3. **Specification → Jira work items (2b).** The skill `agents/skills/po-spec-to-jira-work-items.md` adds a `### Jira work items` subsection: a batch table, one Feature, and independently deliverable Stories. It takes the architecture feedback as input.
4. **Batch approval.** Given by the same merge.
5. **Pull request.** The Business Owner runs *Requirement to Jira* with `action` = `draft` and the Jira requirement key. The `draft` job opens a pull request from `requirement/<key>-<slug>` that changes `docs/requirements/`. The Jira ticket is the source of truth: the agent revises the section to match it, asks no questions, and records any reading of an ambiguous ticket as an assumption or design gate inside the section. The PR description lists what changed. The Business Owner reviews the *Files changed* tab and either merges (approve) or closes the PR (reject); nobody ticks or types an approval. The `validate` job checks the structure of the register. `ci.yml` ignores PRs that change only documentation, agent skills or Markdown.
6. **Merge = approval; sync.** The merge commit that last changed `docs/requirements/` is the approval evidence (author and date), so the synchronization checks no approvals and uses the current register on the default branch as it is. The `sync` job in `requirement-to-jira.yml` runs automatically on every push to the default branch that changes `docs/requirements/` (that is, the merge), and can be started manually any time: Actions → *Requirement to Jira* → *Run workflow* with `action` = `sync`. A merge synchronizes every section; a manual run with a `requirement_key` synchronizes only the section whose `**Jira requirement:**` marker exactly equals that full key (for example `KAN-14`). An empty, absent, or duplicate manual key fails before Jira access. Each run cross-checks Jira and creates or updates the Feature and Stories; it is idempotent, never deletes or re-parents, and moves status only forward. Status targets and transitions are matched by exact status name, not Jira status category: a newly created issue in Quality Gate or Ready for Release fails as a Jira-workflow configuration error because those states require PR and CI evidence. Restrict who may merge to the Business Owner (branch protection or CODEOWNERS on `docs/requirements/`), because a merge to the default branch is the approval.

7. **Implement a Story or Feature (3a).** Run `implement-story.yml` with a Jira key (for example `KAN-15`) or a ticket number in the configured Jira project. The existing `story_key` field is the only input; Jira issue type selects the behavior.
   - A Feature uses Jira `parent = <key>` to find all direct child Stories. The Feature and every child must map uniquely to the same approved requirement; the workflow stops before writing if there are no children, any mapping is invalid, or any child is closed (including Done). Ready for Release is permitted as a recovery input: the workflow does not move it backward, and CI leaves it there. Jira determines membership, not the number of Stories in the register.
   - A Feature creates one branch and PR keyed by the Feature and one `docs/verification/<feature-id>.json` with evidence per child. The Feature and its children follow the same Jira lifecycle, with the Feature moved last. Only child Story criteria are implemented or ticked. If Jira membership changes after publication, the workflow stops rather than changing the scope of an existing PR; close that PR and dispatch again once the Jira scope is valid.
   - A Story that is Done or closed is left alone. A Story already in Ready for Release can be implemented to recover from an invalid Jira state, but it is never moved backward.
   - Otherwise the script finds the Story in `docs/requirements/` through its `jira-sync-*` label and moves the issue to In Progress when that is a forward transition. It then runs one Strands developer agent per open acceptance criterion, a gate fixer (at most five attempts) and a reviewer.
   - It writes `docs/verification/<story-id>.json`, pushes `agent/<key>-<slug>` and creates the pull request to the default branch, or updates the existing one (see step 9).
   - The issue moves to **Quality Gate** only when every criterion is implemented and tested, the gates pass, the reviewer approves and the pull request is published. Otherwise the pull request is a draft and the issue stays In Progress, with the blocked criteria listed on the pull request.
8. **CI and Ready for Release (3b).** `ci.yml` runs on the pull request: component gates, image builds, Compose validation and, for `agent/*` branches, the `story` job, which re-runs the allowlisted checks recorded in the manifest and checks the changed paths and the register. CI always concludes, even for a documentation-only pull request, because Jira depends on its result. When CI completes, `story-status.yml` (`ci-result`, trigger `workflow_run`) moves the issue **Quality Gate → Ready for Release** if CI passed on the current head of the non-draft pull request of that key. If CI failed, nothing changes and the issue stays in Quality Gate. The job has the Jira token and never runs pull-request code.
9. **Fix and re-run.** After a failed CI, or when the pull request is still a draft (blocked criteria, a failed gate or review concerns in its description, even with a green CI), run `implement-story.yml` again with the same key. The script finds the open pull request of the key (branch `agent/<key>-*`, `Jira-Issue: <key>` in the body), checks out its branch, merges the default branch into it, gives the agents the failed CI jobs and steps and the `## Acceptance criteria`, `## Quality gates` and `## Agent review` sections of the pull-request description (a human may add findings there before the re-run), and pushes to the same branch, so the same pull request is updated and CI runs again.
10. **Merge = Done.** A person reviews and merges. `story-status.yml` (`merged`, trigger `push` to the default branch; the merged pull request is found from the pushed commit) moves the issue to **Done**. A merge while the issue is still below Quality Gate does not close it.

The normal status path is To Do → In Progress → Quality Gate → Ready for Release → Done. For a Feature run, the whole group must reach Quality Gate before CI and any configured GitOps check can advance it. A Ready for Release item dispatched as a recovery exception remains Ready for Release while its implementation PR and CI run; it is never reset to an earlier state. Merging before the group reaches Ready for Release does not close it. Moves are forward only. The Jira workflow must offer these transitions for both issue types.

## Mandatory invariants

JI-1 to JI-6 in `agents/skills/po-spec-to-jira-work-items.md` are the rules of this process: Jira is the only tracker; the batch table is the contract; the hierarchy is requirement ← Feature ← Stories; Delivery status is evidence-based; status moves forward only; re-runs are idempotent and non-destructive. The script enforces them; its unit tests are in `.github/scripts/test_*.py` and run in the `validate` job.

## What the synchronization does

For every section of the register on the default branch, it:

1. Reads Jira create metadata and link types (read-only).
2. Asks the planning agent for a JSON plan, then validates the plan strictly. It never trusts the agent's output.
3. Creates, in order: the requirement issue, the Feature, then the Stories.
4. Links the Feature to the requirement issue, and gives every Story the Feature as `parent`.
5. Applies each `Delivery status` from the batch table through permitted exact-status transitions (`To Do` → `In Progress` → `Done`), never selecting Quality Gate or Ready for Release merely because Jira assigns them the same category.
6. Reads every issue back to check its idempotency label.

Re-running is safe. Each issue carries the label `jira-sync-<requirement>-<item>`; existing items are reused and never edited, and missing ones are created.

A section with a structural problem (headings, batch table, item sections, an unresolved `<PLACEHOLDER>`) fails the run before any Jira write.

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
| `JIRA_*`, `LLM_*` | Same names | Also used by `implement-story.yml`; `story-status.yml` uses only `JIRA_*` |

Never commit these values or print them in logs.

## Story implementation and verification (steps 3a and 3b)

Additional configuration: the repository setting *Actions → Allow GitHub Actions to create and approve pull requests* must be on. Optional but recommended: a secret `GH_TOKEN` (a GitHub App or personal access token) so that the push and the pull request start `ci.yml` as usual. Without it `implement-story.yml` uses `GITHUB_TOKEN`, which starts no other workflow, and therefore dispatches `ci.yml` on the agent branch itself (`workflow_dispatch`); `story-status.yml` accepts both kinds of run. Because `workflow_run` and `push` runs read the workflow file from the default branch, `story-status.yml` takes effect only after it is merged. The Jira workflow must have the statuses and transitions In Progress, Quality Gate, Ready for Release and Done.

Rules the scripts enforce:

- Agents write only under `frontend/`, `backend/`, `simhub/`, `docs/` (not `docs/requirements/`, `docs/architecture/`, `docs/spec.md`, `docs/plan.md`, `docs/tasks.md`) and `README.md`. They never edit `.github/`, `agents/`, `quality-gates.sh`, analysis or gate configuration, image definitions, or `AGENTS.md`.
- Agents report a criterion as `blocked`, with a reason, when it depends on an open design gate; they never settle a gate. Blocked criteria stay unticked, make the pull request a draft and keep the issue in In Progress.
- Only the script ticks criteria, only for checks it re-ran successfully, and the verifier rejects any other register change.
- Every check is an allowlisted command without shell syntax (`flutter test|analyze`, `./gradlew test`, `python -m pytest`). Agent and check subprocesses run without secret environment variables.
- Jira moves are forward only and never skip validation of the Story's approvals.

Limits: an agent can write a weak test; the reviewer agent and the human pull-request review are the controls, and nothing merges automatically. Real Jira, LLM and GitHub runs can only be exercised on GitHub (T-PROC-013).

## Local checks

```bash
python3 .github/scripts/sync_jira_work_items.py --validate        # approvals and batch table; no Jira or LLM access
python3 .github/scripts/implement_story.py --story VL-12 --resolve-only   # reads Jira only (needs JIRA_* variables)
```

## Limits

- The workflow does not edit or delete existing Jira items. Scope changes go back through the Proxy PO and a revised specification.
- Open design gates (Android target, CAN transport/profile, retention, synchronization, stale-value threshold) stay visible as blockers in the Stories; the process never settles them.
