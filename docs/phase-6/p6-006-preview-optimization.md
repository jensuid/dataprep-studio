# TASK-P6-006 — Preview filter/sort optimization

> **Status: DONE (2026-12-05)** · **Decision:** `DEC-BRIEF-27` R5 (owner-ratified
> 2026-12-05) · **Baseline:** `c600788` · **No behaviour change:** filter → search
> → stable sort → page, null-last ordering, tie-breaking and error messages are
> identical; only the work per row/comparison changed.
>
> Before/after measured with the benchmark harness on the same fixtures
> (`preview-filter-sort`, release build) and with an import-free re-run
> (`preview-memory`, added by this card).

---

## 1. What changed

| Before | After |
|---|---|
| Filter needle parsed **per row** (`ColumnParsing` on the same string 1M times) | Every filter constant parsed **once** (`PreparedFilter`), then compared typed-to-typed |
| Each row read through the erased DataFrame (`frame[col]` + `wrappedElementType` + typed subscript per access) | Each touched column decoded **once** into a typed array; the row loop does no dictionary lookups |
| Sort comparator copied a `PreviewValue` enum that carries a `String` payload → ARC traffic on **every** numeric comparison | Sort keys copied into **compact typed arrays** (`[Int?]`, `[Double?]`, `[Date?]`, `[Int?]` for bool, `[String?]` for text) and sorted by value; no ARC for numeric keys |
| String sort lowercased both sides **per comparison** | Lowercased keys computed **once per row**; the raw string is only used as the case tie-break |
| One filtered array pass per filter | Single row pass evaluating all filters (AND) |

Ordering contract unchanged: nulls always last (independent of direction), ties
keep source order, strings compare case-insensitively first and then by raw
case — all pinned by tests (§4).

## 2. Results

Real fixtures (release build, same query as `TASK-P6-001-BENCH`:
`f1 > 5000`, sort `f1` desc, page 500):

| Measurement | Before (P6-001) | **After** | Speed-up |
|---|---:|---:|---:|
| 1M filter + sort | 22.507 s | **1.640 s** | **13.7×** |
| 1M filter only | 8.801 s | **1.301 s** | **6.8×** |
| 100k filter + sort | 1.280 s | **0.138 s** | **9.3×** |
| 100k filter only | — | **0.114 s** | — |

Import-free A/B on the same in-memory 1M × 3 frame (no CSV load, evaluator
only), old evaluator at `HEAD` vs new:

| Measurement | Old evaluator | New evaluator | Speed-up |
|---|---:|---:|---:|
| 1M filter + sort | 22.056 s | **1.666 s** | **13.2×** |
| 1M filter only | 8.862 s | **1.936 s** | **4.6×** |

The old in-memory number reproduces the CSV-based baseline (22.06 s vs 22.51 s),
which validates the harness; the two runs were taken under different host load
(27 vs 8), so the CSV before/after pair is the authoritative comparison.

**Spec §9.2 status:** the target is *"simple operation preview under 1 second on
100k × 20"*. At 100k × 12 the filter+sort preview is now **0.138 s** (was
1.28 s); extrapolated to 20 columns it is ~0.2 s, so the **target and the
stretch (< 1 s)** are met on this host. At 1M the same preview is 1.64 s —
usable for an explicit Apply, not a per-keystroke interaction (unchanged design:
the engine still evaluates the whole dataset per request).

## 3. Implementation map

| File | Change |
|---|---|
| `Sources/DataEngine/PreviewQuery.swift` | `PreparedFilter` (constant parsed once), typed column cache, single-pass AND filter, compact sort keys, hoisted lowercased string keys, stable total-order comparator |
| `Sources/DataEngineBench/BenchMain.swift` | New `preview-memory <rows>` scenario (import-free evaluator benchmark, same query shape) |
| `Tests/DataEngineTests/PreviewContractTests.swift` | 2 new semantic tests (§4) |
| `spikes/benchmarks/p6-006-preview-*.txt` | Raw before/after evidence |

## 4. Tests

- Existing `PreviewContractTests` (16) unchanged and green: projection/identity,
  null vs empty-string filters, typed numeric filters with configured decimal
  separator, string-operator rejection, search, directional sort with nulls
  last, stable ties, paging over the filtered total, bounded limit, combined
  query determinism.
- **2 new tests** pin the optimized path against hand-computed oracles:
  - `testPrecomputedKeysMatchHandComputedFilterSearchSort`: typed filter + search
    + string sort (case-insensitive with raw-case tie-break) + numeric descending
    with nulls last and index ties.
  - `testDateFilterAndSortUseTypedValues`: date constant parsed once, typed
    comparison, descending sort.
- No assertion was changed or removed by this card.

## 5. Limitations

- **Still O(rows) per request.** The engine scans the dataset for filter, search
  and sort on every preview (deliberate: results are view-only and never cached
  as preview state). 1M rows ≈ 1.6 s per combined request; paging alone remains
  milliseconds.
- **Memory:** one typed array per touched column (≈ 16–24 B/row; 1M rows ≈
  16–24 MB for the sorted/filtered column) and one lowercased copy for string
  sorts. Both are released after the page is built.
- **Host variance:** numbers move with machine load (the 1M CSV run under load
  86 measured 54.8 s before the compact-key fix; the same build measures 1.6 s
  when the host is quieter). The A/B pairs above are the defensible comparison.
- **String sorts remain slower than numeric** (hashing/lowercase allocates once
  per row, collation per comparison); no string column is in the benchmark
  fixture.
- **Wide projections** (many columns) add page-rendering cost proportional to
  rows × columns; the benchmark query renders one 500-row page.

## 6. Evidence & verification

- Commands:

  ```bash
  swift build -c release --product DataEngineBench
  .build/release/DataEngineBench preview-filter-sort .bench-fixtures/bench_100k.csv
  .build/release/DataEngineBench preview-filter-sort .bench-fixtures/bench_1m.csv
  .build/release/DataEngineBench preview-memory 1000000
  ```

- Raw: `spikes/benchmarks/p6-006-preview-100k.txt`,
  `p6-006-preview-1m.txt`, `p6-006-preview-memory-1m.txt` (+ the `-OLD` A/B
  run).
- `bash scripts/verify.sh` — **573/573** (571 + 2 new), exit 0.
