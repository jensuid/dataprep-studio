# Phase 0 — Technical Validation Report

**Project:** DataPrep Studio
**Date:** 2025-11-29
**Environment:** macOS 13.7.8 (22H730), Xcode 15.2 (Swift 5.9.2), Intel x86_64, `-O` builds
**Inputs:** DPS-SSD-001 v2.0 (spec), Phase 0 Technical Validation brief, `docs/plan/00-evaluation-and-recommendations.md`

---

## 1. Verdict: **CONDITIONAL GO**

The architecture proposed in DPS-SSD-001 is **feasible** and validated in its three critical dimensions (engine correctness, execution model, persistence model). TabularData is usable as the initial engine **only behind an adapter with specific mandatory custom fast paths and semantic corrections**. No blocker was found that invalidates the product design.

### What was validated (with evidence)

| Area | Result | Evidence |
|---|---|---|
| CSV import + type inference | ✓ works; slower than expected | `data-engine-benchmarks.md` |
| Join correctness (inner/left, dup keys) | ✓ verified against reference implementation | `data-engine-run1.txt` (spike/benchmarks) |
| Union / schema alignment | ✓ with manual adapter | same |
| Dedupe, type conversion, split | ✓ implemented correctly | same |
| Execution model (DAG, dirty, cancel) | ✓ all 6 scenarios pass | `execution-engine-run1.txt` |
| DataFrame ownership | ✓ actor boundary proven; compile-probe documented | `execution-engine-findings.md` |
| Persistence model | ✓ all 10 checks pass | `persistence-spike-run1.txt` |
| Workspace UX feasibility | ✓ builds, launches, window verified | `ux-validation.md` |

### Why "Conditional" (not full Go)

Measured against the pre-agreed criteria in `docs/plan/00-evaluation-and-recommendations.md`:

1. **Load speed:** 100k × 20 (15 MB) loads in **5.35 s** (target < 3 s) — fails as-is. Peak memory 92 MB (~6× file size; target < 3×).
2. **Join cost:** inner join of 2×100k tables takes **6.7–9.2 s** — usable with async UI + progress, but must not be on the hot path of preview.
3. **Export cost:** 100k rows exported in **13.1 s** — needs a custom writer fast path.
4. **Row-wise materialization is catastrophic:** materializing a filtered slice row-by-row took **216 s at 100k rows** (2.6 s even at 10k rows). Production code MUST use column-wise construction only.

None of these are blockers — each has a concrete, scoped adapter remedy (below). If more than one remedy proves infeasible in Phase 1, re-evaluate the engine choice.

### Required specification changes (owner confirmation requested)

| # | Change | Rationale |
|---|---|---|
| 1 | §5.1: add mandatory engine adapter fast paths: column-based filter, custom CSV writer, custom right/full join, null-key handling | Measured findings DE-4..DE-9 |
| 2 | §6.1: document that malformed CSV rows **fail the whole import** in TabularData; tolerant parse (skip+count) requires a custom pre-validation pass | DE-2 |
| 3 | §4.4 type conversion: dates MUST be imported as strings and converted by our own conversion layer (multi-format date fixtures cannot be parsed by a single `dateParsers` strategy) | DE-3 |
| 4 | §9.2 performance targets: replace with measured baseline targets (see benchmarks report §4) after this report is approved | Honest acceptance criteria |
| 5 | §5.5: add Phase 1 unit tests for the three engine bugs found by the spike (disabled-node cache reuse, cancelled-upstream handling, stale-status persistence) | Execution findings E-2..E-4 |

### Unresolved risks (carried into Phase 1)

- R-1: No Apple Silicon machine available in this session; performance on arm64 unmeasured (expected equal or better).
- R-2: Stress scaling (memory ceiling) not yet probed beyond wide fixture; needed before promising any dataset size.
- R-3: Distribution model (sandbox vs Developer ID) still undecided — affects persistence bookmarks (spec §8.3).
- R-4: Canvas interaction quality (drag feel, connection UX) mocked only; needs iteration with real data.

## 2. Phase 0 deliverables

```
docs/plan/00-evaluation-and-recommendations.md
docs/plan/01-implementation-plan.md
docs/phase-0/technical-validation-report.md      (this file)
docs/phase-0/data-engine-benchmarks.md
docs/phase-0/execution-engine-findings.md
docs/phase-0/ux-validation.md
docs/phase-0/architecture-decisions.md
spikes/GenerateFixtures/main.swift               (deterministic fixture generator)
spikes/fixtures/  +  /tmp/phase0fixtures/        (generated synthetic datasets)
spikes/DataEngineSpike/main.swift                (+ JoinKindsProbe.swift)
spikes/ExecutionEngineSpike/main.swift
spikes/PersistenceSpike/main.swift
spikes/ux-spike/ (App.swift, WorkspaceView.swift, WorkspaceSpike.app)
spikes/benchmarks/ (raw spike transcripts as evidence)
```

## 3. Recommended next step

Phase 1 (Application foundation) — domain models, project package, graph validation — **without UI**, per `docs/plan/01-implementation-plan.md`. Owner review of this report is the gate.
