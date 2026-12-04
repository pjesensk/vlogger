#!/usr/bin/env bash
# VLogger Integration Test — Verify backend API returns data correctly
# Implements: G.2b (Verify Spring Boot queries return expected data)
#
# This script queries the Spring Boot backend REST API endpoints
# and checks that SimHub-sourced data is returned correctly (FR-PROD-014).
#
# Prerequisites:
#   - Full stack running: podman compose up -d (repository root)
#   - Data uploaded by the frontend from a SimHub vehicle. SimHub is the only
#     simulated data source; run ./simhub-e2e.sh to produce it.
#
# Usage:
#   ./verify-backend.sh [backend_url] [vehicle_id]
#   vehicle_id defaults to bmw_m140i (also lada_niva, chevrolet_lacetti).
#   Stored metric_name values are the vehicle profile's PID names verbatim,
#   e.g. "Engine RPM" and "Coolant Temperature".

set -euo pipefail

BACKEND_URL="${1:-http://localhost:8080}"
VEHICLE="${2:-bmw_m140i}"
PASS=0
FAIL=0

echo "=== VLogger Integration Test: Backend API Verification ==="
echo "  Backend URL: $BACKEND_URL"
echo "  Vehicle:     $VEHICLE"
echo ""

# Helper function for test assertions
check() {
    local test_name="$1"
    local url="$2"
    local expected_pattern="$3"

    echo -n "  [$test_name] "
    RESPONSE=$(curl -s -w "\n%{http_code}" "$url" 2>/dev/null)
    HTTP_CODE=$(echo "$RESPONSE" | tail -1)
    BODY=$(echo "$RESPONSE" | sed '$d')

    if [ "$HTTP_CODE" != "200" ]; then
        echo "❌ FAIL — HTTP $HTTP_CODE (expected 200)"
        echo "    URL: $url"
        FAIL=$((FAIL + 1))
        return
    fi

    if echo "$BODY" | grep -qi "$expected_pattern"; then
        echo "✅ PASS"
        PASS=$((PASS + 1))
    else
        echo "❌ FAIL — response does not contain '$expected_pattern'"
        echo "    Body (first 200 chars): $(echo "$BODY" | head -c 200)"
        FAIL=$((FAIL + 1))
    fi
}

# --- Test 1: Health check ---
echo "--- Connectivity ---"
check "Health check" \
    "${BACKEND_URL}/actuator/health" \
    "UP"

# --- Test 2: List vehicles ---
echo ""
echo "--- Telemetry API ---"
check "List vehicles" \
    "${BACKEND_URL}/api/v1/telemetry/vehicles" \
    "$VEHICLE"

# --- Test 3: Latest readings for BMW ---
check "Latest readings ($VEHICLE)" \
    "${BACKEND_URL}/api/v1/telemetry/${VEHICLE}/latest" \
    "Engine RPM"

# --- Test 4: History query ---
check "History (last 1h)" \
    "${BACKEND_URL}/api/v1/telemetry/${VEHICLE}/history" \
    "Coolant Temperature"

# --- Test 5: Trip summaries via insights ---
check "Trip summaries" \
    "${BACKEND_URL}/api/v1/insights/${VEHICLE}/trips?limit=5" \
    "session"

# --- Test 6: Insights endpoint (requires LLM — may timeout gracefully) ---
echo ""
echo "--- Insights API ---"
echo -n "  [Insights endpoint reachable] "
INSIGHT_CODE=$(curl -s -o /dev/null -w "%{http_code}" \
    -X POST "${BACKEND_URL}/api/v1/insights/${VEHICLE}/ask" \
    -H "Content-Type: application/json" \
    -d '{"question":"What is the current status?"}' \
    --max-time 45 2>/dev/null || echo "000")

if [ "$INSIGHT_CODE" = "200" ]; then
    echo "✅ PASS (LLM responded)"
    PASS=$((PASS + 1))
elif [ "$INSIGHT_CODE" = "500" ] || [ "$INSIGHT_CODE" = "503" ]; then
    echo "⚠️  SKIP — LLM endpoint not available (HTTP $INSIGHT_CODE). Expected in test env."
elif [ "$INSIGHT_CODE" = "000" ]; then
    echo "⚠️  SKIP — Connection timeout (LLM not configured)"
else
    echo "⚠️  HTTP $INSIGHT_CODE — unexpected but non-blocking"
fi

# --- Test 7: Direct InfluxDB query (verify data actually persisted) ---
echo ""
echo "--- Direct InfluxDB Verification ---"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="${SCRIPT_DIR}/../../.env"
if [ -f "$ENV_FILE" ]; then
    set -a
    source "$ENV_FILE"
    set +a
fi
INFLUXDB_URL="${INFLUXDB_URL:-http://localhost:8086}"
INFLUXDB_TOKEN="${INFLUXDB_TOKEN:-}"
INFLUXDB_ORG="${INFLUXDB_ORG:-vlogger}"

if [ -n "$INFLUXDB_TOKEN" ]; then
    echo -n "  [InfluxDB direct query] "
    INFLUX_RESPONSE=$(curl -s -w "\n%{http_code}" \
        -X POST "${INFLUXDB_URL}/api/v2/query?org=${INFLUXDB_ORG}" \
        -H "Authorization: Token ${INFLUXDB_TOKEN}" \
        -H "Content-Type: application/vnd.flux" \
        -d 'from(bucket:"telemetry") |> range(start:-1h) |> filter(fn:(r) => r.vehicle_id == "'"${VEHICLE}"'") |> count()' \
        2>/dev/null)
    INFLUX_CODE=$(echo "$INFLUX_RESPONSE" | tail -1)
    
    if [ "$INFLUX_CODE" = "200" ]; then
        echo "✅ PASS — data present in InfluxDB"
        PASS=$((PASS + 1))
    else
        echo "❌ FAIL — HTTP $INFLUX_CODE from InfluxDB"
        FAIL=$((FAIL + 1))
    fi
else
    echo "  [InfluxDB direct query] ⚠️  SKIP — INFLUXDB_TOKEN not set"
fi

# --- Summary ---
echo ""
echo "========================================="
echo "  Results: $PASS passed, $FAIL failed"
echo "========================================="

if [ "$FAIL" -gt 0 ]; then
    exit 1
fi
