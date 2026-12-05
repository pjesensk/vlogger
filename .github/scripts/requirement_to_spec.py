#!/usr/bin/env python3
"""Step 1: draft one requirement section from a Jira business requirement with an AWS Strands PO agent.

Flow: read the Jira ticket and the Business Owner's comments -> find its section in docs/requirements (marker
`**Jira requirement:** KEY`, else the `Req. <n>` id in the ticket summary, else a new section) -> one read-only
PO agent writes the complete section (Business requirement, Specification, Jira work items) -> this script
validates it, resets both approvals, keeps verified progress and splices it into the register without touching
other sections -> branch `requirement/<key>-<slug>`, commit, pull request, Jira comment. The agent never writes
files; this script is the only code that writes to git, GitHub and Jira, and it never edits or transitions the
ticket. Merging the approved pull request runs step 2b (sync_jira_work_items.py) for the changed sections only.
"""
from __future__ import annotations

import argparse
import os
import re
import sys
from pathlib import Path

import requirement_adf as adf
import requirement_register as register
import story_agents as agents
import story_common as common
import story_io as io
from sync_jira_work_items import Jira, fail, section_problems

START, END = "<<<REQUIREMENT SECTION START>>>", "<<<REQUIREMENT SECTION END>>>"
NOTES_START, NOTES_END = "<<<NOTES START>>>", "<<<NOTES END>>>"
COMMENT_PREFIX = "[requirement-agent]"
MAX_COMMENTS = 20
TEMPLATES = ("po-feature-spec-template.md", "jira-work-item-draft-template.md")


def requirement_id(summary):
    """`[Req. 7] Title` or `Req. 7 — Title` -> `req-7`; None when the summary names no requirement number."""
    match = re.search(r"\bReq\.?\s*(\d+)\b", summary, flags=re.IGNORECASE)
    return f"req-{match.group(1)}" if match else None


def next_requirement_id(requirements):
    numbers = [int(m.group(1)) for m in (re.fullmatch(r"req-(\d+)", span.document_id) for span in register.spans(requirements)) if m]
    return f"req-{max(numbers, default=0) + 1}"


def heading_prefix(document_id):
    number = re.fullmatch(r"req-(\d+)", document_id)
    return f"Req. {number.group(1)}" if number else document_id


def ticket_comments(jira, key):
    """The ticket's human comments, oldest first, as text; this automation's own comments are left out."""
    comments = jira.request("GET", f"/issue/{key}/comment?orderBy=created&maxResults={MAX_COMMENTS}").get("comments", [])
    texts = []
    for comment in comments:
        text = adf.to_text(comment.get("body") or {})
        if text and not text.startswith(COMMENT_PREFIX):
            texts.append(f"- {(comment.get('author') or {}).get('displayName', 'unknown')} ({comment.get('created', '')[:10]}): {text}")
    return "\n".join(texts) or "none"


def extract(response, start, end):
    text = str(response)
    first, last = text.find(start), text.rfind(end)
    return text[first + len(start):last].strip("\n") if first >= 0 and last > first else None


def check(section, key, document_id):
    """Problems of an agent section; [] when it can be used."""
    if not section:
        return [f"The answer must contain the complete section between {START} and {END}"]
    lines = section.split("\n")
    if not lines[0].startswith("## ") or len(register.spans_in("agent", lines)) != 1:
        return ["The section must start with its single '## ' heading and contain no other '## ' heading"]
    if "<PLACEHOLDER>" in section:
        return ["Replace every <PLACEHOLDER>; record unknowns as design gates, assumptions or open questions"]
    return section_problems(section, expected_key=key, expected_id=document_id)


def instructions(root):
    parts = [agents.skill(root, "po-business-requirement-to-spec"), agents.skill(root, "po-spec-to-jira-work-items")]
    parts += [f"TEMPLATE {name}:\n" + (Path(root) / "agents" / "skills" / "templates" / name).read_text(encoding="utf-8") for name in TEMPLATES]
    parts.append(f"""AUTOMATED MODE (overrides the interactive steps above)
You run without a human in the loop. Do not ask questions and do not stop for approval. Nobody answers questions
during this run, so never put questions to the reviewer anywhere.
The Jira ticket (summary, description and Business Owner comments) is the single source of truth. Wherever the existing
section and the ticket differ (title, scope, exclusions, acceptance criteria), the ticket wins: revise or remove the
existing text. Only ticked acceptance criteria and Delivery statuses survive a conflict; the script keeps them for you.
When the ticket is ambiguous or its parts differ (for example a title that promises more than the description), follow
the ticket as written, choose the most conservative reading, and record that reading as an assumption and any decision
a human still owes as a design gate inside the section. Do not omit something from the section only because it is
optional or you are unsure; record it with the ticket's own wording.
You cannot write files; use the read-only tools to read AGENTS.md, AI_CONTEXT.md, docs/spec.md, docs/plan.md and
the existing register so that statements are grounded in repository evidence.
Reply with the complete requirement section between {START} and {END}, then a short bullet list between
{NOTES_START} and {NOTES_END} of what you changed in the section because of the ticket (statements, not questions).
Never mark an approval as given; the script resets them.""")
    return "\n\n---\n\n".join(parts)


def draft(root, key, issue, document_id, existing, architecture, comments):
    """One read-only PO agent drafts the section; one corrective retry. Returns (section, reviewer notes)."""
    worker = agents.new_agent(instructions(root), agents.sandbox_tools(agents.Workspace(root), write=False))
    marker = f"**Jira requirement:** {key}"
    prompt = "\n\n".join([
        f"JIRA BUSINESS REQUIREMENT {key}: {issue.get('summary', '')}",
        "TICKET DESCRIPTION (source of truth for the Business requirement subsection):\n" + (adf.to_text(issue.get("description") or {}) or "(empty)"),
        "BUSINESS OWNER COMMENTS (answers and changes after the description):\n" + comments,
        "EXISTING SECTION (revise it to match the ticket, which overrides it; keep IDs stable, never drop ticked criteria or lower a Delivery status):\n" + (existing or "none: write a new section"),
        "SOLUTION ARCHITECTURE FEEDBACK (docs/architecture):\n" + (architecture or "none"),
        f"REQUIRED SHAPE:\n"
        f"- First line: '## {heading_prefix(document_id)} — <title>' (identifier {document_id}); no other '## ' heading.\n"
        f"- Directly below the heading the line '{marker}'.\n"
        "- '### Business requirement' (the ticket, verbatim where possible), '### Specification', '### Jira work items'.\n"
        "- The batch table with columns ID | Type | Summary | Points | Priority | Delivery status | Dependencies / blockers,\n"
        "  exactly one 'Feature equivalent' row and at least one 'Story' row; Delivery status is To Do, In Progress or Done.\n"
        "- '#### <Feature ID> — <summary>' and one '##### <Story ID> — <summary>' per Story, each with an\n"
        "  '**Acceptance criteria**' line directly followed by '- [ ] ...' items.\n"
        "- Inside the specification use '#### ' headings (never '## '). End it with exactly these approval lines:\n"
        "  '- [ ] Proxy Product Owner approval for Jira work-item decomposition' and the line '" + register.PENDING_SPECIFICATION + "'.\n"
        "  End the Jira work items with '- [ ] Proxy Product Owner approves this Jira batch for creation.' and the line '" + register.PENDING_BACKLOG + "'.",
    ])
    response = worker(prompt)
    section = extract(response, START, END)
    problems = check(section, key, document_id)
    if problems:
        print("Agent section rejected, asking for a correction: " + "; ".join(problems))
        response = worker("Your section cannot be used:\n- " + "\n- ".join(problems) + f"\nReply again with the complete corrected section between {START} and {END}.")
        section = extract(response, START, END)
        problems = check(section, key, document_id)
        if problems:
            fail("The PO agent did not produce a valid section: " + "; ".join(problems))
    return section, extract(response, NOTES_START, NOTES_END) or ""


def finalize(section, existing):
    """Approvals are always reset; verified progress of an existing section is kept."""
    section = register.reset_approvals(section)
    return register.preserve_progress(existing, section) if existing else section


def slug(text):
    return re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")[:40].strip("-")


def approval_lines(updated, document_id):
    """1-based line numbers, in the register file, of the two approval checkboxes of one section (None when missing)."""
    lines = updated.split("\n")
    span = next((s for s in register.spans_in("draft", lines) if s.document_id == document_id), None)
    found = {}
    for number in range(span.start, span.end) if span else []:
        for name in (register.SPECIFICATION_CHECKBOX, register.BACKLOG_CHECKBOX):
            if lines[number].startswith(f"- [ ] {name}"):
                found[name] = number + 1
    return found.get(register.SPECIFICATION_CHECKBOX), found.get(register.BACKLOG_CHECKBOX)


def approval_steps(path, branch, document_id, updated):
    """Reviewer instructions that name the file, the two lines and the exact text to enter."""
    server, repo = os.environ.get("GITHUB_SERVER_URL", "https://github.com"), os.environ.get("GITHUB_REPOSITORY", "")
    spec_line, batch_line = approval_lines(updated, document_id)
    link = f"[edit `{path}` on `{branch}`]({server}/{repo}/edit/{branch}/{path})" if repo else f"edit `{path}` on `{branch}`"
    return "\n".join([
        f"1. Review the section `{document_id}` in the *Files changed* tab. The Jira ticket is the source of truth; if the section differs from it, fix the section or the ticket and re-run the workflow.",
        f"2. Record both approvals: {link} (pencil icon on the file) and change these two pairs of lines" + (f" (lines {spec_line} and {batch_line})" if spec_line and batch_line else "") + ":",
        f"   - `- [ ] {register.SPECIFICATION_CHECKBOX}` -> `- [x] {register.SPECIFICATION_CHECKBOX}`, and on the next line replace the first `_pending_` (after `Approver name:`) with your name",
        f"   - `- [ ] {register.BACKLOG_CHECKBOX}.` -> `- [x] {register.BACKLOG_CHECKBOX}.`, and on the next line replace the first `_pending_` (after `Approver:`) with your name",
        "   Optionally fill in the date and comment. Commit the change to this branch.",
        "3. Click **Ready for review**. The check `approval` runs then and must pass; it does not run while the pull request is a draft.",
        "4. Merge. The Jira synchronization runs for this section only.",
    ])


def pull_request_body(key, document_id, issue, url, notes, created, jira_url, path, branch, updated):
    return "\n\n".join([
        f"Drafted by the requirement agent from [{key}]({jira_url}) ({'new section' if created else 'revised section'} `{document_id}`). Run: {url}",
        f"**Source of truth.** The Jira ticket {key}. Where the register differed from it, the draft follows the ticket; nothing is asked of you except the approval.",
        "**What the agent changed because of the ticket**\n" + (notes.strip() or "- no content change besides the reset approvals"),
        f"**How to approve**\n{approval_steps(path, branch, document_id, updated)}",
        "Merging runs the Jira synchronization for this section only: the Feature is linked to the ticket, Stories are created or updated, nothing is deleted or moved backward.",
    ])


def publish(root, base, branch, title, body, github):
    io.git(root, "push", "--force", "origin", f"HEAD:refs/heads/{branch}", env=io.git_auth_env(os.environ["GH_TOKEN"]))
    open_pulls = github.request("GET", f"/pulls?state=open&head={github.repo.split('/')[0]}:{branch}")
    if open_pulls:
        pull = github.request("PATCH", f"/pulls/{open_pulls[0]['number']}", {"title": title, "body": body})
    else:
        # A draft cannot be merged, so the approval check (which skips drafts) does not fail before a person acted.
        payload = {"title": title, "head": branch, "base": base, "body": body}
        try:
            pull = github.request("POST", "/pulls", {**payload, "draft": True})
        except RuntimeError as error:
            print(f"Draft pull request not possible ({str(error)[:200]}); opening a regular pull request")
            pull = github.request("POST", "/pulls", payload)
    github.request("POST", f"/issues/{pull['number']}/labels", {"labels": ["requirement-draft"]})
    return pull


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--requirement", required=True, help="Jira issue key (VL-3) or number (3) of the business requirement")
    parser.add_argument("--requirements", default="docs/requirements")
    parser.add_argument("--base", default="main", help="branch the pull request targets")
    parser.add_argument("--root", default=".", help="repository checkout")
    parser.add_argument("--dry-run", action="store_true", help="draft locally and print the result; no file, git, GitHub or Jira write")
    args = parser.parse_args()
    root = str(Path(args.root).resolve())
    requirements = Path(root) / args.requirements

    jira = Jira()
    key = common.issue_key(args.requirement, jira.project_key)
    issue = jira.request("GET", f"/issue/{key}?fields=summary,description,labels")["fields"]
    span = register.find_section(requirements, key, requirement_id(issue.get("summary", "")))
    document_id = span.document_id if span else (requirement_id(issue.get("summary", "")) or next_requirement_id(requirements))
    existing = register.section_text(span) if span else None
    print(f"{key} -> {document_id} ({'revising' if span else 'new section'})")
    live = not args.dry_run
    if live:
        # Only the register is rewritten and committed (`git add <target>`); unrelated local changes
        # (venv, caches, tool output) are neither touched nor committed, so they are not a reason to stop.
        dirty = io.git(root, "status", "--porcelain", "--", str(requirements)).strip()
        if dirty:
            fail(f"{args.requirements} has uncommitted changes that the agent would overwrite or commit:\n{dirty}")

    architecture = (Path(root) / "docs" / "architecture" / f"{document_id}.md")
    section, notes = draft(root, key, issue, document_id, existing, architecture.read_text(encoding="utf-8") if architecture.is_file() else "", ticket_comments(jira, key))
    section = finalize(section, existing)
    problems = check(section, key, document_id)
    if problems:
        fail("The finalized section is invalid: " + "; ".join(problems))
    target = span.path if span else (register.files(requirements)[0] if register.files(requirements) else requirements / "requirements.md")
    current = target.read_text(encoding="utf-8") if target.is_file() else ""
    updated = register.splice(current, span, section)
    url = io.run_url()
    if updated == current:
        print("The register already matches the ticket; nothing to change.")
        if live:
            io.jira_comment(jira, key, f"{COMMENT_PREFIX} The specification of {document_id} already matches this ticket; no change was proposed. Run: {url}")
        return
    print(section)
    if not live:
        print(f"Dry run: would write {target} and open a pull request.")
        return

    target.write_text(updated, encoding="utf-8")
    branch = f"requirement/{key.lower()}-{slug(issue['summary'])}"
    io.git(root, "checkout", "-B", branch)
    io.git(root, "add", str(target))
    io.git(root, *io.BOT, "commit", "-m", f"docs({document_id}): draft specification and Jira batch for {key}\n\nJira-Issue: {key}")
    jira_url = f"{jira.base_url}/browse/{key}"
    relative = target.relative_to(root).as_posix()
    body = pull_request_body(key, document_id, issue, url, notes, span is None, jira_url, relative, branch, updated)
    pull = publish(root, args.base, branch, f"[{key}] {issue['summary']}: specification and Jira batch", body, io.GitHub())
    io.jira_comment(jira, key, f"{COMMENT_PREFIX} Specification and Jira batch drafted for review: {pull['html_url']}. Merging an approved pull request creates the Feature and Stories; this ticket is not edited. Run: {url}")
    print(f"Pull request #{pull['number']}: {pull['html_url']}")


if __name__ == "__main__":
    try:
        main()
    except RuntimeError as error:
        print(f"ERROR: {error}", file=sys.stderr)
        sys.exit(1)
