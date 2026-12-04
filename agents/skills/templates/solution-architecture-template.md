# <Requirement ID> — Solution architecture: <Feature name>

**Status:** Draft | Approved
**Requirement:** `docs/requirements/<file>.md`, section `## <Requirement ID> — <title>` (specification approved YYYY-MM-DD by <name>)
**Architect:** <name>
**Created:** YYYY-MM-DD · **Last reviewed:** YYYY-MM-DD
**Repositories:** this monorepo (`frontend/`, `backend/`, `simhub/`, `.github/`) · platform/GitOps repository `<name or "not available in this session">`

## 1. Change summary

<3–5 sentences: what changes, for whom, which modules and repositories are touched, and which are explicitly untouched.>

## 2. Requirement inventory

| ID | Summary | Kind |
| --- | --- | --- |
| FR-<ID>-001 | <paraphrase> | Functional |
| NFR-<ID>-001 | <paraphrase> | Quality |
| AC-<ID>-001 | <paraphrase> | Acceptance |
| DG-<ID>-001 | <paraphrase> | Design gate (Open / Resolved) |

## 3. Current-state baseline (evidence)

| Area | Exists today | Evidence |
| --- | --- | --- |
| <module/flow> | <behaviour> | `<path>` / `<test>` |

## 4. Architecture views

### 4.1 Context

```mermaid
flowchart LR
    U[Driver / technician] --> APP[VLogger Android app]
    ADP[OBD adapter or SimHub] -- ELM327 --> APP
    APP -- optional sync --> BE[VLogger backend]
    BE --> LLM[(Model endpoint)]
    classDef new fill:#fff2cc,stroke:#bf9000,color:#000
    classDef changed fill:#fce5cd,stroke:#e69138,color:#000
```

### 4.2 Containers

```mermaid
flowchart LR
    subgraph Device
        APP[Flutter app<br/>Drift store]
    end
    subgraph Backend network
        BE[backend image<br/>Spring Boot] --> DB[(InfluxDB)]
        OT[OTEL Collector]
    end
    subgraph SimHub network
        SH[simhub image<br/>ELM327 over TCP]
    end
    SH -- TCP :35000 --> APP
    APP -- HTTPS --> BE
```

| Element | Responsibility | Technology | New / changed / unchanged |
| --- | --- | --- | --- |

### 4.3 Components (changed modules only)

| Module | Component | Responsibility | Status (existing / proposed) |
| --- | --- | --- | --- |

### 4.4 Deployment

```mermaid
flowchart LR
    subgraph This repository
        CI[release.yml] --> IMG[ghcr.io/.../vlogger-backend:X.Y.Z<br/>vlogger-simhub:X.Y.Z]
        CI --> APK[APK pre-release]
    end
    subgraph GitOps repository
        HELM[Helm chart / values] --> NS[Namespace]
        TF[Terraform] --> CL[Kubernetes cluster]
    end
    IMG --> HELM
```

| Environment | Unit | Source of truth | Secrets from | Evidence or assumption |
| --- | --- | --- | --- | --- |
| Local | root `compose.yaml` | this repository | `.env` (not committed) | Evidence |
| Cluster | <chart/namespace> | GitOps repository | <secret store> | <Evidence / Assumption> |

### 4.5 Dynamic views

```mermaid
sequenceDiagram
    participant A as Adapter / SimHub
    participant F as Frontend
    participant S as Local store
    participant B as Backend
    A->>F: response
    F->>S: persist reading
    alt backend unavailable
        F-->>F: keep capturing; queue for sync
    else backend available
        F->>B: sync
    end
```

## 5. Interface contracts

| Interface | Provider → consumer | Protocol / format | Version | Auth | Errors / retry | Owner | Status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| | | | | | | | Existing / Proposed / Gate DG-… |

## 6. Quality attributes and failure behaviour

| NFR / EC | Tactic | Element | Planned verification |
| --- | --- | --- | --- |

## 7. Architecture decision records

### ADR-<requirement-id>-001 — <title>

- **Status:** Proposed | Accepted | Superseded · **Gate:** <DG-… or none>
- **Context:** <forces and constraints>
- **Options:** 1. <option> — <pros/cons>; 2. <option> — <pros/cons>
- **Decision:** <chosen option, or "pending DG-…">
- **Consequences:** <what becomes easier/harder; follow-up work>

## 8. Traceability matrix

| Requirement ID | Architecture element(s) | ADR | Planned verification | Candidate Story |
| --- | --- | --- | --- | --- |

Coverage: <covered>/<total> inventory IDs.

## 9. Delivery impact

| Repository / module | Change | Order | Depends on |
| --- | --- | --- | --- |

**Feedback for 2b (Scrum Master / Jira batch):** <proposed Story splits, blockers, dependencies>

**Feedback for the Proxy PO:** <specification gaps or contradictions, or "none">

## 10. Security, safety and risks

- **Trust boundaries (STRIDE):** <boundary — threat — control>
- **Secrets:** <where each credential lives; none in app, images, or SimHub>
- **Safety statement:** No ASIL or ISO 26262 compliance is claimed. <evidence still required>

| Risk | Likelihood | Impact | Mitigation |
| --- | --- | --- | --- |

## 11. Open questions

1. <question> — owner, needed by <step>

## 12. Approval record

- [ ] Architect approves this solution architecture for decomposition and delivery
- Architect: _pending_ · Date: _pending_
- [ ] Proxy PO accepts the specification feedback (only if section 9 lists any)
- Proxy PO: _pending_ · Date: _pending_
