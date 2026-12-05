#!/usr/bin/env python3
"""Record the Proxy Product Owner approval of the requirement sections a merged pull request changed.

The approver is the person who merged the pull request and the date is the merge date, so nobody edits the register
to approve. Only sections that are still fully pending are changed (see requirement_register.approve); a section that
already carries a person's entries is left alone. Deterministic, no network. The calling workflow commits the result.
"""
from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

import requirement_register as register


def record(root, requirements, revision, approver, date, note):
    """Rewrite the register files; return the document ids whose approvals were recorded."""
    recorded = []
    changed = set(register.changed_ids(root, revision, requirements))
    for span in reversed([s for s in register.spans(Path(root) / requirements) if s.document_id in changed]):
        text, done = register.approve(register.section_text(span), approver, date, note)
        if done:
            current = span.path.read_text(encoding="utf-8")
            span.path.write_text(register.splice(current, span, text), encoding="utf-8")
            recorded.append(span.document_id)
    return recorded[::-1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--requirements", default="docs/requirements")
    parser.add_argument("--root", default=".")
    parser.add_argument("--changed-since", required=True, metavar="REVISION", help="git revision the pull request was based on")
    parser.add_argument("--approver", required=True, help="GitHub login of the person who merged the pull request")
    parser.add_argument("--date", required=True, help="merge date, YYYY-MM-DD")
    parser.add_argument("--pull-request", required=True, help="pull request number")
    args = parser.parse_args()
    if not re.fullmatch(r"[A-Za-z0-9](?:[A-Za-z0-9-]{0,38})(?:\[bot\])?", args.approver) or not re.fullmatch(r"\d{4}-\d{2}-\d{2}", args.date) or not args.pull_request.isdigit():
        raise RuntimeError("approver, date or pull request number has an unexpected format")
    note = f"Approved by merging pull request #{args.pull_request}"
    recorded = record(args.root, args.requirements, args.changed_since, "@" + args.approver, args.date, note)
    print("Approval recorded for: " + ", ".join(recorded) if recorded else "No fully pending section changed; nothing to record.")


if __name__ == "__main__":
    try:
        main()
    except RuntimeError as error:
        print(f"ERROR: {error}", file=sys.stderr)
        sys.exit(1)
