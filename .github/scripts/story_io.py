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
# In Progress when work starts, Quality Gate while a PR is verified, Ready for Release when every
# criterion passed. Done is reached by sync_jira_work_items.py when the requirement change merges.
STATUS_RANK = {"empty": 0, "backlog": 0, "to do": 0, "in progress": 1, "quality gate": 2, "ready for release": 3, "done": 4}
IN_PROGRESS, QUALITY_GATE, READY_FOR_RELEASE = "In Progress", "Quality Gate", "Ready for Release"
BOT = ("-c", "user.name=vlogger-story-agent", "-c", "user.email=vlogger-story-agent@users.noreply.github.com")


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
