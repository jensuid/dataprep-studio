#!/usr/bin/env bash
# DataPrep Studio — official verification path (EXECUTION_PROTOCOL §2 step 4).
# Grows per phase: P1-001 skeleton (build+test once Package.swift exists at root).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

if [ ! -f Package.swift ]; then
  echo "verify: baseline — Package.swift belum ada (dibuat di TASK-P1-002); tidak ada build/test untuk dijalankan."
  exit 0
fi

# Sandboxed harnesses (e.g. DSH) deny `sandbox-exec`, which SwiftPM uses for
# manifest evaluation. Detect that and pass --disable-sandbox so the single
# official path still runs build + test; a normal shell keeps the sandbox.
SWIFT_FLAGS=()
if ! sandbox-exec -p '(version 1)(allow default)' true >/dev/null 2>&1; then
  echo "verify: sandbox-exec unavailable — falling back to --disable-sandbox"
  SWIFT_FLAGS+=(--disable-sandbox)
fi

echo "verify: swift build"
swift build ${SWIFT_FLAGS[@]+"${SWIFT_FLAGS[@]}"}

echo "verify: swift test"
swift test ${SWIFT_FLAGS[@]+"${SWIFT_FLAGS[@]}"}
