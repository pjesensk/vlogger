# SimHub - profile-driven synthetic OBD-II simulator

SimHub is one vehicle-agnostic container image. A **vehicle profile** (the same
`frontend/assets/vehicle_profiles/*.yaml` the Android app loads) plus a **scenario**
(`simhub/vehicles/<vehicle>/scenario.yaml`) drive a virtual-CAN ECU, and an ELM327
bridge serves that ECU over TCP port 35000. The app talks to it exactly as it talks
to a Wi-Fi ELM327 adapter.

```text
scenario.yaml + profile.yaml -> virtual ECU -> python-can virtual bus -> ELM327 bridge -> TCP :35000 -> app
```

> **Synthetic data.** Values and CAN layout come from scenarios. No OEM frame mapping,
> ISO 26262 compliance, or ASIL is claimed.

## Isolation boundary

- The only runtime output is the ELM327 TCP port. The simulator never calls the backend,
  and the image carries no backend URL or credentials (enforced by
  `engine/tests/test_container.py`).
- The root `compose.yaml` publishes each port on `127.0.0.1` only, runs as UID 10001 with a read-only
  root filesystem, all capabilities dropped, and `no-new-privileges`.
- The link is unauthenticated plaintext. It is a development path: the app ignores
  `ADAPTER_SOURCE=tcp` in release builds.

## Run

```bash
# From the repository root; one service per vehicle, each on its own localhost port:
#   simhub-lada-niva 35000, simhub-bmw-m140i 35001, simhub-chevrolet-lacetti 35002
podman compose up --build simhub-lada-niva simhub-bmw-m140i simhub-chevrolet-lacetti   # or: docker compose ...
# The Android emulator reaches the host at 10.0.2.2:35000 (35001, 35002 for the others)
cd frontend
flutter run --dart-define=ADAPTER_SOURCE=tcp
# physical phone on the same network:
flutter run --dart-define=ADAPTER_SOURCE=tcp --dart-define=TCP_ADAPTER_ENDPOINT=192.168.0.10:35000
```

Without a container runtime:

```bash
python3 -m venv .venv && .venv/bin/pip install -e 'simhub/engine[dev]'
.venv/bin/vsim --profile frontend/assets/vehicle_profiles/lada_niva.yaml \
               --scenario simhub/vehicles/lada_niva/scenario.yaml
```

Each vehicle is one service in the root `compose.yaml` (the shared `x-simhub` anchor). Add a vehicle by copying a `simhub-*` service, changing its two paths in `command` and giving it a new localhost port. `engine/tests/test_container.py` checks that every `simhub/vehicles/<id>` has exactly one service with a unique localhost port, and the hardening rules for all of them.

The image is built from `simhub/Containerfile` and released as `ghcr.io/<owner>/vlogger-simhub:X.Y.Z`.

## Vehicles

| Vehicle | Profile | Scenario phases |
|---------|---------|-----------------|
| Lada Niva 4x4 | `lada_niva.yaml` | cold start, village, gravel, hill climb with overheat (100 C), descent |
| BMW M140i | `bmw_m140i.yaml` | cold start, warm-up, city, highway, control-module voltage anomaly |
| Chevrolet Lacetti 1.4 | `chevrolet_lacetti.yaml` | cold start, warm idle, rough idle (lean, hunting), stall risk, recovery |

Add a vehicle by adding its profile YAML to the app assets and a
`simhub/vehicles/<id>/scenario.yaml`; no code changes are needed. Validate with
`vsim --profile P --scenario S --validate-only`. See [`engine/README.md`](engine/README.md).
