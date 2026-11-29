# DataPrep Studio — Implementation Plan

**Baseline input:** `DataPrep_Studio_Improved_Software_Specification_v2.md` + this folder's evaluation.
**Rule:** one phase / vertical slice at a time; no post-MVP features without approval (per spec §14).
**Status (30-11):** Phase 0 SELESAI; **Phase 1 sedang dieksekusi** — card P1-001..P1-004 + Design Foundation DONE; gate P1 dalam siklus remediasi (round 1 FAIL → remediasi → round 2 FAIL → remediasi round 3 → round 3 review). Status terkini: `docs/implementation/STATE.md`.

---

## Phase 0 — Technical validation (selesai — Conditional Go)

**Goal:** prove or refute feasibility of the proposed architecture with evidence, before any production implementation.

### Spike workspace layout

```
spikes/
├── fixtures/                  # deterministic synthetic datasets (generated, reproducible)
├── DataEngineSpike/           # TabularData capability + benchmark executable
│   └── main.swift
├── ExecutionEngineSpike/      # DAG execution prototype (topo order, dirty, cache, cancel)
│   ├── main.swift             # runnable demo
│   └── (assertion-based spike tests inside; XCTest deferred to Phase 1)
├── PersistenceSpike/          # save/reopen/relink/missing-source prototype
│   └── main.swift
└── ux-spike/                  # minimal SwiftUI workspace prototype (buildable .app)
    ├── main.swift
    ├── WorkspaceView.swift
    ├── CanvasView.swift
    └── ...
docs/phase-0/                  # reports (Task 6 deliverables)
```

### Task 1 — Repository & requirements inspection
- [x] Compiler/SDK inspection (see evaluation doc).
- [x] Unresolved assumptions listed (Swift concurrency mode, distribution model, Apple Silicon hardware).
- [x] Work plan created (this document).

### Task 2 — Data Engine spike (TabularData)
Scope: CSV import (+ type inference/override), profiling (null/distinct/min/max), filter, dedupe (keep first/last), type conversion with invalid-value policy, split by delimiter, join (inner/left, duplicate-key correctness), union with schema alignment, CSV export.
Fixtures: small 10k×10, medium 100k×20, wide 50k×100, join 2×100k (unique + duplicate-key variants), dirty (nulls, malformed numbers, mixed dates, dupes, long strings).
Measure: wall time and peak RSS per step (`/usr/bin/time -l`, plus in-process counters).
Verify: expected outputs hand-computed for correctness checks (join counts, dedupe counts, conversion failure counts).

### Task 3 — Execution Engine spike
Scope: DAG topological execution, dirty propagation from one node downstream, incremental execution (only dirty nodes), cache invalidation, cancellation between nodes, error propagation (no partial result published), DataFrame ownership/concurrency boundary (actor-owned engine state; document any Sendable decision).
Deliverable: runnable demo + printed findings; no `@unchecked Sendable` unless with written justification.

### Task 4 — Workspace UX spike
Scope: minimal native SwiftUI app — canvas with interactive nodes, edge connections, pan/zoom, inspector, data preview table, selection state.
Limit: feasibility only; no polish. Verified by building and launching the app.

### Task 5 — Persistence spike
Scope: project package (manifest/workflow/sources JSON), save, reopen, source references, missing/changed source detection, relink flow.

### Task 6 — Reporting
Deliverables in `docs/phase-0/`:
- `technical-validation-report.md` — feasibility assessment + Go/Conditional Go/No-Go
- `data-engine-benchmarks.md` — benchmark tables with evidence
- `execution-engine-findings.md` — verified findings, assumptions, limitations
- `ux-validation.md`
- `architecture-decisions.md`

### Acceptance gate
Phase 0 concludes only after the owner reviews the reports. No production implementation before that.

---

## Phase 1 — Application foundation (planned)

- Xcode project, macOS 13 target, Swift package structure per spec §5.1.
- Domain models (persistent graph config separated from runtime state), graph validation + cycle detection.
- Project package format with schema version + migration stub.
- Create/open/save/reopen + source relink behavior.
- Theme tokens.
- XCTest suite for domain rules.
**Exit:** project save/close/reopen/validate passes; graph config independent from runtime data.

## Phase 2 — Data engine & Explore (planned)

- CSV/TSV import with settings capture, schema inference + override, paginated preview, column profiling (exact vs sampled labels), result handles + memory policy, CSV export.
**Exit:** import/profile/export integration tests pass; main thread responsive; sources untouched.

## Phase 3 — Visual workflow & MVP transformations (planned)

- Canvas (Input/Clean/Join/Union/Output), inspector, filter/select/trim-case/null/dedupe/convert/split, inner+left join, union, preview + diagnostics, incremental execution + cancellation.
**Exit:** end-to-end MVP workflows pass; invalidation correct; failures never publish partial output.

## Phase 4 — Reliability & UX completion (planned)

- Undo/redo, autosave + recovery, light/dark QA, keyboard + accessibility pass, Instruments-driven optimization, packaging validation.

## Phase 5 — Learning & extended transformations (post-MVP)

- Concept cards, quality hints, guided challenges, aggregate/unpivot, more join types, JSON.

---

## Open decisions requiring owner input (from spec §15)

| ID | Decision | Recommendation |
|---|---|---|
| DPS-DEC-01 | Minimum OS | macOS 13+ ✓ (confirmed by environment) |
| DPS-DEC-02 | Engine | TabularData, pending Phase 0 |
| DPS-DEC-03/04 | Formats | CSV/TSV in, CSV out |
| DPS-DEC-09 | Persistence | Versioned directory package |
| NEW | Distribution model | Needs decision before Phase 1 (affects sandbox/bookmarks) |
| NEW | Swift concurrency mode | Swift 5 mode for MVP |
