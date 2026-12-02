#!/usr/bin/env bash
# DataPrep Studio — regenerate Workspace (P3) UI evidence.
# Renders real SwiftUI views offscreen at 1280×820 / 1100×700, light and dark,
# then copies the PNGs into docs/phase-3/ui-evidence/.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

OUT="$ROOT/docs/phase-3/ui-evidence"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/dataprep-workspace-evidence.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

echo "workspace-snapshots: build"
swift build --disable-sandbox --product DataPrepApp
BIN="$(swift build --disable-sandbox --show-bin-path)/DataPrepApp"

echo "workspace-snapshots: render -> $TMP"
"$BIN" --workspace-snapshots --output "$TMP"

echo "workspace-snapshots: install -> $OUT"
mkdir -p "$OUT"
find "$OUT" -maxdepth 1 -name '*.png' -delete
cp "$TMP"/*.png "$OUT"/
echo "workspace-snapshots: $(find "$OUT" -maxdepth 1 -name '*.png' | wc -l | tr -d ' ') images"
