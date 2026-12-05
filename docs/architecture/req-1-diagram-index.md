# Req. 1 — Diagram and document index

Every `.mmd` file renders with the Mermaid CLI (`mmdc` 11, Node 20.18). Each file starts with a `%%` comment that names its view and sources. The rendering check was run for all 25 diagrams in this set (the figures are in section 4 below).

## 1. Documents

| File | Purpose | Audience |
| --- | --- | --- |
| `req-1.md` | Entry point: change summary, inventory, baseline, embedded views, interfaces, quality, ADRs, traceability, delivery, risks, open questions, approval | Architect, PO, all |
| `req-1-diagram-index.md` | This index | all |
| `req-1-data-flow.md` | Level 0–2 data flow, stores, data dictionary, lineage, privacy | Architect, Developer, security |
| `req-1-data-model.md` | Drift schema, domain entities, InfluxDB record, proposed types, invariants | Developer, Tester |
| `req-1-quality-scenarios.md` | Quality attribute scenarios with response measures | Architect, Tester, PO |
| `req-1-findings.md` | Code findings with evidence, corrections to `req-1.md`, unverified items | Developer, Architect |
| `req-1-threat-model.md` | Trust boundaries, STRIDE, mitigations, release blockers | Architect, security |

## 2. Diagrams

| Diagram | Type | View | Source files |
| --- | --- | --- | --- |
| `req-1-context.mmd` | flowchart | C4 level 1 context | `frontend/`, `simhub/`, `backend/`, `compose.yaml` |
| `req-1-use-cases.mmd` | flowchart (use case style) | use cases and actors | Req. 1 Acceptance Criteria |
| `req-1-components.mmd` | flowchart | component view by layer | `frontend/lib/{presentation,domain,data,core}` |
| `req-1-deployment.mmd` | flowchart | local Compose, device, CI and release | `compose.yaml`, `ci.yml`, `release.yml` |
| `req-1-classes-domain.mmd` | class | entities and enums | `frontend/lib/domain/entities`, `pid_parser.dart` |
| `req-1-classes-data.mmd` | class | repositories, datasources, store, upload | `frontend/lib/data`, `presentation/providers` |
| `req-1-classes-proposed.mmd` | class | proposed state types (not implemented) | ADR-req-1-001..003 |
| `req-1-er.mmd` | entity-relationship | local Drift store | `app_database.dart` |
| `req-1-state-connection.mmd` | state | `BtConnectionState` | `bluetooth_repository_impl.dart` |
| `req-1-state-capture.mmd` | state | proposed capture and per-PID freshness | ADR-req-1-001 |
| `req-1-state-session.mmd` | state | `SessionStatus` lifecycle | `telemetry_repository_impl.dart`, `sessions_screen.dart` |
| `req-1-seq-startup.mmd` | sequence | launch without optional services | `main.dart`, `home_screen.dart` |
| `req-1-seq-connect.mmd` | sequence | scan, connect, ELM327 init | `bluetooth_repository_impl.dart`, datasources |
| `req-1-seq-capture.mmd` | sequence | start, poll, buffer, stop | `telemetry_repository_impl.dart`, `telemetry_providers.dart` |
| `req-1-seq-source-loss.mmd` | sequence | source loss and reconnect | `_onConnectionError`, `_attemptReconnect` |
| `req-1-seq-restart.mmd` | sequence | restart and recovery | ADR-req-1-002, 003 (proposed) |
| `req-1-seq-outage.mmd` | sequence | capture during optional outage | AC-R1-008 |
| `req-1-seq-upload.mmd` | sequence | manual upload | `telemetry_providers.dart`, `influxdb_uploader.dart` |
| `req-1-activity-polling.mmd` | activity | one poll cycle and per-PID outcome | `_pollCycle` (F-01, F-14) |
| `req-1-activity-stop.mmd` | activity | stop and finalise | `stopSession` (F-09 risk) |
| `req-1-dfd-0.mmd` | data flow | level 0 context | `req-1-data-flow.md` |
| `req-1-dfd-1.mmd` | data flow | level 1 processes and stores | `req-1-data-flow.md` |
| `req-1-dfd-2-lineage.mmd` | data flow | lineage of one reading to backend | `req-1-data-model.md` section 3 |
| `req-1-threat-model.mmd` | data flow with trust boundaries | STRIDE view | `req-1-threat-model.md` |
| `req-1-delivery.mmd` | dependency | gates, Stories, defects | `docs/requirements` batch (read-only) |

## 3. Diagram conventions

- Shapes: rectangle process, cylinder (`[( )]`) store, double circle in DFDs for external entities, rounded for use-case actors.
- Colour: orange = changed by Req. 1; green = unchanged (in `req.md` embedded views); red = defect or risk; yellow = gate or proposed.
- A dashed arrow means optional, user-triggered, or proposed.
- Proposed content is always labelled PROPOSED or (proposed) in the diagram or the text.

## 4. Render check

Command used (Mermaid CLI 11.x via Node 20.18.0, headless Chrome from the CLI bundle):

```bash
mmdc -q -p puppeteer.json -i docs/architecture/req-1-<name>.mmd -o /tmp/req-1-<name>.svg
```

Result for this set: 25 files rendered with no errors after three sequence-diagram fixes (semicolons in message text were a parse error). Rendering was not run on the GitHub Mermaid renderer; the CLI version may differ from GitHub's.

## 5. Keeping diagrams in sync

When code changes, update the `.mmd` file and the matching section of `req-1.md`. The traceability matrix in `req-1.md` section 8 is the authority for which diagram covers which requirement.
