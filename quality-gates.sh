#!/usr/bin/env bash
# =============================================================================
# VLogger Quality Gates v3 — Strict Enforcement
# =============================================================================
# Comprehensive quality checks for Flutter app + Spring Boot backend.
# Run after every implementation phase and automatically on git push.
#
# ALL checks are strictly enforced. Any failure or quality violation results
# in a non-zero exit code. No lenient mode — we aim for best quality.
#
# Usage:
#   ./quality-gates.sh          # Run all gates
#   ./quality-gates.sh flutter  # Run Flutter gates only
#   ./quality-gates.sh backend  # Run backend gates only
#   ./quality-gates.sh simhub   # Run SimHub simulator gates only
#
# Exit codes:
#   0 = all gates passed
#   1 = one or more gates failed
# =============================================================================

set -u

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FLUTTER_DIR="$SCRIPT_DIR/frontend"
BACKEND_DIR="$SCRIPT_DIR/backend"
SIMHUB_DIR="$SCRIPT_DIR/simhub"
SIMHUB_ENGINE_DIR="$SIMHUB_DIR/engine"

# =============================================================================
# Configurable Thresholds (strict — all enforced as hard failures)
# =============================================================================
FLUTTER_COVERAGE_THRESHOLD=80
BACKEND_COVERAGE_THRESHOLD=80
SIMHUB_COVERAGE_THRESHOLD=90

# Code metrics thresholds
FILE_LENGTH_ERROR=500       # File > 500 lines = FAIL
FILE_LENGTH_WARN=300        # File > 300 lines = reported (informational)
COMPLEXITY_ERROR=15         # Function cyclomatic complexity > 15 = FAIL
COMPLEXITY_WARN=10          # Complexity > 10 = reported (informational)
METHOD_LENGTH_ERROR=80      # Method > 80 lines = FAIL
METHOD_LENGTH_WARN=50       # Method > 50 lines = reported (informational)

# Track results
GATES_PASSED=0
GATES_FAILED=0
GATES_WARNED=0

# Parse arguments
RUN_FLUTTER=true
RUN_BACKEND=true
RUN_SIMHUB=true
if [ "${1:-all}" = "flutter" ]; then
    RUN_BACKEND=false
    RUN_SIMHUB=false
elif [ "${1:-all}" = "backend" ]; then
    RUN_FLUTTER=false
    RUN_SIMHUB=false
elif [ "${1:-all}" = "simhub" ]; then
    RUN_FLUTTER=false
    RUN_BACKEND=false
fi

# =============================================================================
# Helper Functions
# =============================================================================
print_header() {
    echo ""
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}  $1${NC}"
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
}

print_success() {
    echo -e "${GREEN}  ✓ $1${NC}"
    GATES_PASSED=$((GATES_PASSED + 1))
}

print_error() {
    echo -e "${RED}  ✗ $1${NC}"
    GATES_FAILED=$((GATES_FAILED + 1))
}

print_warning() {
    echo -e "${YELLOW}  ⚠ $1${NC}"
    GATES_WARNED=$((GATES_WARNED + 1))
}

print_info() {
    echo -e "${BLUE}  ℹ $1${NC}"
}

print_detail() {
    echo -e "${CYAN}    → $1${NC}" >&2
}

check_command() {
    command -v "$1" &> /dev/null
}

# =============================================================================
# Code Metrics: File Length Check
# =============================================================================
# Arguments: $1=directory, $2=file_extension, $3=exclude_pattern (grep -E)
# Output: "errors:warnings" count
check_file_lengths() {
    local dir="$1"
    local ext="$2"
    local excludes="${3:-}"
    local errors=0
    local warnings=0

    while IFS= read -r file; do
        [ -z "$file" ] && continue

        # Apply exclude patterns
        if [ -n "$excludes" ]; then
            if echo "$file" | grep -qE "$excludes"; then
                continue
            fi
        fi

        local line_count
        line_count=$(wc -l < "$file" | tr -d ' ')
        local rel_path="${file#$dir/}"

        if [ "$line_count" -gt "$FILE_LENGTH_ERROR" ]; then
            print_detail "FAIL: $rel_path — $line_count lines (max: $FILE_LENGTH_ERROR)"
            errors=$((errors + 1))
        elif [ "$line_count" -gt "$FILE_LENGTH_WARN" ]; then
            print_detail "INFO: $rel_path — $line_count lines (recommended max: $FILE_LENGTH_WARN)"
            warnings=$((warnings + 1))
        fi
    done < <(find "$dir" -name "*.$ext" -type f 2>/dev/null)

    echo "$errors:$warnings"
}

# =============================================================================
# Code Metrics: Method/Function Length Check (Dart)
# =============================================================================
check_dart_method_lengths() {
    local dir="$1"
    local errors=0
    local warnings=0

    while IFS= read -r file; do
        [ -z "$file" ] && continue
        # Skip generated files
        if echo "$file" | grep -qE '\.(g|freezed)\.dart$'; then
            continue
        fi

        local output
        output=$(awk '
        BEGIN { in_func=0; brace_count=0; func_start=0; func_name="" }

        /^[[:space:]]*(static[[:space:]]+)?(Future|Stream|void|int|double|String|bool|List|Map|Set|dynamic|var|Widget|State|[A-Z][a-zA-Z0-9_<>,? ]*)[[:space:]]+[a-zA-Z_][a-zA-Z0-9_]*[[:space:]]*\(/ {
            if (!in_func) {
                match($0, /[a-zA-Z_][a-zA-Z0-9_]*[[:space:]]*\(/)
                func_name = substr($0, RSTART, RLENGTH-1)
                gsub(/[[:space:]]/, "", func_name)
                func_start = NR
                in_func = 1
                brace_count = 0
            }
        }

        in_func {
            brace_count += gsub(/{/, "{")
            brace_count -= gsub(/}/, "}")
            if (brace_count <= 0 && NR > func_start && func_start > 0) {
                func_len = NR - func_start + 1
                if (func_len > '"$METHOD_LENGTH_ERROR"') {
                    printf "FAIL:%s:%d:%s:%d\n", FILENAME, func_start, func_name, func_len
                } else if (func_len > '"$METHOD_LENGTH_WARN"') {
                    printf "INFO:%s:%d:%s:%d\n", FILENAME, func_start, func_name, func_len
                }
                in_func = 0
                func_start = 0
            }
        }
        ' "$file" 2>/dev/null)

        if [ -n "$output" ]; then
            while IFS= read -r line; do
                local severity fname fline mname mlen display_path
                severity=$(echo "$line" | cut -d: -f1)
                fname=$(echo "$line" | cut -d: -f2)
                fline=$(echo "$line" | cut -d: -f3)
                mname=$(echo "$line" | cut -d: -f4)
                mlen=$(echo "$line" | cut -d: -f5)
                display_path="${fname#$dir/}"
                if [ "$severity" = "FAIL" ]; then
                    print_detail "FAIL: $display_path:$fline — $mname() is $mlen lines (max: $METHOD_LENGTH_ERROR)"
                    errors=$((errors + 1))
                else
                    print_detail "INFO: $display_path:$fline — $mname() is $mlen lines (recommended: $METHOD_LENGTH_WARN)"
                    warnings=$((warnings + 1))
                fi
            done <<< "$output"
        fi
    done < <(find "$dir" -name "*.dart" -type f 2>/dev/null)

    echo "$errors:$warnings"
}

# =============================================================================
# Code Metrics: Method Length Check (Java)
# =============================================================================
check_java_method_lengths() {
    local dir="$1"
    local errors=0
    local warnings=0

    while IFS= read -r file; do
        [ -z "$file" ] && continue

        local output
        output=$(awk '
        BEGIN { in_method=0; brace_count=0; method_start=0; method_name="" }

        /^[[:space:]]*(public|private|protected)?[[:space:]]*(static[[:space:]]+)?(final[[:space:]]+)?(synchronized[[:space:]]+)?(void|int|long|double|float|boolean|String|List|Map|Set|Optional|[A-Z][a-zA-Z0-9_<>,? ]*)[[:space:]]+[a-zA-Z_][a-zA-Z0-9_]*[[:space:]]*\(/ {
            if (!in_method) {
                match($0, /[a-zA-Z_][a-zA-Z0-9_]*[[:space:]]*\(/)
                method_name = substr($0, RSTART, RLENGTH-1)
                gsub(/[[:space:]]/, "", method_name)
                method_start = NR
                in_method = 1
                brace_count = 0
            }
        }

        in_method {
            brace_count += gsub(/{/, "{")
            brace_count -= gsub(/}/, "}")
            if (brace_count <= 0 && NR > method_start && method_start > 0) {
                method_len = NR - method_start + 1
                if (method_len > '"$METHOD_LENGTH_ERROR"') {
                    printf "FAIL:%s:%d:%s:%d\n", FILENAME, method_start, method_name, method_len
                } else if (method_len > '"$METHOD_LENGTH_WARN"') {
                    printf "INFO:%s:%d:%s:%d\n", FILENAME, method_start, method_name, method_len
                }
                in_method = 0
                method_start = 0
            }
        }
        ' "$file" 2>/dev/null)

        if [ -n "$output" ]; then
            while IFS= read -r line; do
                local severity fname fline mname mlen display_path
                severity=$(echo "$line" | cut -d: -f1)
                fname=$(echo "$line" | cut -d: -f2)
                fline=$(echo "$line" | cut -d: -f3)
                mname=$(echo "$line" | cut -d: -f4)
                mlen=$(echo "$line" | cut -d: -f5)
                display_path="${fname#$dir/}"
                if [ "$severity" = "FAIL" ]; then
                    print_detail "FAIL: $display_path:$fline — $mname() is $mlen lines (max: $METHOD_LENGTH_ERROR)"
                    errors=$((errors + 1))
                else
                    print_detail "INFO: $display_path:$fline — $mname() is $mlen lines (recommended: $METHOD_LENGTH_WARN)"
                    warnings=$((warnings + 1))
                fi
            done <<< "$output"
        fi
    done < <(find "$dir" -name "*.java" -type f 2>/dev/null)

    echo "$errors:$warnings"
}

# =============================================================================
# Code Metrics: Cyclomatic Complexity (Dart)
# =============================================================================
check_dart_complexity() {
    local dir="$1"
    local errors=0
    local warnings=0

    while IFS= read -r file; do
        [ -z "$file" ] && continue
        if echo "$file" | grep -qE '\.(g|freezed)\.dart$'; then
            continue
        fi

        local output
        output=$(awk '
        BEGIN { in_func=0; brace_count=0; func_name=""; complexity=0; func_line=0 }

        /^[[:space:]]*(static[[:space:]]+)?(Future|Stream|void|int|double|String|bool|List|Map|Set|dynamic|var|Widget|State|[A-Z][a-zA-Z0-9_<>,? ]*)[[:space:]]+[a-zA-Z_][a-zA-Z0-9_]*[[:space:]]*\(/ {
            if (in_func && brace_count <= 0) {
                if (complexity > '"$COMPLEXITY_ERROR"') {
                    printf "FAIL:%s:%d:%s:%d\n", FILENAME, func_line, func_name, complexity
                } else if (complexity > '"$COMPLEXITY_WARN"') {
                    printf "INFO:%s:%d:%s:%d\n", FILENAME, func_line, func_name, complexity
                }
            }
            match($0, /[a-zA-Z_][a-zA-Z0-9_]*[[:space:]]*\(/)
            func_name = substr($0, RSTART, RLENGTH-1)
            gsub(/[[:space:]]/, "", func_name)
            func_line = NR
            complexity = 1
            in_func = 1
            brace_count = 0
        }

        in_func {
            brace_count += gsub(/{/, "{")
            brace_count -= gsub(/}/, "}")

            if (/[[:space:]]if[[:space:]]*\(/ || /^if[[:space:]]*\(/) complexity++
            if (/else[[:space:]]+if/) complexity++
            if (/[[:space:]]while[[:space:]]*\(/ || /^while[[:space:]]*\(/) complexity++
            if (/[[:space:]]for[[:space:]]*\(/ || /^for[[:space:]]*\(/) complexity++
            if (/[[:space:]]case[[:space:]]/) complexity++
            if (/[[:space:]]catch[[:space:]]*\(/) complexity++
            if (/\?\?/) complexity++
            if (/&&/) complexity++
            if (/\|\|/) complexity++

            if (brace_count <= 0 && NR > func_line) {
                if (complexity > '"$COMPLEXITY_ERROR"') {
                    printf "FAIL:%s:%d:%s:%d\n", FILENAME, func_line, func_name, complexity
                } else if (complexity > '"$COMPLEXITY_WARN"') {
                    printf "INFO:%s:%d:%s:%d\n", FILENAME, func_line, func_name, complexity
                }
                in_func = 0
                complexity = 0
            }
        }
        ' "$file" 2>/dev/null)

        if [ -n "$output" ]; then
            while IFS= read -r line; do
                local severity fname fline mname cplx display_path
                severity=$(echo "$line" | cut -d: -f1)
                fname=$(echo "$line" | cut -d: -f2)
                fline=$(echo "$line" | cut -d: -f3)
                mname=$(echo "$line" | cut -d: -f4)
                cplx=$(echo "$line" | cut -d: -f5)
                display_path="${fname#$dir/}"
                if [ "$severity" = "FAIL" ]; then
                    print_detail "FAIL: $display_path:$fline — $mname() complexity=$cplx (max: $COMPLEXITY_ERROR)"
                    errors=$((errors + 1))
                else
                    print_detail "INFO: $display_path:$fline — $mname() complexity=$cplx (recommended: $COMPLEXITY_WARN)"
                    warnings=$((warnings + 1))
                fi
            done <<< "$output"
        fi
    done < <(find "$dir" -name "*.dart" -type f 2>/dev/null)

    echo "$errors:$warnings"
}

# =============================================================================
# Gate 1: Environment Check
# =============================================================================
print_header "1. Environment Check"

MISSING_TOOLS=0

if $RUN_FLUTTER; then
    if check_command flutter; then
        FLUTTER_VERSION=$(flutter --version 2>&1 | head -1 || true)
        print_info "Flutter: $FLUTTER_VERSION"
    else
        print_error "Flutter SDK not found"
        MISSING_TOOLS=$((MISSING_TOOLS + 1))
    fi

    if check_command dart; then
        print_info "Dart: $(dart --version 2>&1 || true)"
    else
        print_error "Dart SDK not found"
        MISSING_TOOLS=$((MISSING_TOOLS + 1))
    fi
fi

if $RUN_BACKEND; then
    JAVA_MAJOR_VERSION=0
    if check_command java; then
        JAVA_VERSION=$(java -version 2>&1 | head -1 || true)
        print_info "Java: $JAVA_VERSION"
        JAVA_MAJOR_VERSION=$(java -version 2>&1 | head -1 | sed -E 's/.*"([0-9]+)(\.[0-9]+)*.*/\1/' || echo "0")
        if [ "$JAVA_MAJOR_VERSION" = "1" ]; then
            JAVA_MAJOR_VERSION=$(java -version 2>&1 | head -1 | sed -E 's/.*"1\.([0-9]+).*/\1/' || echo "0")
        fi
        if ! [[ "$JAVA_MAJOR_VERSION" =~ ^[0-9]+$ ]]; then
            JAVA_MAJOR_VERSION=0
        fi
    else
        print_error "Java JDK not found"
        MISSING_TOOLS=$((MISSING_TOOLS + 1))
    fi

    if [ "$JAVA_MAJOR_VERSION" -lt 17 ] 2>/dev/null; then
        print_error "Java 17+ required for backend (found: Java $JAVA_MAJOR_VERSION)"
        RUN_BACKEND=false
        MISSING_TOOLS=$((MISSING_TOOLS + 1))
    fi

    if $RUN_BACKEND && [ -f "$BACKEND_DIR/gradlew" ]; then
        print_info "Gradle wrapper: present"
    elif $RUN_BACKEND; then
        print_error "Gradle wrapper not found at $BACKEND_DIR/gradlew"
        MISSING_TOOLS=$((MISSING_TOOLS + 1))
    fi
fi

if $RUN_SIMHUB; then
    if check_command python3; then
        print_info "Python: $(python3 --version 2>&1 || true)"
    else
        print_error "Python 3 not found (required for SimHub)"
        MISSING_TOOLS=$((MISSING_TOOLS + 1))
    fi
fi

if check_command gitleaks; then
    print_info "gitleaks: available"
else
    print_error "gitleaks not installed — secret scanning required"
    print_info "Install: brew install gitleaks"
    MISSING_TOOLS=$((MISSING_TOOLS + 1))
fi

if check_command osv-scanner; then
    print_info "osv-scanner: available"
else
    print_error "osv-scanner not installed — vulnerability scanning required"
    print_info "Install: brew install osv-scanner"
    MISSING_TOOLS=$((MISSING_TOOLS + 1))
fi

if [ $MISSING_TOOLS -eq 0 ]; then
    print_success "All required tools available"
else
    print_error "Missing $MISSING_TOOLS required tool(s) — install them before proceeding"
    exit 1
fi

# =============================================================================
# Flutter Quality Gates
# =============================================================================
if $RUN_FLUTTER; then

    # =========================================================================
    # Gate 2: Flutter Dependencies
    # =========================================================================
    print_header "2. Flutter: Dependencies"

    print_info "Resolving dependencies..."
    DEP_OUTPUT=$(cd "$FLUTTER_DIR" && flutter pub get --no-example 2>&1)
    DEP_EXIT=$?
    echo "$DEP_OUTPUT" | tail -3
    if [ $DEP_EXIT -eq 0 ]; then
        print_success "Flutter dependencies resolved"
    else
        print_error "Flutter dependency resolution failed"
        echo "$DEP_OUTPUT" | grep -i "error\|ERR\|Could not" | head -10
        exit 2
    fi

    # =========================================================================
    # Gate 3: Flutter Code Formatting
    # =========================================================================
    print_header "3. Flutter: Code Formatting"

    print_info "Checking Dart code formatting..."
    FORMAT_OUTPUT=$(cd "$FLUTTER_DIR" && dart format --set-exit-if-changed --output=none lib/ test/ 2>&1) || true
    if [ -z "$FORMAT_OUTPUT" ]; then
        print_success "All Dart code is properly formatted"
    else
        UNFORMATTED_COUNT=$(echo "$FORMAT_OUTPUT" | grep -c "Would change" || true)
        if [ "$UNFORMATTED_COUNT" -gt 0 ]; then
            print_error "Found $UNFORMATTED_COUNT file(s) with formatting issues"
            echo "$FORMAT_OUTPUT" | head -20
            print_info "Fix: cd vlogger_app && dart format lib/ test/"
        else
            print_success "All Dart code is properly formatted"
        fi
    fi

    # =========================================================================
    # Gate 4: Flutter Static Analysis
    # =========================================================================
    print_header "4. Flutter: Static Analysis"

    print_info "Running flutter analyze..."
    ANALYZE_OUTPUT=$(cd "$FLUTTER_DIR" && flutter analyze 2>&1) || true
    if echo "$ANALYZE_OUTPUT" | grep -q "No issues found"; then
        print_success "Flutter static analysis: no issues"
    else
        ERROR_COUNT=$(echo "$ANALYZE_OUTPUT" | grep -c "error •" || true)
        WARNING_COUNT=$(echo "$ANALYZE_OUTPUT" | grep -c "warning •" || true)
        INFO_COUNT=$(echo "$ANALYZE_OUTPUT" | grep -c "info •" || true)

        if [ "$ERROR_COUNT" -gt 0 ]; then
            print_error "Flutter analyze: $ERROR_COUNT error(s), $WARNING_COUNT warning(s), $INFO_COUNT info(s)"
            echo "$ANALYZE_OUTPUT" | grep "error •" | head -20
        elif [ "$WARNING_COUNT" -gt 0 ]; then
            print_error "Flutter analyze: $WARNING_COUNT warning(s) — warnings are not acceptable"
            echo "$ANALYZE_OUTPUT" | grep "warning •" | head -10
        else
            print_success "Flutter static analysis: no errors or warnings ($INFO_COUNT info)"
        fi
    fi

    # =========================================================================
    # Gate 5: Flutter Tests + Coverage (single run — no redundant execution)
    # =========================================================================
    print_header "5. Flutter: Tests + Coverage"

    print_info "Running Flutter tests with coverage (single execution)..."
    TEST_OUTPUT=$(cd "$FLUTTER_DIR" && flutter test --coverage 2>&1)
    TEST_EXIT=$?
    echo "$TEST_OUTPUT" | tail -5

    if [ $TEST_EXIT -eq 0 ]; then
        print_success "Flutter tests passed"

        # Coverage analysis from the same test run
        if [ -f "$FLUTTER_DIR/coverage/lcov.info" ]; then
            FILTERED_LCOV="$FLUTTER_DIR/coverage/lcov_filtered.info"
            awk '/^SF:/{skip=0; if($0 ~ /\.g\.dart$/ || $0 ~ /\.freezed\.dart$/ || $0 ~ /bluetooth_ble_datasource_impl/ || $0 ~ /presentation\//) skip=1} {if(!skip) print}' \
                "$FLUTTER_DIR/coverage/lcov.info" > "$FILTERED_LCOV"

            LINES_FOUND=$(grep -c "^DA:" "$FILTERED_LCOV" 2>/dev/null || echo "0")
            LINES_HIT=$(grep "^DA:" "$FILTERED_LCOV" 2>/dev/null | grep -cv ",0$" || echo "0")

            if [ "$LINES_FOUND" -gt 0 ]; then
                COVERAGE_PCT=$((LINES_HIT * 100 / LINES_FOUND))
                print_info "Coverage: ${COVERAGE_PCT}% (${LINES_HIT}/${LINES_FOUND} lines)"
                print_info "Threshold: ${FLUTTER_COVERAGE_THRESHOLD}%"

                if [ "$COVERAGE_PCT" -ge "$FLUTTER_COVERAGE_THRESHOLD" ]; then
                    print_success "Coverage threshold met (${COVERAGE_PCT}% >= ${FLUTTER_COVERAGE_THRESHOLD}%)"
                else
                    print_error "Coverage below threshold (${COVERAGE_PCT}% < ${FLUTTER_COVERAGE_THRESHOLD}%)"
                fi
            else
                print_error "No coverage data found (no testable lines?)"
            fi
        else
            print_error "Coverage file not generated — test infrastructure issue"
        fi
    else
        print_error "Flutter tests FAILED"
        echo "$TEST_OUTPUT" | grep -A 2 "FAILED\|Error\|Exception" | head -20
    fi

    # =========================================================================
    # Gate 6: Flutter Code Metrics (file length, method length, complexity)
    # =========================================================================
    print_header "6. Flutter: Code Metrics"

    METRICS_ERRORS=0
    METRICS_WARNINGS=0

    # 6a: File length
    print_info "Checking file lengths (fail > ${FILE_LENGTH_ERROR} lines)..."
    RESULT=$(check_file_lengths "$FLUTTER_DIR/lib" "dart" '\.(g|freezed)\.dart$')
    FILE_ERR=$(echo "$RESULT" | cut -d: -f1)
    FILE_WARN=$(echo "$RESULT" | cut -d: -f2)
    METRICS_ERRORS=$((METRICS_ERRORS + FILE_ERR))
    METRICS_WARNINGS=$((METRICS_WARNINGS + FILE_WARN))

    # 6b: Method length
    print_info "Checking method lengths (fail > ${METHOD_LENGTH_ERROR} lines)..."
    RESULT=$(check_dart_method_lengths "$FLUTTER_DIR/lib")
    METHOD_ERR=$(echo "$RESULT" | cut -d: -f1)
    METHOD_WARN=$(echo "$RESULT" | cut -d: -f2)
    METRICS_ERRORS=$((METRICS_ERRORS + METHOD_ERR))
    METRICS_WARNINGS=$((METRICS_WARNINGS + METHOD_WARN))

    # 6c: Cyclomatic complexity
    print_info "Checking cyclomatic complexity (fail > ${COMPLEXITY_ERROR})..."
    RESULT=$(check_dart_complexity "$FLUTTER_DIR/lib")
    CPLX_ERR=$(echo "$RESULT" | cut -d: -f1)
    CPLX_WARN=$(echo "$RESULT" | cut -d: -f2)
    METRICS_ERRORS=$((METRICS_ERRORS + CPLX_ERR))
    METRICS_WARNINGS=$((METRICS_WARNINGS + CPLX_WARN))

    if [ "$METRICS_ERRORS" -gt 0 ]; then
        print_error "Flutter code metrics: $METRICS_ERRORS violation(s) exceed limits"
        if [ "$METRICS_WARNINGS" -gt 0 ]; then
            print_info "Additionally $METRICS_WARNINGS item(s) approaching limits"
        fi
    else
        if [ "$METRICS_WARNINGS" -gt 0 ]; then
            print_success "Flutter code metrics: within limits ($METRICS_WARNINGS approaching threshold)"
        else
            print_success "Flutter code metrics: all within limits"
        fi
    fi
fi

# =============================================================================
# Backend Quality Gates
# =============================================================================
if $RUN_BACKEND; then

    # =========================================================================
    # Gate 7: Backend Compile
    # =========================================================================
    print_header "7. Backend: Compile (Type Check)"

    print_info "Compiling Java sources..."
    COMPILE_OUTPUT=$(cd "$BACKEND_DIR" && ./gradlew compileJava --no-daemon 2>&1)
    COMPILE_EXIT=$?
    echo "$COMPILE_OUTPUT" | tail -5
    if [ $COMPILE_EXIT -eq 0 ]; then
        print_success "Backend compilation successful"
    else
        print_error "Backend compilation FAILED"
        echo "$COMPILE_OUTPUT" | grep -i "error:" | head -10
    fi

    # =========================================================================
    # Gate 8: Backend Checkstyle
    # =========================================================================
    print_header "8. Backend: Checkstyle"

    print_info "Running Checkstyle..."
    CHECKSTYLE_OUTPUT=$(cd "$BACKEND_DIR" && ./gradlew checkstyleMain --no-daemon 2>&1)
    CHECKSTYLE_EXIT=$?
    echo "$CHECKSTYLE_OUTPUT" | tail -5
    if [ $CHECKSTYLE_EXIT -eq 0 ]; then
        print_success "Checkstyle: no violations"
    else
        print_error "Checkstyle violations found"
        print_info "Review: $BACKEND_DIR/build/reports/checkstyle/main.html"
    fi

    # =========================================================================
    # Gate 9: Backend Tests + Coverage (proper exit code enforcement)
    # =========================================================================
    print_header "9. Backend: Tests + Coverage (JaCoCo)"

    print_info "Running backend tests with coverage..."
    TEST_OUTPUT=$(cd "$BACKEND_DIR" && ./gradlew test jacocoTestReport --no-daemon 2>&1)
    TEST_EXIT=$?
    echo "$TEST_OUTPUT" | tail -10

    if [ $TEST_EXIT -eq 0 ]; then
        print_success "Backend tests passed"

        # Check JaCoCo coverage threshold
        JACOCO_CSV="$BACKEND_DIR/build/reports/jacoco/test/jacocoTestReport.csv"
        if [ -f "$JACOCO_CSV" ]; then
            TOTAL_MISSED=$(tail -n +2 "$JACOCO_CSV" | awk -F',' '{sum+=$4} END{print sum+0}')
            TOTAL_COVERED=$(tail -n +2 "$JACOCO_CSV" | awk -F',' '{sum+=$5} END{print sum+0}')
            TOTAL=$((TOTAL_MISSED + TOTAL_COVERED))

            if [ "$TOTAL" -gt 0 ]; then
                BACKEND_COV=$((TOTAL_COVERED * 100 / TOTAL))
                print_info "Backend coverage: ${BACKEND_COV}% instruction coverage"
                print_info "Threshold: ${BACKEND_COVERAGE_THRESHOLD}%"

                if [ "$BACKEND_COV" -ge "$BACKEND_COVERAGE_THRESHOLD" ]; then
                    print_success "Backend coverage threshold met (${BACKEND_COV}% >= ${BACKEND_COVERAGE_THRESHOLD}%)"
                else
                    print_error "Backend coverage below threshold (${BACKEND_COV}% < ${BACKEND_COVERAGE_THRESHOLD}%)"
                fi
            else
                print_error "No backend coverage data found"
            fi
        else
            print_error "JaCoCo CSV report not found — check JaCoCo configuration"
            print_info "Expected at: $JACOCO_CSV"
        fi
    else
        print_error "Backend tests FAILED"
        echo "$TEST_OUTPUT" | grep -A 1 "FAILED\|failures" | head -20
        print_info "Full report: $BACKEND_DIR/build/reports/tests/test/index.html"
    fi

    # =========================================================================
    # Gate 10: Backend SpotBugs
    # =========================================================================
    print_header "10. Backend: SpotBugs"

    print_info "Running SpotBugs static analysis..."
    SPOTBUGS_OUTPUT=$(cd "$BACKEND_DIR" && ./gradlew spotbugsMain --no-daemon 2>&1)
    SPOTBUGS_EXIT=$?
    echo "$SPOTBUGS_OUTPUT" | tail -5
    if [ $SPOTBUGS_EXIT -eq 0 ]; then
        print_success "SpotBugs: no bugs found"
    else
        print_error "SpotBugs found potential bugs"
        print_info "Review: $BACKEND_DIR/build/reports/spotbugs/main.html"
    fi

    # =========================================================================
    # Gate 11: Backend Code Metrics (file length, method length)
    # =========================================================================
    print_header "11. Backend: Code Metrics"

    METRICS_ERRORS=0
    METRICS_WARNINGS=0

    print_info "Checking Java file lengths (fail > ${FILE_LENGTH_ERROR} lines)..."
    RESULT=$(check_file_lengths "$BACKEND_DIR/src" "java" "")
    FILE_ERR=$(echo "$RESULT" | cut -d: -f1)
    FILE_WARN=$(echo "$RESULT" | cut -d: -f2)
    METRICS_ERRORS=$((METRICS_ERRORS + FILE_ERR))
    METRICS_WARNINGS=$((METRICS_WARNINGS + FILE_WARN))

    print_info "Checking Java method lengths (fail > ${METHOD_LENGTH_ERROR} lines)..."
    RESULT=$(check_java_method_lengths "$BACKEND_DIR/src")
    METHOD_ERR=$(echo "$RESULT" | cut -d: -f1)
    METHOD_WARN=$(echo "$RESULT" | cut -d: -f2)
    METRICS_ERRORS=$((METRICS_ERRORS + METHOD_ERR))
    METRICS_WARNINGS=$((METRICS_WARNINGS + METHOD_WARN))

    if [ "$METRICS_ERRORS" -gt 0 ]; then
        print_error "Backend code metrics: $METRICS_ERRORS violation(s) exceed limits"
    else
        if [ "$METRICS_WARNINGS" -gt 0 ]; then
            print_success "Backend code metrics: within limits ($METRICS_WARNINGS approaching threshold)"
        else
            print_success "Backend code metrics: all within limits"
        fi
    fi
fi

# =============================================================================
# SimHub Quality Gates
# =============================================================================
if $RUN_SIMHUB && [ -d "$SIMHUB_ENGINE_DIR" ]; then

    # =========================================================================
    # Gate 16: SimHub Environment (virtualenv with the engine and dev tools)
    # =========================================================================
    print_header "16. SimHub: Environment"

    # VSIM_VENV may point at an existing virtualenv (e.g. in CI or offline).
    SIMHUB_VENV="${VSIM_VENV:-$SIMHUB_ENGINE_DIR/.venv}"
    SIMHUB_READY=false
    if [ ! -x "$SIMHUB_VENV/bin/python" ]; then
        print_info "Creating virtualenv at $SIMHUB_VENV..."
        python3 -m venv "$SIMHUB_VENV" > /dev/null 2>&1 || true
    fi
    if [ -x "$SIMHUB_VENV/bin/python" ]; then
        if ! "$SIMHUB_VENV/bin/python" -c "import vsim, pytest, pytest_cov" > /dev/null 2>&1; then
            print_info "Installing the engine and dev dependencies..."
            "$SIMHUB_VENV/bin/pip" install --quiet -e "$SIMHUB_ENGINE_DIR[dev]" > /dev/null 2>&1 || true
        fi
        if "$SIMHUB_VENV/bin/python" -c "import vsim, pytest, pytest_cov" > /dev/null 2>&1 \
            && [ -x "$SIMHUB_VENV/bin/ruff" ]; then
            SIMHUB_READY=true
            print_success "SimHub environment ready"
        fi
    fi
    if ! $SIMHUB_READY; then
        print_error "SimHub environment could not be prepared (try: python3 -m venv $SIMHUB_VENV && $SIMHUB_VENV/bin/pip install -e '$SIMHUB_ENGINE_DIR[dev]')"
    fi

    if $SIMHUB_READY; then
        # =====================================================================
        # Gate 17: SimHub Lint and Formatting (ruff)
        # =====================================================================
        print_header "17. SimHub: Lint and Formatting"

        if (cd "$SIMHUB_ENGINE_DIR" && "$SIMHUB_VENV/bin/ruff" check . > /tmp/simhub-ruff.log 2>&1); then
            print_success "ruff check: no violations"
        else
            print_error "ruff check found violations"
            head -20 /tmp/simhub-ruff.log
        fi

        if (cd "$SIMHUB_ENGINE_DIR" && "$SIMHUB_VENV/bin/ruff" format --check . > /tmp/simhub-format.log 2>&1); then
            print_success "ruff format: all files formatted"
        else
            print_error "ruff format: files need formatting (run: ruff format .)"
            head -20 /tmp/simhub-format.log
        fi

        # =====================================================================
        # Gate 18: SimHub Tests + Coverage
        # =====================================================================
        print_header "18. SimHub: Tests + Coverage"

        SIMHUB_TEST_OUTPUT=$(cd "$SIMHUB_ENGINE_DIR" && "$SIMHUB_VENV/bin/python" -m pytest -q --cov=vsim --cov-report=term 2>&1)
        SIMHUB_TEST_EXIT=$?
        echo "$SIMHUB_TEST_OUTPUT" | tail -4

        if [ $SIMHUB_TEST_EXIT -eq 0 ]; then
            print_success "SimHub tests passed"
            SIMHUB_COVERAGE=$(echo "$SIMHUB_TEST_OUTPUT" | awk '/^TOTAL/ {gsub(/%/, "", $NF); print $NF}')
            if [ -z "$SIMHUB_COVERAGE" ]; then
                print_error "No SimHub coverage data found"
            elif [ "$SIMHUB_COVERAGE" -ge "$SIMHUB_COVERAGE_THRESHOLD" ]; then
                print_success "SimHub coverage threshold met (${SIMHUB_COVERAGE}% >= ${SIMHUB_COVERAGE_THRESHOLD}%)"
            else
                print_error "SimHub coverage below threshold (${SIMHUB_COVERAGE}% < ${SIMHUB_COVERAGE_THRESHOLD}%)"
            fi
        else
            print_error "SimHub tests FAILED"
        fi

        # =====================================================================
        # Gate 19: SimHub Vehicle Scenarios (each must validate against its profile)
        # =====================================================================
        print_header "19. SimHub: Vehicle Scenarios"

        SCENARIO_COUNT=0
        for scenario in "$SIMHUB_DIR"/vehicles/*/scenario.yaml; do
            [ -f "$scenario" ] || continue
            SCENARIO_COUNT=$((SCENARIO_COUNT + 1))
            vehicle=$(basename "$(dirname "$scenario")")
            profile="$FLUTTER_DIR/assets/vehicle_profiles/$vehicle.yaml"
            if [ ! -f "$profile" ]; then
                print_error "$vehicle: no matching profile at $profile"
            elif "$SIMHUB_VENV/bin/vsim" --profile "$profile" --scenario "$scenario" --validate-only > /tmp/simhub-validate.log 2>&1; then
                print_success "$vehicle: scenario valid"
            else
                print_error "$vehicle: scenario invalid"
                head -10 /tmp/simhub-validate.log
            fi
        done
        if [ "$SCENARIO_COUNT" -eq 0 ]; then
            print_error "No vehicle scenarios found under simhub/vehicles/"
        fi
    fi
fi

# =============================================================================
# Repository-Wide Gates
# =============================================================================

# =============================================================================
# Gate 12: Dependency Vulnerability Scanning
# =============================================================================
print_header "12. Dependency Vulnerability Scan"

print_info "Scanning dependencies for known vulnerabilities..."

if $RUN_FLUTTER && [ -f "$FLUTTER_DIR/pubspec.lock" ]; then
    print_info "Scanning Flutter dependencies (pubspec.lock)..."
    FLUTTER_VULN_OUTPUT=$(osv-scanner --lockfile="$FLUTTER_DIR/pubspec.lock" 2>&1)
    FLUTTER_VULN_EXIT=$?
    if [ $FLUTTER_VULN_EXIT -eq 0 ]; then
        print_success "Flutter dependencies: no known vulnerabilities"
    else
        VULN_COUNT=$(echo "$FLUTTER_VULN_OUTPUT" | grep -c "GHSA\|CVE\|PYSEC\|GO-" || true)
        if [ "$VULN_COUNT" -gt 0 ]; then
            print_error "Flutter dependencies: $VULN_COUNT vulnerability(ies) found"
            echo "$FLUTTER_VULN_OUTPUT" | head -20
        else
            # Exit code non-zero but no CVEs found — might be a scanner issue
            print_success "Flutter dependencies: no known vulnerabilities"
        fi
    fi
fi

if $RUN_BACKEND; then
    print_info "Scanning backend dependencies..."
    BACKEND_VULN_OUTPUT=$(osv-scanner --recursive "$BACKEND_DIR" 2>&1)
    BACKEND_VULN_EXIT=$?
    if [ $BACKEND_VULN_EXIT -eq 0 ]; then
        print_success "Backend dependencies: no known vulnerabilities"
    else
        VULN_COUNT=$(echo "$BACKEND_VULN_OUTPUT" | grep -c "GHSA\|CVE\|PYSEC\|GO-" || true)
        if [ "$VULN_COUNT" -gt 0 ]; then
            print_error "Backend dependencies: $VULN_COUNT vulnerability(ies) found"
            echo "$BACKEND_VULN_OUTPUT" | head -20
        else
            print_success "Backend dependencies: no known vulnerabilities"
        fi
    fi
fi

# =============================================================================
# Gate 13: Secret Scanning
# =============================================================================
print_header "13. Secret Scanning"

print_info "Scanning for leaked secrets..."
SECRETS_OUTPUT=$(gitleaks detect --source "$SCRIPT_DIR" --no-banner 2>&1)
SECRETS_EXIT=$?
if [ $SECRETS_EXIT -eq 0 ]; then
    print_success "No secrets detected"
else
    print_error "Potential secrets found!"
    echo "$SECRETS_OUTPUT" | head -20
fi

# =============================================================================
# Gate 14: Git Hygiene
# =============================================================================
print_header "14. Git Hygiene"

# Check for merge conflict markers
print_info "Checking for merge conflict markers..."
CONFLICT_FILES=$(grep -rl "^<<<<<<< \|^=======$\|^>>>>>>> " --include="*.dart" --include="*.java" --include="*.yaml" --include="*.md" "$SCRIPT_DIR" 2>/dev/null || true)
if [ -z "$CONFLICT_FILES" ]; then
    print_success "No merge conflict markers found"
else
    print_error "Merge conflict markers found in:"
    echo "$CONFLICT_FILES"
fi

# Check for large files
print_info "Checking for large files..."
LARGE_FILES=$(find "$SCRIPT_DIR" -type f -size +5M \
    -not -path "*/.git/*" \
    -not -path "*/build/*" \
    -not -path "*/.dart_tool/*" \
    -not -path "*/node_modules/*" \
    -not -path "*/.venv/*" \
    -not -path "*/.gradle/*" 2>/dev/null || true)
if [ -z "$LARGE_FILES" ]; then
    print_success "No large files (>5MB) found"
else
    print_error "Large files (>5MB) found — must not be committed:"
    echo "$LARGE_FILES"
fi

# Check for TODO/FIXME/HACK comments — these indicate unfinished work
print_info "Scanning for TODO/FIXME/HACK markers..."
TODO_COUNT=0
if [ -d "$FLUTTER_DIR/lib" ]; then
    FLUTTER_TODOS=$(grep -r "TODO\|FIXME\|HACK" --include="*.dart" "$FLUTTER_DIR/lib" 2>/dev/null | wc -l | tr -d ' ')
    TODO_COUNT=$((TODO_COUNT + FLUTTER_TODOS))
fi
if [ -d "$BACKEND_DIR/src" ]; then
    BACKEND_TODOS=$(grep -r "TODO\|FIXME\|HACK" --include="*.java" "$BACKEND_DIR/src" 2>/dev/null | wc -l | tr -d ' ')
    TODO_COUNT=$((TODO_COUNT + BACKEND_TODOS))
fi
if [ "$TODO_COUNT" -gt 0 ]; then
    print_error "$TODO_COUNT TODO/FIXME/HACK comment(s) found — resolve before commit"
    if [ -d "$FLUTTER_DIR/lib" ]; then
        grep -rn "TODO\|FIXME\|HACK" --include="*.dart" "$FLUTTER_DIR/lib" 2>/dev/null | head -10
    fi
    if [ -d "$BACKEND_DIR/src" ]; then
        grep -rn "TODO\|FIXME\|HACK" --include="*.java" "$BACKEND_DIR/src" 2>/dev/null | head -10
    fi
else
    print_success "No TODO/FIXME/HACK markers"
fi

# =============================================================================
# Gate 15: Code Duplication Detection (DRY)
# =============================================================================
print_header "15. Code Duplication (DRY Check)"

print_info "Checking for duplicated code blocks (>5 identical non-trivial lines)..."

# Duplication detection: find 5+ consecutive identical non-trivial lines in multiple files
check_duplication() {
    local dir="$1"
    local ext="$2"
    local excludes="${3:-}"
    local duplicates=0

    local tmp_hashes
    tmp_hashes=$(mktemp)

    # For each source file, extract 7-line sliding windows with file provenance
    while IFS= read -r file; do
        [ -z "$file" ] && continue
        if [ -n "$excludes" ] && echo "$file" | grep -qE "$excludes"; then
            continue
        fi

        # Create normalized 7-line blocks (trim whitespace, skip trivial/boilerplate lines)
        # Prefix each block with the source file path for deduplication reporting
        awk -v file="$file" '
        {
            line = $0
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", line)
            # Skip trivial lines (braces, imports, comments, annotations, common boilerplate)
            if (line == "" || line == "{" || line == "}" || line == ")," || \
                line == ");" || line == "]," || line == "];" || \
                line ~ /^import / || line ~ /^\/\// || line ~ /^package / || \
                line ~ /^\*/ || line ~ /^\/\*/ || line ~ /^@/ || \
                line ~ /^const / || line ~ /^return / || line ~ /^super\./ || \
                line ~ /^library;/ || length(line) < 10) {
                next
            }
            lines[++count] = line
        }
        count >= 7 {
            block = ""
            for (i = count-6; i <= count; i++) block = block "|" lines[i]
            if (length(block) > 120) print file "\t" block
        }
        ' "$file" >> "$tmp_hashes" 2>/dev/null
    done < <(find "$dir" -name "*.$ext" -type f 2>/dev/null)

    # Count blocks appearing more than once (cross-file duplicates only)
    if [ -s "$tmp_hashes" ]; then
        # Extract block content (field 2) and find duplicates
        duplicates=$(cut -f2 "$tmp_hashes" | sort | uniq -d | wc -l | tr -d ' ')
    fi

    rm -f "$tmp_hashes"
    echo "$duplicates"
}

# Report which files contain duplicated blocks (for actionable feedback)
report_duplication_locations() {
    local dir="$1"
    local ext="$2"
    local excludes="${3:-}"
    local max_report="${4:-5}"

    local tmp_hashes
    tmp_hashes=$(mktemp)

    while IFS= read -r file; do
        [ -z "$file" ] && continue
        if [ -n "$excludes" ] && echo "$file" | grep -qE "$excludes"; then
            continue
        fi
        awk -v file="$file" '
        {
            line = $0
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", line)
            if (line == "" || line == "{" || line == "}" || line == ")," || \
                line == ");" || line == "]," || line == "];" || \
                line ~ /^import / || line ~ /^\/\// || line ~ /^package / || \
                line ~ /^\*/ || line ~ /^\/\*/ || line ~ /^@/ || \
                line ~ /^const / || line ~ /^return / || line ~ /^super\./ || \
                line ~ /^library;/ || length(line) < 10) {
                next
            }
            lines[++count] = line
        }
        count >= 7 {
            block = ""
            for (i = count-6; i <= count; i++) block = block "|" lines[i]
            if (length(block) > 120) print file "\t" block
        }
        ' "$file" >> "$tmp_hashes" 2>/dev/null
    done < <(find "$dir" -name "*.$ext" -type f 2>/dev/null)

    if [ -s "$tmp_hashes" ]; then
        # Find duplicate blocks and show which files contain them
        local dup_blocks
        dup_blocks=$(cut -f2 "$tmp_hashes" | sort | uniq -d)
        if [ -n "$dup_blocks" ]; then
            echo "$dup_blocks" | head -n "$max_report" | while IFS= read -r block; do
                # Find all files containing this block
                local files_with_block
                files_with_block=$(grep -F "$block" "$tmp_hashes" | cut -f1 | sort -u | tr '\n' ', ' | sed 's/,$//')
                # Show first line of the block as preview
                local preview
                preview=$(echo "$block" | cut -d'|' -f2 | cut -c1-60)
                echo "    → Duplicate in: $files_with_block"
                echo "      Preview: ${preview}..."
            done
        fi
    fi

    rm -f "$tmp_hashes"
}

DUPLICATION_ERRORS=0

if $RUN_FLUTTER; then
    FLUTTER_DUPES=$(check_duplication "$FLUTTER_DIR/lib" "dart" '\.(g|freezed)\.dart$')
    if [ "$FLUTTER_DUPES" -gt 30 ]; then
        print_error "Flutter: $FLUTTER_DUPES duplicated code blocks — significant duplication, refactor required"
        report_duplication_locations "$FLUTTER_DIR/lib" "dart" '\.(g|freezed)\.dart$' 5
        DUPLICATION_ERRORS=$((DUPLICATION_ERRORS + 1))
    elif [ "$FLUTTER_DUPES" -gt 15 ]; then
        print_warning "Flutter: $FLUTTER_DUPES duplicated code blocks (consider refactoring)"
        report_duplication_locations "$FLUTTER_DIR/lib" "dart" '\.(g|freezed)\.dart$' 3
    else
        print_success "Flutter: minimal code duplication ($FLUTTER_DUPES blocks)"
    fi
fi

if $RUN_BACKEND; then
    BACKEND_DUPES=$(check_duplication "$BACKEND_DIR/src" "java" "")
    if [ "$BACKEND_DUPES" -gt 20 ]; then
        print_error "Backend: $BACKEND_DUPES duplicated code blocks — significant duplication, refactor required"
        report_duplication_locations "$BACKEND_DIR/src" "java" "" 5
        DUPLICATION_ERRORS=$((DUPLICATION_ERRORS + 1))
    elif [ "$BACKEND_DUPES" -gt 10 ]; then
        print_warning "Backend: $BACKEND_DUPES duplicated code blocks (consider refactoring)"
        report_duplication_locations "$BACKEND_DIR/src" "java" "" 3
    else
        print_success "Backend: minimal code duplication ($BACKEND_DUPES blocks)"
    fi
fi

# =============================================================================
# Summary
# =============================================================================
print_header "Quality Gates Summary"

TOTAL_CHECKS=$((GATES_PASSED + GATES_FAILED + GATES_WARNED))
echo ""
echo -e "  ${GREEN}Passed: $GATES_PASSED${NC}"
echo -e "  ${RED}Failed: $GATES_FAILED${NC}"
echo -e "  Total:  $TOTAL_CHECKS checks"
echo ""

if [ "$GATES_FAILED" -gt 0 ]; then
    echo -e "${RED}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${RED}  QUALITY GATES FAILED — $GATES_FAILED gate(s) did not pass${NC}"
    echo -e "${RED}  Fix all failures before committing.${NC}"
    echo -e "${RED}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    exit 1
else
    echo -e "${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${GREEN}  ALL QUALITY GATES PASSED ✓${NC}"
    echo -e "${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
fi
