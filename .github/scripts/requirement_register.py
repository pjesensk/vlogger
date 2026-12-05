#!/usr/bin/env python3
"""The requirements register (`## ` sections of docs/requirements/*.md) at line level. Deterministic, no network.

Used by step 1 (requirement_to_spec.py) to find and replace one section without touching the others, and by
step 2b (sync_jira_work_items.py) to read a section's Jira requirement key, its Feature/Story subsections and the
sections a merged pull request changed.
"""
from __future__ import annotations

import re
import subprocess
from dataclasses import dataclass
from pathlib import Path

MARKER_LINE = re.compile(r"\*\*Jira requirement:\*\*\s*`?([A-Z][A-Z0-9]+-\d+)`?.*")
ITEM_HEADING = re.compile(r"#{4,5} (\S+) [—–-] (.+)")
CRITERIA_HEADING = "**Acceptance criteria**"
CHECKBOX = re.compile(r"- \[( |x)\] (.+)")
SPECIFICATION_CHECKBOX = "Proxy Product Owner approval for Jira work-item decomposition"
BACKLOG_CHECKBOX = "Proxy Product Owner approves this Jira batch for creation"
PENDING_SPECIFICATION = "- Approver name: _pending_ · Date: _pending_ · Decision/comments: _pending_"
PENDING_BACKLOG = "- Approver: _pending_ · Date: _pending_ · Jira schema checked: by the workflow at run time · Creation/verification evidence: the workflow log after merge"
STATUS_RANK = {"To Do": 0, "In Progress": 1, "Done": 2}


def fail(message):
    raise RuntimeError(message)


@dataclass(frozen=True)
class Span:
    path: Path
    start: int  # index of the `## ` heading line
    end: int  # exclusive
    title: str
    document_id: str


def document_id(title):
    """`Req. 1 — Name` -> `req-1`: the part of the heading before the first dash or colon separator."""
    return re.sub(r"[^a-z0-9]+", "-", re.split(r"\s*[—–:]\s+|\s+-\s+", title, maxsplit=1)[0].lower()).strip("-")


def fenced_flags(lines):
    """True for every line inside a fenced code block, including its fences."""
    flags, fenced = [], False
    for line in lines:
        opening = line.startswith("```")
        flags.append(fenced or opening)
        fenced ^= opening
    return flags


def files(requirements):
    root = Path(requirements)
    return [root] if root.is_file() else sorted(root.glob("*.md"))


def spans_in(path, lines):
    flags, heads = fenced_flags(lines), []
    for index, line in enumerate(lines):
        match = None if flags[index] else re.fullmatch(r"## (\S.*)", line)
        if match:
            heads.append((index, match.group(1).strip()))
    return [Span(Path(path), start, heads[n + 1][0] if n + 1 < len(heads) else len(lines), title, document_id(title))
            for n, (start, title) in enumerate(heads)]


def spans(requirements):
    return [span for path in files(requirements) for span in spans_in(path, path.read_text(encoding="utf-8").split("\n"))]


def section_text(span):
    lines = span.path.read_text(encoding="utf-8").split("\n")
    return "\n".join(lines[span.start:span.end]).rstrip("\n")


def jira_requirement_key(text):
    """The key on the section's `**Jira requirement:** KEY` line, or None. Two different keys fail."""
    keys = {match.group(1) for match in (MARKER_LINE.fullmatch(line.strip()) for line in text.split("\n")) if match}
    if len(keys) > 1:
        fail(f"A requirement section names more than one Jira requirement: {sorted(keys)}")
    return next(iter(keys), None)


def find_section(requirements, key, wanted_id):
    """The section that carries `key`; otherwise the unmarked section whose identifier is `wanted_id`; otherwise None."""
    all_spans = spans(requirements)
    marked = [span for span in all_spans if jira_requirement_key(section_text(span)) == key]
    if len(marked) > 1:
        fail(f"{key} is named by more than one requirement section")
    if marked:
        return marked[0]
    by_id = [span for span in all_spans if wanted_id and span.document_id == wanted_id]
    if by_id:
        other = jira_requirement_key(section_text(by_id[0]))
        if other:
            fail(f"Section {wanted_id} already belongs to Jira requirement {other}, not {key}")
        return by_id[0]
    return None


def splice(file_text, span, section):
    """Replace the lines of `span` with `section` (append when span is None); every other line is kept."""
    lines = file_text.split("\n")
    body = section.strip("\n").split("\n")
    if span is None:
        while lines and not lines[-1].strip():
            lines.pop()
        return "\n".join(lines + [""] + body) + "\n"
    tail = lines[span.end:]
    return "\n".join(lines[:span.start] + body + ([""] if tail and tail[0].strip() else []) + tail).rstrip("\n") + "\n"


def subsection(text, name):
    """Body of the `### <name>` subsection, or None."""
    lines = text.split("\n")
    flags = fenced_flags(lines)
    start = next((i for i, line in enumerate(lines) if not flags[i] and line.strip() == f"### {name}"), None)
    if start is None:
        return None
    end = next((j for j in range(start + 1, len(lines)) if not flags[j] and re.match(r"#{2,3} ", lines[j])), len(lines))
    return "\n".join(lines[start + 1:end]).strip()


def item_sections(text):
    """{item id: (summary, body)} for each `#### <id> — summary` (Feature) and `##### <id> — summary` (Story) section."""
    lines = text.split("\n")
    flags = fenced_flags(lines)
    found, index = {}, 0
    while index < len(lines):
        match = None if flags[index] else ITEM_HEADING.fullmatch(lines[index])
        if not match:
            index += 1
            continue
        end = next((j for j in range(index + 1, len(lines)) if not flags[j] and re.match(r"#{1,5} ", lines[j])), len(lines))
        # The batch approval record closes the section; it is not part of the last item.
        end = next((j for j in range(index + 1, end) if (box := CHECKBOX.fullmatch(lines[j])) and box.group(2).startswith(BACKLOG_CHECKBOX)), end)
        found[match.group(1)] = (match.group(2).strip(), "\n".join(lines[index + 1:end]).strip())
        index = end
    return found


def criteria(body):
    """[(checked, text)] of the `**Acceptance criteria**` list of an item body, read as story_common reads it."""
    lines = body.split("\n")
    heading = next((i for i, line in enumerate(lines) if line.strip() == CRITERIA_HEADING), None)
    result = []
    for line in lines[heading + 1:] if heading is not None else []:
        match = CHECKBOX.fullmatch(line)
        if match:
            result.append((match.group(1) == "x", match.group(2)))
        elif line.strip() or result:
            break
    return result


def table_rows(text):
    """[(line index, cells)] of the table rows whose Delivery status cell (sixth column) is a known status."""
    rows = []
    for index, line in enumerate(text.split("\n")):
        cells = [cell.strip() for cell in line.strip().strip("|").split("|")]
        if line.lstrip().startswith("|") and len(cells) >= 7 and cells[5] in STATUS_RANK:
            rows.append((index, cells))
    return rows


def reset_approvals(text):
    """Untick both approvals and set their approvers to _pending_: a drafted section always needs a new human approval."""
    out = []
    for line in text.split("\n"):
        stripped = line.strip()
        if re.fullmatch(rf"- \[[ xX]\] {re.escape(SPECIFICATION_CHECKBOX)}\.?", stripped):
            line = f"- [ ] {SPECIFICATION_CHECKBOX}"
        elif re.fullmatch(rf"- \[[ xX]\] {re.escape(BACKLOG_CHECKBOX)}\.?", stripped):
            line = f"- [ ] {BACKLOG_CHECKBOX}."
        elif stripped.startswith("- Approver name:"):
            line = PENDING_SPECIFICATION
        elif stripped.startswith("- Approver:"):
            line = PENDING_BACKLOG
        out.append(line)
    return "\n".join(out)


def approve(text, approver, date, note):
    """Record both approvals of a drafted section: tick them and name the approver and the date.

    Only a section that is fully pending is changed (both boxes unticked, both records still the reset text). Anything
    else, including a half-approved or hand-edited section, is returned unchanged so a person's entries are never
    overwritten. Returns (new text, True when the section was changed).
    """
    lines = text.split("\n")
    boxes = [(index, re.fullmatch(r"- \[( |x|X)\] (.+?)\.?", line.strip())) for index, line in enumerate(lines)]
    spec = [i for i, m in boxes if m and m.group(2) == SPECIFICATION_CHECKBOX]
    backlog = [i for i, m in boxes if m and m.group(2) == BACKLOG_CHECKBOX]
    pending = [i for i, line in enumerate(lines) if line.strip() in (PENDING_SPECIFICATION, PENDING_BACKLOG)]
    if len(spec) != 1 or len(backlog) != 1 or len(pending) != 2:
        return text, False
    if any(boxes[i][1].group(1) != " " for i in spec + backlog):
        return text, False
    for index in spec + backlog:
        lines[index] = lines[index].replace("- [ ]", "- [x]", 1)
    for index in pending:
        lines[index] = lines[index].replace("_pending_ · Date: _pending_", f"{approver} · Date: {date}", 1).replace("Decision/comments: _pending_", f"Decision/comments: {note}", 1)
    return "\n".join(lines), True


def preserve_progress(old, new):
    """Keep verified delivery progress of an existing section in a redraft.

    A criterion that is ticked in `old` stays ticked when the same item keeps the same criterion text, and no
    batch-table Delivery status moves backward. Both are written by verification (step 3b), not by the PO agent.
    """
    ticked = {(item_id, text) for item_id, (_, body) in item_sections(old).items() for checked, text in criteria(body) if checked}
    old_status = {cells[0]: cells[5] for _, cells in table_rows(old)}
    lines, current = new.split("\n"), None
    for index, line in enumerate(lines):
        heading = ITEM_HEADING.fullmatch(line)
        if heading:
            current = heading.group(1)
        match = CHECKBOX.fullmatch(line)
        if match and match.group(1) == " " and (current, match.group(2)) in ticked:
            lines[index] = "- [x] " + match.group(2)
    for index, cells in table_rows(new):
        previous = old_status.get(cells[0])
        if previous and STATUS_RANK[cells[5]] < STATUS_RANK[previous]:
            cells[5] = previous
            lines[index] = "| " + " | ".join(cells) + " |"
    return "\n".join(lines)


def sections_at(root, revision, requirements):
    """{document_id: text} of the register at a git revision; empty when the path did not exist there."""
    listing = subprocess.run(["git", "ls-tree", "--name-only", revision, "--", requirements.rstrip("/") + ("/" if not requirements.endswith(".md") else "")],
                             cwd=root, capture_output=True, text=True)
    if listing.returncode != 0:
        fail(f"git ls-tree {revision} failed: {listing.stderr.strip()[:300]}")
    found = {}
    for name in sorted(n for n in listing.stdout.split("\n") if n.endswith(".md")):
        lines = subprocess.run(["git", "show", f"{revision}:{name}"], cwd=root, capture_output=True, text=True, check=True).stdout.split("\n")
        for span in spans_in(name, lines):
            found[span.document_id] = "\n".join(lines[span.start:span.end]).rstrip("\n")
    return found


def changed_ids(root, revision, requirements):
    """Identifiers of the sections that are new or differ from `revision`, in register order."""
    before = sections_at(root, revision, requirements)
    return [span.document_id for span in spans(Path(root) / requirements) if before.get(span.document_id) != section_text(span)]
