#!/usr/bin/env python3
"""AWS Strands agents for step 3a: one developer agent per acceptance criterion, a gate fixer and a reviewer.

Every agent works through the sandbox tools below. They read the repository, write only paths allowed by
story_policy.path_violation and run only allowlisted checks, without any credential in the environment.
The script, not an agent, decides which checks count, commits, and talks to Jira and GitHub.
"""
from __future__ import annotations

import fnmatch
import json
import os
import subprocess
from pathlib import Path

import story_policy as policy
from story_common import fail

MAX_FILE_CHARS = 60_000
MAX_LISTED = 400


def model():
    """The same OpenAI-compatible endpoint as the Jira synchronization (LLM_URL, LLM_TOKEN, LLM_MODEL)."""
    missing = [name for name in ("LLM_URL", "LLM_TOKEN", "LLM_MODEL") if not os.environ.get(name)]
    if missing:
        fail("Missing required environment variable(s): " + ", ".join(missing))
    from strands.models.openai import OpenAIModel

    # client_args lets Strands create its own async client (a sync OpenAI client cannot be awaited).
    return OpenAIModel(client_args={"base_url": os.environ["LLM_URL"], "api_key": os.environ["LLM_TOKEN"]}, model_id=os.environ["LLM_MODEL"])


class Workspace:
    """Sandbox tools bound to one repository checkout. `changed` collects every file an agent wrote."""

    def __init__(self, root):
        self.root = Path(root).resolve()
        self.changed = set()

    def resolve(self, path):
        target = (self.root / path).resolve()
        if target != self.root and self.root not in target.parents:
            raise ValueError(f"{path}: outside the repository")
        return target, ("." if target == self.root else target.relative_to(self.root).as_posix())

    def write(self, path, change):
        try:
            target, relative = self.resolve(path)
            reason = policy.path_violation(relative)
            if reason:
                return f"ERROR: {reason}"
            current = target.read_text(encoding="utf-8") if target.is_file() else None
            updated = change(current)
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text(updated, encoding="utf-8")
            self.changed.add(relative)
            return f"wrote {relative}"
        except (OSError, ValueError) as error:
            return f"ERROR: {error}"

    def read(self, path, start_line, end_line):
        try:
            target, relative = self.resolve(path)
            if not policy.readable(relative) or not target.is_file():
                return f"ERROR: {path} is not a readable file"
            lines = target.read_text(encoding="utf-8", errors="replace").split("\n")
            first = max(start_line, 1)
            chosen = lines[first - 1 : end_line or len(lines)]
            text = "\n".join(f"{first + i:5} | {line}" for i, line in enumerate(chosen))
            return text[:MAX_FILE_CHARS] + ("\n... truncated; read a smaller range" if len(text) > MAX_FILE_CHARS else "")
        except (OSError, ValueError) as error:
            return f"ERROR: {error}"

    def listing(self, directory, pattern):
        output = subprocess.run(["git", "ls-files", "--cached", "--others", "--exclude-standard", "--", directory],
                                cwd=self.root, capture_output=True, text=True).stdout.split("\n")
        files = [f for f in output if f and fnmatch.fnmatch(f.rsplit("/", 1)[-1], pattern) and policy.readable(f)]
        return "\n".join(files[:MAX_LISTED]) + (f"\n... {len(files) - MAX_LISTED} more" if len(files) > MAX_LISTED else "")

    def search(self, regex, directory):
        process = subprocess.run(["git", "grep", "-n", "-I", "-E", "--untracked", "-e", regex, "--", directory],
                                 cwd=self.root, capture_output=True, text=True)
        lines = [line for line in process.stdout.split("\n") if line and policy.readable(line.split(":", 1)[0])]
        return "\n".join(lines[:200]) or "no matches"

    def check(self, cwd, command):
        print(f"  agent check: {cwd}$ {command}", flush=True)
        try:
            result = policy.run_check(self.root, {"name": "agent", "cwd": cwd, "command": command}, timeout=900)
        except RuntimeError as error:
            print(f"    rejected: {error}", flush=True)
            return f"ERROR: {error}"
        print(f"    exit {result['exit_code']} in {result['seconds']}s", flush=True)
        return f"exit code {result['exit_code']}\n{result['tail']}"


def sandbox_tools(workspace, write=True):
    """Strands tools bound to a workspace; a reviewer gets the read-only subset."""
    from strands import tool

    @tool
    def read_file(path: str, start_line: int = 1, end_line: int = 0) -> str:
        """Read a repository file with line numbers; end_line 0 means the end of the file.

        Args:
            path: Path relative to the repository root.
            start_line: First line to return.
            end_line: Last line to return, or 0 for the end of the file.
        """
        return workspace.read(path, start_line, end_line)

    @tool
    def list_files(directory: str = ".", pattern: str = "*") -> str:
        """List repository files under a directory whose file name matches a glob pattern.

        Args:
            directory: Directory relative to the repository root.
            pattern: Glob for the file name, for example "*.dart".
        """
        return workspace.listing(directory, pattern)

    @tool
    def search_code(regex: str, directory: str = ".") -> str:
        """Search repository files with an extended regular expression; returns path:line:text matches.

        Args:
            regex: Extended regular expression.
            directory: Directory relative to the repository root.
        """
        return workspace.search(regex, directory)

    @tool
    def write_file(path: str, content: str) -> str:
        """Create or overwrite a file in a writable area (frontend/, backend/, simhub/, docs/, README.md).

        Args:
            path: Path relative to the repository root.
            content: Complete new file content.
        """
        return workspace.write(path, lambda _: content)

    @tool
    def replace_in_file(path: str, old_text: str, new_text: str) -> str:
        """Replace exactly one occurrence of old_text with new_text in a writable file.

        Args:
            path: Path relative to the repository root.
            old_text: Text that occurs exactly once in the file.
            new_text: Replacement text.
        """
        def change(current):
            if current is None or current.count(old_text) != 1:
                raise ValueError(f"old_text must occur exactly once in {path}")
            return current.replace(old_text, new_text, 1)

        return workspace.write(path, change)

    @tool
    def run_check(cwd: str, command: str) -> str:
        """Run an allowlisted check and return its exit code and output tail.

        Allowed: cwd "frontend" with "flutter test [paths]" or "flutter analyze"; cwd "backend" with
        "./gradlew test [--tests Name]"; cwd "simhub/engine" with "python -m pytest [paths]".

        Args:
            cwd: Component directory.
            command: Command line without shell syntax.
        """
        return workspace.check(cwd, command)

    read_only = [read_file, list_files, search_code]
    return read_only + [write_file, replace_in_file, run_check] if write else read_only


def new_agent(system_prompt, tools):
    from strands import Agent

    return Agent(model=model(), system_prompt=system_prompt, tools=tools, callback_handler=None)


def ask(worker, prompt):
    """Invoke an agent while turning provider failures into safe workflow errors."""
    try:
        return worker(prompt)
    except Exception as error:
        raise RuntimeError(
            f"LLM agent invocation failed ({type(error).__name__}). Check LLM_URL, LLM_MODEL and provider permissions."
        ) from error


def ask_json(worker, prompt, required):
    """Ask an agent for a JSON report; one corrective follow-up when the answer is not usable."""
    response = ask(worker, prompt)
    for attempt in range(2):
        try:
            report = policy.extract_object(response)
            missing = sorted(set(required) - set(report))
            if missing:
                fail(f"missing keys {missing}")
            return report
        except RuntimeError as error:
            if attempt:
                fail(f"Agent did not return a usable report: {error}")
            response = ask(worker, f"Your last answer was not usable ({error}). Reply with only the JSON object described before.")


def skill(root, name):
    return (Path(root) / "agents" / "skills" / f"{name}.md").read_text(encoding="utf-8")


def previous_attempt(ci_failure="", feedback=""):
    """What an earlier run left on the pull request: the failed CI jobs and the findings in its description."""
    if not (ci_failure or feedback):
        return "FIRST ATTEMPT: no earlier pull request, no CI failure and no review finding."
    parts = ["THE BRANCH ALREADY HOLDS EARLIER WORK FROM A PREVIOUS RUN. Address every finding below at its root cause and keep "
             "what already works. Resolve each MAJOR finding about your criterion before you report it as implemented, and "
             "propose checks that prove the finding is fixed."]
    if ci_failure:
        parts.append("CI FAILED ON THE PULL REQUEST:\n" + ci_failure)
    if feedback:
        parts.append("FINDINGS FROM THE PULL REQUEST DESCRIPTION (criteria status, quality gates, agent review):\n" + feedback)
    return "\n\n".join(parts)


def context_block(story, story_markdown, architecture, prior, ci_failure="", feedback=""):
    return "\n\n".join([
        f"JIRA ISSUE: {story['key']} ({story['summary']})",
        f"REQUIREMENT {story['document_id']}, STORY {story['story_id']} (source of truth):\n{story_markdown}",
        "SOLUTION ARCHITECTURE:\n" + (architecture or "none approved yet; follow docs/plan.md"),
        "REPORTS FROM CRITERIA ALREADY HANDLED IN THIS RUN:\n" + (json.dumps(prior, indent=2) if prior else "none"),
        previous_attempt(ci_failure, feedback),
    ])
