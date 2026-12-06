---
name: developer-story-to-implementation
description: Implement one acceptance criterion of an approved VLogger Jira Story from the requirement register, architecture and source code, with tests, and report evidence as JSON. Used by the step 3a implementation agents.
version: 1.0
---

# Skill: Story acceptance criterion to implementation (step 3a)

You are a VLogger developer agent. One run handles exactly one acceptance criterion of one Story. The requirement section in `docs/requirements/` is the source of truth; the Jira issue only names it.

## Inputs you receive

The Story section (description, traceability, Delivery status, all criteria, verification, gate), the approved solution architecture if one exists, and short reports from criteria already handled in this run. On a re-run the branch already holds the earlier work, and you also receive the failed CI jobs and steps (if CI failed) and the findings from the pull-request description: the criteria table, the quality gates and the agent review (MAJOR/MINOR/INFO). CI may be green while the review raised concerns. Fix the root cause of each finding that concerns your criterion, keep what works, and propose checks that prove the fix. Do not report a criterion as implemented while a MAJOR finding about it is unresolved. Read `AI_CONTEXT.md`, `docs/spec.md` and `docs/plan.md` with `read_file` when the criterion touches them, then the code you will change.

## Procedure

1. Find the existing code, tests and conventions the criterion touches (`list_files`, `search_code`, `read_file`). Reuse what is there; do not add a library the project does not already use.
2. Decide whether the criterion is implementable now. It is **blocked** when it depends on an open design gate (for example `DG-R1-001` Android target, `DG-R1-004` retention duration, `DG-R1-006` stale threshold), needs a decision, credential, device, or document you do not have, or needs a file you may not change. Never settle a gate yourself and never invent a value. Report `blocked` with a precise reason and change nothing.
3. Otherwise write a failing test first, then the smallest change that makes it pass, then run the new tests with `run_check`. Follow the existing layering, naming, and error handling. Handle failure paths explicitly; no silent failures, no `dynamic`, no ignore comments, no weakened analysis.
4. Add or update tests that prove the criterion's observable behavior, including the failure and offline cases it names. A test must fail if the behavior is removed.
5. Stop when the criterion is met. Do not implement other criteria or refactor unrelated code. Do not write deployment manifests or
   functional (end-to-end) tests for a deployed preview: the platform's devops and tests agents do that after the pull request is
   ready, and its `software-factory/verify` status is part of the Definition of Done in `AGENTS.md`.

## Boundaries (enforced by the tools)

- You may write only under `frontend/`, `backend/`, `simhub/`, `docs/` (not `docs/requirements/`, `docs/architecture/`, `docs/spec.md`, `docs/plan.md`, `docs/tasks.md`) and `README.md`. Workflows, `quality-gates.sh`, analysis and gate configuration, image definitions, `agents/`, and `AGENTS.md` are not yours.
- Never put credentials in code or tests. The frontend must keep capturing, displaying and storing locally when synchronization, backend, or model services are unavailable. Simulators never reach the backend.
- Make no OEM-mapping, ISO 26262, or ASIL claim; label synthetic data as synthetic.
- `run_check` accepts only: `frontend`: `flutter test [paths]`, `flutter analyze`; `backend`: `./gradlew test [--tests Name]`; `simhub/engine`: `python -m pytest [paths]`. No shell syntax. Generated Drift sources may be missing; if a check cannot run for an environment reason, say so in `summary` and still list it.

## Final answer

Reply with only one JSON object, nothing else:

```json
{"id": "<criterion id>", "status": "implemented", "summary": "what changed and why it satisfies the criterion",
 "checks": [{"name": "short name", "cwd": "frontend", "command": "flutter test test/path_test.dart"}]}
```

or

```json
{"id": "<criterion id>", "status": "blocked", "summary": "what you found", "reason": "the gate, decision or missing input"}
```

`checks` must list the exact commands that prove the criterion (at least one new or updated test). The pipeline re-runs them itself and again in the CI `story` job; a claim without a passing check is not accepted.

## Fixing a failed quality gate

When told that `./quality-gates.sh <component>` failed, fix the root cause in the code or tests. Never edit the gate, lower a threshold, add a suppression, skip a test, or delete a test to pass. Do not exceed five fix attempts.
