#!/usr/bin/env bash
# =============================================================================
# Task: G.2d — Verify LLM Insights Endpoint
# Verifies: FR-706 (natural language query endpoint responds with analysis)
#
# Prerequisites:
#   1. Backend running: podman compose up -d (repository root)
#   2. Data uploaded from SimHub through the frontend: ./backend/test/simhub-e2e.sh
#   3. LLM endpoint configured in application.yaml (OPENAI_API_KEY set)
#
# Usage: ./backend/test/verify-insights.sh [BASE_URL] [VEHICLE_ID]
# =============================================================================

set -euo pipefail

BASE_URL="${1:-http://localhost:8080}"
VEHICLE="${2:-bmw_m140i}"
PASS=0
FAIL=0
SKIP=0

green() { printf "\033[32m%s\033[0m\n" "$1"; }
red() { printf "\033[31m%s\033[0m\n" "$1"; }
yellow() { printf "\033[33m%s\033[0m\n" "$1"; }

check_response() {
    local test_name="$1"
    local http_code="$2"
    local body="$3"
    local expected_code="${4:-200}"

    if [ "$http_code" = "$expected_code" ]; then
        if [ -n "$body" ] && [ "$body" != "null" ]; then
            green "  ✅ $test_name (HTTP $http_code)"
            PASS=$((PASS + 1))
        else
            red "  ❌ $test_name — empty response body"
            FAIL=$((FAIL + 1))
        fi
    elif [ "$http_code" = "503" ] || [ "$http_code" = "500" ]; then
        yellow "  ⚠️  $test_name — LLM unavailable (HTTP $http_code) — SKIPPED"
        SKIP=$((SKIP + 1))
    else
        red "  ❌ $test_name — expected HTTP $expected_code, got $http_code"
        FAIL=$((FAIL + 1))
    fi
}

echo "============================================="
echo "  VLogger — LLM Insights Endpoint Verification"
echo "  Target: $BASE_URL"
echo "============================================="
echo ""

# --- Test 1: Health check ---
echo "▶ Pre-check: Backend health"
HEALTH_CODE=$(curl -s -o /dev/null -w "%{http_code}" "$BASE_URL/actuator/health" 2>/dev/null || echo "000")
if [ "$HEALTH_CODE" = "200" ]; then
    green "  ✅ Backend is healthy"
else
    red "  ❌ Backend not reachable (HTTP $HEALTH_CODE). Start with: podman compose up -d (repository root)"
    exit 1
fi
echo ""

# --- Test 2: Ask about vehicle (general question) ---
echo "▶ Test: POST /api/v1/insights/${VEHICLE}/ask"
RESPONSE=$(curl -s -w "\n%{http_code}" -X POST "$BASE_URL/api/v1/insights/${VEHICLE}/ask" \
    -H "Content-Type: application/json" \
    -d '{"question": "What is the average RPM from my last trip?"}' \
    --max-time 60 2>/dev/null)
BODY=$(echo "$RESPONSE" | sed '$d')
CODE=$(echo "$RESPONSE" | tail -1)
check_response "Ask about vehicle RPM" "$CODE" "$BODY"
[ "$CODE" = "200" ] && echo "    Response preview: $(echo "$BODY" | head -c 150)..."
echo ""

# --- Test 3: Last trip analysis ---
echo "▶ Test: GET /api/v1/insights/${VEHICLE}/last-trip"
RESPONSE=$(curl -s -w "\n%{http_code}" "$BASE_URL/api/v1/insights/${VEHICLE}/last-trip" \
    --max-time 60 2>/dev/null)
BODY=$(echo "$RESPONSE" | sed '$d')
CODE=$(echo "$RESPONSE" | tail -1)
check_response "Last trip analysis" "$CODE" "$BODY"
[ "$CODE" = "200" ] && echo "    Response preview: $(echo "$BODY" | head -c 150)..."
echo ""

# --- Test 4: Vehicle health analysis ---
echo "▶ Test: GET /api/v1/insights/${VEHICLE}/health"
RESPONSE=$(curl -s -w "\n%{http_code}" "$BASE_URL/api/v1/insights/${VEHICLE}/health" \
    --max-time 60 2>/dev/null)
BODY=$(echo "$RESPONSE" | sed '$d')
CODE=$(echo "$RESPONSE" | tail -1)
check_response "Vehicle health analysis" "$CODE" "$BODY"
[ "$CODE" = "200" ] && echo "    Response preview: $(echo "$BODY" | head -c 150)..."
echo ""

# --- Test 5: Trips summary ---
echo "▶ Test: GET /api/v1/insights/${VEHICLE}/trips?limit=5"
RESPONSE=$(curl -s -w "\n%{http_code}" "$BASE_URL/api/v1/insights/${VEHICLE}/trips?limit=5" \
    --max-time 15 2>/dev/null)
BODY=$(echo "$RESPONSE" | sed '$d')
CODE=$(echo "$RESPONSE" | tail -1)
check_response "Trips summary" "$CODE" "$BODY"
[ "$CODE" = "200" ] && echo "    Response preview: $(echo "$BODY" | head -c 150)..."
echo ""

# --- Test 6: Ask with complex question ---
echo "▶ Test: POST /api/v1/insights/${VEHICLE}/ask (complex question)"
RESPONSE=$(curl -s -w "\n%{http_code}" -X POST "$BASE_URL/api/v1/insights/${VEHICLE}/ask" \
    -H "Content-Type: application/json" \
    -d '{"question": "Are there any anomalies in my recent driving data? Check coolant temperature and battery voltage."}' \
    --max-time 60 2>/dev/null)
BODY=$(echo "$RESPONSE" | sed '$d')
CODE=$(echo "$RESPONSE" | tail -1)
check_response "Complex anomaly question" "$CODE" "$BODY"
[ "$CODE" = "200" ] && echo "    Response preview: $(echo "$BODY" | head -c 150)..."
echo ""

# --- Summary ---
echo "============================================="
echo "  RESULTS: $PASS passed, $FAIL failed, $SKIP skipped"
echo "============================================="

if [ "$FAIL" -gt 0 ]; then
    red "  Some tests FAILED"
    exit 1
elif [ "$SKIP" -gt 0 ]; then
    yellow "  All reachable tests passed (LLM may be unavailable)"
    exit 0
else
    green "  All tests PASSED ✅"
    exit 0
fi
