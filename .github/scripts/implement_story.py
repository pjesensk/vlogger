#!/usr/bin/env python3
"""Step 3a: implement a Jira Story or an Epic's direct Stories in one pull request.

Flow: read the Jira status (a closed Story is left alone; Ready for Release is accepted as a forward-only recovery state) ->
resolve the Story (Jira label -> approved requirement) -> In Progress when that is a forward transition -> one developer
agent per open acceptance criterion -> quality gates with a fixer
agent -> read-only reviewer -> verification manifest and criteria bookkeeping -> commit -> Quality Gate (only when every
criterion is implemented and tested and the gates pass) -> push and pull request to the default branch. A re-run with the
same key continues on the branch of the Story's open pull request, updates that pull request, and gives the agents both
the earlier CI failure and the findings recorded in the pull-request description (criteria status, gates, review), so a
draft with a green CI is iterated as well. Agents only edit files and propose checks; this script runs every check itself and is the
only code that writes to Jira, git and GitHub. ci.yml tests the pull request; story-status.yml moves the issue on.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from pathlib import Path

import story_agents as agents
import story_common as common
import story_flow as flow
import story_io as io
import story_policy as policy
from sync_jira_work_items import Jira, fail

MAX_FIX_ROUNDS = 5  # repository rule: at most five fix iterations per gate
MAX_REPAIR_ROUNDS = 2
DIFF_LIMIT = 60_000
REPORT_KEYS = ("id", "status", "summary")


def merge_base(root, base):
    return io.git(root, "merge-base", f"origin/{base}", "HEAD").strip()


def changed_paths(root, base):
    """Every file the pull request would change against the default branch, including untracked files."""
    tracked = io.git(root, "diff", "--name-only", "--no-renames", merge_base(root, base)).split("\n")
    untracked = io.git(root, "ls-files", "--others", "--exclude-standard").split("\n")
    return sorted({path for path in tracked + untracked if path})


def scope_remit_violations(root, base, scope):
    """Allow only the script-owned register files and the single scope manifest as exceptions."""
    allowed = {story.path.relative_to(root).as_posix() for story in scope.stories}
    allowed.add(f"{policy.MANIFEST_DIR}/{scope.manifest_id}.json")
    return [v for v in (None if path in allowed else policy.path_violation(path) for path in changed_paths(root, base)) if v]


def run_gate(root, component):
    try:
        process = subprocess.run(["./quality-gates.sh", component], cwd=root, capture_output=True, text=True, env=policy.clean_env())
    except OSError as error:
        return 127, str(error)
    return process.returncode, (process.stdout + process.stderr)[-6000:]


def develop(root, workspace, skill_text, context, criterion):
    """One developer agent for one criterion; every proposed check is re-run here, with repair rounds."""
    prompt = f"{context}\n\nIMPLEMENT ONLY THIS ACCEPTANCE CRITERION: {criterion.id}: {criterion.text}\n\nReply with only the JSON object from your instructions."
    try:
        worker = agents.new_agent(skill_text, agents.sandbox_tools(workspace))
        report = agents.ask_json(worker, prompt, REPORT_KEYS)
    except RuntimeError as error:
        return {"id": criterion.id, "status": "blocked", "summary": "Developer agent unavailable", "reason": str(error)}
    for attempt in range(MAX_REPAIR_ROUNDS + 1):
        report["id"] = criterion.id
        if report["status"] != "implemented":
            reason = str(report.get("reason") or "").strip() or f"The agent reported status '{report['status']}' without a reason"
            return {"id": criterion.id, "status": "blocked", "summary": str(report.get("summary", "")), "reason": reason}
        try:
            policy.validate_manifest({"story": "x", "acceptance": [report]}, "x", [criterion.id], [criterion.id])
        except RuntimeError as error:
            failures = [str(error)]
        else:
            print(f"  re-running {len(report['checks'])} proposed check(s) for {criterion.id}", flush=True)
            results = [policy.run_check(root, check) for check in report["checks"]]
            report["results"] = results
            failures = [f"{r['name']} ({r['command']}) exit {r['exit_code']}:\n{r['tail']}" for r in results if r["exit_code"] != 0]
        if not failures:
            return report
        if attempt == MAX_REPAIR_ROUNDS:
            return {"id": criterion.id, "status": "blocked", "summary": report.get("summary", ""),
                    "reason": "Checks did not pass after repair attempts: " + failures[0][:400]}
        try:
            report = agents.ask_json(worker, "These checks failed. Fix the code or the checks and reply with the same JSON object:\n" + "\n---\n".join(failures)[:8000], REPORT_KEYS)
        except RuntimeError as error:
            return {"id": criterion.id, "status": "blocked", "summary": "Developer agent unavailable", "reason": str(error)}
    return report


def pass_gates(root, base, workspace, skill_text, context):
    """Run the gates of every changed component; a fixer agent repairs failures. Returns (passed, results)."""
    results = {}
    for component in policy.changed_components(changed_paths(root, base)):
        fixer = None
        for round_number in range(MAX_FIX_ROUNDS + 1):
            print(f"Quality gate {component}, round {round_number}", flush=True)
            code, tail = run_gate(root, component)
            results[component] = {"exit_code": code, "rounds": round_number, "tail": tail}
            if code == 0 or round_number == MAX_FIX_ROUNDS:
                break
            try:
                fixer = fixer or agents.new_agent(skill_text, agents.sandbox_tools(workspace))
                agents.ask(fixer, f"{context}\n\nThe quality gate './quality-gates.sh {component}' failed. Fix the root cause without weakening any gate, "
                           f"suppressing warnings or deleting tests. Output tail:\n{tail}")
            except RuntimeError as error:
                results[component]["agent_error"] = str(error)
                print(f"Quality gate fixer unavailable for {component}: {error}", flush=True)
                break
    return all(r["exit_code"] == 0 for r in results.values()), results


def review(root, base, skill_text, feedback=""):
    """Read-only review of the whole pull-request diff; on a re-run it also judges the earlier findings."""
    io.git(root, "add", "-A")
    diff = io.git(root, "diff", "--cached", merge_base(root, base))[:DIFF_LIMIT]
    prompt = 'Review this diff against the safety and quality rules. Reply with only JSON: {"verdict": "approve"|"concerns", "findings": ["..."]}.'
    if feedback:
        prompt += ("\n\nAn earlier run of this pull request recorded the findings below. For each MAJOR or MINOR finding, check the "
                   "diff and state in `findings` whether it is resolved; an unresolved MAJOR finding means the verdict is "
                   "\"concerns\".\n\nEARLIER FINDINGS:\n" + feedback)
    try:
        reviewer = agents.new_agent(skill_text, agents.sandbox_tools(agents.Workspace(root), write=False))
        return agents.ask_json(reviewer, prompt + "\n\nDIFF:\n" + diff, ("verdict", "findings"))
    except RuntimeError as error:
        return {"verdict": "concerns", "findings": [f"Review agent unavailable: {error}"]}


def write_manifest(root, scope, key, criteria_by_story, reports_by_story):
    """Write legacy single-Story or consolidated Feature verification manifest."""
    children = []
    for story in scope.stories:
        by_id = {report["id"]: report for report in reports_by_story[story.story_id]}
        entries = []
        for criterion in criteria_by_story[story.story_id]:
            report = by_id[criterion.id]
            entry = {"id": criterion.id, "text": criterion.text, "status": report["status"], "summary": str(report.get("summary", ""))}
            if report["status"] == "implemented":
                entry["checks"] = [{k: check[k] for k in ("name", "cwd", "command")} for check in report["checks"]]
            else:
                entry["reason"] = str(report.get("reason", ""))
            entries.append(entry)
        children.append({"story": story.story_id, "jira": common.jira_key_for_story(scope, story), "acceptance": entries})
    manifest = ({"feature": scope.feature_id, "jira": key, "stories": children} if scope.feature else
                {"story": scope.stories[0].story_id, "jira": key, "acceptance": children[0]["acceptance"]})
    path = Path(root) / policy.MANIFEST_DIR / f"{scope.manifest_id}.json"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    return manifest


def record_progress(stories, reports_by_story, url, done):
    """Record only checks-backed criteria in every participating Story section."""
    for story in stories:
        implemented = {r["id"] for r in reports_by_story[story.story_id] if r["status"] == "implemented"}
        text = story.path.read_text(encoding="utf-8")
        note = f"Implemented by agent run {url}; pending verification on the pull request."
        story.path.write_text(common.apply_verification(text, story.story_id, implemented, done, note), encoding="utf-8")


def pull_request_body(key, scope, reports_by_story, gates, review_report, url, complete):
    rows = "\n".join(f"| {story.story_id} | {r['id']} | {r['status']} | {str(r.get('summary') or r.get('reason', '')).replace('|', '/')[:200]} |"
                      for story in scope.stories for r in reports_by_story[story.story_id])
    gate_rows = "\n".join(
        f"- `{name}`: {'passed' if g['exit_code'] == 0 else 'FAILED'} after {g['rounds']} fix round(s)"
        + (f"; fixer unavailable: {g['agent_error']}" if g.get("agent_error") else "")
        for name, g in gates.items()
    ) or "- no component changed"
    findings = "\n".join(f"- {finding}" for finding in review_report["findings"]) or "- none"
    tickets = f"{key} and its child Stories" if scope.feature else key
    state = (f"Every included Story criterion is implemented and tested. {tickets}: Quality Gate after publication, "
             "Ready for Release after verification, and Done after merge." if complete else
             "This is a draft: a criterion, gate or review is incomplete. No Jira issues advance to Quality Gate on this run.")
    mapping = ", ".join(f"{story.story_id} ({common.jira_key_for_story(scope, story)})" for story in scope.stories)
    item_word = "Feature" if scope.feature else "Story"
    return (f"Jira-Issue: {key}\n{item_word}: {scope.feature_id or scope.stories[0].story_id}\nStories: {mapping}\nAgent run: {url}\n\n{state}\n\n## Acceptance criteria\n"
            f"| Story | Criterion | Status | Summary |\n| --- | --- | --- | --- |\n{rows}\n\n## Quality gates\n{gate_rows}\n\n"
            f"## Agent review ({review_report['verdict']})\n{findings}\n\n{io.PULL_FOOTER} If CI fails, or this is a draft, run `Implement Jira story` "
            f"again with {key}: it updates this pull request and hands the CI failure and the findings above to the agents.")


def prepare_branch(root, base, key, summary, scope, github):
    """Check out the branch of the Story's open pull request (updated with the default branch), or a new branch.

    Returns (branch, existing pull request or None). The register file and manifest are reset to the default branch,
    because progress is recorded again on every run from the criteria that are still open there.
    """
    existing = io.open_agent_pull(github, key, base) if github else None
    if existing:
        branch = existing["head"]["ref"]
        io.git(root, "fetch", "origin", f"+refs/heads/{branch}:refs/remotes/origin/{branch}", env=io.git_auth_env(os.environ["GH_TOKEN"]))
        io.git(root, "checkout", "-B", branch, f"origin/{branch}")
        io.git(root, *io.BOT, "merge", "--no-edit", f"origin/{base}")
        for story in scope.stories:
            relative = story.path.resolve().relative_to(Path(root).resolve()).as_posix()
            io.git(root, "checkout", f"origin/{base}", "--", relative)
        (Path(root) / policy.MANIFEST_DIR / f"{scope.manifest_id}.json").unlink(missing_ok=True)
    else:
        branch = f"agent/{key.lower()}-{slug(summary)}"
        io.git(root, "checkout", "-b", branch)
    return branch, existing


def publish(root, base, branch, title, body, ready, existing, github):
    """Push the branch, then create the pull request or update the existing one and set its draft state."""
    io.git(root, "push", *([] if existing else ["--force"]), "origin", f"HEAD:refs/heads/{branch}", env=io.git_auth_env(os.environ["GH_TOKEN"]))
    if existing:
        pull = github.request("PATCH", f"/pulls/{existing['number']}", {"title": title, "body": body})
        io.set_draft(github, pull, draft=not ready)
    else:
        pull = github.request("POST", "/pulls", {"title": title, "head": branch, "base": base, "body": body, "draft": not ready})
        github.request("POST", f"/issues/{pull['number']}/labels", {"labels": ["agent-generated"]})
    return pull


def publish_scope(root, base, branch, scope, body, complete, existing, github, jira, dispatch_ci):
    # Keep Feature PRs draft until every issue has reached Quality Gate, even on reruns.
    if scope.feature and existing:
        io.set_draft(github, existing, draft=True)
        existing = {**existing, "draft": True}
    pull = publish(root, base, branch, f"[{scope.key}] {scope.summary}", body, complete and not scope.feature, existing, github)
    if complete:
        for key in scope.transition_keys:
            io.move_to(jira, key, io.QUALITY_GATE)
        if scope.feature:
            io.set_draft(github, pull, draft=False)
    if dispatch_ci:
        github.request("POST", "/actions/workflows/ci.yml/dispatches", {"ref": branch})
    return pull


def slug(text):
    return re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")[:40].strip("-")


def load_architecture(root, document_id):
    path = Path(root) / "docs" / "architecture" / f"{document_id}.md"
    return path.read_text(encoding="utf-8") if path.is_file() else ""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--story", required=True, help="Jira Story or Epic (Feature) issue key (VL-12) or number (12)")
    parser.add_argument("--requirements", default="docs/requirements")
    parser.add_argument("--base", default="main", help="branch the pull request targets")
    parser.add_argument("--root", default=".", help="repository checkout")
    parser.add_argument("--resolve-only", action="store_true", help="read Jira and the register, print the Story and open criteria, change nothing")
    parser.add_argument("--dry-run", action="store_true", help="run the agents locally; no Jira write, commit, push or pull request")
    args = parser.parse_args()
    root = str(Path(args.root).resolve())

    jira = Jira()
    key = common.issue_key(args.story, jira.project_key)
    issue = jira.request("GET", f"/issue/{key}?fields=summary,labels,status,issuetype,parent")
    issue_fields = issue["fields"]
    status_name, category = issue_fields["status"]["name"], (issue_fields["status"].get("statusCategory") or {}).get("key", "")
    refusal = flow.implementation_refusal(status_name, category)
    if refusal:
        print(f"{key} is {status_name}: {refusal}. Nothing to do.")
        return
    scope = common.resolve_scope(Path(root) / args.requirements, jira, key, {**issue, "key": key})
    criteria_by_story = {story.story_id: common.acceptance_criteria(story.path.read_text(encoding="utf-8").split("\n"), story.story_id)
                         for story in scope.stories}
    open_by_story = {story_id: [criterion for criterion in criteria if not criterion.checked]
                     for story_id, criteria in criteria_by_story.items()}
    if scope.feature:
        if status_name.casefold() not in io.STATUS_RANK:
            fail(f"Feature {key} has an unknown status: {status_name!r}")
        for story in scope.stories:
            if not criteria_by_story[story.story_id] or (story.status == "Done" and open_by_story[story.story_id]):
                fail(f"Story {story.story_id} has missing or inconsistent acceptance criteria")
    print(f"{key} ({status_name}) -> {[(story.story_id, story.document_id, story.status) for story in scope.stories]}; "
          f"open criteria: { {story_id: [criterion.id for criterion in criteria] for story_id, criteria in open_by_story.items()} }")
    if args.resolve_only:
        return
    if not scope.feature and (scope.stories[0].status == "Done" or not any(open_by_story.values())):
        print(f"{key} has no open acceptance criteria on {args.base}; nothing to implement.")
        return
    if io.git(root, "status", "--porcelain").strip():
        fail("The working tree must be clean before the agents start")

    url = io.run_url()
    live = not args.dry_run
    github = io.GitHub() if live else None
    branch, existing = prepare_branch(root, args.base, key, issue_fields["summary"], scope, github)
    if scope.feature and existing:
        before = io.read_manifest(github, scope.manifest_id, existing["head"]["sha"])
        policy.validate_feature_scope(before, scope)
    if live:
        for transition_key in scope.transition_keys:
            io.move_to(jira, transition_key, io.IN_PROGRESS)
    # A re-run learns from both the failed CI jobs and the findings in the description (blocked criteria, failed gates,
    # review concerns): a green CI on a draft does not mean the Story is complete.
    ci_failure = io.ci_failures(github, existing["head"]["sha"]) if existing else ""
    feedback = io.pull_feedback(existing) if existing else ""
    if existing:
        print(f"Re-run on PR #{existing['number']}: CI failure {'found' if ci_failure else 'none'}; "
              f"description findings {'found' if feedback else 'none'}", flush=True)
    if live:
        again = f" on pull request {existing['html_url']}" if existing else ""
        io.jira_comment(jira, key, f"Implementation agents started for {key}{again}: "
                        f"{sum(map(len, open_by_story.values()))} open child-Story criteria across {len(scope.stories)} Story/Stories. Run: {url}")
    workspace = agents.Workspace(root)
    developer, reviewer = agents.skill(root, "developer-story-to-implementation"), agents.skill(root, "code-review-safety")
    reports_by_story = {}
    for story in scope.stories:
        reports = []
        child = common.jira_issue_for_story(scope, story)
        story_info = {"key": child["key"], "summary": child["fields"]["summary"],
                      "document_id": story.document_id, "story_id": story.story_id}
        markdown, architecture = common.story_text(story), load_architecture(root, story.document_id)
        for criterion in open_by_story[story.story_id]:
            print(f"Developer agent: {story.story_id} {criterion.id}")
            context = agents.context_block(story_info, markdown, architecture,
                        [{k: r.get(k) for k in ("id", "status", "summary")} for r in reports], ci_failure, feedback)
            reports.append(develop(root, workspace, developer, context, criterion))
            print(f"  -> {reports[-1]['status']}: {reports[-1].get('summary') or reports[-1].get('reason', '')}")
        reports_by_story[story.story_id] = reports
    if any(open_by_story.values()) and not any(r["status"] == "implemented" for reports in reports_by_story.values() for r in reports):
        if live:
            reasons = "; ".join(f"{r['id']}: {r.get('reason', 'blocked')}" for reports in reports_by_story.values() for r in reports)
            io.jira_comment(jira, key, f"No criterion could be implemented automatically. {reasons} Run: {url}")
        fail("No acceptance criterion was implemented; no pull request is opened")

    violations = scope_remit_violations(root, args.base, scope)
    if violations:
        fail("Agents changed files outside their remit: " + "; ".join(violations))
    all_stories = "\n\n".join(common.story_text(story) for story in scope.stories)
    context = agents.context_block({"key": key, "summary": scope.summary, "document_id": scope.stories[0].document_id,
                                    "story_id": scope.manifest_id}, all_stories,
                                   load_architecture(root, scope.stories[0].document_id), [], ci_failure, feedback)
    passed, gates = pass_gates(root, args.base, workspace, developer, context)
    write_manifest(root, scope, key, open_by_story, reports_by_story)
    violations = scope_remit_violations(root, args.base, scope)
    if violations:
        fail("Agents or gates left files outside their remit: " + "; ".join(violations))
    review_report = review(root, args.base, reviewer, feedback)
    # Quality Gate means: every criterion implemented and tested (checks re-run above), gates green, review approved.
    complete = all(flow.ready_for_quality_gate(criteria_by_story[story.story_id], reports_by_story[story.story_id], passed)
                   for story in scope.stories) and review_report["verdict"] == "approve"
    # Feature Jira statuses are driven solely by the combined PR, not by register sync on merge.
    record_progress(scope.stories, reports_by_story, url, complete and not scope.feature)
    body = pull_request_body(key, scope, reports_by_story, gates, review_report, url, complete)
    print(body)
    if not live:
        print("Dry run: stopping before commit, push and pull request.")
        return

    io.git(root, "add", "-A")
    committed = bool(io.git(root, "status", "--porcelain").strip())
    if committed:
        io.git(root, *io.BOT, "commit", "-m", f"feat({scope.manifest_id.lower()}): {scope.summary}\n\nJira-Issue: {key}")
    # Without a new commit (or with GITHUB_TOKEN) no pull_request event starts ci.yml, so it is dispatched.
    dispatch_ci = os.environ.get("STORY_DISPATCH_CI") == "true" or not committed
    pull = publish_scope(root, args.base, branch, scope, body, complete, existing, github, jira, dispatch_ci)
    blocked = [r for reports in reports_by_story.values() for r in reports if r["status"] != "implemented"]
    outcome = ("every criterion implemented; the issue is in Quality Gate until CI passes" if complete else
               f"{len(blocked)} criteria blocked" if blocked else "gates or review did not pass; draft")
    io.jira_comment(jira, key, f"Pull request {'updated' if existing else 'opened'}: {pull['html_url']} ({outcome}; gates {'passed' if passed else 'FAILED'}). Run: {url}")
    print(f"{'Updated' if existing else 'Opened'} PR #{pull['number']}: {pull['html_url']}")


if __name__ == "__main__":
    try:
        main()
    except RuntimeError as error:
        print(f"ERROR: {error}", file=sys.stderr)
        sys.exit(1)
