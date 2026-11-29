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

echo "verify: swift build"
swift build

echo "verify: swift test"
swift test
