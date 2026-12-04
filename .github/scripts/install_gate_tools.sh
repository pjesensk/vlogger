#!/usr/bin/env bash
# Install the scanners required by ./quality-gates.sh on a Linux x64 CI runner.
# Versions are pinned; every download is verified against the checksum file that is
# published with the same release.
set -euo pipefail

GITLEAKS_VERSION="8.30.1"
OSV_SCANNER_VERSION="2.7.1"
BIN_DIR="${1:-$HOME/.local/bin}"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT
mkdir -p "$BIN_DIR"

verify() { # verify <checksum-file> <file-name>
  (cd "$WORK_DIR" && grep " \*\?$2\$" "$1" | sha256sum --check --strict -)
}

gl_base="https://github.com/gitleaks/gitleaks/releases/download/v${GITLEAKS_VERSION}"
gl_file="gitleaks_${GITLEAKS_VERSION}_linux_x64.tar.gz"
curl -fsSL -o "$WORK_DIR/$gl_file" "$gl_base/$gl_file"
curl -fsSL -o "$WORK_DIR/gitleaks.sha256" "$gl_base/gitleaks_${GITLEAKS_VERSION}_checksums.txt"
verify gitleaks.sha256 "$gl_file"
tar -xzf "$WORK_DIR/$gl_file" -C "$BIN_DIR" gitleaks

osv_base="https://github.com/google/osv-scanner/releases/download/v${OSV_SCANNER_VERSION}"
curl -fsSL -o "$WORK_DIR/osv-scanner_linux_amd64" "$osv_base/osv-scanner_linux_amd64"
curl -fsSL -o "$WORK_DIR/osv.sha256" "$osv_base/osv-scanner_SHA256SUMS"
verify osv.sha256 osv-scanner_linux_amd64
install -m 0755 "$WORK_DIR/osv-scanner_linux_amd64" "$BIN_DIR/osv-scanner"

"$BIN_DIR/gitleaks" version
"$BIN_DIR/osv-scanner" --version
