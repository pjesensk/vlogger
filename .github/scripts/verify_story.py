#!/usr/bin/env python3
"""Step 3b: test an agent pull request in CI and move its Jira issue on when CI has decided.

`test` runs inside ci.yml WITHOUT Jira, LLM or write credentials. It checks the path policy against the base branch,
validates docs/verification/<story>.json, re-runs every allowlisted check and exits non-zero when any of it fails, so a
broken Story fails CI. `ci-result` and `merged` run in story-status.yml on a checkout of the default branch and never
execute pull-request code: after a CI run on an agent branch completes, `ci-result` moves the issue from Quality Gate
to Ready for Release when CI passed on the current head of the ready pull request (a failure leaves the issue where it
is); after the pull request is merged, `merged` moves the issue to Done. Both only ever move an issue forward.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from pathlib import Path

import story_common as common
import story_flow as flow
import story_io as io
import story_policy as policy
from sync_jira_work_items import Jira, fail

MARKER = "<!-- story-status -->"


def changed_files(root, base_sha):
    names = io.git(root, "diff", "--name-only", "--no-renames", f"{base_sha}...HEAD").split("\n")
    return sorted(name for name in names if name)


def file_at(root, sha, path):
    process = subprocess.run(["git", "show", f"{sha}:{path}"], cwd=root, capture_output=True, text=True)
    return process.stdout if process.returncode == 0 else None


def policy_violations(files, manifest_path, story_path):
    """Every changed file must be writable for an agent, except the Story's own manifest and requirement file."""
    allowed = {manifest_path, story_path}
    return [v for v in (None if f in allowed else policy.path_violation(f) for f in files) if v]


def requirement_violations(base_text, head_text, story_id):
    """In the requirement register only ticks, the Story's Delivery status and its batch row may change."""
    if base_text is None:
        return ["The requirement file does not exist on the base branch"]
    try:
        if common.neutralize(base_text, story_id) != common.neutralize(head_text, story_id):
            return [f"docs/requirements changed beyond ticks, status and Delivery status of {story_id}"]
    except RuntimeError as error:
        return [str(error)]
    return []


def newly_ticked(base_text, head_text, story_id):
    before = {c.id for c in common.acceptance_criteria(base_text.split("\n"), story_id) if c.checked}
    return sorted(c.id for c in common.acceptance_criteria(head_text.split("\n"), story_id) if c.checked and c.id not in before)


def run_gates(root, components):
    gates = {}
    for component in components:
        try:
            process = subprocess.run(["./quality-gates.sh", component], cwd=root, capture_output=True, text=True, env=policy.clean_env())
            gates[component] = {"exit_code": process.returncode, "tail": (process.stdout + process.stderr)[-3000:]}
        except OSError as error:
            gates[component] = {"exit_code": 127, "tail": str(error)}
    return gates


def verdicts(results):
    """Pure verdict logic over results.json: which criteria passed, failed or are blocked, and whether the Story is complete."""
    passed, failed, blocked = [], [], []
    for criterion in results["criteria"]:
        if criterion["status"] == "blocked":
            blocked.append(criterion["id"])
        elif criterion["checks"] and all(check["exit_code"] == 0 for check in criterion["checks"]):
            passed.append(criterion["id"])
        else:
            failed.append(criterion["id"])
    ungrounded = [i for i in results["newly_ticked"] if i not in passed]
    gates_ok = all(gate["exit_code"] == 0 for gate in results["gates"].values())
    problems = list(results["errors"]) + [f"{i} is ticked in the register without passing evidence" for i in ungrounded]
    ok = not problems and not failed and gates_ok
    return {"passed": passed, "failed": failed, "blocked": blocked, "gates_ok": gates_ok, "problems": problems,
            "ok": ok, "complete": ok and not blocked and results["all_ticked"]}


def test(args):
    """Run in the credential-free job: policy, manifest, checks and gates; write results.json."""
    root = str(Path(args.root).resolve())
    errors = []
    files = changed_files(root, args.base_sha)
    manifests = [f for f in files if f.startswith(policy.MANIFEST_DIR + "/") and f.endswith(".json")]
    if len(manifests) != 1:
        fail(f"A story pull request must add exactly one {policy.MANIFEST_DIR}/<story>.json; found {len(manifests)}")
    manifest_path = manifests[0]
    story_id = Path(manifest_path).stem
    story_path = common.find_story_file(Path(root) / args.requirements, story_id)
    story_rel = story_path.relative_to(root).as_posix()
    errors += policy_violations(files, manifest_path, story_rel)

    head_text = story_path.read_text(encoding="utf-8")
    base_text = file_at(root, args.base_sha, story_rel)
    errors += requirement_violations(base_text, head_text, story_id)
    if common.row_status(head_text, story_id) == "Done" and not all(c.checked for c in common.acceptance_criteria(head_text.split("\n"), story_id)):
        errors.append(f"{story_id} is marked Done in the batch table but not every acceptance criterion is ticked")
    manifest = json.loads((Path(root) / manifest_path).read_text(encoding="utf-8"))
    head_criteria = common.acceptance_criteria(head_text.split("\n"), story_id)
    ticked = newly_ticked(base_text, head_text, story_id) if base_text else []
    base_open = [c.id for c in common.acceptance_criteria(base_text.split("\n"), story_id) if not c.checked] if base_text else []
    criteria = []
    try:
        policy.validate_manifest(manifest, story_id, base_open, [c.id for c in head_criteria])
    except RuntimeError as error:
        errors.append(str(error))
    else:
        texts = {c.id: c.text for c in head_criteria}
        for entry in manifest["acceptance"]:
            checks = [policy.run_check(root, check) for check in entry.get("checks", [])] if entry["status"] == "implemented" else []
            criteria.append({"id": entry["id"], "text": texts[entry["id"]], "status": entry["status"], "reason": entry.get("reason", ""), "checks": checks})
    gates = {} if args.no_gates else run_gates(root, policy.changed_components(files))
    results = {"story": story_id, "jira": manifest.get("jira"), "head_sha": args.head_sha, "criteria": criteria, "gates": gates,
               "errors": errors, "newly_ticked": ticked, "all_ticked": all(c.checked for c in head_criteria)}
    verdict = verdicts(results)
    if args.output:
        Path(args.output).write_text(json.dumps(results, indent=2) + "\n", encoding="utf-8")
    print(comment_body(results, verdict, io.run_url()))
    if not verdict["ok"]:
        reasons = verdict["problems"] + [f"failed criteria {verdict['failed']}"] * bool(verdict["failed"]) + ["a quality gate failed"] * (not verdict["gates_ok"])
        fail("Story verification failed: " + "; ".join(reasons))


def comment_body(results, verdict, url):
    rows = []
    for criterion in results["criteria"]:
        state = "passed" if criterion["id"] in verdict["passed"] else "blocked" if criterion["id"] in verdict["blocked"] else "FAILED"
        evidence = "; ".join(f"`{c['command']}` exit {c['exit_code']}" for c in criterion["checks"]) or criterion["reason"] or "no check"
        rows.append(f"| {criterion['id']} | {state} | {criterion['text'][:120].replace('|', '/')} | {evidence.replace('|', '/')} |")
    gates = "\n".join(f"- `{name}`: {'passed' if g['exit_code'] == 0 else 'FAILED'}" for name, g in results["gates"].items()) or "- no component changed"
    problems = "\n".join(f"- {p}" for p in verdict["problems"]) or "- none"
    outcome = "all criteria verified" if verdict["complete"] else "verification passed with blocked criteria" if verdict["ok"] else "verification FAILED"
    return (f"### Story verification: {outcome}\nCommit `{results['head_sha'][:10]}` · [run]({url})\n\n"
            f"| Criterion | Result | Text | Evidence |\n| --- | --- | --- | --- |\n" + "\n".join(rows) + f"\n\n**Quality gates**\n{gates}\n\n**Problems**\n{problems}")


def story_issue(jira, key, requirements):
    """The Story (from the register on the default branch) that the Jira issue maps to."""
    labels = jira.request("GET", f"/issue/{key}?fields=labels")["fields"].get("labels", [])
    return common.resolve_story(Path(requirements), labels)


def latest_ci_conclusion(github, head_sha):
    """Conclusion of the latest completed ci.yml run for this commit, or "" when there is none (the status event has no CI run)."""
    runs = github.request("GET", f"/actions/workflows/ci.yml/runs?head_sha={head_sha}&per_page=10").get("workflow_runs", [])
    done = [r for r in runs if r.get("status") == "completed"]
    return done[0].get("conclusion") or "" if done else ""


def verify_state(github, head_sha):
    """State of software-factory/verify on the commit ("" when the GitOps pipeline has not set it), or None when the GitOps
    verification is not configured (no GITOPS_REPO variable): then CI alone decides, as before."""
    if not os.environ.get("GITOPS_REPO"):
        return None
    statuses = github.request("GET", f"/commits/{head_sha}/status").get("statuses", [])
    return next((s["state"] for s in statuses if s["context"] == flow.VERIFY_CONTEXT), "")


def ci_result(args):
    """After a CI run (or a verify status) on an agent branch: Quality Gate -> Ready for Release when CI passed and, when the
    GitOps verification is configured, software-factory/verify is success; otherwise the issue stays."""
    key = io.agent_branch_key(args.branch)
    if not key:
        print(f"{args.branch} is not an agent branch; nothing to do")
        return
    github, jira = io.GitHub(), Jira()
    status, _ = io.jira_status(jira, key)
    pull = io.pull_for_branch(github, args.branch)
    conclusion = args.conclusion or latest_ci_conclusion(github, args.head_sha)
    action, message = flow.ci_transition(key, status, conclusion, pull, args.head_sha, verify_state(github, args.head_sha))
    print(f"{key} ({status}): {action}: {message}")
    if action == flow.IGNORE:
        return
    note = f"CI {conclusion} on {pull['html_url']} ({args.head_sha[:10]}): {message}. Run: {args.run_url}"
    io.jira_comment(jira, key, note)
    if action == flow.READY_FOR_RELEASE:
        io.move_to(jira, key, io.READY_FOR_RELEASE)
        io.upsert_comment(github, pull["number"], MARKER, f"{MARKER}\n### {key}: Ready for Release\nCI passed on `{args.head_sha[:10]}`. Merging this pull request moves {key} to Done.")
    else:
        io.upsert_comment(github, pull["number"], MARKER, f"{MARKER}\n### {key}: {status}\n{message}.")


def merged(args):
    """After an agent pull request was merged: tick the verified criteria on the issue and move it to Done.

    The pull request is given by number (`--pr`) or found from the commit that the merge pushed to the default branch
    (`--sha`; merge, squash and rebase merges are all associated with their pull request by the GitHub API).
    """
    github, jira = io.GitHub(), Jira()
    if args.pr:
        numbers = [args.pr]
    elif args.sha:
        pulls = github.request("GET", f"/commits/{args.sha}/pulls?per_page=100")
        numbers = [str(p["number"]) for p in pulls if p.get("merged_at")]
        if not numbers:
            print(f"commit {args.sha[:10]} belongs to no merged pull request; nothing to do")
    else:
        fail("merged needs --pr or --sha")
    for number in numbers:
        merged_pull(github, jira, github.request("GET", f"/pulls/{number}"), args.requirements)


def merged_pull(github, jira, pull, requirements):
    """Move the issue of one merged agent pull request to Done."""
    if (pull["head"].get("repo") or {}).get("full_name") != github.repo:
        print(f"pull request #{pull['number']} comes from a fork; nothing to do")
        return
    key = io.agent_branch_key(pull["head"]["ref"])
    if not key:
        print(f"{pull['head']['ref']} is not an agent branch; nothing to do")
        return
    status, _ = io.jira_status(jira, key)
    move, message = flow.merge_transition(key, status, pull)
    print(f"{key} ({status}): {message}")
    if not move:
        io.jira_comment(jira, key, f"Pull request {pull['html_url']}: {message}.")
        return
    story = story_issue(jira, key, requirements)
    lines = story.path.read_text(encoding="utf-8").split("\n")
    texts = [c.text for c in common.acceptance_criteria(lines, story.story_id) if c.checked]
    ticked = io.tick_jira_criteria(jira, key, texts)
    io.jira_comment(jira, key, f"Pull request {pull['html_url']} was merged; {ticked} checklist item(s) ticked. Run: {io.run_url()}")
    io.move_to(jira, key, io.DONE)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    t = sub.add_parser("test")
    t.add_argument("--root", default=".")
    t.add_argument("--requirements", default="docs/requirements")
    t.add_argument("--base-sha", required=True)
    t.add_argument("--head-sha", required=True)
    t.add_argument("--output", default="", help="optional results.json")
    t.add_argument("--no-gates", action="store_true", help="skip ./quality-gates.sh (ci.yml runs the gates in its own jobs)")
    c = sub.add_parser("ci-result")
    c.add_argument("--branch", required=True)
    c.add_argument("--head-sha", required=True)
    c.add_argument("--conclusion", default="", help="CI conclusion; empty: look up the latest ci.yml run of the commit")
    c.add_argument("--run-url", default="(unknown run)")
    m = sub.add_parser("merged")
    m.add_argument("--pr", default="", help="pull request number")
    m.add_argument("--sha", default="", help="commit pushed to the default branch by the merge")
    m.add_argument("--requirements", default="docs/requirements")
    args = parser.parse_args()
    {"test": test, "ci-result": ci_result, "merged": merged}[args.command](args)


if __name__ == "__main__":
    try:
        main()
    except RuntimeError as error:
        print(f"ERROR: {error}", file=sys.stderr)
        sys.exit(1)
