# Phase 1 — Application Foundation: Plan (APPROVED, NOT YET EXECUTED)

**Status:** Plan approved by owner — **execution not started**; awaiting explicit go-ahead.
**Date approved:** owner confirmations in session (see `docs/plan/decision-log.md`).
**Baseline:** DPS-SSD-001 v2.0 + Phase 0 reports in `docs/phase-0/` (verdict: Conditional Go).

---

## 1. Goal

Foundation slice, **no UI**: domain models, project package, graph validation, persistence —
satisfying spec Phase 1 exit criteria:

> A project can be saved, closed, reopened, and validated. Graph configuration is independent from runtime data.

## 2. Owner decisions locked for this phase

| Decision | Value |
|---|---|
| Spec changes from Phase 0 report (§"Required specification changes") | Accepted (C-1) |
| Phase 2 performance baselines from `data-engine-benchmarks.md` §4 | Accepted (C-3) |
| Proceed to Phase 1 on Conditional Go | Accepted (C-4) |
| Distribution | Local development **without Developer ID** for now; no sandbox signing. Persistence stays bookmark-ready (path references only, no security-scoped bookmarks implemented in this phase). |
| Swift concurrency mode | Swift 5 language mode; Sendable-safe boundaries designed in from the start (AD-6) |

## 3. Slice breakdown

### Slice 1.1 — Domain models + graph validation + project persistence (this slice)

| File | Content | Spec reference |
|---|---|---|
| `Package.swift` | SPM package, macOS 13.0, targets: Domain, Persistence, + test targets | §5.1 (module guide, SPM first; Xcode project wrapping deferred to slice 1.3) |
| `Sources/Domain/Models.swift` | `PointCodable`, `NodeKind` (+ port rules per kind), `Operation` enum & sub-types (FilterOperator, ColumnType, InvalidValuePolicy, KeepStrategy, CleanupMode, NullPolicy, JoinKind, JoinKeyPair), `FlowNode`, `FlowEdge`, `NodeExecutionStatus` (runtime-only, documented as never-serialized) | §4.4–4.6, §5.3 |
| `Sources/Domain/FlowGraph.swift` | Graph container; mutations (add/remove/update node, `connect` with pre-save validation, disconnect); queries (inputs/outputs/downstream/upstream, topological order); `GraphChange` → `dirtySet` (position changes ⇒ empty dirty set) | §3.3, §5.5 |
| `Sources/Domain/GraphValidator.swift` | Full validation: edge references, duplicate edges, direction constraints (output can't be source; input can't be target), input-count rules (join exactly 2; union ≥2; others exactly 1), cycle detection | §3.3, §4.5, §4.6 |
| `Sources/Persistence/ProjectModels.swift` | `ProjectManifest` (schemaVersion = 1), `SourceReference` + `SourceFingerprint` (mtime normalized to whole seconds — Phase 0 finding), `ImportConfiguration`, `WorkflowDocument`, `ProjectSnapshot` (durable config only) | §8.1, §4.1 |
| `Sources/Persistence/ProjectStore.swift` | Atomic save/open of `*.dataprep` package (`manifest.json`, `workflow.json`, `sources.json`); schema-version gate + migration hook (stub); `checkSources()` → ok/changed/missing per source; `relink()`; clean failure on corrupt or unknown-version files | §8.1, §8.2, §4.1 |
| `Tests/DomainTests/FlowGraphTests.swift` | see test matrix §4 | §12.1 |
| `Tests/PersistenceTests/ProjectStoreTests.swift` | see test matrix §4 | §12.1, §12.2 |

### Slice 1.2 — Project lifecycle use cases

- Create/open/save/close project use cases with unsaved-changes state and autosave policy (coalesced, never autosaving mid-gesture) — spec §8.2.
- Source-change report surfacing + relink flow as a use case (UI wiring deferred).
- Undo/redo command stack for graph & operation configuration (no DataFrames stored — re-execution after undo) — spec §8.2.

### Slice 1.3 — App shell + theme

- Xcode project wrapping the SPM package; macOS 13 deployment target validation (Phase 0 brief Task 1).
- App composition root + basic navigation skeleton (reusing `spikes/ux-spike/` layout lessons).
- Theme tokens (semantic colors, node-type color/icon mapping, spacing, typography roles) — spec §3.7 — created before any feature views.
- Light + dark appearance from day one.

### Deferred beyond Phase 1 (explicit)

- Row lineage design (AD-7) — required before Phase 2 engine work; separate design note.
- Security-scoped bookmarks (only needed if/when sandbox distribution is chosen).
- Any canvas interaction beyond what Phase 0 spike proved.

## 4. Test matrix (acceptance gate for slice 1.1)

**DomainTests** (spec §12.1 mapped):
1. Empty graph validates clean.
2. Valid linear DAG validates clean.
3. Cycle rejected (A→B→C→A) — `cycleDetected`.
4. Output node cannot be a source — rejected at `connect` and by full validation.
5. Input node cannot be a target.
6. Join accepts exactly 2 inputs; third input rejected.
7. Union accepts ≥2 inputs; 1 input fails full validation.
8. Duplicate edge rejected.
9. Edge referencing missing node rejected.
10. Topological order of a diamond DAG is correct (ancestors before target).
11. `dirtySet`: configuration change ⇒ node + downstream only; position change ⇒ empty; fingerprint change ⇒ source + downstream; node removal ⇒ downstream only.
12. `Operation` Codable round-trip for every case (deterministic configs).

**PersistenceTests**:
1. Save → open round-trip preserves manifest, sources, workflow exactly.
2. Unchanged source detected as unchanged.
3. Modified source (size/mtime) detected as changed.
4. Missing source detected; relink updates reference + fingerprint.
5. Unknown future schema version → `unsupportedSchemaVersion` error (no partial state).
6. Corrupt `workflow.json` → `corruptProject` error (clean failure, no crash).
7. Atomic save leaves no `.tmp` leftovers and never tears the previous project.
8. Project with zero sources and empty graph round-trips (empty-state support).

## 5. Risks & mitigations

| Risk | Mitigation |
|---|---|
| `Operation` enum evolution breaking old project files | Schema version + migration hook from day one; named Codable payloads |
| Path-based sources break under sandbox | Bookmarked only when distribution decision changes; documented limitation |
| Validation rules drift from engine needs | Validator mirrors spec §3.3 port table; engine re-validates at execution |
| Undo/redo scope creep | Slice 1.2 only covers graph/config commands; no runtime state ever enters the stack |

## 6. Execution order (when approved)

1. Restore draft sources from `docs/phase-1/draft/` into package layout (they are plan-stage drafts, written before the halt instruction; review before reuse).
2. Add Persistence layer + tests.
3. `swift test` green.
4. Report per spec §14.12: files changed, behavior, test results, known limitations, next recommended task.
5. **Stop and wait for owner confirmation** before slice 1.2.
