#!/usr/bin/env bash
# Builds the release web bundle into build/web: pub get, generated sources, the two run-time files of the browser
# database (tool/fetch_web_assets.sh) and `flutter build web --release`. Used by ci.yml and release.yml.
# Usage: tool/build_web.sh [version]   (the version is only recorded in the bundle's version file)
set -euo pipefail

cd "$(dirname "$0")/.."

flutter pub get
dart run build_runner build --delete-conflicting-outputs
./tool/fetch_web_assets.sh
if [ -n "${1:-}" ]; then
  flutter build web --release --build-name "$1"
else
  flutter build web --release
fi
[ -s build/web/main.dart.js ] && [ -s build/web/sqlite3.wasm ] && [ -s build/web/drift_worker.js ]
