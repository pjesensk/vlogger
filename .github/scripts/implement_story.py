#!/usr/bin/env python3
"""Step 3a: implement one Jira Story with AWS Strands agents and open a pull request.

Flow: resolve the Story (Jira label -> approved requirement) -> In Progress -> one developer agent per open
acceptance criterion -> quality gates with a fixer agent -> read-only reviewer -> verification manifest and
criteria bookkeeping -> branch, push, pull request, verification dispatch. Agents only edit files and
propose checks; this script runs every check itself and is the only code that writes to Jira, git and GitHub.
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
import story_io as io
import story_policy as policy
from sync_jira_work_items import Jira, fail

MAX_FIX_ROUNDS = 5  # repository rule: at most five fix iterations per gate
MAX_REPAIR_ROUNDS = 2
DIFF_LIMIT = 60_000
REPORT_KEYS = ("id", "status", "summary")


def changed_paths(root):
    lines = io.git(root, "status", "--porcelain", "-uall").split("\n")
    return sorted({line[3:].split(" -> ")[-1].strip('"') for line in lines if line.strip()})


def run_gate(root, component):
    try:
        process = subprocess.run(["./quality-gates.sh", component], cwd=root, capture_output=True, text=True, env=policy.clean_env())
    except OSError as error:
        return 127, str(error)
    return process.returncode, (process.stdout + process.stderr)[-6000:]


def develop(root, workspace, skill_text, context, criterion):
    """One developer agent for one criterion; every proposed check is re-run here, with repair rounds."""
    worker = agents.new_agent(skill_text, agents.sandbox_tools(workspace))
    prompt = f"{context}\n\nIMPLEMENT ONLY THIS ACCEPTANCE CRITERION: {criterion.id}: {criterion.text}\n\nReply with only the JSON object from your instructions."
    report = agents.ask_json(worker, prompt, REPORT_KEYS)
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
            results = [policy.run_check(root, check) for check in report["checks"]]
            report["results"] = results
            failures = [f"{r['name']} ({r['command']}) exit {r['exit_code']}:\n{r['tail']}" for r in results if r["exit_code"] != 0]
        if not failures:
            return report
        if attempt == MAX_REPAIR_ROUNDS:
            return {"id": criterion.id, "status": "blocked", "summary": report.get("summary", ""),
                    "reason": "Checks did not pass after repair attempts: " + failures[0][:400]}
        report = agents.ask_json(worker, "These checks failed. Fix the code or the checks and reply with the same JSON object:\n" + "\n---\n".join(failures)[:8000], REPORT_KEYS)
    return report


def pass_gates(root, workspace, skill_text, context):
    """Run the gates of every changed component; a fixer agent repairs failures. Returns (passed, results)."""
    results = {}
    for component in policy.changed_components(changed_paths(root)):
        fixer = None
        for round_number in range(MAX_FIX_ROUNDS + 1):
            code, tail = run_gate(root, component)
            results[component] = {"exit_code": code, "rounds": round_number, "tail": tail}
            if code == 0 or round_number == MAX_FIX_ROUNDS:
                break
            fixer = fixer or agents.new_agent(skill_text, agents.sandbox_tools(workspace))
            fixer(f"{context}\n\nThe quality gate './quality-gates.sh {component}' failed. Fix the root cause without weakening any gate, "
                  f"suppressing warnings or deleting tests. Output tail:\n{tail}")
    return all(r["exit_code"] == 0 for r in results.values()), results


def review(root, skill_text):
    io.git(root, "add", "-A")
    diff = io.git(root, "diff", "--cached")[:DIFF_LIMIT]
    reviewer = agents.new_agent(skill_text, agents.sandbox_tools(agents.Workspace(root), write=False))
    prompt = 'Review this diff against the safety and quality rules. Reply with only JSON: {"verdict": "approve"|"concerns", "findings": ["..."]}.\n\n' + diff
    return agents.ask_json(reviewer, prompt, ("verdict", "findings"))


def write_manifest(root, story, key, criteria, reports):
    """docs/verification/<story>.json: what verification must run per criterion (re-validated by verify_story.py)."""
    by_id = {report["id"]: report for report in reports}
    entries = []
    for criterion in criteria:
        report = by_id[criterion.id]
        entry = {"id": criterion.id, "text": criterion.text, "status": report["status"], "summary": str(report.get("summary", ""))}
        if report["status"] == "implemented":
            entry["checks"] = [{k: check[k] for k in ("name", "cwd", "command")} for check in report["checks"]]
        else:
            entry["reason"] = str(report.get("reason", ""))
        entries.append(entry)
    manifest = {"story": story.story_id, "jira": key, "acceptance": entries}
    path = Path(root) / policy.MANIFEST_DIR / f"{story.story_id}.json"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    return manifest


def record_progress(story, criteria, reports, url):
    """Tick the implemented criteria; the batch row becomes Done only when every criterion is implemented."""
    implemented = {r["id"] for r in reports if r["status"] == "implemented"}
    done = all(c.checked or c.id in implemented for c in criteria)
    text = story.path.read_text(encoding="utf-8")
    note = f"Implemented by agent run {url}; pending verification on the pull request."
    story.path.write_text(common.apply_verification(text, story.story_id, implemented, done, note), encoding="utf-8")
    return done


def pull_request_body(key, story, reports, gates, review_report, url):
    rows = "\n".join(f"| {r['id']} | {r['status']} | {str(r.get('summary') or r.get('reason', '')).replace('|', '/')[:200]} |" for r in reports)
    gate_rows = "\n".join(f"- `{name}`: {'passed' if g['exit_code'] == 0 else 'FAILED'} after {g['rounds']} fix round(s)" for name, g in gates.items()) or "- no component changed"
    findings = "\n".join(f"- {finding}" for finding in review_report["findings"]) or "- none"
    return (f"Jira-Issue: {key}\nStory: {story.story_id} ({story.document_id})\nAgent run: {url}\n\n## Acceptance criteria\n"
            f"| Criterion | Status | Summary |\n| --- | --- | --- |\n{rows}\n\n## Quality gates\n{gate_rows}\n\n"
            f"## Agent review ({review_report['verdict']})\n{findings}\n\nGenerated by the story-implementation agents. Verification runs "
            f"separately (`verify-story.yml`) and reports on this PR and on {key}. Review before merging; merging moves the Story to Done through the requirements sync.")


def publish(root, base, branch, title, body, draft, github):
    io.git(root, "push", "origin", f"HEAD:refs/heads/{branch}", env=io.git_auth_env(os.environ["GH_TOKEN"]))
    pull = github.request("POST", "/pulls", {"title": title, "head": branch, "base": base, "body": body, "draft": draft})
    github.request("POST", f"/issues/{pull['number']}/labels", {"labels": ["agent-generated"]})
    github.request("POST", "/actions/workflows/verify-story.yml/dispatches", {"ref": base, "inputs": {"pr_number": str(pull["number"])}})
    return pull



def slug(text):
    return re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")[:40].strip("-")


def load_architecture(root, document_id):
    path = Path(root) / "docs" / "architecture" / f"{document_id}.md"
    return path.read_text(encoding="utf-8") if path.is_file() else ""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--story", required=True, help="Jira issue key (VL-12) or number (12)")
    parser.add_argument("--requirements", default="docs/requirements")
    parser.add_argument("--base", default="main", help="branch the pull request targets")
    parser.add_argument("--root", default=".", help="repository checkout")
    parser.add_argument("--resolve-only", action="store_true", help="read Jira and the register, print the Story and open criteria, change nothing")
    parser.add_argument("--dry-run", action="store_true", help="run the agents locally; no Jira write, commit, push or pull request")
    args = parser.parse_args()
    root = str(Path(args.root).resolve())

    jira = Jira()
    key = common.issue_key(args.story, jira.project_key)
    issue = jira.request("GET", f"/issue/{key}?fields=summary,labels")["fields"]
    story = common.resolve_story(Path(root) / args.requirements, issue.get("labels", []))
    criteria = common.acceptance_criteria(story.path.read_text(encoding="utf-8").split("\n"), story.story_id)
    open_criteria = [c for c in criteria if not c.checked]
    print(f"{key} -> {story.story_id} ({story.document_id}, {story.status}); open criteria: {[c.id for c in open_criteria]}")
    if args.resolve_only:
        return
    if story.status == "Done" or not open_criteria:
        fail(f"{story.story_id} has no open acceptance criteria; nothing to implement")
    if io.git(root, "status", "--porcelain").strip():
        fail("The working tree must be clean before the agents start")

    url = io.run_url()
    live = not args.dry_run
    if live:
        io.move_to(jira, key, io.IN_PROGRESS)
        io.jira_comment(jira, key, f"Implementation agents started for {story.story_id}: {len(open_criteria)} open criteria. Run: {url}")

    branch = f"agent/{key.lower()}-{slug(issue['summary'])}"
    io.git(root, "checkout", "-b", branch)
    workspace = agents.Workspace(root)
    developer, reviewer = agents.skill(root, "developer-story-to-implementation"), agents.skill(root, "code-review-safety")
    story_info = {"key": key, "summary": issue["summary"], "document_id": story.document_id, "story_id": story.story_id}
    markdown, architecture = common.story_text(story), load_architecture(root, story.document_id)

    reports = []
    for criterion in open_criteria:
        print(f"Developer agent: {criterion.id}")
        context = agents.context_block(story_info, markdown, architecture, [{k: r.get(k) for k in ("id", "status", "summary")} for r in reports])
        reports.append(develop(root, workspace, developer, context, criterion))
        print(f"  -> {reports[-1]['status']}: {reports[-1].get('summary') or reports[-1].get('reason', '')}")
    if not any(r["status"] == "implemented" for r in reports):
        if live:
            reasons = "; ".join(f"{r['id']}: {r.get('reason', 'blocked')}" for r in reports)
            io.jira_comment(jira, key, f"No criterion could be implemented automatically. {reasons} Run: {url}")
        fail("No acceptance criterion was implemented; no pull request is opened")

    violations = [v for v in (policy.path_violation(p) for p in changed_paths(root)) if v]
    if violations:
        fail("Agents changed files outside their remit: " + "; ".join(violations))
    passed, gates = pass_gates(root, workspace, developer, agents.context_block(story_info, markdown, architecture, []))
    done = record_progress(story, criteria, reports, url)
    write_manifest(root, story, key, open_criteria, reports)
    violations = [v for v in (policy.path_violation(p) for p in changed_paths(root)) if v]
    if violations:
        fail("Agents or gates left files outside their remit: " + "; ".join(violations))
    review_report = review(root, reviewer)
    body = pull_request_body(key, story, reports, gates, review_report, url)
    blocked = [r for r in reports if r["status"] != "implemented"]
    print(body)
    if not live:
        print("Dry run: stopping before commit, push and pull request.")
        return

    io.git(root, "add", "-A")
    io.git(root, *io.BOT, "commit", "-m", f"feat({story.story_id.lower()}): {issue['summary']}\n\nJira-Issue: {key}")
    pull = publish(root, args.base, branch, f"[{key}] {issue['summary']}", body, draft=bool(blocked) or not passed or review_report["verdict"] != "approve", github=io.GitHub())
    status = "all criteria implemented" if done else f"{len(blocked)} criteria blocked"
    io.jira_comment(jira, key, f"Pull request opened: {pull['html_url']} ({status}; gates {'passed' if passed else 'FAILED'}). Verification starts automatically.")
    print(f"Opened PR #{pull['number']}: {pull['html_url']}")


if __name__ == "__main__":
    try:
        main()
    except RuntimeError as error:
        print(f"ERROR: {error}", file=sys.stderr)
        sys.exit(1)
