# TASK-P6-004 — Preflight estimator 2.0 (JSON columns, 8× floor, peak vs memory)

> **Status: DONE (2026-12-05)** · **Decisions:** `DEC-BRIEF-27` R4 + R6
> (owner-ratified 2026-12-05) · **Baseline:** `79831a6` · **No UI change.**
>
> Replaces the interim guard from `TASK-P6-003` (JSON > 1 MiB never `proceed`)
> with a real estimator. The guard is gone; the same files are now measured.

---

## 1. Scope delivered

| Card DoD | Result |
|---|---|
| JSON > 1 MiB: real `columnCount` + `avgRowBytes` | `JSONImport.sniff` scans a **4 MiB prefix** of **complete objects**: the first object gives the column count, the completed records give the average row length (separators included). Files ≤ 1 MiB keep the exact parse. |
| `resident = max(rows×cols×16 + fileSize, 8×fileSize)` | Implemented in `preflightImport`; the floor is the measured worst case (1M CSV 8.0×, 1M JSON 9.3×, 100k CSV 9.6×). |
| Peak estimate vs **available memory** (not budget) | `estimatedPeakBytes` (CSV **3.2×**, JSON **1.3×** resident — measured 2.76–3.15× / 1.25×, rounded up) + `availableMemoryBytes` (Mach `free + inactive + speculative + purgeable` pages) + `fitsAvailableMemory`; `proceed` requires **both** budget and memory to fit. |
| Interim guard removed | The `jsonEstimateUnreliable` branch is deleted; the estimator now handles the case. |
| Tests incl. 1M-shaped JSON, small JSON, wide/degenerate | 6 new tests + 3 updated (see §4). |

## 2. Validation on the real benchmark fixtures

`DataEngineBench preflight` on the 1M/100k fixtures (release build,
`.bench-fixtures/`), compared with the **measured** post-import footprint from
`TASK-P6-001-BENCH`:

| Fixture | Metric | Old heuristic | **New estimator** | Measured (P6-001) | New error |
|---|---|---:|---:|---:|---:|
| 1M × 12 CSV | columns | 12 | **12** | 12 | 0 % |
| | rows | 1,088,483 | **1,088,483** | 1,000,000 | +8.8 % (CSV sniff, unchanged) |
| | resident | 305 MiB | **847 MiB** | 850 MiB | **−0.4 %** |
| | peak | — | **2,711 MiB** | 2,680 MiB | **+1.1 %** |
| 1M × 12 JSON | columns | **1** | **12** | 12 | 0 % |
| | rows | 1,586,134 | **1,025,380** | 1,000,000 | **+2.5 %** (was +58.6 %) |
| | resident | 218 MiB | **1,549 MiB** | 1,806 MiB | **−14.2 %** |
| | peak | — | **2,014 MiB** | 2,255 MiB | **−10.7 %** |
| 100k × 12 CSV | resident | 46 MiB | **82 MiB** | 99 MiB | **−16.7 %** |
| | peak | — | **264 MiB** | 273 MiB | **−3.4 %** |

Recommendations: 1M CSV → `proceed` (847 MiB fits the 1 GiB budget; peak
2.7 GiB < 7.3 GiB available); 1M JSON → **`previewFirst`** (1.55 GiB resident >
1 GiB budget) — the unsafe `proceed` is gone; 100k CSV → `proceed`.

Advisory accuracy is now **−17 % … +2.5 %** on resident and **±11 %** on peak
across the three fixtures (previously −52 % … −87 % and unbounded for peak).

## 3. Implementation map

| File | Change |
|---|---|
| `Sources/DataEngine/JSONImport.swift` | Prefix scan (`scanCompleteObjects`, `matchingBrace`, `objectKeyCount`); ≥1 MiB files use it instead of the 1-column/128 B placeholder |
| `Sources/DataEngine/DataEngine.swift` | 8× floor, peak factors (`csvPeakFactor = 3.2`, `jsonPeakFactor = 1.3`), `availableMemoryBytes()` via `host_statistics64`, new note/recommendation; interim guard removed |
| `Sources/DataEngine/DataEngineModels.swift` | `ImportPreflight` gains `estimatedPeakBytes`, `availableMemoryBytes`, `fitsAvailableMemory` (additive, defaults in the initializer) |
| `Sources/DataEngineBench/BenchMain.swift` | `PREFLIGHT` line now prints peak, available memory and `fits_memory` |
| Tests | `PreflightEstimatorTests` (6 new); guard/heuristic tests updated (§4) |

## 4. Tests

`PreflightEstimatorTests` (6): >1 MiB JSON infers **12 columns** and rows within
20 %; pretty-printed JSON scans the same way; a single object larger than the
4 MiB prefix falls back conservatively (columns 1, resident ≥ 8× file, peak >
resident); small CSV uses the file-size floor; available memory is page-aligned
when the kernel answers; a 1-byte budget still recommends preview.

**A4 notes (assertions updated because the ratified decision changed behaviour):**
1. `LifecycleMemoryExportTests.testPreflightJSONAboveOneMiBNeverProceeds` →
   `…InfersRealColumns`: the file now reports 3 columns, resident ≥ 8× file, and
   no “estimate is not reliable” note. The old assertion encoded the *interim*
   guard, not the target contract.
2. `JSONContractTests.testJSONLargeFilePreflightUsesSampleRowHeuristic` →
   `…MeasuresRowLength`: 120,000 one-key objects now estimate ~120k rows
   (±10 %), not the old ~10k from `fileSize/128`.
3. No assertion was loosened elsewhere: the new tests bound accuracy (±20 %),
   the floor, the peak factor and the guard removal.

## 5. Limitations

- **CSV row estimate is still +8.8 %** (128 KiB sniff, unchanged by this card);
  the 8× floor dominates the resident estimate, so the error does not reach the
  recommendation. A future CSV sniff improvement can tighten it.
- **Available memory is advisory.** `free + inactive + speculative + purgeable`
  pages can be claimed by another process between preflight and import; the
  import path still relies on real allocation.
- **Prefix scan is bounded at 4 MiB.** A file whose first object is larger than
  that falls back to the conservative 1-column/1-record estimate plus the 8×
  floor (tested). No hang, no unbounded read.
- **Peak factors come from the 2012 Intel benchmark host** (legacy lower bound,
  `docs/phase-6/data-engine-benchmarks.md`). They are ratios, not absolute RAM;
  re-measure with the arm64 release gate (`TASK-P6-008`).
- The per-file estimate is still an estimate: the engine never claims a fixed RAM
  ceiling (spec §5.6).

## 6. Evidence & verification

- Fixture measurements: commands in §2 using `.build/release/DataEngineBench
  preflight`; raw 1M numbers in `docs/phase-6/data-engine-benchmarks.md` §4.1.
- Code: `Sources/DataEngine/JSONImport.swift`, `DataEngine.swift`,
  `DataEngineModels.swift`; test `Tests/DataEngineTests/PreflightEstimatorTests.swift`.
- `bash scripts/verify.sh` — **571/571** (565 + 6 new), exit 0.
