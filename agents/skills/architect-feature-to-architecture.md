---
name: architect-feature-to-architecture
description: Turn an approved VLogger requirement specification (Feature) into a traceable solution architecture with views, interface contracts, ADRs, risks, and delivery impact, then stop for Architect approval.
trigger: When an Architect asks to design, review, or document the solution architecture for an approved requirement, Feature, or specification.
version: 1.0
---

# Skill: Architect Feature to Solution Architecture

## Purpose

Describe **how** an approved specification will be delivered across the VLogger system: the frontend app, the backend image, the SimHub image, and the platform (GitOps) repository. The architecture is a reviewable contract between the Architect, the Proxy Product Owner, and the delivery team. It does not change the specification, settle a gated decision without approval, or create Jira items.

## Position in the flow

1. PO: business requirement → specification (`po-business-requirement-to-spec`).
2. **2a. Architect: approved specification → solution architecture (this skill).**
3. 2b. PO / Scrum Master: specification + architecture → Jira Feature and Stories (`po-spec-to-jira-work-items`), synchronized by the `synchronize` job in `requirement-to-jira.yml` after merge.

The specification must be approved before you start. Do not wait for the Jira batch. If the batch is already approved, the architecture can still add blockers and propose follow-up Stories. It never edits the approved batch.

## Inputs

- A requirement section in `docs/requirements/` whose `### Specification` has the ticked and named `Proxy Product Owner approval for Jira work-item decomposition`.
- The current system: `AI_CONTEXT.md`, `AGENTS.md`, `docs/spec.md`, `docs/plan.md`, `docs/tasks.md`, `compose.yaml`, `backend/Containerfile`, `simhub/Containerfile`, `.github/workflows/`, and the source modules the specification touches.
- The platform/GitOps repository (Terraform, Helm, platform agents), if it is open in the workspace or its path is given. If it is not available, treat everything about the cluster as an assumption or an open question. Never invent manifest contents.
- The Architect's answers to open design questions.

## Output contract

Write one file, `docs/architecture/<requirement-id>.md`. Directly under `docs/architecture/` only, with no per-requirement folders. `<requirement-id>` is the slug the Jira synchronization derives from the `## ` heading: the text before ` — `, lower-cased, with non-alphanumerics replaced by `-`. For example, `## Req. 1 — …` gives `req-1`. Start from `templates/solution-architecture-template.md`.

The document contains:
- status, source, and approval
- the requirement inventory
- the current-state baseline
- the architecture views
- interface contracts
- quality attributes and failure behaviour
- ADRs
- the traceability matrix
- delivery impact
- security, safety, and risk notes
- open questions

Diagrams are Mermaid only (repository rule), written as `flowchart` and `sequenceDiagram`, so they render on GitHub and in VS Code.

Then add one short `## <Requirement ID> solution architecture` subsection to `docs/plan.md`. It links the document and lists the ADRs and open gates. It does not repeat the content.

## Required discovery

1. Confirm the specification approval checkbox is ticked and has a named approver. If not, stop and report that step 1 is not finished.
2. Build the **requirement inventory**: every `FR-`, `NFR-`, `AC-`, `EC-` and `DG-` ID in the section, with a one-line paraphrase. This is the list the traceability matrix must cover.
3. Build the **current-state baseline** from evidence. Use file paths, classes, services, ports, images, workflows, and tests that exist today. Reuse the section's "Implementation baseline" when it exists, and check it against the code.
4. Identify the deployment facts that exist:
   - Compose services and networks
   - image names and tags
   - release workflow outputs
   - Helm chart, Terraform module, and namespace names, but only if the GitOps repository is available.
5. Look for existing ADR-like decisions in `docs/plan.md` and the `AI_CONTEXT.md` decision table. Do not reopen an approved decision without a stated reason.

## Procedure

1. **Frame the change.** In 3–5 sentences, state what changes for which user and which modules and repositories are touched. Say explicitly which modules are untouched.
2. **Resolve gaps one at a time.** Ask the Architect one question at a time. Recommend a safe default and give the trade-off. Do not ask what the repository already answers.
3. **Context view.** Show actors, the VLogger system, and external systems: vehicle or OBD adapter, SimHub, Jira, the LLM endpoint, the registry, and the cluster. Mark trust boundaries.
4. **Container view.** Show deployable units: the Android app, the backend image, the SimHub image, InfluxDB, the OTEL Collector, and the model endpoint. Give each one's responsibility, technology, and the protocol on every edge. Mark new, changed, and unchanged elements.
5. **Component view.** Only for the modules that change. Name the real classes and packages, or the proposed new ones marked *proposed*.
6. **Deployment view.** Draw two columns:
   - local: the root `compose.yaml`
   - cluster: image → Helm chart/values → namespace → ingress/secret source in the GitOps repository.

   Record what this repository produces (versioned images, APK, digests) and what the GitOps repository owns. Cluster manifests never live in this repository.
7. **Dynamic views.** Draw one `sequenceDiagram` per key acceptance criterion. Each one needs at least one failure or degraded path, such as source loss, backend unavailable, or restart.
8. **Interface contracts.** Make a table with one row per interface. Columns:
   - provider and consumer
   - protocol and format
   - version
   - authentication
   - error/retry behaviour
   - owner
   - status: `Existing`, `Proposed`, or `Gate DG-…`

   Any new or changed CAN transport, Android target, or frontend-to-backend synchronization interface is `Proposed` and needs explicit review.
9. **Quality attributes and failure behaviour.** Map each NFR to the tactic that meets it, the element that implements it, and the planned verification. Cover offline capture, stale or invalid data, restart and recovery, resource bounds, and observability.
10. **ADRs.** Write one ADR per significant decision, numbered `ADR-<requirement-id>-NNN`. Each has context, at least two options, the decision, consequences, and a status. An ADR you draft is `Proposed`. Only the Architect makes it `Accepted`. A decision that depends on an open `DG-` stays `Proposed` and names that gate.
11. **Traceability matrix.** Map every inventory ID → architecture element(s) → ADR(s) → planned verification → candidate Story. Every architecture element must trace to at least one requirement. Remove or justify anything that does not (no gold plating). Do not mark planned verification as executed.
12. **Delivery impact.** List the changes per repository and module: `frontend/`, `backend/`, `simhub/`, `.github/`, and the GitOps repository. Give the suggested order and dependencies. Add a **Feedback for 2b** list: proposed Story splits, new blockers, and dependencies for the Scrum Master. Add **Feedback for the PO** for any specification gap or contradiction. Never edit the specification or the Jira batch yourself.
13. **Security, safety, risks.** Run a short STRIDE pass over each trust boundary and check secret handling (no credentials in the app, the images, or SimHub). Add a safety statement: no ASIL or ISO 26262 claim without an approved assessment. Make a risk table with likelihood, impact, and mitigation, then list the open questions.
14. **Present and stop.** Show the document, the coverage summary (inventory IDs covered / total), the ADR list, and the open questions. Stop for the Architect's named approval. If the architecture needs a specification change, the Proxy PO must accept it first.

## VLogger safeguards

- The frontend keeps acquisition, display, and local storage working when sync, backend, network, or model services are unavailable. Every design must show that path.
- SimHub publishes only to its isolated endpoint. It has no backend credentials and never reaches the backend. The Compose networks `backend` and `simhub` are never shared.
- CAN transport, the Android target, the CAN profile, and the synchronization contract are design gates. You may propose an option. Do not mark it selected without approval evidence.
- Do not claim OEM frame mappings, ISO 26262 compliance, or an ASIL.
- Production clients carry no InfluxDB or model credentials. Secrets come from GitHub or the cluster secret store, never from files in this repository.
- This repository produces versioned artifacts. Deployment to a cluster belongs to the GitOps repository.

## Output

- `docs/architecture/<requirement-id>.md` with status `Draft`, changed to `Approved` only after the Architect's named approval.
- A link subsection in `docs/plan.md`.
- Feedback lists for the PO and the Scrum Master, used as input to `po-spec-to-jira-work-items`.

## Completion checklist

- [ ] Specification approval verified before starting.
- [ ] Every FR/NFR/AC/EC/DG in the inventory is covered by the traceability matrix, and every element traces back.
- [ ] Context, container, deployment and at least one dynamic view per key AC exist, in Mermaid.
- [ ] Every interface has an owner, version, auth, and status; gated interfaces are `Proposed`.
- [ ] Offline/degraded behaviour is shown in a dynamic view.
- [ ] ADRs list options and consequences; gated ADRs stay `Proposed`.
- [ ] GitOps facts are evidenced or recorded as assumptions.
- [ ] No specification, Jira batch, source, or build file was changed.
- [ ] Architect approval (named, dated) is recorded before the architecture is used for decomposition.
