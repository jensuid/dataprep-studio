# Phase 0 — Architecture Decisions

Status codes: **VALIDATED** (proven by spike), **ADOPTED** (decided based on evidence, pending owner confirmation), **DEFERRED** (decision postponed with owner input required).

---

## AD-1 — Engine: TabularData behind a mandatory adapter — VALIDATED + ADOPTED

TabularData works correctness-wise (verified join/dedupe/conversion semantics vs reference implementations) but requires an adapter that:

1. **Never materializes results row-wise** (measured 216 s @ 100k); uses column-wise construction.
2. Implements **custom fast paths**: typed-column filter (~6× faster than `DataFrame.filter`), custom CSV export writer (built-in: 13 s @ 100k).
3. Implements **right/full outer join** natively (TabularData traps on `.right`/`.full`).
4. Enforces **null-key join semantics** (TabularData matches nil-to-nil; spec requires documented SQL-like policy).
5. Performs **manual union schema alignment** (`append(rowsOf:)` traps on mismatch).
6. Handles **malformed CSV rows** (TabularData fails the whole file; spec requires skip-with-count / quarantine options).
7. Owns **date parsing** (import dates as strings; convert with our own multi-format layer).

Engine abstraction (spec §6.2) is confirmed as necessary, not optional.

## AD-2 — DataFrame ownership: actor boundary, no `@unchecked Sendable` — VALIDATED

`DataFrame` is not Sendable (compile-verified). All DataFrames live inside the Engine actor; the UI receives metadata and preview pages only. Consequence: preview/profile extraction methods must be actor methods — accepted cost, prevents a whole class of data races.

## AD-3 — Execution model: single-actor serialized execution — VALIDATED

Topological order + dirty propagation + cache keys (config + upstream fingerprints) + generation counters + cancellation checkpoints. Three bugs found by the spike (E-2, E-3, E-4) map directly to required Phase 1 unit tests. Bounded parallelism deferred to Phase 3 with profiling.

## AD-4 — Persistence: versioned directory package — VALIDATED

`Project.dataprep/` with `manifest.json`, `workflow.json`, `sources.json`, `cache/`. Confirmed requirements:
- Platform types (tuples, geometry) are not Codable — `PointCodable` style value types required (spec §5.3 confirmed by two separate compile errors).
- Fingerprint timestamps must be normalized (ISO-8601 round-trip loses sub-second precision).
- Atomic writes via `replaceItemAt` verified (no torn files, no `.tmp` leftovers).
- Corrupt/future-version files must fail validation cleanly (verified pattern).

## AD-5 — Workspace rendering split — VALIDATED

SwiftUI node views + one `Canvas` edge layer + SwiftUI `Table` paged preview. Feasible at target OS with no AppKit escape hatch. Canvas is for non-interactive content only (spec §9.5).

## AD-6 — Swift concurrency mode — ADOPTED (pending owner confirmation)

Build with Swift 5 language mode (current toolchain default). Design concurrency-safe boundaries now (actor engine, Sendable metadata) so a future Swift 6 strict-concurrency adoption is incremental, not a rewrite.

## AD-7 — Row lineage — DEFERRED to Phase 1 design

Stable row identity (spec §6.3) was not exercised by the spike. It must be designed with the engine adapter in Phase 1 because it affects every transformation's output shape.

## AD-8 — In-memory-first data strategy — VALIDATED

MVP-scale fixtures fit comfortably (100k×20 ≈ 92 MB; 50k×100 ≈ 266 MB cumulative). Out-of-core backend stays post-MVP per spec DEC-12. Stress ceiling still unmeasured (R-2).

---

## Decisions requiring owner confirmation before Phase 1

| # | Decision | Recommendation |
|---|---|---|
| C-1 | Accept the 5 specification changes in `technical-validation-report.md` §"Required specification changes" | Yes |
| C-2 | Distribution model: App Store sandbox vs Developer ID | Needed before persistence bookmark design |
| C-3 | Accept measured Phase 2 performance baselines (benchmarks report §4) as acceptance criteria | Yes |
| C-4 | Proceed to Phase 1 (Application foundation) on Conditional Go verdict | Yes |
