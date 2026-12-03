# Production Architecture Plan

**Status:** Repository migration complete. CAN and Android integration remain blocked on product decisions.

## Architecture decision

The production flow is:

```mermaid
flowchart LR
    L[Lada SimHub simulator] --> LC[Isolated Lada CAN endpoint]
    B[BMW SimHub simulator] --> BC[Isolated BMW CAN endpoint]
    V[Physical vehicle] --> A[Vehicle adapter]
    LC --> F[Android frontend]
    BC --> F
    A --> F
    F --> D[Display and local Drift storage]
    D --> S[Authenticated frontend synchronization]
    S --> BE[Backend and web dashboard]
```

The simulator endpoints are alternatives, not one shared vehicle network. The frontend remains the only component allowed to synchronize captured telemetry. Backend deployment is outside this repository; this repository produces versioned application and OCI artifacts.

## Module design

| Module | Design responsibility |
| --- | --- |
| `frontend/` | Existing Flutter acquisition and ELM327 parser, local persistence, presentation, and sync ownership. Embedded runtime simulator removal is a later behavior change. |
| `backend/` | Flat Spring Boot project, local Compose configuration, InfluxDB integration, analytics, and web dashboard. |
| `simhub/lada-simulator/` | Lada-specific CAN fixture/profile boundary and future independent container. |
| `simhub/bmw-simulator/` | BMW-specific CAN fixture/profile boundary and future independent container. |
| `agents/` | Tool-neutral workflow procedures under `agents/skills/`. Current product requirements and SDD records are maintained under `docs/`. |

## Mandatory design gates

1. **Android surface:** decide Android Auto projection, Android Automotive OS, or both; validate UI, adapter access, distribution, and Flutter constraints on that target.
2. **CAN bridge:** validate virtual CAN plus an ELM327-compatible bridge versus a raw CAN adapter. A bridge must translate actual CAN ECU request/response traffic, not create an independent telemetry source.
3. **CAN profile:** approve versioned synthetic or evidenced mappings for both simulators, including diagnostic request/response versus broadcast-frame behavior.
4. **Sync contract:** reconcile current InfluxDB line-protocol export with historical OTLP documentation, then define authenticated versioned ingestion, identity, acknowledgement, deduplication, retry, and recovery behavior.

## Verification approach

- Structural: path-reference scan, Gradle wrapper execution from `backend/`, and Flutter package discovery from `frontend/`.
- CAN: golden frames, malformed traffic, unsupported signals, source-loss, independent-container, and cross-talk tests after profile approval.
- Frontend: hardware/target proof that known frames produce displayed values and local records while backend access is disabled.
- End-to-end: prove a traced reading arrives at the dashboard only through the frontend synchronization path.
- Process: preserve business requirement → approved feature specification → Jira Feature/Story → implementation/test evidence traceability using `docs/agentic-sdlc.md` and the PO skills. Jira creation follows Proxy Product Owner approval and Jira schema discovery.
- Jira automation: a pull-request validation workflow has no Jira or LLM credentials. A separate workflow runs only for a merged PR to the default branch that changes `docs/requirements/`. Every `## ` section there is a requirement; only sections with both Proxy PO approvals recorded are synchronized, and drafts are skipped. An AWS Strands agent reads the approved Markdown and current Jira schema to produce the Feature/Story, parent, dependency, and field plan at runtime through an OpenAI-compatible endpoint. The deterministic executor validates that plan against Jira create metadata before any write, uses document/source-ID labels for idempotency, and reads items back. No backlog topology is encoded in the workflow script.

## Risk controls

CAN and Android transport are communication-protocol changes and require safety-aware review. No source implementation will be selected from this plan until both design gates are approved. Existing physical BLE/ELM327 behavior is preserved by this structural migration.