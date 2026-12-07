# R2-S05 — verification data provenance

Scope: R2-S05-AC2 / NFR-R2-006. All values used here are synthetic, not OEM mapping evidence or vehicle diagnoses.

## Permitted sources

- **Integration checks:** reuse `backend/test/simhub-e2e.sh` for `bmw_m140i` and `lada_niva` against the existing local stack. It invokes `frontend/test/integration/simhub_upload_test.dart`: SimHub ELM327 TCP → `TcpElm327DatasourceImpl` → `BluetoothRepositoryImpl` → `TelemetryRepositoryImpl` / local Drift → `InfluxDbUploader` → InfluxDB. The test reads records back and checks the schema and profile tags. SimHub must never publish directly to the backend. Use a clean verification bucket so unrelated pre-existing records cannot be mistaken for this capture. Do not seed it with telemetry files or direct database writes.
- **Unit checks:** construct synthetic records in code with `InfluxTestHelper.createObdRecord`. The helper produces the actual Flux record shape, not extra fabricated session or vehicle-name tags. `TelemetryMockSchemaTest` pins both vehicles' record shape and capture-time nanosecond precision. Model-response strings and browser request/response stubs are not evidence of captured telemetry or model grounding.

## Stored record contract

The source is `frontend/lib/data/datasources/influxdb_uploader.dart` (FR-PROD-014): measurement `prometheus`, tags `vehicle_id`, uppercase two-character hex `pid`, verbatim profile `metric_name` and `unit`, a floating-point `gauge` field, and capture timestamp at nanosecond precision. The unit examples use PID `0C`, `Engine RPM`, `rpm`, as defined by both shipped profiles. No hand-written telemetry files are introduced or permitted; test values stay in code or are captured through the frontend.

## Evidence boundary

`./gradlew test --tests com.vlogger.testutil.TelemetryMockSchemaTest` proves the in-code record contract without network, database or model access. `./gradlew test` additionally checks existing consumers of the helper. These are unit checks only: they do not prove an executed SimHub capture, the automatic widget's result states, isolation of model input, or deployed end-to-end behavior. The integration path above is an existing capability, not a claim that it ran for this Story. R2-S05-AC1 and AC3 remain separate; state-boundary and result-contract gates must not be resolved by inventing telemetry thresholds or expected assessments here.
