#!/usr/bin/env python3
"""Compute the next semantic version for a release (FR-PROD-013).

The latest ``vX.Y.Z`` tag is the base. Commits since that tag decide the bump:
``BREAKING CHANGE`` or ``type!:`` gives major, ``feat`` gives minor, anything else gives
patch. With no tag the first release is ``0.1.0`` (the module versions). The script only
reads Git history; it never creates a tag (the release workflow does that last).

Usage: release_version.py [--output FILE]   (FILE defaults to $GITHUB_OUTPUT when set)
Outputs ``version=X.Y.Z``, ``tag=vX.Y.Z`` and ``release=true|false``.
"""
import argparse
import os
import re
import subprocess
import sys

FIRST_VERSION = (0, 1, 0)
TAG_RE = re.compile(r"^v(\d+)\.(\d+)\.(\d+)$")
BREAKING_SUBJECT_RE = re.compile(r"^\w+(\([^)]*\))?!:")
BREAKING_BODY_RE = re.compile(r"^BREAKING[ -]CHANGE\b", re.MULTILINE)
FEATURE_RE = re.compile(r"^feat(\([^)]*\))?:")
RECORD_SEPARATOR = "\x1e"


def parse_tag(tag):
    """Return ``(major, minor, patch)`` for a ``vX.Y.Z`` tag, otherwise ``None``."""
    match = TAG_RE.match(tag.strip())
    return tuple(int(part) for part in match.groups()) if match else None


def latest_version(tags):
    """Highest version among ``vX.Y.Z`` tags, or ``None`` when there is none."""
    versions = [v for v in (parse_tag(tag) for tag in tags) if v is not None]
    return max(versions) if versions else None


def bump_kind(messages):
    """``major``, ``minor`` or ``patch`` for the commit messages since the last tag."""
    kind = "patch"
    for message in messages:
        subject = message.strip().splitlines()[0] if message.strip() else ""
        if BREAKING_SUBJECT_RE.match(subject) or BREAKING_BODY_RE.search(message):
            return "major"
        if FEATURE_RE.match(subject):
            kind = "minor"
    return kind


def next_version(latest, messages):
    """Next ``(major, minor, patch)``, or ``None`` when there is nothing new to release."""
    if latest is None:
        return FIRST_VERSION
    if not [m for m in messages if m.strip()]:
        return None
    major, minor, patch = latest
    kind = bump_kind(messages)
    if kind == "major":
        return (major + 1, 0, 0)
    if kind == "minor":
        return (major, minor + 1, 0)
    return (major, minor, patch + 1)


def _git(*args):
    return subprocess.run(
        ["git", *args], check=True, capture_output=True, text=True
    ).stdout


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--output", default=os.environ.get("GITHUB_OUTPUT"))
    args = parser.parse_args(argv)

    latest = latest_version(_git("tag", "--list", "v*").split())
    if latest is None:
        messages = []
    else:
        tag = "v{}.{}.{}".format(*latest)
        log = _git("log", f"{tag}..HEAD", f"--format=%B{RECORD_SEPARATOR}")
        messages = [m for m in log.split(RECORD_SEPARATOR) if m.strip()]

    version = next_version(latest, messages)
    if version is None:
        # Nothing new since the latest tag: report that tag and do not release.
        version, release = latest, "false"
    else:
        release = "true"
    text = ".".join(str(part) for part in version)
    lines = [f"version={text}", f"tag=v{text}", f"release={release}"]
    print("\n".join(lines))
    if args.output:
        with open(args.output, "a", encoding="utf-8") as handle:
            handle.write("\n".join(lines) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
