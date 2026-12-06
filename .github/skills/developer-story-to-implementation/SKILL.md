---
name: developer-story-to-implementation
description: Implement the open acceptance criteria of an approved VLogger Jira Story with tests, then open or update a pull request that CI checks. Normally run by the implement-story.yml workflow; usable locally as the developer.
argument-hint: '[Jira key or number, e.g. VL-12]'
---

# VLogger: Story to implementation

Use this skill when acting as the developer for a Story whose requirement and Jira batch are approved.

1. Read [the canonical procedure](../../../agents/skills/developer-story-to-implementation.md), `AI_CONTEXT.md`, `AGENTS.md`, the Story section in `docs/requirements/`, `docs/architecture/<requirement-id>.md` if it exists, and the code the criterion touches.
2. Work one acceptance criterion at a time: failing test, smallest change, passing test. Mark a criterion `blocked`, with the reason, when it depends on an open design gate.
3. Do not write deployment manifests or functional tests for a deployed preview: the platform's devops and tests agents do, and `software-factory/verify` is part of the Definition of Done in `AGENTS.md`.
   Write only under `frontend/`, `backend/`, `simhub/`, `docs/` (not the register, architecture, spec, plan or tasks) and `README.md`. Never edit workflows, gates, or `AGENTS.md`.
4. Run `./quality-gates.sh <component>` for each changed component and fix root causes (at most five attempts).
5. Record `docs/verification/<story-id>.json` (criterion, status, exact allowlisted check commands) and open a PR to `main` with `Jira-Issue: <key>` in the body. `ci.yml` then re-runs the checks; the issue moves to Ready for Release when CI passes and to Done on merge. After a failed CI, or while the pull request is a draft (blocked criteria, failed gates or review concerns in its description, even with a green CI), run the workflow again with the same key: it updates the same branch and pull request and hands the CI failure and the description findings to the agents.

Automated path: run the `Implement Jira story` workflow (`implement-story.yml`) with the Story key. Local rehearsal: `python3 .github/scripts/implement_story.py --story VL-12 --dry-run` (needs `JIRA_*` and `LLM_*` variables; no Jira write and no pull request).
