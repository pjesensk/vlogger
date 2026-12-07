#!/usr/bin/env python3
"""What an implementing agent may change and run, and how its report is validated (steps 3a and 3b).

Deterministic and LLM-free. The same policy is applied twice: by the sandbox tools while the agents
work (implement_story.py) and again on the finished pull request (verify_story.py).
"""
from __future__ import annotations

import json
import os
import re
import shlex
import subprocess
import sys
import time
from pathlib import Path

from story_common import fail

ALLOWED_PREFIXES = ("frontend/", "backend/", "simhub/", "docs/", "README.md")
# Governed by another role or by the pipeline itself: workflows, gates, specification, architecture, images.
DENIED_PREFIXES = (
    ".github/", "agents/", "backend/config/", "docs/requirements/", "docs/architecture/", "docs/spec.md", "docs/plan.md",
    "docs/tasks.md", "frontend/analysis_options.yaml", "AGENTS.md", "AI_CONTEXT.md", "quality-gates.sh", "compose.yaml",
)
DENIED_NAMES = ("Containerfile", "Dockerfile", "compose.yaml", "quality-gates.sh")
MANIFEST_DIR = "docs/verification"
# cwd -> permitted command prefixes. No shell, no pipes; arguments are validated in validate_command.
CHECK_COMMANDS = {
    "frontend": (("flutter", "test"), ("flutter", "analyze")),
    "backend": (("./gradlew", "test"),),
    "simhub/engine": (("python", "-m", "pytest"),),
}
CHECK_FLAGS = {"--tests", "--coverage", "-q", "--plain-name", "--name"}
COMPONENT_OF = {"frontend/": "flutter", "backend/": "backend", "simhub/": "simhub"}
SECRET_ENV = re.compile(r"(TOKEN|SECRET|PASSWORD|API_KEY|CREDENTIAL|^JIRA_|^LLM_|^GH_|^ACTIONS_)", re.IGNORECASE)


def path_violation(path):
    """Return the reason an agent must not change `path`, or None."""
    clean = os.path.normpath(path).replace(os.sep, "/")
    name = clean.rsplit("/", 1)[-1]
    if clean.startswith("/") or clean == ".." or clean.startswith("../"):
        return f"{path}: outside the repository"
    if clean == ".git" or clean.startswith(".git/") or name.startswith(".env"):
        return f"{path}: protected file"
    if clean.startswith(DENIED_PREFIXES) or name in DENIED_NAMES:
        return f"{path}: governed by another role (workflow, gate, specification, architecture or image definition)"
    if not clean.startswith(ALLOWED_PREFIXES):
        return f"{path}: outside the writable areas {', '.join(ALLOWED_PREFIXES)}"
    return None


def readable(path):
    """True when an agent may read `path` (the repository, minus VCS data and local secrets)."""
    clean = os.path.normpath(path).replace(os.sep, "/")
    name = clean.rsplit("/", 1)[-1]
    return not (clean.startswith("/") or clean == ".." or clean.startswith("../") or clean.startswith(".git/") or name.startswith(".env"))


def changed_components(paths):
    return sorted({component for path in paths for prefix, component in COMPONENT_OF.items() if path.startswith(prefix)})


def validate_command(cwd, command):
    """Parse an allowlisted check command into an argv list; anything else fails."""
    prefixes = CHECK_COMMANDS.get(cwd)
    if prefixes is None:
        fail(f"Check cwd '{cwd}' is not allowed; use one of {', '.join(CHECK_COMMANDS)}")
    tokens = shlex.split(command)
    prefix = next((p for p in prefixes if tuple(tokens[: len(p)]) == p), None)
    if prefix is None:
        fail(f"Command '{command}' is not allowed in {cwd}")
    for token in tokens[len(prefix):]:
        if token in CHECK_FLAGS:
            continue
        if not re.fullmatch(r"[A-Za-z0-9_][A-Za-z0-9_./:*#=-]*", token) or ".." in token:
            fail(f"Argument '{token}' of '{command}' is not allowed")
    return tokens


def validate_manifest(manifest, story_id, open_ids, all_ids):
    """The manifest covers every open criterion (and only criteria of the Story), each with allowlisted checks."""
    if not isinstance(manifest, dict) or manifest.get("story") != story_id or not isinstance(manifest.get("acceptance"), list):
        fail(f"Manifest must be an object for story {story_id} with an 'acceptance' list")
    entries = manifest["acceptance"]
    if not all(isinstance(entry, dict) for entry in entries):
        fail("Every manifest acceptance entry must be an object")
    ids = [str(entry.get("id")) for entry in entries]
    if len(set(ids)) != len(ids) or not set(open_ids) <= set(ids) <= set(all_ids):
        fail(f"Manifest ids {sorted(ids)} must be unique, cover the open criteria {sorted(open_ids)}, and belong to {story_id}")
    for entry in entries:
        if entry.get("status") == "blocked":
            if not str(entry.get("reason", "")).strip():
                fail(f"{entry['id']} is blocked without a reason")
        elif entry.get("status") == "implemented":
            checks = entry.get("checks")
            if not isinstance(checks, list) or not checks:
                fail(f"{entry['id']} is implemented without a check")
            for check in checks:
                if not isinstance(check, dict) or not str(check.get("name", "")).strip():
                    fail(f"{entry['id']} has a check without a name")
                validate_command(check.get("cwd"), str(check.get("command", "")))
        else:
            fail(f"{entry.get('id')} has status '{entry.get('status')}'; expected implemented or blocked")


def feature_entries(manifest, feature_id):
    """Validate Feature manifest identity and return its unique Story-to-Jira entries."""
    def jira_key(value):
        return isinstance(value, str) and re.fullmatch(r"[A-Z][A-Z0-9]+-\d+", value)

    if not isinstance(manifest, dict) or set(manifest) != {"feature", "jira", "stories"} or manifest["feature"] != feature_id or not jira_key(manifest["jira"]):
        fail(f"Invalid Feature manifest for {feature_id}")
    entries = manifest["stories"]
    if not isinstance(entries, list) or not entries:
        fail("Feature manifest must contain at least one child Story")
    ids, keys = set(), {manifest["jira"]}
    for item in entries:
        if (not isinstance(item, dict) or not isinstance(item.get("story"), str) or not item["story"]
                or not jira_key(item.get("jira")) or item["story"] in ids or item["jira"] in keys):
            fail("Feature manifest contains an invalid or duplicate child Story or Jira key")
        ids.add(item["story"])
        keys.add(item["jira"])
    return entries


def validate_feature_scope(manifest, scope):
    """Check that a rerun is continuing the exact Jira child scope recorded previously."""
    entries = feature_entries(manifest, scope.feature_id)
    if manifest["jira"] != scope.key:
        fail("Existing Feature PR manifest does not match the requested Feature")
    recorded = {(item["story"], item["jira"]) for item in entries}
    actual = {(story.story_id, scope.jira_issues[index + 1]["key"]) for index, story in enumerate(scope.stories)}
    if recorded != actual:
        fail("Feature Jira child set changed since the PR manifest was created; refusing to extend or shrink an existing run")
    return entries


def extract_object(response):
    """Parse the JSON object in an agent response, tolerating prose and code fences around it."""
    text = str(response)
    start, end = text.find("{"), text.rfind("}")
    if start < 0 or end <= start:
        fail("Agent response contains no JSON object")
    try:
        return json.loads(text[start : end + 1])
    except json.JSONDecodeError as error:
        fail(f"Agent response is not valid JSON: {error}")


def clean_env():
    """Environment for repository code and agent commands: no Jira, LLM or GitHub credentials."""
    return {key: value for key, value in os.environ.items() if not SECRET_ENV.search(key)}


def run_check(root, check, timeout=1800):
    """Run one allowlisted check without credentials; return its result record."""
    argv = validate_command(check["cwd"], check["command"])
    if argv[0] == "python":
        argv[0] = sys.executable
    started = time.time()
    try:
        process = subprocess.run(argv, cwd=Path(root) / check["cwd"], capture_output=True, text=True, timeout=timeout, env=clean_env())
        code, output = process.returncode, process.stdout + process.stderr
    except subprocess.TimeoutExpired:
        code, output = 124, "timed out"
    except OSError as error:
        code, output = 127, str(error)
    return {"name": check["name"], "cwd": check["cwd"], "command": check["command"], "exit_code": code,
            "seconds": round(time.time() - started, 1), "tail": output[-3000:]}
