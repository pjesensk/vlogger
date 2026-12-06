#!/usr/bin/env python3
"""Markdown <-> Atlassian Document Format (ADF) for the requirements register. Deterministic, no network, no LLM.

Jira descriptions are rendered from the register by this code, never by an LLM, so every synchronization produces
the same text. Checkbox lines become ADF checklist items whose text is the raw register line, because
verify_story.py ticks Jira criteria by that text; ticks already present in Jira are kept (they only move forward).
"""
from __future__ import annotations

import re
import uuid


def _text(value, marks=None):
    node = {"type": "text", "text": value}
    if marks:
        node["marks"] = marks
    return node


def inline(text):
    nodes = []
    for part in re.split(r"(\*\*[^*]+\*\*|`[^`]+`)", text):
        if not part:
            continue
        if re.fullmatch(r"\*\*[^*]+\*\*", part):
            nodes.append(_text(part[2:-2], [{"type": "strong"}]))
        elif re.fullmatch(r"`[^`]+`", part):
            nodes.append(_text(part[1:-1], [{"type": "code"}]))
        else:
            nodes.append(_text(part))
    return nodes or [_text(" ")]


class _Builder:
    def __init__(self, seed):
        self.seed, self.counter, self.blocks, self.paragraph, self.list = seed, 0, [], [], (None, None)

    def local_id(self):
        self.counter += 1
        return str(uuid.uuid5(uuid.NAMESPACE_URL, f"{self.seed}:{self.counter}"))

    def flush(self, close_list=True):
        if self.paragraph:
            content = []
            for position, line in enumerate(self.paragraph):
                if position:
                    content.append({"type": "hardBreak"})
                content.extend(inline(line))
            self.blocks.append({"type": "paragraph", "content": content})
            self.paragraph = []
        if close_list:
            self.list = (None, None)

    def item(self, kind, node):
        self.flush(close_list=False)
        if self.list[0] != kind:
            container = {"type": "taskList", "attrs": {"localId": self.local_id()}, "content": []} if kind == "task" else \
                {"type": "orderedList" if kind == "ordered" else "bulletList", "content": []}
            self.blocks.append(container)
            self.list = (kind, container)
        self.list[1]["content"].append(node)


def markdown_to_adf(markdown, seed="item"):
    """Convert the Markdown subset used in the register to ADF; ids derive from `seed` and position."""
    lines, build, index = markdown.split("\n"), _Builder(seed), 0
    while index < len(lines):
        line = lines[index].rstrip()
        stripped = line.strip()
        index += 1
        task = re.fullmatch(r"\s*[-*] \[( |x)\] (.+)", line)
        bullet = re.fullmatch(r"\s*[-*] (.+)", line)
        ordered = re.fullmatch(r"\s*\d+\. (.+)", line)
        heading = re.fullmatch(r"(#{1,6}) (.+)", line)
        if line.startswith("```"):
            build.flush()
            body = []
            while index < len(lines) and not lines[index].startswith("```"):
                body.append(lines[index])
                index += 1
            index += 1
            code = "\n".join(body)
            build.blocks.append({"type": "codeBlock", "content": [_text(code)]} if code else {"type": "codeBlock"})
        elif not stripped:
            build.flush()
        elif task:
            build.item("task", {"type": "taskItem", "attrs": {"localId": build.local_id(), "state": "DONE" if task.group(1) == "x" else "TODO"},
                                "content": [_text(task.group(2))]})
        elif bullet:
            build.item("bullet", {"type": "listItem", "content": [{"type": "paragraph", "content": inline(bullet.group(1))}]})
        elif ordered:
            build.item("ordered", {"type": "listItem", "content": [{"type": "paragraph", "content": inline(ordered.group(1))}]})
        elif heading:
            build.flush()
            build.blocks.append({"type": "heading", "attrs": {"level": len(heading.group(1))}, "content": inline(heading.group(2))})
        elif stripped.startswith("|"):
            build.flush()
            if not re.fullmatch(r"\|[\s:|-]+\|?", stripped):
                cells = [cell.strip() for cell in stripped.strip("|").split("|")]
                build.blocks.append({"type": "paragraph", "content": inline(" · ".join(cells))})
        else:
            if build.list[0]:
                build.flush()
            build.paragraph.append(stripped)
    build.flush()
    return {"type": "doc", "version": 1, "content": build.blocks or [{"type": "paragraph", "content": [_text("-")]}]}


def with_provenance(adf, where):
    """Append the note that the text is generated from the register and overwritten by the next synchronization."""
    note = f"Generated from the requirements register ({where}). Edit the register, not this text: the next synchronization overwrites it."
    adf["content"].append({"type": "paragraph", "content": [_text(note)]})
    return adf


def plain(node):
    kind = node.get("type")
    if kind == "text":
        return node.get("text", "")
    if kind == "hardBreak":
        return " "
    return "".join(plain(child) for child in node.get("content", []))


def normal(text):
    return re.sub(r"\s+", " ", text).strip().casefold()


def to_text(node):
    """Readable Markdown-like text of an ADF document (for example a Jira ticket description given to an agent)."""
    if not node:
        return ""
    kind, children = node.get("type"), node.get("content", [])
    if kind == "text":
        return node.get("text", "")
    if kind == "hardBreak":
        return "\n"
    if kind in ("paragraph", "listItem", "taskItem"):
        return " ".join(part for part in (to_text(child) for child in children) if part) if kind != "paragraph" else "".join(to_text(child) for child in children)
    if kind == "heading":
        return "#" * int(node.get("attrs", {}).get("level", 1)) + " " + "".join(to_text(child) for child in children)
    if kind == "bulletList":
        return "\n".join("- " + to_text(child) for child in children)
    if kind == "orderedList":
        return "\n".join(f"{number}. " + to_text(child) for number, child in enumerate(children, 1))
    if kind == "taskList":
        return "\n".join(f"- [{'x' if child.get('attrs', {}).get('state') == 'DONE' else ' '}] " + to_text(child) for child in children)
    if kind == "codeBlock":
        return "```\n" + "".join(to_text(child) for child in children) + "\n```"
    return "\n\n".join(part for part in (to_text(child) for child in children) if part).strip()


def outline(node, out=None):
    """Formatting-insensitive signature of an ADF document: kind, tick state and text of each block."""
    out = [] if out is None else out
    kind = node.get("type")
    if kind in ("paragraph", "heading", "taskItem", "codeBlock"):
        out.append((kind, node.get("attrs", {}).get("state", ""), normal(plain(node))))
        return out
    for child in node.get("content", []):
        outline(child, out)
    return out


def done_items(node, found=None):
    found = set() if found is None else found
    if node.get("type") == "taskItem" and node.get("attrs", {}).get("state") == "DONE":
        found.add(normal(plain(node)))
    for child in node.get("content", []):
        done_items(child, found)
    return found


def keep_done(new, old):
    """Tick the checklist items of `new` that are already DONE in `old`; return how many were ticked."""
    done, changed = done_items(old or {}), 0

    def walk(node):
        nonlocal changed
        if node.get("type") == "taskItem" and node.get("attrs", {}).get("state") != "DONE" and normal(plain(node)) in done:
            node["attrs"]["state"] = "DONE"
            changed += 1
        for child in node.get("content", []):
            walk(child)

    walk(new)
    return changed


# The GitOps verification adds a platform checklist to an issue whose register section has none yet, followed by this note
# (the text must equal ADDED_NOTE in the GitOps repository's agents/orchestrator/src/factory_agent/tools/jira.py).
PIPELINE_NOTE = "Added by the GitOps verification (no platform acceptance criteria in the register yet). Ticked by successful runs."


def keep_pipeline_platform(new, old):
    """Carry the platform checklist the GitOps pipeline added (label, checklist, note) from `old` into `new` when the register
    has no platform list of its own, so a synchronization does not delete it or its ticks. Inserted before the provenance
    paragraph. Returns True when it was carried over. A register list, once written, replaces it on the next run."""
    blocks = (old or {}).get("content") or []
    for i in range(len(blocks) - 2):
        label, checklist, note = blocks[i], blocks[i + 1], blocks[i + 2]
        if (normal(plain(note)) == normal(PIPELINE_NOTE) and checklist.get("type") == "taskList"
                and normal(plain(label)).rstrip(":") == "platform acceptance criteria"):
            if any(normal(plain(b)).rstrip(":") == "platform acceptance criteria" for b in new.get("content", [])):
                return False
            content = new.setdefault("content", [])
            at = len(content) - 1 if content and "Generated from the requirements register" in plain(content[-1]) else len(content)
            content[at:at] = [label, checklist, note]
            return True
    return False
