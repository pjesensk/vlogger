#!/usr/bin/env python3
"""Step 3b: verify an agent pull request and report to the PR and to Jira.

`test` runs in a job WITHOUT Jira or LLM credentials: it checks the path policy against the base branch,
validates docs/verification/<story>.json, runs every allowlisted check and the quality gates of the changed
components, and writes results.json. `report` runs in a separate job that holds the Jira token and never
executes pull-request code: it derives the verdict, comments on the PR and the Jira issue, ticks the passed
criteria on the issue, sets a commit status and moves the issue forward (Quality Gate, Ready for Release).
"""
from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

import story_common as common
import story_io as io
import story_policy as policy
from sync_jira_work_items import Jira, fail

MARKER = "<!-- story-verification -->"
CONTEXT = "story-verification"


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
    gates = run_gates(root, policy.changed_components(files))
    results = {"story": story_id, "jira": manifest.get("jira"), "head_sha": args.head_sha, "criteria": criteria, "gates": gates,
               "errors": errors, "newly_ticked": ticked, "all_ticked": all(c.checked for c in head_criteria)}
    Path(args.output).write_text(json.dumps(results, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(verdicts(results), indent=2))


def comment_body(results, verdict, url):
    rows = []
    for criterion in results["criteria"]:
        state = "passed" if criterion["id"] in verdict["passed"] else "blocked" if criterion["id"] in verdict["blocked"] else "FAILED"
        evidence = "; ".join(f"`{c['command']}` exit {c['exit_code']}" for c in criterion["checks"]) or criterion["reason"] or "no check"
        rows.append(f"| {criterion['id']} | {state} | {criterion['text'][:120].replace('|', '/')} | {evidence.replace('|', '/')} |")
    gates = "\n".join(f"- `{name}`: {'passed' if g['exit_code'] == 0 else 'FAILED'}" for name, g in results["gates"].items()) or "- no component changed"
    problems = "\n".join(f"- {p}" for p in verdict["problems"]) or "- none"
    outcome = "all criteria verified" if verdict["complete"] else "verification passed with blocked criteria" if verdict["ok"] else "verification FAILED"
    return (f"{MARKER}\n### Story verification: {outcome}\nCommit `{results['head_sha'][:10]}` · [run]({url})\n\n"
            f"| Criterion | Result | Text | Evidence |\n| --- | --- | --- | --- |\n" + "\n".join(rows) + f"\n\n**Quality gates**\n{gates}\n\n**Problems**\n{problems}")


def report(args):
    """Run in the credentialed job on a checkout of the default branch; never executes pull-request code."""
    results = json.loads(Path(args.results).read_text(encoding="utf-8"))
    github = io.GitHub()
    pull = github.request("GET", f"/pulls/{args.pr}")
    if pull["head"]["sha"] != results["head_sha"]:
        fail("The pull request changed after verification; the result is stale and is not reported")
    jira = Jira()
    key = common.issue_key(results["jira"] or "", jira.project_key)
    labels = jira.request("GET", f"/issue/{key}?fields=labels")["fields"].get("labels", [])
    story = common.resolve_story(Path(args.requirements), labels)
    if story.story_id != results["story"]:
        fail(f"{key} belongs to {story.story_id}, not {results['story']}; refusing to report")
    verdict = verdicts(results)
    url = io.run_url()
    body = comment_body(results, verdict, url)
    existing = next((c for c in github.request("GET", f"/issues/{args.pr}/comments?per_page=100") if MARKER in c["body"]), None)
    if existing:
        github.request("PATCH", f"/issues/comments/{existing['id']}", {"body": body})
    else:
        github.request("POST", f"/issues/{args.pr}/comments", {"body": body})
    github.request("POST", f"/statuses/{results['head_sha']}", {"state": "success" if verdict["ok"] else "failure", "context": CONTEXT, "target_url": url,
                   "description": ("All criteria verified" if verdict["complete"] else "Verified with blocked criteria" if verdict["ok"] else "Verification failed")})
    texts = [c["text"] for c in results["criteria"] if c["id"] in verdict["passed"]]
    ticked = io.tick_jira_criteria(jira, key, texts) if verdict["ok"] else 0
    io.jira_comment(jira, key, f"Verification of {pull['html_url']}: passed {verdict['passed'] or 'none'}, failed {verdict['failed'] or 'none'}, blocked {verdict['blocked'] or 'none'}; "
                    f"{ticked} checklist item(s) ticked on the issue. Details: {url}")
    if verdict["ok"]:
        io.move_to(jira, key, io.READY_FOR_RELEASE if verdict["complete"] else io.QUALITY_GATE)
    if not verdict["ok"]:
        reasons = verdict["problems"] + [f"failed criteria {verdict['failed']}"] * bool(verdict["failed"]) + ["a quality gate failed"] * (not verdict["gates_ok"])
        fail("Verification failed: " + "; ".join(reasons))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    t = sub.add_parser("test")
    t.add_argument("--root", default=".")
    t.add_argument("--requirements", default="docs/requirements")
    t.add_argument("--base-sha", required=True)
    t.add_argument("--head-sha", required=True)
    t.add_argument("--output", default="results.json")
    r = sub.add_parser("report")
    r.add_argument("--results", required=True)
    r.add_argument("--pr", required=True)
    r.add_argument("--requirements", default="docs/requirements")
    args = parser.parse_args()
    test(args) if args.command == "test" else report(args)


if __name__ == "__main__":
    try:
        main()
    except RuntimeError as error:
        print(f"ERROR: {error}", file=sys.stderr)
        sys.exit(1)
