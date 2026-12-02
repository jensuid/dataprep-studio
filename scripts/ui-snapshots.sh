#!/usr/bin/env bash
# DataPrep Studio — regenerate Explore UI evidence (TASK-P2-005).
# Renders real SwiftUI views offscreen at 1280×820 / 1100×700 (+ sheets),
# light and dark, then copies the PNGs into docs/phase-2/ui-evidence/.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

OUT="$ROOT/docs/phase-2/ui-evidence"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/dataprep-ui-evidence.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

echo "snapshots: build"
swift build --disable-sandbox
BIN="$(swift build --disable-sandbox --show-bin-path)/DataPrepApp"

echo "snapshots: render -> $TMP"
"$BIN" --snapshots --output "$TMP"

echo "snapshots: install -> $OUT"
mkdir -p "$OUT"
find "$OUT" -maxdepth 1 -name '*.png' -delete
cp "$TMP"/*.png "$OUT"/
echo "snapshots: $(find "$OUT" -maxdepth 1 -name '*.png' | wc -l | tr -d ' ') images"
