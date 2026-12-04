#!/usr/bin/env python3
"""Story resolution and acceptance-criteria bookkeeping shared by steps 3a (implement) and 3b (verify).

Nothing here calls an LLM. The requirements register in docs/requirements/ stays the source of truth:
a Jira Story is found through its `jira-sync-<requirement>-<id>` label (JI-6), and acceptance criteria
are the `- [ ]` items of the Story section, identified by position (`<story>-AC<n>`).
"""
from __future__ import annotations

import re
from dataclasses import dataclass
from pathlib import Path

import sync_jira_work_items as sync

fail = sync.fail


@dataclass(frozen=True)
class Story:
    document_id: str
    story_id: str
    status: str
    path: Path


@dataclass(frozen=True)
class Criterion:
    id: str
    checked: bool
    text: str
    line: int


def issue_key(value, project_key):
    value = str(value).strip().upper()
    if re.fullmatch(r"\d+", value):
        return f"{project_key}-{value}"
    if re.fullmatch(r"[A-Z][A-Z0-9]+-\d+", value):
        return value
    fail(f"'{value}' is not a Jira issue key or number")


def requirement_files(requirements):
    root = Path(requirements)
    return [root] if root.is_file() else sorted(root.glob("*.md"))


def section_bounds(lines, story_id):
    """Return (start, end) line indexes of the `##### <story_id>` section, or None."""
    for index, line in enumerate(lines):
        if line.startswith(f"##### {story_id} "):
            end = next((j for j in range(index + 1, len(lines)) if re.match(r"#{1,5} ", lines[j])), len(lines))
            return index, end
    return None


def find_story_file(requirements, story_id):
    hits = [f for f in requirement_files(requirements) if section_bounds(f.read_text(encoding="utf-8").split("\n"), story_id)]
    if len(hits) != 1:
        fail(f"Story {story_id} must be described in exactly one requirements file; found {len(hits)}")
    return hits[0]


def resolve_story(requirements, labels):
    """Find the approved Story whose idempotency label is on the Jira issue."""
    matches = []
    for document_id, title, text in sync.requirement_sections(requirements):
        if not sync.is_approved(title, text):
            continue
        for item_id, (role, status) in sync.backlog_items(text).items():
            if role == "story" and sync.sync_label(document_id, item_id) in labels:
                matches.append((document_id, item_id, status))
    if len(matches) != 1:
        fail(f"The Jira issue maps to {len(matches)} approved Stories in {requirements}; expected exactly one (label jira-sync-<requirement>-<id>)")
    document_id, story_id, status = matches[0]
    return Story(document_id, story_id, status, find_story_file(requirements, story_id))


def story_text(story):
    lines = story.path.read_text(encoding="utf-8").split("\n")
    start, end = section_bounds(lines, story.story_id)
    return "\n".join(lines[start:end]).strip()


def acceptance_criteria(lines, story_id):
    """Story acceptance criteria in document order; ids are positional (`<story>-AC<n>`)."""
    bounds = section_bounds(lines, story_id)
    if not bounds:
        fail(f"Story {story_id} not found")
    start, end = bounds
    heading = next((i for i in range(start, end) if lines[i].strip() == "**Acceptance criteria**"), None)
    if heading is None:
        fail(f"Story {story_id} has no '**Acceptance criteria**' list")
    criteria = []
    for index in range(heading + 1, end):
        match = re.fullmatch(r"- \[( |x)\] (.+)", lines[index])
        if match:
            criteria.append(Criterion(f"{story_id}-AC{len(criteria) + 1}", match.group(1) == "x", match.group(2), index))
        elif lines[index].strip():
            break
    return criteria


def set_row_status(text, story_id, status):
    """Set the Delivery status cell of the batch-table row (columns: ID|Type|Summary|Points|Priority|Delivery status|...)."""
    pattern = rf"^(\| {re.escape(story_id)} \|(?:[^|\n]*\|){{4}}\s*)({'|'.join(sync.STATUSES)})(\s*\|)"
    updated, count = re.subn(pattern, rf"\g<1>{status}\g<3>", text, count=1, flags=re.MULTILINE)
    if count != 1:
        fail(f"Batch table row for {story_id} not found")
    return updated


def apply_verification(text, story_id, passed_ids, done, evidence):
    """Tick the passed criteria; when `done`, set the batch row and the Delivery status line to Done."""
    lines = text.split("\n")
    for criterion in acceptance_criteria(lines, story_id):
        if criterion.id in passed_ids and not criterion.checked:
            lines[criterion.line] = lines[criterion.line].replace("- [ ]", "- [x]", 1)
    if not done:
        return "\n".join(lines)
    start, end = section_bounds(lines, story_id)
    for index in range(start, end):
        if lines[index].startswith("**Delivery status:**"):
            earlier = lines[index][len("**Delivery status:**"):].strip()
            lines[index] = f"**Delivery status:** Done. {evidence} Earlier note: {earlier}"
    return set_row_status("\n".join(lines), story_id, "Done")


def neutralize(text, story_id):
    """Blank what verification may legitimately change (ticks, status), so two versions can be compared."""
    lines = text.split("\n")
    start, end = section_bounds(lines, story_id)
    for index in range(start, end):
        if lines[index].startswith("**Delivery status:**"):
            lines[index] = "**Delivery status:**"
        elif lines[index].startswith("- [x] "):
            lines[index] = "- [ ] " + lines[index][6:]
    return set_row_status("\n".join(lines), story_id, "To Do")


def row_status(text, story_id):
    """Delivery status of the Story's batch-table row, or None when the row is missing."""
    match = re.search(rf"^\| {re.escape(story_id)} \|(?:[^|\n]*\|){{4}}\s*({'|'.join(sync.STATUSES)})\s*\|", text, flags=re.MULTILINE)
    return match.group(1) if match else None
