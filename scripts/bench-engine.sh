#!/usr/bin/env bash
# TASK-P6-001-BENCH — release-build data-engine benchmark driver.
#
# Usage:
#   bash scripts/bench-engine.sh [repeats] [fixture-dir]
#
# Environment:
#   BENCH_ONLY="suite-csv-1m join-1m"   run only those scenarios
#   BENCH_HEAVY_REPEATS=1               repeats for the 1M scenarios (default 2)
#   BENCH_OUT=path                      raw output path (default timestamped)
#
# - Builds the DataEngineBench executable in RELEASE configuration.
# - Generates deterministic 1M-row fixtures (never committed; default dir
#   `.bench-fixtures/`, gitignored).
# - Runs every scenario in a fresh process, `repeats` times (default 5 for cheap
#   scenarios, 2 for 1M scenarios), then computes median and p95 (spec §9.2).
# - Raw per-run output goes to spikes/benchmarks/data-engine-1m-<date>.txt.
#
# A full run is hours, not minutes: on the 4-core Intel MacBook Pro used for
# TASK-P6-001-BENCH a single 1M-row CSV import measured 285–1171 s and a 1M-row
# JSON import 966–3577 s (thermal degradation over a long run). JSON import
# parses the whole document and transiently uses multiple GB of RAM; do not run
# it on a memory-critical machine. Use BENCH_ONLY to finish a partial run.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

REPEATS="${1:-5}"
FIXTURE_DIR="${2:-.bench-fixtures}"
OUT_DEFAULT="spikes/benchmarks/data-engine-1m-$(date +%Y%m%d-%H%M%S).txt"
OUT="${BENCH_OUT:-$OUT_DEFAULT}"
# Heavy scenarios (1M import/join/suite/evict) default to 2 repeats because a
# full suite run is tens of minutes; override with BENCH_HEAVY_REPEATS=1 when
# resuming an interrupted run.
HEAVY_REPEATS="${BENCH_HEAVY_REPEATS:-2}"
# Optional whitespace-separated scenario filter, e.g.
#   BENCH_ONLY="suite-csv-1m join-1m" bash scripts/bench-engine.sh
ONLY="${BENCH_ONLY:-}"

should_run() {
  [ -z "$ONLY" ] || case " $ONLY " in *" $1 "*) return 0 ;; *) return 1 ;; esac
}

if ! sandbox-exec -p '(version 1)(allow default)' true >/dev/null 2>&1; then
  SWIFT_FLAGS=(--disable-sandbox)
else
  SWIFT_FLAGS=()
fi

echo "bench: swift build -c release --product DataEngineBench"
swift build "${SWIFT_FLAGS[@]+"${SWIFT_FLAGS[@]}"}" -c release --product DataEngineBench

BIN="$(swift build "${SWIFT_FLAGS[@]+"${SWIFT_FLAGS[@]}"}" -c release --product DataEngineBench --show-bin-path)/DataEngineBench"

if [ ! -f "$FIXTURE_DIR/bench_1m.json" ]; then
  echo "bench: generating deterministic fixtures in $FIXTURE_DIR"
  "$BIN" gen "$FIXTURE_DIR"
fi

# Keep the scratch fixtures out of git.
if ! grep -q "^\.bench-fixtures" .gitignore 2>/dev/null; then
  echo ".bench-fixtures/" >> .gitignore
fi

run_scenario() {
  local name="$1"; shift
  local repeats="$1"; shift
  echo "=== SCENARIO $name (repeats=$repeats) ==="
  for _ in $(seq 1 "$repeats"); do
    "$BIN" "$@"
  done
}

{
  echo "# DataEngineBench run — $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "# harness version: $($BIN env 2>/dev/null | grep '^ENV benchmark' || echo unknown)"
  echo "# swift: $(swift --version 2>&1 | head -1)"
  echo "# repeats: cheap scenarios $REPEATS, heavy scenarios $HEAVY_REPEATS, filter: ${ONLY:-all}"
  echo "# fixture dir: $FIXTURE_DIR (not committed)"

  EXPORT_TMP="$(mktemp -d)"

  if should_run idle; then
    run_scenario idle "$REPEATS" idle
  fi
  if should_run preflight-csv; then
    run_scenario preflight-csv "$REPEATS" preflight "$FIXTURE_DIR/bench_1m.csv" csv
  fi
  if should_run preflight-json; then
    run_scenario preflight-json "$REPEATS" preflight "$FIXTURE_DIR/bench_1m.json" json
  fi
  # Dedicated import runs give a clean process peak RSS per import.
  if should_run import-csv-1m; then
    run_scenario import-csv-1m "$HEAVY_REPEATS" import "$FIXTURE_DIR/bench_1m.csv" csv 1000000
  fi
  if should_run import-json-1m; then
    run_scenario import-json-1m "$HEAVY_REPEATS" import "$FIXTURE_DIR/bench_1m.json" json 1000000
  fi
  # Operation suite: one shared 1M import; per-op memory = footprint delta.
  if should_run suite-csv-1m; then
    run_scenario suite-csv-1m "$HEAVY_REPEATS" suite-csv "$FIXTURE_DIR/bench_1m.csv" "$FIXTURE_DIR/bench_100k.csv" "$EXPORT_TMP"
  fi
  # Join: 1M left × 500k duplicate-key right (fresh process per run).
  if should_run join-1m; then
    run_scenario join-1m "$HEAVY_REPEATS" join "$FIXTURE_DIR/bench_1m.csv" "$FIXTURE_DIR/bench_1m_right.csv"
  fi
  # Sample fidelity: quick (10k sample) vs exact full profile on the 1M fixture.
  if should_run profile-accuracy-1m; then
    run_scenario profile-accuracy-1m "$HEAVY_REPEATS" profile-accuracy "$FIXTURE_DIR/bench_1m.csv" 10000
  fi
  # 100k baseline + threshold boundary (quick profile exact at 100k rows).
  if should_run suite-100k; then
    run_scenario suite-100k "$REPEATS" suite-100k "$FIXTURE_DIR/bench_100k.csv" "$EXPORT_TMP"
  fi
  # Forced small budget: eviction + reload from source.
  if should_run evict-reload; then
    run_scenario evict-reload "$HEAVY_REPEATS" evict-reload "$FIXTURE_DIR/bench_100k.csv" "$FIXTURE_DIR/bench_1m.csv"
  fi

  rm -rf "$EXPORT_TMP"
} | tee "$OUT"

# ---- median / p95 per RESULT line, grouped by scenario ----------------------
echo ""
echo "=== SUMMARY (median / p95 over repeats) ==="
awk '
  /^=== SCENARIO / { scenario = $3; seen[scenario] = 0; next }
  /^RESULT / {
    time = ""; fb = ""; fa = ""; fd = ""; rss = ""
    for (i = 2; i <= NF; i++) {
      if ($i ~ /^time_s=/)           { sub(/^time_s=/, "", $i);           time = $i }
      else if ($i ~ /^footprint_before_mb=/) { sub(/^footprint_before_mb=/, "", $i); fb = $i }
      else if ($i ~ /^footprint_after_mb=/)  { sub(/^footprint_after_mb=/, "", $i);  fa = $i }
      else if ($i ~ /^footprint_delta_mb=/)  { sub(/^footprint_delta_mb=/, "", $i);  fd = $i }
      else if ($i ~ /^peak_rss_mb=/) { sub(/^peak_rss_mb=/, "", $i);      rss = $i }
    }
    n[scenario]++
    t[scenario "," n[scenario]] = time
    d[scenario "," n[scenario]] = fd
    r[scenario "," n[scenario]] = rss
  }
  END {
    printf "%-40s %8s %10s %10s %14s %14s %14s\n", "scenario", "runs", "t_med", "t_p95", "dfoot_med", "dfoot_p95", "rss_med"
    for (s in n) {
      m = n[s]
      # insertion sort on time / delta / rss
      for (i = 2; i <= m; i++) {
        tv = t[s "," i]; dv = d[s "," i]; rv = r[s "," i]
        for (j = i - 1; j >= 1 && t[s "," j] + 0 > tv + 0; j--) {
          t[s "," (j+1)] = t[s "," j]; d[s "," (j+1)] = d[s "," j]; r[s "," (j+1)] = r[s "," j]
        }
        t[s "," (j+1)] = tv; d[s "," (j+1)] = dv; r[s "," (j+1)] = rv
      }
      med = int((m + 1) / 2)
      p95 = m; if (p95 >= 2) p95 = int(0.95 * m + 0.5); if (p95 < 1) p95 = 1
      printf "%-40s %8d %10s %10s %14s %14s %14s\n", s, m, t[s "," med], t[s "," p95], d[s "," med], d[s "," p95], r[s "," med]
    }
  }
' "$OUT"

echo ""
echo "bench: raw output saved to $OUT"
echo "bench: done"
