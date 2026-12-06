#!/usr/bin/env python3
"""Jira status rules of the Story delivery flow (steps 3a and 3b). Pure functions: no network, no LLM.

    To Do / In Progress --implement-story.yml, every criterion implemented and tested, gates green--> Quality Gate
    Quality Gate        --ci.yml succeeds on the current head of the ready (non-draft) pull request, and, when the GitOps
                          verification is configured, the commit status software-factory/verify is success--> Ready for Release
    Ready for Release   --pull request merged--> Done
    CI fails            --> the Story stays in Quality Gate; re-running implement-story.yml updates the same pull request

Statuses only move forward (JI-5). implement_story.py and verify_story.py call these functions and do the I/O.
"""
from __future__ import annotations

# Status names (case-insensitive) that close an issue even when the Jira status category is not "done".
CLOSED_NAMES = frozenset({"done", "closed", "resolved", "cancelled", "canceled", "rejected", "won't do", "won't fix", "duplicate", "obsolete"})
# CI conclusions that are a verdict on the code; others (cancelled, skipped, neutral, ...) are ignored.
CI_VERDICTS = frozenset({"success", "failure", "timed_out", "startup_failure", "action_required"})

IGNORE, STAY, READY_FOR_RELEASE = "ignore", "stay", "ready-for-release"
# The commit status the GitOps pipeline sets on the pull request head (agents, Argo CD preview, functional tests).
VERIFY_CONTEXT = "software-factory/verify"


def implementation_refusal(status_name, category):
    """Why implement-story.yml must not work on an issue in this status, or None when it may.

    Closed issues (status category `done` or a closing status name) are never implemented. Ready for Release is
    refused as well: CI already passed on its pull request, and new commits would invalidate that verification
    while the status cannot move back to Quality Gate.
    """
    name = (status_name or "").strip().casefold()
    if category == "done" or name in CLOSED_NAMES:
        return f"the issue is {status_name} (closed); nothing is implemented"
    if name == "ready for release":
        return ("the issue is Ready for Release: CI passed on its pull request and the pull request awaits merge "
                "(merging moves it to Done). Re-implementing would invalidate the verified pull request")
    return None


def ready_for_quality_gate(criteria, reports, gates_passed):
    """True when every acceptance criterion of the Story is closed after this run and every quality gate passed.

    `criteria` are the Story's criteria on the default branch (ticked ones are already done); `reports` are the
    developer reports of this run. A report is `implemented` only after the script re-ran its checks successfully.
    """
    implemented = {report["id"] for report in reports if report.get("status") == "implemented"}
    return bool(gates_passed) and bool(criteria) and all(c.checked or c.id in implemented for c in criteria)


def ci_transition(key, jira_status, conclusion, pull, run_head_sha, verify=None):
    """(action, message) for a completed CI run on an agent branch; action is IGNORE, STAY or READY_FOR_RELEASE.

    verify is the state of the commit status software-factory/verify on the head ("success", "failure", "error", "pending" or
    "" when the pipeline has not reported yet), or None when the GitOps verification is not configured: then CI alone decides."""
    if pull is None:
        return IGNORE, "no open pull request for the branch"
    if f"Jira-Issue: {key}" not in (pull.get("body") or ""):
        return IGNORE, f"the pull request body does not carry 'Jira-Issue: {key}'"
    if pull["head"]["sha"] != run_head_sha:
        return IGNORE, f"the run tested {run_head_sha[:10]}, but the pull request head is now {pull['head']['sha'][:10]}"
    if conclusion not in CI_VERDICTS:
        return IGNORE, f"CI concluded '{conclusion}', which is no verdict"
    name = (jira_status or "").strip().casefold()
    if name in ("ready for release", "done"):
        return IGNORE, f"the issue is already {jira_status}"
    if conclusion != "success":
        return STAY, (f"CI concluded '{conclusion}'; the issue stays {jira_status}. Re-run implement-story.yml with the "
                      "Story key to update this pull request")
    if pull.get("draft"):
        return STAY, f"CI passed, but the pull request is a draft (not every criterion is implemented); the issue stays {jira_status}"
    if name != "quality gate":
        return STAY, f"CI passed, but the issue is {jira_status}, not Quality Gate; implement-story.yml has not completed the Story"
    if verify is not None and verify != "success":
        waiting = "has not reported yet" if verify in ("", "pending") else f"is {verify}"
        return STAY, (f"CI passed, but the GitOps verification ({VERIFY_CONTEXT}) {waiting}; the issue stays {jira_status}. "
                      "It moves to Ready for Release when the status is success")
    return READY_FOR_RELEASE, "CI passed" + (" and the GitOps verification succeeded" if verify else "") + " on the current head of the pull request"


def merge_transition(key, jira_status, pull):
    """(move to Done?, message) for a closed agent pull request."""
    if not pull.get("merged"):
        return False, "the pull request was closed without merging"
    if f"Jira-Issue: {key}" not in (pull.get("body") or ""):
        return False, f"the pull request body does not carry 'Jira-Issue: {key}'"
    name = (jira_status or "").strip().casefold()
    if name == "done":
        return False, "the issue is already Done"
    if name in ("quality gate", "ready for release"):
        return True, "the pull request was merged"
    return False, (f"the pull request was merged, but the issue is {jira_status}: not every acceptance criterion was implemented, "
                   "so the Story stays open. Re-run implement-story.yml for the remaining criteria")
