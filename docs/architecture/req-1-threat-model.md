# Req. 1 — Threat model (STRIDE)

Diagram: `req-1-threat-model.mmd`. Scope: the app and its direct connections for Req. 1. The backend's threat model belongs to the backend and is not repeated here. No ISO 26262 compliance, ASIL, or safety claim is made (NFR-PROD-005 risk noted).

## 1. Assets

| Asset | Why it matters | Where |
| --- | --- | --- |
| Captured telemetry | user data; the basis of trust in displayed values | `vlogger.sqlite` |
| Displayed live values | safety-relevant if trusted while stale | `TelemetryState` |
| InfluxDB token | write access to the telemetry bucket | `AppConfig.influxDbToken` (compiled in) |
| Vehicle profile assets | define PID decoding | `frontend/assets/vehicle_profiles/` |

## 2. Trust boundaries

| Boundary | Crossing | Trust |
| --- | --- | --- |
| A: vehicle and adapter | BLE GATT notifications; TCP ELM327 lines | untrusted input |
| B: device app | parser, framer, state, store | app code |
| C: backend network | HTTP to InfluxDB | trusted only with a valid token |

## 3. STRIDE

| Threat | Flow or element | Example | Control today | Gap | Mitigation proposed | Release blocker |
| --- | --- | --- | --- | --- | --- | --- |
| S: spoofing | TCP source (F0.3) | another host on the same network answers as the simulator | TCP only in debug and profile builds (`useTcpAdapter`); not in release | plaintext, unauthenticated | keep TCP out of release; document for testers | no, if the release gate holds |
| S: spoofing | BLE source | a rogue BLE device named `OBDII` | name prefix only for highlighting; OS pairing (assumption) | no app-level authentication of the adapter | show the connected address; accept as limitation | to decide (DG-R1-002) |
| T: tampering | ELM327 frames | malformed or altered frames change a value | parser checks prefix and byte count; `PidParser` does not check min and max | out-of-range values stored as valid | range check per profile (proposed) | no |
| T: tampering | `INFLUXDB_URL` | build-time override points upload elsewhere | value from `--dart-define` | no check of the endpoint | fixed release endpoint or review | yes if upload ships |
| R: repudiation | upload | the user denies an upload, or the store shows none | snackbar only; no upload log | no upload record | record upload result in the session (`uploaded` status, F-08) | no |
| I: information disclosure | InfluxDB token | token read from the APK | none | token compiled in as default (F-11) | remove the default in release; move to sync (DG-R1-005) | **yes** |
| I: information disclosure | local store | readings read from a rooted device | app sandbox | no encryption at rest | accept for Req. 1 and record as limitation | to decide |
| I: information disclosure | upload over cleartext | token and data on a local network | default URL is `http://localhost:8086` | non-local URL can be cleartext | require HTTPS for non-local targets (proposed) | yes if upload ships |
| D: denial of service | TCP or BLE flood | a source sends lines with no `>` | `ElmResponseFramer` buffers without a limit | unbounded buffer (F-09 class) | cap buffer size and drop oldest (proposed) | no |
| D: denial of service | write buffer | persistent DB error | re-queue without a limit (F-09) | memory growth | cap and report drops (proposed) | no |
| D: denial of service | event log | long session | cap of 5000 entries | bounded | none needed | no |
| E: elevation of privilege | app | malicious profile YAML | assets are bundled and reviewed, not downloaded | profile loader trusts YAML | none needed for bundled assets; re-check if profiles can be imported | no |

## 4. Other risks (not STRIDE)

| Risk | Likelihood | Impact | Mitigation | Owner |
| --- | --- | --- | --- | --- |
| Capture stops after a stop mid-query (F-01) | high | high (second recording gives no data) | fix plus regression test | Developer |
| Stale value shown as current after loss (F-05) | high | high | ADR-req-1-001 | Developer |
| Release has no upload path (F-10) | high | medium | decide in DG-R1-005; record as limitation | Business Owner |
| Background capture undefined on Android (F-12) | medium | high | verify on device with the surface decision (DG-R1-001) | Architect |

## 5. Release blockers from this model

1. Remove the compiled-in token default from release builds, or disable upload in release (F-11, QS-11).
2. Upload needs `INTERNET` in the release manifest, or upload is removed from release scope (F-10).
3. Non-local upload URLs use HTTPS (or the release refuses them).

These are proposals for the Architect and Proxy PO. Nothing in this document changes the gate status of DG-R1-005.
