#!/usr/bin/env bash
# Downloads the two files the web build of the local database loads at run time (see
# lib/data/datasources/local_db/connection/web.dart): sqlite3.wasm and drift_worker.js.
# The versions are read from pubspec.lock, so they always match the Dart packages. Run it from frontend/ before
# `flutter build web` or `flutter run -d chrome`; the files land in web/ and are git-ignored.
set -euo pipefail

cd "$(dirname "$0")/.."

locked_version() {
  awk -v pkg="$1" '$0 == "  " pkg ":" {found = 1} found && $1 == "version:" {gsub(/"/, "", $2); print $2; exit}' pubspec.lock
}

drift_version="$(locked_version drift)"
sqlite3_version="$(locked_version sqlite3)"
[[ "$drift_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$sqlite3_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || {
  echo "cannot read the drift and sqlite3 versions from pubspec.lock" >&2
  exit 1
}

fetch() {
  curl --fail --silent --show-error --location --retry 3 --output "web/$2" "$1"
  [ -s "web/$2" ] || { echo "web/$2 is empty" >&2; exit 1; }
  echo "web/$2 <- $1"
}

fetch "https://github.com/simolus3/sqlite3.dart/releases/download/sqlite3-${sqlite3_version}/sqlite3.wasm" sqlite3.wasm
fetch "https://github.com/simolus3/drift/releases/download/drift-${drift_version}/drift_worker.js" drift_worker.js
