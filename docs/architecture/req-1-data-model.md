# Req. 1 — Data model

Diagrams: `req-1-er.mmd` (local store), `req-1-classes-domain.mmd` (entities and enums), `req-1-classes-data.mmd` (repositories, datasources, persistence), `req-1-classes-proposed.mmd` (proposed state types). Data flow is in `req-1-data-flow.md`.

## 1. Local store (Drift, schema version 1)

Source: `frontend/lib/data/datasources/local_db/app_database.dart`, generated `app_database.g.dart`, file `vlogger.sqlite` in the application documents directory.

| Table | Columns | Keys and indexes | Writers | Readers |
| --- | --- | --- | --- | --- |
| `sessions` | `id` (autoincrement), `vehicle_name`, `start_time`, `end_time` (null), `status` (default `active`), `frequency_hz` (default 5), `reading_count` (default 0), `pid_codes`, `notes` (null) | PK `id` | `createSession`, `updateSession` (stop) | `getAllSessions`, `getSession` |
| `telemetry_readings` | `id`, `session_id` (FK to `sessions.id`), `pid_code`, `pid_name`, `value` (REAL), `unit`, `timestamp`, `raw_hex` (null) | PK `id`; `idx_readings_session_time (session_id, timestamp)`; `idx_readings_pid (session_id, pid_code)` | `insertReadingsBatch` (1 s flush) | `getReadings` (ordered by timestamp), `getReadingCount` |
| `dtc_events` | `id`, `dtc_code`, `description`, `category`, `event_type` (`read` or `cleared`, by comment only), `timestamp`, `session_id` (null, no FK) | PK `id` | `insertDtcEvent` (no caller found) | `getDtcHistory` (no caller found) |

Notes:

- Drift does not enforce foreign keys unless `PRAGMA foreign_keys = ON` is set. No such statement was found in this pass (**verify**). `deleteSession` deletes readings first, so the order is correct either way.
- `event_type` is free text documented only by a comment.
- `dateTime()` columns use Drift's default storage: Unix seconds (F-02).
- `schemaVersion` is 1. Writing `interrupted` or `uploaded` needs **no** schema change, since `status` is TEXT. Retention needs none. The per-PID `lastValidAt` lives in memory only.
- Migrations: `onCreate` only. No `onUpgrade` exists, so any schema change in R1-S04 needs a migration strategy first.

## 2. Domain entities

| Entity | Fields | Invariants (as coded) | Gap |
| --- | --- | --- | --- |
| `LoggingSession` | `id`, `vehicleName`, `startTime`, `endTime?`, `status`, `frequencyHz`, `readingCount`, `pidCodes`, `notes?` | `endTime` null means active; `duration` uses `DateTime.now()` for active sessions | `interrupted` has no writer (F-06) |
| `TelemetryReading` | `id?`, `sessionId`, `pidCode`, `pidName`, `value`, `unit`, `timestamp`, `rawHex?` | none | timestamp precision (F-02) |
| `PidDefinition` | `pid`, `name`, `unit`, `formula`, `min` (default 0), `max` (default 255) | none | `min` and `max` not enforced by `PidParser` |
| `PidReading` | `pid`, `value`, `rawBytes`, `timestamp` | produced by the parser only | |
| `VehicleProfile` | `name`, `year?`, `protocol` (default `auto`), `standardPids`, `extendedPids`, `logging` | none | |
| `Dtc` | `code`, `description?`, `category`, `status` | equality on `code` and `status` | |
| `Failure` | `bluetooth`, `obd`, `database`, `network`, `unexpected` (freezed sealed) | none | `network` unused by Req. 1 paths |

Profiles are read by both the app and the SimHub engine (`vsim.profile`), so the profile is the single source of PID truth.

## 3. Telemetry record for the backend (InfluxDB)

Produced by `InfluxDbUploader._toLineProtocol`:

```text
prometheus,vehicle_id=<profile>,pid=<hex>,metric_name=<pid name>,unit=<unit> gauge=<value> <timestamp ns>
```

| Element | Type | Source | Backend use |
| --- | --- | --- | --- |
| measurement `prometheus` | constant | uploader | `filter(_measurement)` in `FluxQueryBuilder` |
| tag `vehicle_id` | escaped string | profile filename without `.yaml` | `filter(vehicle_id)` in every query |
| tag `pid` | hex | `PidDefinition.pid` | `TelemetryQueryService.getHistory` filter, `recordToDataPoint` |
| tag `metric_name` | escaped string | `PidDefinition.name` | `recordToDataPoint`, anomaly rules by PID |
| tag `unit` | escaped string | `PidDefinition.unit` | `recordToDataPoint` |
| field `gauge` | float | `TelemetryReading.value` | `getValue()` |
| time | ns | `timestamp.microsecondsSinceEpoch * 1000` | `getTime()` |

Escaping covers `,`, `=` and space in tag values. Field values are not escaped. Newlines in tag values are not escaped; tags come from bundled profile data, so the risk is low.

**Compatibility:** the upload test (`frontend/test/integration/simhub_upload_test.dart`) and the backend test helper use this shape. The OTEL collector path writes the same measurement name (`metrics_schema: telegraf-prometheus-v2`). Neither was tested end to end in this pass.

**Tag-name inconsistency (F-13):** `TelemetryDataPoint.fromFluxRecord` expects dotted tags. The query service expects underscored tags. The app's data uses the second path.

## 4. Proposed additions (not implemented)

| Type | Purpose | ADR | Gate |
| --- | --- | --- | --- |
| `CaptureStatus` enum (`notConnected`, `connecting`, `awaitingData`, `capturing`, `sourceLost`) | user-visible capture state | ADR-req-1-001 | DG-R1-006 for thresholds |
| `PidFreshness` enum (`noData`, `current`, `stale`, `invalid`) | per-PID display state | ADR-req-1-001 | DG-R1-006 |
| `PidSnapshot` (`lastValid`, `lastValidAt`, `lastFailure`) | per-PID state in memory | ADR-req-1-001 | none |
| `PidFailure` and `FailureKind` | per-PID failure record, replaces the silent skip | F-14 fix | none |
| `FreshnessPolicy.staleAfter` | threshold as a parameter | ADR-req-1-001 | DG-R1-006 |
| `RetentionPolicy.maxAge` | retention rule | ADR-req-1-002 | DG-R1-004 |
| `SessionRecovery.recoverOrphans` | `active` to `interrupted` at startup | ADR-req-1-003 | none |

No schema change is proposed. If DG-R1-004 requires capacity limits or per-PID retention, a new decision and a migration are needed.

## 5. Data invariants to test (proposed, for T-R1-003 and T-R1-004)

1. A session with `endTime` null has status `active`, or `interrupted` after recovery.
2. Every reading's `session_id` refers to an existing session, so none remain after `deleteSession`.
3. `reading_count` equals the count of readings at stop.
4. Readings written before an outage are returned after a restart, in timestamp order.
5. A PID's `current` state requires a `lastValidAt` within `staleAfter` of now.
6. A value outside the profile's `min`..`max` is marked invalid (proposed rule).
