# vsim — SimHub engine

Python package behind the SimHub image (`vsim` command). It turns a vehicle profile and
a scenario into a virtual CAN ECU and serves it as an ELM327 adapter over TCP.

> **Synthetic data.** Nothing here is an OEM frame mapping. The CAN layout follows the
> public SAE J1979 / ISO 15765-4 conventions (11-bit IDs, request `0x7DF`/`0x7E0`,
> response `0x7E8`) and every value is generated from a scenario. No ISO 26262
> compliance or ASIL is claimed. The earlier per-vehicle `can-profile.yaml` records were
> incomplete design placeholders; they are replaced by this explicit synthetic statement.

## Architecture

| Module | Responsibility |
|--------|----------------|
| `formula.py` | Safe parser and inverter for profile formulas (`((A*256)+B)/4`), no `eval` |
| `profile.py` | Loads the app's vehicle profile YAML (single source of truth for PIDs) |
| `scenario.py` | Scenario schema: phases, noise, seed, DTCs, adapter identity; validated against the profile |
| `isotp.py` | ISO-TP single/first/consecutive frame encode and decode |
| `dtc.py` | `P0300` style code to two-byte encoding |
| `ecu.py` | Virtual ECU: broadcasts signals from process start, answers Modes 01, 03, 04, 07, 22 |
| `can_client.py` | Tester side of the virtual bus; relays responses `0x7E8..0x7EF` |
| `elm327.py` | ELM327 session state machine (AT commands, echo, headers, framing) |
| `server.py` | TCP server, one session per connection |
| `cli.py` | `vsim` entry point |

The bridge never creates values: it only translates between ASCII and CAN frames.
Signals flow on the bus before any client connects.

## Wire mapping

- Requests: `010C\r` becomes a CAN frame `7DF 02 01 0C`; the ECU answers
  `7E8 04 41 0C hh ll`, shown as `41 0C hh ll`.
- Responses end with `\r\r>` (`\r\n\r\n>` for `?`, `ATI`, `ATZ` when echo is off).
- The first OBD request while the protocol is on auto is preceded by `SEARCHING...`.
- `NO DATA` is returned for unsupported PIDs, `?` for unknown or malformed input,
  `UNABLE TO CONNECT` when the bus is silent (a `silent` phase).
- **DTC count byte.** Mode 03 and 07 answers follow ISO 15765-4 on CAN:
  service byte, **DTC count**, then two bytes per code (`43 02 03 00 01 71`).
  The app's `DtcParser` reads that count byte and decodes at most that many codes, so
  padding is ignored and the count is never mistaken for a code. Only CAN is simulated.
- Mode 04 clears stored and pending DTCs (`44`); subsequent Mode 03/07 report none.
- Mode 22 uses the profile's extended PIDs.

## Scenario file

```yaml
schema: 1
profile: lada_niva          # must match the profile's vehicle id
synthetic: true             # required
seed: 42
sample_period_ms: 100
loop: true
adapter: {battery_voltage: 13.8}
stored_dtcs: [P0217]
pending_dtcs: [P0118]
defaults:                   # applied to every phase unless overridden
  "0E": {value: 10, noise: 5}
phases:
  - name: cold_start
    duration_s: 30
    signals:
      "0C": {value: 950, noise: 70}      # physical value in the PID's unit
      "0D": 0
      "1F": {value: 0, end: 30}          # linear ramp to `end` over the phase
      "01": {raw: "82"}                  # raw data bytes when a formula cannot be inverted
```

Values outside the PID's `min`/`max`, unknown PIDs, bad DTC codes, or a profile mismatch
fail validation with an actionable message. Output is deterministic for a given `seed`.

## Develop

```bash
python3 -m venv .venv && .venv/bin/pip install -e '.[dev]'
.venv/bin/ruff format . && .venv/bin/ruff check .
.venv/bin/pytest -q --cov=vsim
.venv/bin/vsim --profile ../../frontend/assets/vehicle_profiles/lada_niva.yaml \
               --scenario ../vehicles/lada_niva/scenario.yaml --validate-only
```

Tests include golden DTC and mode frames, per-vehicle story checks (Lada overheat, BMW
voltage drop, Lacetti idle hunting), a profile/scenario consistency check for every
vehicle, and a container test that is skipped when neither podman nor docker is installed.
