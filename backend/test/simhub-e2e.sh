#!/usr/bin/env bash
# VLogger end-to-end test: SimHub -> frontend -> InfluxDB -> backend API.
# Implements: T-PROD-134 (FR-PROD-014, AC-PROD-016)
#
# SimHub is the only simulated data source. This script drives the real
# frontend acquisition and upload code (frontend/test/integration/
# simhub_upload_test.dart) against a running SimHub container, then verifies
# the stored records through the backend API with verify-backend.sh.
#
# Prerequisites:
#   - Stack running from the repository root: podman compose up -d --build
#   - Flutter SDK on PATH
#   - INFLUXDB_TOKEN in the environment or in the repository-root .env
#
# Usage:
#   ./simhub-e2e.sh [vehicle_id] [backend_url]
#   vehicle_id: bmw_m140i (default, SimHub port 35001), lada_niva (35000),
#               chevrolet_lacetti (35002)

set -euo pipefail

VEHICLE="${1:-bmw_m140i}"
BACKEND_URL="${2:-http://localhost:8080}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

if [ -f "${REPO_ROOT}/.env" ]; then
    set -a
    # shellcheck disable=SC1091
    source "${REPO_ROOT}/.env"
    set +a
fi

case "$VEHICLE" in
    lada_niva)         SIMHUB_PORT=35000 ;;
    bmw_m140i)         SIMHUB_PORT=35001 ;;
    chevrolet_lacetti) SIMHUB_PORT=35002 ;;
    *)
        echo "Unknown vehicle '$VEHICLE' (expected bmw_m140i, lada_niva or chevrolet_lacetti)" >&2
        exit 2
        ;;
esac

if [ -z "${INFLUXDB_TOKEN:-}" ]; then
    echo "INFLUXDB_TOKEN is not set (export it or put it in ${REPO_ROOT}/.env)" >&2
    exit 2
fi
if ! command -v flutter >/dev/null 2>&1; then
    echo "flutter is not on PATH; the SimHub end-to-end test needs the Flutter SDK" >&2
    exit 2
fi

export SIMHUB_ENDPOINT="127.0.0.1:${SIMHUB_PORT}"
export SIMHUB_PROFILE="${VEHICLE}.yaml"
export INFLUXDB_URL="${INFLUXDB_URL:-http://localhost:8086}"
export INFLUXDB_ORG="${INFLUXDB_ORG:-vlogger}"
export INFLUXDB_BUCKET="${INFLUXDB_BUCKET:-telemetry}"

echo "=== VLogger SimHub end-to-end: ${VEHICLE} (SimHub ${SIMHUB_ENDPOINT}) ==="

echo "--- Frontend: SimHub -> acquisition -> InfluxDB ---"
(cd "${REPO_ROOT}/frontend" && flutter test test/integration/simhub_upload_test.dart)

echo ""
echo "--- Backend: stored records served by the API ---"
"${SCRIPT_DIR}/verify-backend.sh" "$BACKEND_URL" "$VEHICLE"
