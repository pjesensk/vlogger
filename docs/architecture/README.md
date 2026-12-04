# Architect Guide

This guide describes how to create the solution architecture for an approved requirement with GitHub Copilot in VS Code. The result is one document per requirement in this folder, named `<requirement-id>.md` (for example `req-1.md` for the section `## Req. 1 — …`).

## Prerequisites

- The requirement specification is approved: in `docs/requirements/`, the line `Proxy Product Owner approval for Jira work-item decomposition` is ticked and names an approver.
- GitHub Copilot Chat is enabled, and the repository root is the opened workspace folder.
- Recommended: the platform repository (Terraform, Helm) is added to the workspace. Without it, statements about the cluster are recorded as assumptions.

## Procedure

### 1. Select the agent

Open a new chat in the Chat view and select **architect** in the agent picker.

### 2. Start the session

Replace `Req. 1` with the requirement heading or ID.

```text
/architect-feature-to-architecture Req. 1
```

If skill commands are not available, use this prompt:

```text
Design the solution architecture for the approved requirement "Req. 1" in docs/requirements/. Follow the skill architect-feature-to-architecture and use agents/skills/templates/solution-architecture-template.md. Write docs/architecture/req-1.md. Do not change the specification or any source or build file. Ask one question at a time and stop for my approval.
```

The agent checks the specification approval and lists all requirement IDs. Verify the list against the specification and correct it in the chat.

### 3. Answer the design questions

The agent asks one question at a time and proposes a default. Accept it, choose another option, or defer the decision:

```text
Accept the default.
```

```text
Defer. Record this as an open question for the Business Owner and keep the related ADR Proposed.
```

If the platform repository is added during the session:

```text
The platform repository is now in the workspace. Read its Helm charts and Terraform modules and update the deployment view and the assumptions.
```

### 4. Review the draft

Open `docs/architecture/<requirement-id>.md` and preview it (`Cmd+Shift+V` on macOS, `Ctrl+Shift+V` on Windows and Linux). Check that:

- every requirement ID appears in the traceability matrix (section 8)
- capture, display and local storage continue when the backend or synchronization is unavailable (sections 4.5 and 6)
- CAN transport, Android target, CAN profile and synchronization contract are `Proposed` or gated, not selected (sections 5 and 7)
- no ISO 26262, ASIL or OEM frame-mapping claim is made (section 10)
- no backend credential is placed in the application, container images or SimHub (section 10)
- every statement about the cluster is backed by a file or labelled as an assumption (section 4.4)
- all diagrams render

Request changes in the chat, for example:

```text
In the container view, show the OTEL Collector between the backend and InfluxDB, and mark it as unchanged.
```

```text
Add a sequence diagram for the restart-and-recover acceptance criterion, including the case where the local store is empty.
```

```text
Challenge the first ADR. Add a third option and state why it was rejected.
```

To get a summary of coverage, ADR status, open questions and feedback for the Proxy Product Owner:

```text
Show the coverage summary (requirement IDs covered out of total), the ADR list with status, the interfaces marked Proposed or gated, the open questions, and the feedback lists.
```

The agent does not edit the specification. Specification gaps are listed as feedback for the Proxy Product Owner.

### 5. Approve

```text
I approve this solution architecture. Architect: <full name>. Record the approval in section 12, set the status to Approved, and update the last-reviewed date.
```

ADRs remain `Proposed` until named for acceptance, for example `Accept ADR-req-1-001 and ADR-req-1-003`. An ADR that depends on an open design gate remains `Proposed`.

### 6. Submit

Verify in Source Control that the changes are limited to `docs/architecture/` and a link subsection in `docs/plan.md`. Commit and open a pull request.

## Troubleshooting

| Symptom | Action |
| --- | --- |
| `architect` is not in the agent picker | Open the repository root as the workspace folder and verify that `.github/agents/architect.agent.md` exists. |
| `/architect-feature-to-architecture` is not offered | Use the prompt from step 2. |
| The agent refuses to start | The specification approval is missing. Obtain it from the Proxy Product Owner. |
| The agent states cluster details without a file | Add the platform repository to the workspace, or instruct: `Label all cluster statements as assumptions.` |
| A diagram does not render | Instruct: `Correct the Mermaid syntax of the diagram in section 4.x so that it renders in the VS Code preview.` |
| The agent proposes a change to the specification | Instruct: `Do not edit the specification. Record the change in the feedback for the Proxy Product Owner.` |
