# Req. 1 — Data flow model

Diagrams: `req-1-dfd-0.mmd` (context), `req-1-dfd-1.mmd` (level 1 processes and stores), `req-1-dfd-2-lineage.mmd` (level 2 lineage of one reading). Findings referenced here are in `req-1-findings.md`.

## 1. Level 0 — context

| Flow | From → to | Content | Trigger | Frequency | Notes |
| --- | --- | --- | --- | --- | --- |
| F0.1 | Operator → app | connect, start, stop, read or clear DTCs, upload | user action | on demand | |
| F0.2 | app → operator | live values, event log, capture and connection state | state change | up to 10 Hz per PID | |
| F0.3 | source → app | ELM327 ASCII responses, `>`-terminated | poll | 1–10 Hz × PIDs | BLE or TCP (SimHub) |
| F0.4 | app → source | `ATZ`, `ATE0`, `ATL0`, `ATS0`, `ATSP0`, `01xx`, `03`, `04`, `07` | init, poll, user | sequential, one in flight | |
| F0.5 | app → InfluxDB | line protocol over HTTP POST, token header | manual upload only | per session | Off the capture path |
| F0.6 | InfluxDB → app | HTTP status | response | per upload | Boolean result only |

## 2. Level 1 — processes and data stores

| Process | Responsibility | Code |
| --- | --- | --- |
| 1.0 Connection manager | State machine, command lock, init, reconnect | `BluetoothRepositoryImpl` |
| 2.0 Poller and parser | Timer, per-PID query, formula evaluation, buffering | `TelemetryRepositoryImpl`, `PidParser`, `Elm327Parser` |
| 3.0 Live state | Latest value per PID, event log (cap 5000) | `TelemetryController`, `TelemetryState` |
| 4.0 Session and reading store | Sessions and readings, batch insert, counts | `AppDatabase` |
| 5.0 Upload | Read session, build line protocol, POST | `UploadController`, `InfluxDbUploader` |
| 6.0 Profile loader | YAML assets to `VehicleProfile` | `VehicleProfileLoader` |

| Store | Physical | Owner | Retention today | Key |
| --- | --- | --- | --- | --- |
| D1 `sessions` | Drift table in `vlogger.sqlite` | 4.0 | none (F-07) | `id` |
| D2 `telemetry_readings` | Drift table, indexes `(session_id, timestamp)` and `(session_id, pid_code)` | 4.0 | none (F-07) | `id`, `session_id` |
| D3 `dtc_events` | Drift table; `insertDtcEvent` and `getDtcHistory` have no callers found in this pass | 4.0 | none | `id` |
| D4 vehicle profiles | Bundled assets `frontend/assets/vehicle_profiles/*.yaml`: `lada_niva` 12 standard PIDs, `bmw_m140i` 10 standard and 4 extended, `chevrolet_lacetti` 28 standard | Repository | versioned in git | profile filename |
| D5 configuration | `AppConfig` constants and `--dart-define` values | Build | build-time | key name |

## 3. Data dictionary (local store and in-memory model)

| Field | Type (Dart / SQL) | Source | Unit | Precision today | Validity rule |
| --- | --- | --- | --- | --- | --- |
| `TelemetryReading.pidCode` | String / TEXT | `PidDefinition.pid` | hex | exact | 2 hex digits |
| `pidName` | String / TEXT | profile `name` | text | exact | non-empty |
| `value` | double / REAL | formula result | profile `unit` | double | not range-checked (see below) |
| `unit` | String / TEXT | profile `unit` | e.g. rpm, km/h | exact | |
| `timestamp` | DateTime / INTEGER | `DateTime.now()` at parse | local time | **Unix seconds in the database** (F-02) | |
| `rawHex` | String? / TEXT | data bytes | hex | exact | nullable |
| `sessionId` | int / INTEGER FK | `createSession` | | | references `sessions.id` |
| `startTime`, `endTime` | DateTime / INTEGER | session | | **seconds** (F-02) | `endTime` null while active |
| `status` | String / TEXT | state machine | `active`, `stopped`, `interrupted`, `uploaded` | | `interrupted` and `uploaded` never written (F-06, F-08) |
| `readingCount` | int | `getReadingCount` at stop | count | | set once at stop; stays 0 if the app dies before stop |

**Value range.** `PidDefinition.min` and `max` are loaded from the profile, but `PidParser.parse` does not reject values outside them, so an out-of-range value is stored as valid. The SimHub engine rejects out-of-range scenario values; the app does not. Adding a range check to the proposed validity rules (AC-R1-006, EC-R1-002) is a **design decision for the Developer**, not a confirmed defect.

## 4. Data lineage of one reading

See `req-1-dfd-2-lineage.mmd`. In order:

1. Raw bytes from the source, framed on the `>` prompt by `ElmResponseFramer`.
2. `PidParser.extractDataBytes` checks the `41` plus PID prefix (or `62` plus PID for extended PIDs). Multi-line responses are split on `<digit>:` separators.
3. `evaluateFormula` computes the value (for example `((A*256)+B)/4`).
4. `PidReading` is emitted to the stream and to `TelemetryState`.
5. A `TelemetryReadingsCompanion` is buffered and inserted within about 1 s.
6. On upload, the reading is read back ordered by `timestamp` and converted to line protocol: `prometheus,vehicle_id=<profile filename without .yaml>,pid=<hex>,metric_name=<pid name>,unit=<unit> gauge=<value> <ns>`.
7. The backend reads the point with `TelemetryQueryService.recordToDataPoint` (`pid`, `metric_name`, `vehicle_id`).

**Lineage break:** step 6 uses the `timestamp` from the database, which has second precision after F-02 is taken into account.

**Identity:** `vehicle_id` is the profile file name, not a VIN or device identifier. Two physical vehicles with the same profile share one `vehicle_id`. This is a limitation for the Business Owner to accept.

## 5. Data classification and privacy

| Data | Classification (proposed) | Stored where | Leaves device | Control |
| --- | --- | --- | --- | --- |
| Telemetry values | Internal | local sqlite | only on manual upload | token only |
| Profile name (used as `vehicle_id`) | Internal | sessions, upload tag | yes (upload) | none |
| Device address (BLE device, TCP host:port) | Internal | memory only (`_lastConnectedAddress`) | no | not persisted |
| InfluxDB token | Secret | compiled into the client (F-11) | yes (header) | **gap** |
| Location permissions | Platform | Android manifest (BLE scan on Android 12 and earlier) | no | not used in app code (check for scan use before release) |

No personal data is intentionally collected, and no VIN is read. Confirm with the Business Owner before release, because BLE scan permissions include location on older Android versions.

## 6. Data-flow security notes

- The TCP path (F0.3, F0.4) is plaintext and unauthenticated. `AppConfig.useTcpAdapter` ignores it in release builds (`kReleaseMode`).
- The upload path (F0.5) sends the token in an `Authorization` header. The default URL is `http://localhost:8086` (plain HTTP). A non-local URL set in Settings is also plain HTTP unless the user enters `https`.
- No retry queue exists for F0.5. Readings stay in the local store, and the user must upload again.
