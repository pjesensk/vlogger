#!/usr/bin/env python3
"""Synchronize approved requirements in docs/requirements to Jira Features and Stories."""
import argparse
import base64
import json
import os
import re
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path


def fail(message):
    raise RuntimeError(message)


SPECIFICATION_APPROVAL = ("- [x] Proxy Product Owner approval for Jira work-item decomposition", r"Approver name:\s*(?!_pending_)\S+")
BACKLOG_APPROVAL = ("- [x] Proxy Product Owner approves this Jira batch for creation", r"Approver:\s*(?!_pending_)\S+")


def requirement_sections(path):
    """Return (document_id, title, text) for every `## ` requirement section under path.

    path is a Markdown file or a directory of Markdown files. Nothing about a
    requirement (name, number, location) is known to this script.
    """
    root = Path(path)
    files = [root] if root.is_file() else sorted(root.glob("*.md"))
    sections, seen = [], set()
    for file in files:
        current, fenced = None, False
        for line in file.read_text(encoding="utf-8").splitlines():
            fenced ^= line.startswith("```")
            heading = None if fenced else re.fullmatch(r"## (\S.*)", line)
            if heading:
                current = [heading.group(1).strip(), []]
                sections.append(current)
            elif current:
                current[1].append(line)
    result = []
    for title, lines in sections:
        document_id = re.sub(r"[^a-z0-9]+", "-", re.split(r"\s*[—–:]\s+|\s+-\s+", title, maxsplit=1)[0].lower()).strip("-")
        if not document_id or document_id in seen:
            fail(f"Requirement heading '{title}' does not give a unique identifier")
        seen.add(document_id)
        result.append((document_id, title, "## " + title + "\n" + "\n".join(lines)))
    return result


STATUSES = ("To Do", "In Progress", "Done")


def backlog_items(text):
    """JI-2/JI-4: parse the batch table. Return {item_id: (role, delivery_status)} parsed from the batch table of an approved section.

    The table columns are: ID | Type | Summary | Points | Priority | Delivery status | Dependencies.
    A row whose Type starts with "Feature" is the Feature; a "Story" row is a Story. The section must
    contain exactly one Feature and at least one Story, and every status must be one of STATUSES.
    """
    items = {}
    for line in text.splitlines():
        cells = [cell.strip() for cell in line.strip().strip("|").split("|")]
        if not line.lstrip().startswith("|") or len(cells) < 7:
            continue
        role = "feature" if cells[1].startswith("Feature") else "story" if cells[1] == "Story" else None
        if role is None:
            continue
        if cells[5] not in STATUSES:
            fail(f"Backlog item {cells[0]} has delivery status '{cells[5]}'; expected one of {', '.join(STATUSES)}")
        if cells[0] in items:
            fail(f"Backlog item {cells[0]} is listed more than once")
        items[cells[0]] = (role, cells[5])
    roles = [role for role, _ in items.values()]
    if roles.count("feature") != 1 or "story" not in roles:
        fail("The batch table must list exactly one Feature and at least one Story")
    return items


def is_approved(title, text):
    """True when both approvals are recorded; False for a draft; fail on a checked but unnamed approval."""
    approvals = (SPECIFICATION_APPROVAL, BACKLOG_APPROVAL)
    checked = [checkbox in text for checkbox, _ in approvals]
    if any(checked) and not all(re.search(approver, text) for (checkbox, approver), done in zip(approvals, checked) if done):
        fail(f"{title}: an approval is checked without a named approver")
    if not all(checked):
        return False
    if "<PLACEHOLDER>" in text:
        fail(f"{title}: approved requirement contains an unresolved <PLACEHOLDER>")
    return True


class Jira:
    def __init__(self):
        required = ("JIRA_URL", "JIRA_EMAIL", "JIRA_TOKEN", "JIRA_PROJECT_KEY")
        missing = [name for name in required if not os.environ.get(name)]
        if missing:
            fail("Missing required environment variable(s): " + ", ".join(missing))
        self.base_url = os.environ["JIRA_URL"].rstrip("/")
        if not self.base_url.startswith("https://"):
            fail("JIRA_URL must use HTTPS")
        encoded = base64.b64encode(f"{os.environ['JIRA_EMAIL']}:{os.environ['JIRA_TOKEN']}".encode()).decode()
        self.headers = {"Accept": "application/json", "Authorization": "Basic " + encoded}
        self.project_key = os.environ["JIRA_PROJECT_KEY"]

    def request(self, method, path, payload=None):
        data = json.dumps(payload).encode() if payload is not None else None
        headers = self.headers | ({"Content-Type": "application/json"} if data else {})
        request = urllib.request.Request(self.base_url + "/rest/api/3" + path, data=data, headers=headers, method=method)
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                return json.loads(response.read() or b"{}")
        except urllib.error.HTTPError as error:
            detail = error.read().decode(errors="replace")[:1000]
            fail(f"Jira {method} {path} failed with HTTP {error.code}: {detail}")


def jira_schema(jira):
    metadata = jira.request("GET", "/issue/createmeta?projectKeys=" + urllib.parse.quote(jira.project_key) + "&expand=projects.issuetypes.fields")
    if not metadata.get("projects"):
        fail(f"No create metadata for Jira project {jira.project_key}; confirm access and create permission")
    return {"project": metadata["projects"][0], "link_types": jira.request("GET", "/issueLinkType").get("issueLinkTypes", [])}


def extract_json(response):
    candidate = str(response).strip()
    fenced = re.search(r"```(?:json)?\s*(\{.*\})\s*```", candidate, re.DOTALL)
    if fenced:
        candidate = fenced.group(1)
    try:
        return json.loads(candidate)
    except json.JSONDecodeError as error:
        fail(f"LLM did not return a JSON synchronization plan: {error}")


def create_plan(document_id, requirement, schema, items):
    required = ("LLM_URL", "LLM_TOKEN", "LLM_MODEL")
    missing = [name for name in required if not os.environ.get(name)]
    if missing:
        fail("Missing required environment variable(s): " + ", ".join(missing))
    from openai import OpenAI
    from strands import Agent
    from strands.models.openai import OpenAIModel

    client = OpenAI(base_url=os.environ["LLM_URL"], api_key=os.environ["LLM_TOKEN"])
    agent = Agent(model=OpenAIModel(client=client, model_id=os.environ["LLM_MODEL"]))
    prompt = """You are a Jira delivery-planning agent. Translate the approved Markdown requirement (business input, specification, and proposed Feature/Story backlog) into exactly one JSON object, with no Markdown or explanation. The Jira project metadata is authoritative: use only its issue-type IDs, creatable field IDs, and link-type IDs. Do not create, transition, delete, or modify Jira issues yourself.

Return this schema:
{"issues":[{"source_id":"stable ID from the document","role":"requirement|feature|story","summary":"...","issue_type_id":"...","description_adf":{...},"labels":["..."],"fields":{},"parent_source_id":null}],"links":[{"source_id":"...","target_source_id":"...","link_type_id":"...","direction":"inward_to_outward"}]}

Jira is the only tracker, so the plan has three levels. (1) Exactly one issue with role "requirement" and source_id equal to the REQUIREMENT_ID value below represents the business requirement itself (summary from the section heading, description from its Business requirement subsection); it has no parent. (2) Exactly one issue with role "feature" (the Feature row of the batch table) with no parent, plus exactly one link whose source_id is the Feature and whose target_source_id is the requirement issue, using a link type from the metadata (prefer one named like Relates or Implements). (3) Every other documented backlog item has role "story" and parent_source_id equal to the Feature source_id. List the requirement first, then the Feature, then the Stories. Use the ID in the first column of the batch table as the source_id of each Feature and Story.

Include each documented backlog item exactly once; preserve its wording, acceptance criteria, traceability, estimates, labels, priorities, delivery-status text, and dependencies; represent rich descriptions as valid Jira ADF; do not invent values; omit a field when schema does not support it. Add a link for each documented story-to-story dependency. The script applies the Delivery status column itself, so never put status into fields.

REQUIREMENT_ID: """ + document_id + "\n\nBACKLOG ITEM IDS AND DELIVERY STATUS: " + json.dumps(items) + """

REQUIREMENT:
""" + requirement + "\n\nJIRA METADATA:\n" + json.dumps(schema)
    return extract_json(agent(prompt))


def issue_types(schema):
    return {item["id"]: item for item in schema["project"]["issuetypes"]}


def validate_plan(plan, schema, document_id, items):
    if set(plan) != {"issues", "links"} or not isinstance(plan["issues"], list) or not isinstance(plan["links"], list):
        fail("LLM plan must contain only issues and links arrays")
    types = issue_types(schema)
    source_ids = set()
    for issue in plan["issues"]:
        required = {"source_id", "role", "summary", "issue_type_id", "description_adf", "labels", "fields", "parent_source_id"}
        if set(issue) != required or not all(isinstance(issue[key], str) and issue[key] for key in ("source_id", "summary", "issue_type_id")):
            fail("Every LLM-planned issue must have the required typed fields")
        if issue["source_id"] in source_ids:
            fail(f"Duplicate LLM source ID: {issue['source_id']}")
        source_ids.add(issue["source_id"])
        issue_type = types.get(issue["issue_type_id"])
        if not issue_type:
            fail(f"Plan uses unsupported issue type ID: {issue['issue_type_id']}")
        allowed = set(issue_type["fields"])
        if not set(issue["fields"]).issubset(allowed):
            fail(f"Plan uses non-creatable fields for {issue['source_id']}")
        parent = issue["parent_source_id"]
        if parent is not None and (not isinstance(parent, str) or "parent" not in allowed):
            fail(f"Plan cannot safely apply parent for {issue['source_id']}")
        if parent is not None and parent not in source_ids:
            fail(f"Plan must create parent {parent} before child {issue['source_id']}")
    links = {link["id"] for link in schema["link_types"]}
    for link in plan["links"]:
        if set(link) != {"source_id", "target_source_id", "link_type_id", "direction"} or link["direction"] != "inward_to_outward":
            fail("Every LLM-planned link must have supported source, target, type, and direction")
        if link["source_id"] not in source_ids or link["target_source_id"] not in source_ids or link["link_type_id"] not in links:
            fail("Plan link references an unknown item or Jira link type")
    validate_hierarchy(plan, document_id, items)
    return source_ids


def validate_hierarchy(plan, document_id, items):
    """JI-1/JI-2/JI-3: requirement <- Feature (link) <- Stories (parent), matching the batch table exactly."""
    by_role = {role: [issue for issue in plan["issues"] if issue["role"] == role] for role in ("requirement", "feature", "story")}
    if sum(len(group) for group in by_role.values()) != len(plan["issues"]):
        fail("Every planned issue must have the role requirement, feature, or story")
    if len(by_role["requirement"]) != 1 or by_role["requirement"][0]["source_id"] != document_id:
        fail(f"Plan must contain exactly one requirement issue with source ID {document_id}")
    if len(by_role["feature"]) != 1:
        fail("Plan must contain exactly one Feature")
    requirement, feature = by_role["requirement"][0], by_role["feature"][0]
    if requirement["parent_source_id"] or feature["parent_source_id"]:
        fail("The requirement and the Feature must not have a parent")
    planned = {issue["source_id"]: issue["role"] for issue in plan["issues"] if issue["role"] != "requirement"}
    documented = {item_id: role for item_id, (role, _) in items.items()}
    if planned != documented:
        fail(f"Planned Feature/Stories {sorted(planned)} do not match the batch table {sorted(documented)}")
    if any(story["parent_source_id"] != feature["source_id"] for story in by_role["story"]):
        fail("Every Story must have the Feature as its parent")
    if not any(link["source_id"] == feature["source_id"] and link["target_source_id"] == requirement["source_id"] for link in plan["links"]):
        fail("The Feature must be linked to the requirement issue")


def sync_label(document_id, source_id):
    safe = re.sub(r"[^a-z0-9-]+", "-", f"jira-sync-{document_id}-{source_id}".lower()).strip("-")
    return safe[:255]


def find_issue(jira, label):
    result = jira.request("POST", "/search/jql", {"jql": f'project = "{jira.project_key}" AND labels = "{label}"', "fields": ["labels"], "maxResults": 2})
    issues = result.get("issues", [])
    if len(issues) > 1:
        fail(f"Multiple Jira issues use idempotency label {label}")
    return issues[0]["key"] if issues else None


CATEGORY = {"To Do": "new", "In Progress": "indeterminate", "Done": "done"}
RANK = {"new": 0, "indeterminate": 1, "done": 2}


def apply_status(jira, key, status):
    """JI-5: move an issue forward to the documented delivery status; never move it backward."""
    target = CATEGORY[status]
    for _ in range(2):
        current = jira.request("GET", f"/issue/{key}?fields=status")["fields"]["status"]
        category = current["statusCategory"]["key"]
        if RANK.get(category, 0) >= RANK[target]:
            print(f"{key} is {current['name']}; documented status is {status}")
            return
        transitions = jira.request("GET", f"/issue/{key}/transitions").get("transitions", [])
        # Prefer a direct move to the target category; otherwise step through In Progress once.
        step = next((t for t in transitions if t["to"]["statusCategory"]["key"] == target), None) or next(
            (t for t in transitions if t["to"]["statusCategory"]["key"] == "indeterminate" and RANK[target] > 1), None
        )
        if step is None:
            fail(f"{key} cannot be moved to {status}: no permitted Jira transition from {current['name']}")
        jira.request("POST", f"/issue/{key}/transitions", {"transition": {"id": step["id"]}})
        print(f"Transitioned {key}: {current['name']} -> {step['to']['name']}")
    final = jira.request("GET", f"/issue/{key}?fields=status")["fields"]["status"]
    if RANK.get(final["statusCategory"]["key"], 0) < RANK[target]:
        fail(f"{key} did not reach {status}; it is {final['name']}")


def apply_plan(jira, plan, document_id, items):
    keys = {}
    for issue in plan["issues"]:
        label = sync_label(document_id, issue["source_id"])
        keys[issue["source_id"]] = find_issue(jira, label)
        if keys[issue["source_id"]]:
            print(f"Reusing {issue['source_id']}: {keys[issue['source_id']]}")
    for issue in plan["issues"]:
        if keys[issue["source_id"]]:
            continue
        fields = {"project": {"key": jira.project_key}, "summary": issue["summary"], "issuetype": {"id": issue["issue_type_id"]}, "description": issue["description_adf"], "labels": sorted(set(issue["labels"] + [sync_label(document_id, issue["source_id"])]))} | issue["fields"]
        if issue["parent_source_id"]:
            fields["parent"] = {"key": keys[issue["parent_source_id"]]}
        keys[issue["source_id"]] = jira.request("POST", "/issue", {"fields": fields})["key"]
        print(f"Created {issue['source_id']}: {keys[issue['source_id']]}")
    for link in plan["links"]:
        existing = jira.request("GET", f"/issue/{keys[link['source_id']]}?fields=issuelinks")
        if any(
            str(candidate["type"]["id"]) == str(link["link_type_id"])
            and (candidate.get("inwardIssue") or candidate.get("outwardIssue"))["key"] == keys[link["target_source_id"]]
            for candidate in existing["fields"].get("issuelinks", [])
        ):
            continue
        jira.request("POST", "/issueLink", {"type": {"id": link["link_type_id"]}, "inwardIssue": {"key": keys[link["source_id"]]}, "outwardIssue": {"key": keys[link["target_source_id"]]}})
    for source_id, (_, status) in items.items():
        apply_status(jira, keys[source_id], status)
    for source_id, key in keys.items():
        result = jira.request("GET", f"/issue/{key}?fields=labels")
        if sync_label(document_id, source_id) not in result["fields"].get("labels", []):
            fail(f"Jira read-back failed for {key}: idempotency label is missing")
    print(json.dumps({"issues": keys}, indent=2))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--requirements", default="docs/requirements", help="Markdown file or directory of requirement documents")
    parser.add_argument("--validate", action="store_true", help="check approvals only; no Jira or LLM access")
    args = parser.parse_args()
    approved = []
    for document_id, title, text in requirement_sections(args.requirements):
        if is_approved(title, text):
            approved.append((document_id, text, backlog_items(text)))
            print(f"Approved: {title}")
        else:
            print(f"Skipped draft: {title}")
    if args.validate or not approved:
        return
    jira = Jira()
    schema = jira_schema(jira)
    for document_id, text, items in approved:
        plan = create_plan(document_id, text, schema, items)
        validate_plan(plan, schema, document_id, items)
        apply_plan(jira, plan, document_id, items)


if __name__ == "__main__":
    try:
        main()
    except RuntimeError as error:
        print(f"ERROR: {error}", file=sys.stderr)
        sys.exit(1)