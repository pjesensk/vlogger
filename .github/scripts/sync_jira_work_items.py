#!/usr/bin/env python3
"""Synchronize the requirements in docs/requirements to Jira Features and Stories (step 2b).

The register on the default branch is approved by the merge commit that last changed it; this script reads its
current version and checks no approvals. Every run cross-checks and updates Jira: missing items are created, reused
items are refreshed from the register, nothing is deleted or re-parented, and status only moves forward.

The LLM only maps the batch onto the Jira project metadata (issue types, fields, links). Summaries and
descriptions are rendered from the register by code (requirement_adf), so every run writes the same text.
A section that names its Jira business requirement (`**Jira requirement:** VL-1`) is linked to that ticket,
which is never edited; a section without the marker gets its own requirement issue, as before.
"""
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

import requirement_adf as adf
import requirement_register as register


def fail(message):
    raise RuntimeError(message)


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


def select_requirement_sections(sections, requirement_key):
    """Return the one section marked with requirement_key, rejecting missing or duplicate exact matches."""
    requirement_key = requirement_key.strip()
    if not requirement_key:
        fail("--requirement must be a non-empty Jira requirement key such as KAN-14")
    selected = [section for section in sections if register.jira_requirement_key(section[2]) == requirement_key]
    if len(selected) != 1:
        fail(f"Expected exactly one requirement section marked '{requirement_key}', found {len(selected)}")
    return selected


STATUSES = ("To Do", "In Progress", "Done")


def backlog_items(text):
    """JI-2/JI-4: parse the batch table. Return {item_id: (role, delivery_status)} parsed from the batch table of a section.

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


REQUIRED_SUBSECTIONS = ("Business requirement", "Specification", "Jira work items")


def section_problems(text, expected_key=None, expected_id=None):
    """Structural problems of one requirement section ([] when it is well formed); drafts are allowed.

    Checks the heading identifier, the Jira requirement marker, the three subsections, the batch table, and that
    the Feature and every Story of the batch have their own section with an `**Acceptance criteria**` checklist.
    """
    problems = []
    heading = re.fullmatch(r"## (\S.*)", text.split("\n", 1)[0])
    if not heading:
        return ["The section must start with a '## <ID> — <title>' heading"]
    if expected_id and register.document_id(heading.group(1)) != expected_id:
        problems.append(f"The heading identifier is '{register.document_id(heading.group(1))}', expected '{expected_id}'")
    try:
        key = register.jira_requirement_key(text)
    except RuntimeError as error:
        problems.append(str(error))
        key = None
    if expected_key and key != expected_key:
        problems.append(f"The section must contain the line '**Jira requirement:** {expected_key}'")
    problems += [f"Missing subsection '### {name}'" for name in REQUIRED_SUBSECTIONS if register.subsection(text, name) is None]
    try:
        items = backlog_items(register.subsection(text, "Jira work items") or "")
    except RuntimeError as error:
        return problems + [f"Batch table: {error}"]
    sections = register.item_sections(text)
    for item_id, (role, _) in items.items():
        if item_id not in sections:
            problems.append(f"{item_id} has no '{'####' if role == 'feature' else '#####'} {item_id} — <summary>' section")
        elif not register.criteria(sections[item_id][1]):
            problems.append(f"{item_id} has no '**Acceptance criteria**' checklist ('- [ ] ...' items directly below it)")
    return problems + platform_problems(text)


def platform_problems(text):
    """Problems of the optional platform checklist: when a section has one, it must have items. Developers never read it."""
    problems = []
    for item_id, (_, body) in register.item_sections(text).items():
        if register.PLATFORM_HEADING in body and not register.platform_criteria(body):
            problems.append(f"{item_id}: '{register.PLATFORM_HEADING}' has no '- [ ] ...' items below it")
    return problems


class Jira:
    def __init__(self):
        required = ("JIRA_URL", "JIRA_EMAIL", "JIRA_TOKEN", "JIRA_PROJECT_KEY")
        missing = [name for name in required if not os.environ.get(name)]
        if missing:
            fail("Missing required environment variable(s): " + ", ".join(missing))
        # The REST API lives at the site root; tolerate a pasted path such as /jira or /browse/KAN-4.
        site = urllib.parse.urlsplit(os.environ["JIRA_URL"].strip())
        if site.scheme != "https" or not site.netloc:
            fail("JIRA_URL must be an https URL such as https://<site>.atlassian.net")
        self.base_url = f"https://{site.netloc}"
        encoded = base64.b64encode(f"{os.environ['JIRA_EMAIL']}:{os.environ['JIRA_TOKEN']}".encode()).decode()
        self.headers = {"Accept": "application/json", "Authorization": "Basic " + encoded}
        self.project_key = os.environ["JIRA_PROJECT_KEY"]

    def request(self, method, path, payload=None):
        data = json.dumps(payload).encode() if payload is not None else None
        headers = self.headers | ({"Content-Type": "application/json"} if data else {})
        request = urllib.request.Request(self.base_url + "/rest/api/3" + path, data=data, headers=headers, method=method)
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                body = response.read()
                try:
                    return json.loads(body or b"{}")
                except json.JSONDecodeError:
                    snippet = body.decode(errors="replace")[:300]
                    fail(f"Jira {method} {path} returned HTTP {response.status} from {response.geturl()} "
                         f"with content type '{response.headers.get('Content-Type')}', not JSON. Check the JIRA_URL secret "
                         f"(https://<site>.atlassian.net, no path) and the credentials. Body starts: {snippet!r}")
        except urllib.error.HTTPError as error:
            detail = error.read().decode(errors="replace")[:1000]
            fail(f"Jira {method} {path} failed with HTTP {error.code}: {detail}")
        except urllib.error.URLError as error:
            fail(f"Jira {method} {path} failed: {error.reason}")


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


def create_plan(document_id, requirement, schema, items, requirement_key=None):
    required = ("LLM_URL", "LLM_TOKEN", "LLM_MODEL")
    missing = [name for name in required if not os.environ.get(name)]
    if missing:
        fail("Missing required environment variable(s): " + ", ".join(missing))
    from strands import Agent
    from strands.models.openai import OpenAIModel

    # client_args lets Strands create its own async client (a sync OpenAI client cannot be awaited).
    model = OpenAIModel(client_args={"base_url": os.environ["LLM_URL"], "api_key": os.environ["LLM_TOKEN"]}, model_id=os.environ["LLM_MODEL"])
    agent = Agent(model=model)
    if requirement_key:
        level_one = f"""(1) The business requirement already exists in Jira as {requirement_key}. Do NOT plan an issue for it; in links only, refer to it with the exact string "{document_id}" (the REQUIREMENT_ID value below), never with "{requirement_key}"."""
    else:
        level_one = """(1) Exactly one issue with role "requirement" and source_id equal to the REQUIREMENT_ID value below represents the business requirement itself; it has no parent."""
    prompt = """You are a Jira delivery-planning agent. Map the approved Markdown requirement (business input, specification, and proposed Feature/Story backlog) onto the Jira project metadata and return exactly one JSON object, with no Markdown or explanation. The Jira project metadata is authoritative: use only its issue-type IDs, creatable field IDs, and link-type IDs. Do not create, transition, delete, or modify Jira issues yourself. Do not write descriptions: the script renders every summary and description from the document itself.

Return this schema:
{"issues":[{"source_id":"stable ID from the document","role":"requirement|feature|story","summary":"...","issue_type_id":"...","labels":["..."],"fields":{},"parent_source_id":null}],"links":[{"source_id":"...","target_source_id":"...","link_type_id":"...","direction":"inward_to_outward"}]}

Jira is the only tracker, so the plan has three levels. """ + level_one + """ (2) Exactly one issue with role "feature" (the Feature row of the batch table) with no parent, plus exactly one link whose source_id is the Feature and whose target_source_id is REQUIREMENT_ID, using a link type from the metadata (prefer one named like Relates or Implements) and copying its "id" as a JSON string. (3) Every other documented backlog item has role "story" and parent_source_id equal to the Feature source_id. List the requirement first (when planned), then the Feature, then the Stories. Use the ID in the first column of the batch table as the source_id of each Feature and Story.

Include each documented backlog item exactly once; map documented estimates, labels and priorities to supported fields; do not invent values; omit a field when schema does not support it. Never put summary, description, labels, parent, project, issuetype or status into fields. Add a link for each documented story-to-story dependency. The script applies the Delivery status column itself.

REQUIREMENT_ID: """ + document_id + "\n\nBACKLOG ITEM IDS AND DELIVERY STATUS: " + json.dumps(items) + """

REQUIREMENT:
""" + requirement + "\n\nJIRA METADATA:\n" + json.dumps(schema)
    return extract_json(agent(prompt))


def issue_types(schema):
    return {item["id"]: item for item in schema["project"]["issuetypes"]}


RESERVED_FIELDS = {"summary", "description", "labels", "parent", "project", "issuetype", "status"}


def validate_plan(plan, schema, document_id, items, requirement_key=None):
    if set(plan) != {"issues", "links"} or not isinstance(plan["issues"], list) or not isinstance(plan["links"], list):
        fail("LLM plan must contain only issues and links arrays")
    types = issue_types(schema)
    source_ids = set()
    for issue in plan["issues"]:
        # description_adf is tolerated for older prompts but ignored: descriptions are rendered from the register.
        issue.pop("description_adf", None)
        required = {"source_id", "role", "summary", "issue_type_id", "labels", "fields", "parent_source_id"}
        if set(issue) != required or not all(isinstance(issue[key], str) and issue[key] for key in ("source_id", "summary", "issue_type_id")):
            fail("Every LLM-planned issue must have the required typed fields")
        if not isinstance(issue["labels"], list) or not all(isinstance(label, str) and label and " " not in label for label in issue["labels"]):
            fail(f"Plan labels of {issue['source_id']} must be a list of strings without spaces")
        if not isinstance(issue["fields"], dict) or RESERVED_FIELDS & set(issue["fields"]):
            fail(f"Plan fields of {issue['source_id']} must be an object without {sorted(RESERVED_FIELDS)}")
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
    known = source_ids | ({document_id} if requirement_key else set())
    links = {str(link["id"]): link.get("name", "") for link in schema["link_types"]}
    aliases = {"REQUIREMENT_ID", requirement_key} - {None}
    for link in plan["links"]:
        if not isinstance(link, dict) or set(link) != {"source_id", "target_source_id", "link_type_id", "direction"} or link["direction"] != "inward_to_outward":
            fail(f"Every LLM-planned link must have supported source, target, type, and direction; got {link!r}")
        # The model may name the existing business requirement by the placeholder or its Jira key instead of the
        # document ID, and may return the numeric link type ID as a number. Both are unambiguous, so normalize them.
        for side in ("source_id", "target_source_id"):
            if link[side] in aliases:
                link[side] = document_id
        link["link_type_id"] = str(link["link_type_id"])
        problems = [f"{side} {link[side]!r} is not a planned item{' or the requirement ' + repr(document_id) if requirement_key else ''}"
                    for side in ("source_id", "target_source_id") if link[side] not in known]
        if link["link_type_id"] not in links:
            problems.append(f"link_type_id {link['link_type_id']!r} is not one of the Jira link types {sorted(links.items())}")
        if problems:
            fail("Plan link references an unknown item or Jira link type: " + "; ".join(problems) + f". Planned items: {sorted(source_ids)}")
    validate_hierarchy(plan, document_id, items, requirement_key)
    return source_ids


def validate_hierarchy(plan, document_id, items, requirement_key=None):
    """JI-1/JI-2/JI-3: requirement <- Feature (link) <- Stories (parent), matching the batch table exactly.

    With requirement_key the requirement is the existing Business Owner ticket: the plan must not create one.
    """
    by_role = {role: [issue for issue in plan["issues"] if issue["role"] == role] for role in ("requirement", "feature", "story")}
    if sum(len(group) for group in by_role.values()) != len(plan["issues"]):
        fail("Every planned issue must have the role requirement, feature, or story")
    if requirement_key and by_role["requirement"]:
        fail(f"The requirement is the existing Jira issue {requirement_key}; the plan must not create a requirement issue")
    if not requirement_key and (len(by_role["requirement"]) != 1 or by_role["requirement"][0]["source_id"] != document_id):
        fail(f"Plan must contain exactly one requirement issue with source ID {document_id}")
    if len(by_role["feature"]) != 1:
        fail("Plan must contain exactly one Feature")
    feature = by_role["feature"][0]
    if feature["parent_source_id"] or any(issue["parent_source_id"] for issue in by_role["requirement"]):
        fail("The requirement and the Feature must not have a parent")
    planned = {issue["source_id"]: issue["role"] for issue in plan["issues"] if issue["role"] != "requirement"}
    documented = {item_id: role for item_id, (role, _) in items.items()}
    if planned != documented:
        fail(f"Planned Feature/Stories {sorted(planned)} do not match the batch table {sorted(documented)}")
    if any(story["parent_source_id"] != feature["source_id"] for story in by_role["story"]):
        fail("Every Story must have the Feature as its parent")
    if not any(link["source_id"] == feature["source_id"] and link["target_source_id"] == document_id for link in plan["links"]):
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


STATUS_RANK = {
    "to do": 0,
    "backlog": 0,
    "in progress": 1,
    "quality gate": 2,
    "ready for release": 3,
    "done": 4,
}


def apply_status(jira, key, status, newly_created=False):
    """Move to the documented status using exact Jira statuses, never an ambiguous status category (JI-5).

    Jira groups Quality Gate, Ready for Release and In Progress in the same status category. Selecting a transition by
    category can therefore skip directly to Ready for Release without implementation or CI evidence. For a just-created
    issue, either verification status is an invalid Jira workflow default and must fail rather than look synchronized.
    """
    target = status.casefold()
    target_rank = STATUS_RANK[target]
    for _ in range(3):
        current = jira.request("GET", f"/issue/{key}?fields=status")["fields"]["status"]
        current_name = current["name"]
        current_key = current_name.casefold()
        rank = STATUS_RANK.get(current_key)
        if rank is None:
            fail(f"{key} is in the unknown status '{current_name}'; expected one of {', '.join(STATUS_RANK)}")
        if newly_created and current_key in {"quality gate", "ready for release"}:
            fail(f"New Jira issue {key} was created in {current_name}; configure the Jira create/default transition to start "
                 "in To Do or In Progress. Verification statuses require implementation and CI evidence")
        if rank >= target_rank:
            print(f"{key} is {current['name']}; documented status is {status}")
            return
        transitions = jira.request("GET", f"/issue/{key}/transitions").get("transitions", [])
        # For Done, use In Progress as the only permitted intermediate; never choose Quality Gate or Ready for Release
        # merely because Jira exposes all three in the same category.
        has_done = any(t["to"]["name"].casefold() == "done" for t in transitions)
        if target == "done" and not has_done:
            if current_key != "to do" and current_key != "backlog":
                fail(f"{key} cannot be moved from {current_name} to Done: no permitted exact-status transition; "
                     f"available: {', '.join(t['to']['name'] for t in transitions) or 'none'}")
            destination = "in progress"
        else:
            destination = target
        step = next((t for t in transitions if t["to"]["name"].casefold() == destination), None)
        if step is None:
            fail(f"{key} cannot be moved from {current_name} to {status}: no permitted exact-status transition; "
                 f"available: {', '.join(t['to']['name'] for t in transitions) or 'none'}")
        jira.request("POST", f"/issue/{key}/transitions", {"transition": {"id": step["id"]}})
        print(f"Transitioned {key}: {current_name} -> {step['to']['name']}")
    final = jira.request("GET", f"/issue/{key}?fields=status")["fields"]["status"]
    if STATUS_RANK.get(final["name"].casefold(), -1) < target_rank:
        fail(f"{key} did not reach {status}; it is {final['name']}")


def render(document_id, text, source_id, title):
    """(summary, ADF description) of one planned issue, rendered from the register section without an LLM."""
    if source_id == document_id:
        body = register.subsection(text, "Business requirement") or title
        return title, adf.with_provenance(adf.markdown_to_adf(body, seed=f"{document_id}:requirement"), f"section {document_id}")
    summary, body = register.item_sections(text)[source_id]
    return summary, adf.with_provenance(adf.markdown_to_adf(body, seed=f"{document_id}:{source_id}"), f"section {document_id}, item {source_id}")


def refresh_issue(jira, key, summary, description, labels, parent_key=None):
    """Bring a reused issue in line with the register without ever removing anything (JI-6).

    Summary and description are rewritten only when their text differs, ticks already DONE in Jira are kept,
    labels are only added, and a different parent fails the run instead of re-parenting the Story.
    Returns the sorted names of the changed fields.
    """
    current = jira.request("GET", f"/issue/{key}?fields=summary,description,labels,parent")["fields"]
    if parent_key is not None:
        actual = (current.get("parent") or {}).get("key")
        if actual != parent_key:
            fail(f"{key} has parent {actual}; the register says {parent_key}. Re-parenting is not done automatically (JI-6): fix it in Jira or the register")
    update = {}
    if current.get("summary") != summary:
        update["summary"] = summary
    old = current.get("description")
    if old:
        adf.keep_done(description, old)
        adf.keep_pipeline_platform(description, old)  # a platform list the GitOps verification added survives the sync
    if not old or adf.outline(old) != adf.outline(description):
        update["description"] = description
    if set(labels) - set(current.get("labels", [])):
        update["labels"] = sorted(set(current.get("labels", [])) | set(labels))
    if update:
        jira.request("PUT", f"/issue/{key}", {"fields": update})
    return sorted(update)


def apply_plan(jira, plan, document_id, items, text, title, requirement_key=None):
    keys = {document_id: requirement_key} if requirement_key else {}
    created = set()
    if requirement_key:
        jira.request("GET", f"/issue/{requirement_key}?fields=summary")  # it must exist; it is never edited
        print(f"Linking to the business requirement {requirement_key}")
    for issue in plan["issues"]:
        keys[issue["source_id"]] = find_issue(jira, sync_label(document_id, issue["source_id"]))
    for issue in plan["issues"]:
        source_id = issue["source_id"]
        summary, description = render(document_id, text, source_id, title)
        labels = sorted(set(issue["labels"] + [sync_label(document_id, source_id)]))
        parent_key = keys[issue["parent_source_id"]] if issue["parent_source_id"] else None
        if keys[source_id]:
            changed = refresh_issue(jira, keys[source_id], summary, description, labels, parent_key)
            print(f"Reused {source_id}: {keys[source_id]}" + (f" (updated {', '.join(changed)})" if changed else " (unchanged)"))
            continue
        fields = {"project": {"key": jira.project_key}, "summary": summary, "issuetype": {"id": issue["issue_type_id"]}, "description": description, "labels": labels} | issue["fields"]
        if parent_key:
            fields["parent"] = {"key": parent_key}
        keys[source_id] = jira.request("POST", "/issue", {"fields": fields})["key"]
        created.add(source_id)
        print(f"Created {source_id}: {keys[source_id]}")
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
        apply_status(jira, keys[source_id], status, newly_created=source_id in created)
    for issue in plan["issues"]:
        key = keys[issue["source_id"]]
        result = jira.request("GET", f"/issue/{key}?fields=labels")
        if sync_label(document_id, issue["source_id"]) not in result["fields"].get("labels", []):
            fail(f"Jira read-back failed for {key}: idempotency label is missing")
    print(json.dumps({"issues": keys}, indent=2))



def check_section(document_id, title, text):
    """Fail with every structural problem of a section (headings, batch table, item sections)."""
    problems = section_problems(text, expected_id=document_id)
    if "<PLACEHOLDER>" in text:
        problems.append("unresolved <PLACEHOLDER>")
    if problems:
        fail(f"{title}: " + "; ".join(problems))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--requirements", default="docs/requirements", help="Markdown file or directory of requirement documents")
    parser.add_argument("--requirement", help="synchronize or validate only the section with this exact Jira requirement key")
    parser.add_argument("--validate", action="store_true", help="check the structure only; no Jira or LLM access")
    args = parser.parse_args()
    # The register on the default branch is approved by the merge commit that last changed it, so every section is
    # synchronized as it is now. Re-running is safe: items are reused by idempotency label and status only moves forward.
    sections = []
    source_sections = requirement_sections(args.requirements)
    if args.requirement is not None:
        source_sections = select_requirement_sections(source_sections, args.requirement)
    for document_id, title, text in source_sections:
        check_section(document_id, title, text)
        sections.append((document_id, title, text, backlog_items(text), register.jira_requirement_key(text)))
        print(f"Section: {title}")
    if args.validate or not sections:
        return
    jira = Jira()
    schema = jira_schema(jira)
    for document_id, title, text, items, requirement_key in sections:
        plan = create_plan(document_id, text, schema, items, requirement_key)
        validate_plan(plan, schema, document_id, items, requirement_key)
        apply_plan(jira, plan, document_id, items, text, title, requirement_key)


if __name__ == "__main__":
    try:
        main()
    except RuntimeError as error:
        print(f"ERROR: {error}", file=sys.stderr)
        sys.exit(1)
