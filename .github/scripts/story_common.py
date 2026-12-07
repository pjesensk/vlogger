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
import story_flow

fail = sync.fail
FEATURE_ISSUE_TYPES = {"feature", "epic"}


def is_feature_issue(issue):
    """Return whether Jira uses this issue as the feature-level work scope."""
    issue_type = (issue.get("fields", {}).get("issuetype") or {}).get("name", "").casefold()
    return issue_type in FEATURE_ISSUE_TYPES


@dataclass(frozen=True)
class Story:
    document_id: str
    story_id: str
    status: str
    path: Path


@dataclass(frozen=True)
class WorkScope:
    """One Story (legacy dispatch) or a Feature plus all its direct child Stories."""
    key: str
    summary: str
    feature: bool
    stories: tuple[Story, ...]
    jira_issues: tuple[dict, ...]
    feature_id: str | None = None

    @property
    def manifest_id(self):
        return self.feature_id or self.stories[0].story_id

    @property
    def transition_keys(self):
        return [issue['key'] for issue in self.jira_issues[1:]] + [self.key] if self.feature else [self.key]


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
    """Find the Story whose idempotency label is on the Jira issue (the register on the default branch is approved)."""
    matches = []
    for document_id, title, text in sync.requirement_sections(requirements):
        for item_id, (role, status) in sync.backlog_items(text).items():
            if role == "story" and sync.sync_label(document_id, item_id) in labels:
                matches.append((document_id, item_id, status))
    if len(matches) != 1:
        fail(f"The Jira issue maps to {len(matches)} Stories in {requirements}; expected exactly one (label jira-sync-<requirement>-<id>)")
    document_id, story_id, status = matches[0]
    return Story(document_id, story_id, status, find_story_file(requirements, story_id))


def register_items(requirements):
    """Approved register items indexed by Jira idempotency label; fail on collisions."""
    items, ids = {}, set()
    for document_id, _, text in sync.requirement_sections(requirements):
        for item_id, (role, status) in sync.backlog_items(text).items():
            label = sync.sync_label(document_id, item_id)
            if label in items or item_id in ids:
                fail(f"Register item {item_id} or label {label} maps to more than one Feature or Story")
            ids.add(item_id)
            items[label] = (document_id, item_id, role, status)
    return items


def resolve_feature(requirements, feature_issue, child_issues, *, dispatch=True):
    """Resolve Jira's complete direct-child set into one approved Feature and its same-requirement Stories."""
    items = register_items(requirements)
    feature_labels = [label for label in feature_issue["fields"].get("labels", []) if label in items]
    if len(feature_labels) != 1 or items[feature_labels[0]][2] != "feature":
        fail(f"Feature {feature_issue['key']} maps to {len(feature_labels)} approved Features; expected exactly one")
    document_id, feature_id, _, _ = items[feature_labels[0]]
    if not child_issues:
        fail(f"Feature {feature_issue['key']} has no direct child Stories")
    stories, seen, keys = [], set(), {feature_issue['key']}
    child_issues = sorted(child_issues, key=lambda child: child['key'])
    for child in child_issues:
        key = child['key']
        if issue_key(key, "") != key or key in keys:
            fail(f"Invalid or duplicate Jira child key {key}")
        keys.add(key)
        if (child.get("fields", {}).get("issuetype", {}).get("name", "").casefold() != "story"
                or (child.get("fields", {}).get("parent") or {}).get("key") != feature_issue["key"]):
            fail(f"Feature {feature_issue['key']} has a direct child that is not a Story with this Feature as parent: {child.get('key')}")
        matches = [label for label in child.get("fields", {}).get("labels", [])
                   if label in items]
        if len(matches) != 1 or items[matches[0]][2] != "story":
            fail(f"Child {child['key']} maps to {len(matches)} approved Stories; expected exactly one")
        child_doc, story_id, _, status = items[matches[0]]
        if child_doc != document_id:
            fail(f"Child {child['key']} maps to {child_doc}, not Feature {feature_issue['key']}'s requirement {document_id}")
        if story_id in seen:
            fail(f"More than one Jira child maps to Story {story_id}")
        seen.add(story_id)
        story = Story(child_doc, story_id, status, find_story_file(requirements, story_id))
        jira_status = child.get("fields", {}).get("status", {}).get("name", "")
        category = (child.get("fields", {}).get("status", {}).get("statusCategory") or {}).get("key", "")
        refusal = story_flow.implementation_refusal(jira_status, category)
        if dispatch and refusal:
            fail(f"Feature child {child['key']} cannot be included: {refusal}")
        if dispatch and jira_status.casefold() not in {"empty", "backlog", "to do", "in progress", "quality gate", "ready for release"}:
            fail(f"Feature child {key} has an unknown status: {jira_status!r}")
        stories.append(story)
    return WorkScope(feature_issue["key"], feature_issue["fields"]["summary"], True, tuple(stories),
                     tuple([feature_issue, *child_issues]), feature_id)


def resolve_scope(requirements, jira, key, issue, *, dispatch=True):
    """Resolve the dispatch target by Jira issue type; Jira's parent hierarchy defines Feature children."""
    fields = issue["fields"]
    issue_type = (fields.get("issuetype") or {}).get("name", "").casefold()
    if issue_type == "story":
        story = resolve_story(requirements, fields.get("labels", []))
        return WorkScope(key, fields["summary"], False, (story,), ({**issue, "key": key},))
    if issue_type not in FEATURE_ISSUE_TYPES:
        fail(f"{key} has Jira issue type '{(fields.get('issuetype') or {}).get('name', 'unknown')}'; expected Story or Epic (Feature)")
    children, token, tokens = [], None, set()
    while True:
        payload = {"jql": f'parent = "{key}"', "fields": ["summary", "issuetype", "parent", "labels", "status"], "maxResults": 100}
        if token:
            payload["nextPageToken"] = token
        page = jira.request("POST", "/search/jql", payload)
        if not isinstance(page.get("issues"), list):
            fail(f"Jira did not return a valid child list for {key}")
        children.extend(page["issues"])
        token = page.get("nextPageToken")
        if not token:
            if page.get("isLast") is False:
                fail(f"Jira returned an incomplete child list for {key}")
            break
        if token in tokens:
            fail(f"Jira repeated a child search page token for {key}")
        tokens.add(token)
    return resolve_feature(requirements, {"key": key, "fields": fields}, children, dispatch=dispatch)


def jira_key_for_story(scope, story):
    return jira_issue_for_story(scope, story)["key"]


def jira_issue_for_story(scope, story):
    return scope.jira_issues[scope.stories.index(story) + int(scope.feature)]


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


def neutralize_ticks(text, story_id):
    lines = text.split("\n")
    for criterion in acceptance_criteria(lines, story_id):
        lines[criterion.line] = lines[criterion.line].replace("- [x]", "- [ ]", 1)
    return "\n".join(lines)


def neutralize(text, story_id):
    """Blank what verification may legitimately change (ticks, status), so two versions can be compared."""
    lines = neutralize_ticks(text, story_id).split("\n")
    start, end = section_bounds(lines, story_id)
    for index in range(start, end):
        if lines[index].startswith("**Delivery status:**"):
            lines[index] = "**Delivery status:**"
    return set_row_status("\n".join(lines), story_id, "To Do")


def row_status(text, story_id):
    """Delivery status of the Story's batch-table row, or None when the row is missing."""
    match = re.search(rf"^\| {re.escape(story_id)} \|(?:[^|\n]*\|){{4}}\s*({'|'.join(sync.STATUSES)})\s*\|", text, flags=re.MULTILINE)
    return match.group(1) if match else None
