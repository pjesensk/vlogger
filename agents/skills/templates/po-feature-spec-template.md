# <Requirement ID>: <Feature name>

**Status:** Draft | Approved
**Source:** Jira `<KEY>` — <URL or immutable source reference>
**Owner:** <Proxy Product Owner>
**Created:** YYYY-MM-DD
**Last reviewed:** YYYY-MM-DD

## Objective

<Business outcome and measurable value.>

## Users and user stories

- As a <user>, I want <action> so that <outcome>.

## Scope

- <Included capability>

## Out of scope

- <Explicit exclusion>

## Functional requirements

| ID | Requirement | Source trace |
| --- | --- | --- |
| FR-<ID>-001 | The system SHALL … | Source AC <n> |

## Non-functional and safety requirements

| ID | Requirement | Source trace |
| --- | --- | --- |
| NFR-<ID>-001 | The system SHALL … | Source AC <n> |

## Acceptance criteria

| ID | Given | When | Then | Planned evidence |
| --- | --- | --- | --- | --- |
| AC-<ID>-001 | <precondition> | <action> | <observable result> | <test/procedure> |

Acceptance criteria are the developer's list. The developer agents implement and test them in the repository.

### Platform acceptance criteria (optional, per Story)

Criteria specific to this Story that only the platform's end-to-end pipeline can prove, by calling the backend deployed as a
preview on Argo CD. The developer agents never read this list and it never blocks Quality Gate. The pipeline ticks each item
after a successful run, in Jira. Do not list the generic gates ("deploys on Argo CD", "the preview is healthy", "the functional
tests pass"): they apply to every backend Story and are in the Definition of Done (`AGENTS.md`); the pipeline records them itself.
Write the list in the Story's own section as a checklist:

**Platform acceptance criteria**
- [ ] <observable behaviour of the deployed preview, e.g. GET /api/v1/telemetry/{id}/summary returns min, max and avg>

Keep the two lists apart: a criterion that needs a person, a device or a design decision is an open gate, not a platform criterion.

## Edge cases and failure states

| ID | Condition | Required behavior |
| --- | --- | --- |
| EC-<ID>-001 | <condition> | <behavior> |

## Dependencies and design gates

| ID | Decision or dependency | Status | Owner | Effect if unresolved |
| --- | --- | --- | --- | --- |
| DG-<ID>-001 | <gate> | Open | <role> | <blocked scope> |

## Assumptions and known limitations

- <Assumption or accepted limitation>

## Traceability and verification

| Source criterion | Specification IDs | Delivery evidence |
| --- | --- | --- |
| <source AC> | <FR/NFR/AC IDs> | <planned evidence> |

## Approval

- [ ] Proxy Product Owner approval for Jira work-item decomposition
- Approver name: _pending_ · Date: _pending_ · Decision/comments: _pending_