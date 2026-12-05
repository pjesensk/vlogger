# Req. 1 — Code findings and corrections from the architecture review

**Scope:** what the code does today, checked against `frontend/lib`, `frontend/test`, `backend/src`, `simhub/engine`, `compose.yaml`, `.github/workflows`. Findings marked **verify** are read from code only and need a failing test before they are accepted as defects. Nothing here changes code; the Developer owns the fixes through R1-S03 and R1-S04.

| ID | Severity for Req. 1 | Finding | Evidence | Status |
| --- | --- | --- | --- | --- |
| F-01 | High | A stop during an in-flight poll cycle can leave `_cycleInProgress` true. Every later poll tick is then skipped, so a second recording in the same app run captures nothing. | `telemetry_repository_impl.dart` `_pollCycle`: `if (!_isPolling) return;` inside the PID loop, before `_cycleInProgress = false;` | **verify** (test: start, stop during a query, start again, expect readings) |
| F-02 | High | Drift stores `dateTime()` as Unix seconds by default. Timestamps are ms precision in memory but seconds after a database round trip, so exported `timestamp_ns` values lose sub-second precision. No `build.yaml` sets `store_date_time_values_as_text`. | `app_database.dart` `Sessions`, `TelemetryReadings`; Drift docs ("DateTime options"); `pid_parser.dart` comment claims ms precision (FR-309) | **verify** (round-trip test) |
| F-03 | High | Auto-reconnect runs one attempt, not three. `_attemptReconnect` calls `connect()`, which on failure sets `disconnected` and returns `Left`; `_onConnectionError` returns early when the state is `disconnected`, so the loop that `btMaxReconnectAttempts` implies never runs. | `bluetooth_repository_impl.dart` `connect`, `_onConnectionError`, `_attemptReconnect`; no reconnect test in `frontend/test` | **verify** (fault test with a stopped SimHub) |
| F-04 | Medium | Polling is not stopped on source loss. After `disconnected` the timers keep running, each query fails with `Not connected`, and the failures are dropped silently. | `telemetry_repository_impl.dart` `_pollCycle`: `(_) {}` on failure; `sendCommand` returns `Left` when not connected | Confirmed by reading |
| F-05 | Medium | Values stay on the telemetry screen after source loss. The screen does not watch connection state. | `telemetry_screen.dart` has no reference to `connectionControllerProvider`; `TelemetryState.latestReadings` is never cleared | Confirmed by reading (AC-R1-003 gap) |
| F-06 | Medium | No `interrupted` session is ever written, and no active-session recovery runs at startup. | grep: `'interrupted'` only in `_parseStatus` and the sessions icon switch | Confirmed by reading |
| F-07 | Medium | `deleteSessionsOlderThan` and `AppConfig.dataRetentionDays` have no callers. Storage is unbounded. | grep for both names: definitions only | Confirmed by reading |
| F-08 | Medium | `uploaded` is never written. The sessions screen shows "Not yet synced" for every session, including ones that were uploaded. | grep: `SessionStatus.uploaded` only read | Confirmed by reading |
| F-09 | Medium | The write buffer re-queue has no bound. On a persistent database error every failed flush re-inserts the batch at the front, so memory grows at the capture rate. | `_flushWriteBuffer`: `_writeBuffer.insertAll(0, toWrite)` in `catch (_)` | Confirmed by reading |
| F-10 | High (release) | A release APK cannot reach InfluxDB. `INTERNET` is declared only in the debug and profile manifests. Manual upload fails in a release build with only "Sync failed" as feedback. | `android/app/src/main/AndroidManifest.xml` has no `INTERNET`; `debug/` and `profile/` do | Confirmed by reading (open question 8) |
| F-11 | High (release) | A development InfluxDB token is compiled into the client as the default of `INFLUXDB_TOKEN`. | `app_config.dart` `influxDbToken` default `changeme-influx-admin-token` | Confirmed by reading (DG-R1-005) |
| F-12 | Medium | Capture has no lifecycle handling. The app has no `WidgetsBindingObserver` and no foreground-service permission, so background behaviour on Android is undefined. | `grep` for `AppLifecycle`, `didChangeAppLifecycleState`, `FOREGROUND`: no matches in `frontend/` | **verify** on device (DG-R1-001 matters here) |
| F-13 | Low | Tag naming differs between the query code and the model test. `TelemetryQueryService` reads `vehicle_id`, `pid`, `metric_name`; `ModelTest` and `TelemetryDataPoint.fromFluxRecord` use dotted tags (`vehicle.id`, `pid.code`). Only the query path serves app data. | `TelemetryQueryService.recordToDataPoint`, `TelemetryDataPoint.fromFluxRecord`, `ModelTest.java` | Confirmed by reading; `fromFluxRecord` appears unused by the service |
| F-14 | Medium | `_pollCycle` and `queryAllPids` both drop failed PIDs silently, so AC-R1-003 cannot be evidenced from logs. | `telemetry_repository_impl.dart`; `queryAllPids` `(_) {}` | Confirmed by reading |
| F-15 | Info | Session detail is not implemented ("coming in Phase G"); the Sessions list is the only history view. | `sessions_screen.dart` `onTap` snackbar | Confirmed by reading |

## Corrections to `req-1.md`

The main document was written before this code pass. Correct these when `req-1.md` is next revised:

1. Sections 4.5.2 and 6 describe "attempt 1 of 3" and bounded retries. The code makes one attempt (F-03). Treat three attempts as the target, not the baseline.
2. Section 4.3 and ADR-req-1-003 rely on "the latest stored reading timestamp". Timestamps are stored at second precision (F-02), so this holds only after the Drift timestamp is fixed.
3. Section 6 "Resource bounds" says the buffer is re-queued on error. True, but unbounded (F-09).
4. Section 3 says `_pollCycle` skips failed PIDs silently. Confirmed (F-14). Add F-01: the same method can stop all later cycles.
5. The ER diagram earlier claimed ms precision; corrected to Unix seconds, marked verify (`req-1-er.mmd`).

## Not verified

- Whether the Flutter suite passes. No Flutter SDK on this host, so F-01 to F-03 and any test claim are unconfirmed.
- Drift's generated code path for `dateTime()` (F-02). The Drift documentation says Unix seconds by default; a round-trip test confirms it.
- Android background behaviour (F-12) on the supported target (DG-R1-001).
- `docs/tasks.md` cites `bluetooth_repository_impl_test.dart` for reconnect. That file has no reconnect test, only a comment at line 278.
