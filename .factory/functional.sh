#!/bin/sh

: "${BASE_URL:?set BASE_URL}"
REPORT_DIR="${REPORT_DIR:-${TMPDIR:-/tmp}/functional-report}"
mkdir -p "$REPORT_DIR" || exit 1

repo_dir=$(CDPATH='' cd "$(dirname "$0")/.." && pwd) || exit 1
set -- "$repo_dir"/tests/functional/*.hurl

if [ "$#" -eq 1 ] && [ ! -f "$1" ]; then
    printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>' \
        '<testsuites tests="0" failures="0" errors="0" skipped="0">' \
        '  <testsuite name="backend-functional" tests="0" failures="0" errors="0" skipped="0"/>' \
        '</testsuites>' > "$REPORT_DIR/junit.xml" || exit 1
    printf '%s\n' 'No backend HTTP functional tests to run.'
    exit 0
fi

# Hurl appends to an existing JUnit report.
rm -f "$REPORT_DIR/junit.xml" || exit 1
exec hurl --test --no-color --variable base_url="${BASE_URL%/}" \
    --report-junit "$REPORT_DIR/junit.xml" "$@"
