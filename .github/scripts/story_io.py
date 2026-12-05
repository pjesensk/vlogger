#!/usr/bin/env python3
"""Git, GitHub and Jira operations for the story automation (steps 3a and 3b). Standard library only."""
from __future__ import annotations

import base64
import json
import os
import re
import subprocess
import urllib.error
import urllib.request

from story_common import fail

# Jira statuses of the VLogger task workflow, ordered. The automation only moves an issue forward (JI-5):
#   In Progress        implement-story.yml started working on the Story
#   Quality Gate       implement-story.yml implemented and tested every criterion; the pull request is open
#   Ready for Release  ci.yml passed on the current head of that pull request (story-status.yml)
#   Done               the pull request was merged (story-status.yml; the requirement sync agrees)
STATUS_RANK = {"empty": 0, "backlog": 0, "to do": 0, "in progress": 1, "quality gate": 2, "ready for release": 3, "done": 4}
IN_PROGRESS, QUALITY_GATE, READY_FOR_RELEASE, DONE = "In Progress", "Quality Gate", "Ready for Release", "Done"
BOT = ("-c", "user.name=vlogger-story-agent", "-c", "user.email=vlogger-story-agent@users.noreply.github.com")
AGENT_BRANCH = re.compile(r"agent/([a-z][a-z0-9]+-\d+)-[a-z0-9-]*")


def git(root, *args, env=None, check=True):
    process = subprocess.run(["git", *args], cwd=root, capture_output=True, text=True, env=env)
    if check and process.returncode != 0:
        fail(f"git {args[0]} failed: {process.stderr.strip()[:500]}")
    return process.stdout


def git_auth_env(token):
    """Environment that authenticates one git command without persisting the token in .git/config."""
    server = os.environ.get("GITHUB_SERVER_URL", "https://github.com")
    header = base64.b64encode(f"x-access-token:{token}".encode()).decode()
    return {**os.environ, "GIT_TERMINAL_PROMPT": "0", "GIT_CONFIG_COUNT": "1",
            "GIT_CONFIG_KEY_0": f"http.{server}/.extraheader", "GIT_CONFIG_VALUE_0": f"AUTHORIZATION: basic {header}"}


def run_url():
    server, repo, run = (os.environ.get(name, "") for name in ("GITHUB_SERVER_URL", "GITHUB_REPOSITORY", "GITHUB_RUN_ID"))
    return f"{server}/{repo}/actions/runs/{run}" if run else "(local run)"


class GitHub:
    def __init__(self):
        missing = [name for name in ("GH_TOKEN", "GITHUB_REPOSITORY") if not os.environ.get(name)]
        if missing:
            fail("Missing required environment variable(s): " + ", ".join(missing))
        self.repo = os.environ["GITHUB_REPOSITORY"]
        self.token = os.environ["GH_TOKEN"]
        self.api = os.environ.get("GITHUB_API_URL", "https://api.github.com").rstrip("/")

    def request(self, method, path, payload=None):
        data = json.dumps(payload).encode() if payload is not None else None
        headers = {"Authorization": "Bearer " + self.token, "Accept": "application/vnd.github+json", "X-GitHub-Api-Version": "2022-11-28"}
        request = urllib.request.Request(f"{self.api}/repos/{self.repo}{path}", data=data, headers=headers, method=method)
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                return json.loads(response.read() or b"{}")
        except urllib.error.HTTPError as error:
            fail(f"GitHub {method} {path} failed with HTTP {error.code}: {error.read().decode(errors='replace')[:500]}")

    def graphql(self, query, variables):
        """GitHub GraphQL call; the REST API cannot change the draft state of a pull request."""
        url = os.environ.get("GITHUB_GRAPHQL_URL", f"{self.api}/graphql")
        headers = {"Authorization": "Bearer " + self.token, "Content-Type": "application/json"}
        request = urllib.request.Request(url, data=json.dumps({"query": query, "variables": variables}).encode(), headers=headers, method="POST")
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                result = json.loads(response.read() or b"{}")
        except urllib.error.HTTPError as error:
            fail(f"GitHub GraphQL failed with HTTP {error.code}: {error.read().decode(errors='replace')[:500]}")
        if result.get("errors"):
            fail(f"GitHub GraphQL failed: {json.dumps(result['errors'])[:500]}")
        return result.get("data", {})


def agent_branch_key(ref):
    """Jira key encoded in an agent branch name (`agent/kan-12-some-slug` -> `KAN-12`), or None."""
    match = AGENT_BRANCH.fullmatch(ref or "")
    return match.group(1).upper() if match else None


def open_agent_pull(github, key, base):
    """The open pull request from this repository's `agent/<key>-*` branch to `base`, or None (a re-run updates it)."""
    pulls = github.request("GET", f"/pulls?state=open&per_page=100&base={base}")
    mine = [p for p in pulls if agent_branch_key(p["head"]["ref"]) == key and (p["head"].get("repo") or {}).get("full_name") == github.repo]
    if len(mine) > 1:
        fail(f"{key} has {len(mine)} open agent pull requests ({', '.join(str(p['number']) for p in mine)}); close all but one")
    return mine[0] if mine else None


def pull_for_branch(github, branch):
    """The open pull request whose head is `branch` in this repository, or None."""
    owner = github.repo.split("/")[0]
    pulls = github.request("GET", f"/pulls?state=open&head={owner}:{branch}")
    return pulls[0] if pulls else None


def upsert_comment(github, number, marker, body):
    """Create or replace the pull-request comment that carries `marker`."""
    existing = next((c for c in github.request("GET", f"/issues/{number}/comments?per_page=100") if marker in c["body"]), None)
    if existing:
        github.request("PATCH", f"/issues/comments/{existing['id']}", {"body": body})
    else:
        github.request("POST", f"/issues/{number}/comments", {"body": body})


def ci_failures(github, head_sha, workflow="ci.yml"):
    """Short description of the failed jobs and steps of the latest CI run for `head_sha`, or "" when it did not fail."""
    runs = github.request("GET", f"/actions/workflows/{workflow}/runs?head_sha={head_sha}&per_page=10").get("workflow_runs", [])
    completed = [run for run in runs if run.get("status") == "completed"]
    if not completed or completed[0].get("conclusion") == "success":
        return ""
    run = completed[0]
    jobs = github.request("GET", f"/actions/runs/{run['id']}/jobs?per_page=100").get("jobs", [])
    lines = [f"CI run {run['html_url']} concluded {run.get('conclusion')}."]
    for job in jobs:
        if job.get("conclusion") not in ("failure", "timed_out", "cancelled"):
            continue
        steps = [step["name"] for step in job.get("steps", []) if step.get("conclusion") == "failure"]
        lines.append(f"- job '{job['name']}' {job['conclusion']}" + (f" in step(s): {', '.join(steps)}" if steps else ""))
    return "\n".join(lines)


def set_draft(github, pull, draft):
    """Mark a pull request as draft or as ready for review; no-op when it already is."""
    if bool(pull.get("draft")) == bool(draft):
        return
    mutation = "convertPullRequestToDraft" if draft else "markPullRequestReadyForReview"
    github.graphql(f"mutation($id: ID!) {{ {mutation}(input: {{pullRequestId: $id}}) {{ clientMutationId }} }}", {"id": pull["node_id"]})


def jira_status(jira, key):
    """(name, category key) of the issue's current Jira status; the category is new, indeterminate or done."""
    status = jira.request("GET", f"/issue/{key}?fields=status")["fields"]["status"]
    return status["name"], (status.get("statusCategory") or {}).get("key", "")


def adf(text):
    paragraphs = [{"type": "paragraph", "content": [{"type": "text", "text": line}]} for line in text.splitlines() if line.strip()]
    return {"type": "doc", "version": 1, "content": paragraphs or [{"type": "paragraph", "content": [{"type": "text", "text": "-"}]}]}


def jira_comment(jira, key, text):
    jira.request("POST", f"/issue/{key}/comment", {"body": adf(text)})


def move_to(jira, key, target):
    """Move an issue forward towards `target` through permitted transitions; never backward (JI-5)."""
    goal = STATUS_RANK[target.casefold()]
    for _ in range(4):
        current = jira.request("GET", f"/issue/{key}?fields=status")["fields"]["status"]["name"]
        rank = STATUS_RANK.get(current.casefold())
        if rank is None:
            fail(f"{key} is in the unknown status '{current}'; expected one of {', '.join(STATUS_RANK)}")
        if rank >= goal:
            print(f"{key} is {current}; {target} not needed")
            return
        options = jira.request("GET", f"/issue/{key}/transitions").get("transitions", [])
        ahead = [(STATUS_RANK.get(t["to"]["name"].casefold(), -1), t) for t in options]
        ahead = [(r, t) for r, t in ahead if rank < r <= goal]
        if not ahead:
            fail(f"{key} cannot move from {current} to {target}; available: {', '.join(t['to']['name'] for t in options) or 'none'}")
        _, step = max(ahead, key=lambda item: item[0])
        jira.request("POST", f"/issue/{key}/transitions", {"transition": {"id": step["id"]}})
        print(f"Transitioned {key}: {current} -> {step['to']['name']}")
    fail(f"{key} did not reach {target}")


def _normal(text):
    return re.sub(r"\s+", " ", text).strip().casefold()


def _plain(node):
    if node.get("type") == "text":
        return node.get("text", "")
    return "".join(_plain(child) for child in node.get("content", []))


def tick_tasks(node, passed_texts):
    """Mark ADF checklist items (taskItem) whose text equals a passed criterion as DONE; return how many changed."""
    changed = 0
    if node.get("type") == "taskItem" and node.get("attrs", {}).get("state") != "DONE" and _normal(_plain(node)) in passed_texts:
        node.setdefault("attrs", {})["state"] = "DONE"
        changed += 1
    for child in node.get("content", []):
        changed += tick_tasks(child, passed_texts)
    return changed


def tick_jira_criteria(jira, key, passed_texts):
    """Tick passed criteria in the issue description when it is a checklist; return the number ticked."""
    description = jira.request("GET", f"/issue/{key}?fields=description")["fields"].get("description")
    if not description:
        return 0
    changed = tick_tasks(description, {_normal(text) for text in passed_texts})
    if changed:
        jira.request("PUT", f"/issue/{key}", {"fields": {"description": description}})
    return changed
