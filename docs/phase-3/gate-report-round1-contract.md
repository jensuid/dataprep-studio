# P3 Gate Round 1 — Contract / Correctness / Security (independent)

- **Commit:** `31ee50e` (`P3/TASK-P3-001+002`) · **Date:** 2026-12-02 · **Scope:** TASK-P3-001/002 slice + STATE/TASKS claims.
- **Mode:** read-only inspection; only this report written. Full `scripts/verify.sh` **not rerun** (lead reported 322/322, EXIT=0).
- **Verdict: FAIL** — a transformed/pipeline result can be exported over the original source CSV (G1C-01).

## 1. Critical — source safety (G1C-01, BLOCKING)

The P2 "never overwrite the source" defense is **bypassed for every pipeline result**, at all three layers:

1. `WorkspaceModel.exportContext` sets `sourceURL` only from `sources.first { $0.nodeID == nodeID }` (`Sources/WorkspaceUI/WorkspaceModel.swift:880`). Only `input` nodes exist in `sources` (`:365-376`); a filter/join/output node gets `sourceURL == nil`.
2. `ExportDraft.destinationMatchesSource` returns `false` when the context source is nil (`Sources/ExploreUI/ExportDraft.swift:101-104`), so `validate()`/`canExport` never set `sourceBlocked` (`:164-176`) and the sheet shows no error (`Sources/ExploreUI/ExportSheetView.swift:158` — banner is dead).
3. `DataEngine.exportCSV` only rejects `ds.sourceURL == destination` (`Sources/DataEngine/DataEngine.swift:643`). Pipeline datasets are created by `storeDataset` with `sourceURL: nil` (`:238-245`), so the guard cannot fire.

**Exact user path:** import `/data/orders.csv` → Add Step (Filter) → Run → select Filter (or Output) → toolbar Export (`WorkspaceRootView.swift:237-276`) → "Choose…" `NSSavePanel` (`ExportSheetView.swift:579-585`, unrestricted) → pick `/data/orders.csv` → engine returns `.exportDestinationExists` → "Replace" panel, which states *"The original source … is not affected"* (`:430`; also `:152` "it will never be modified or overwritten") → `confirmReplace()` → `export(overwrite: true)` (`ExportDraft.swift:251-253`) → `.overwrite` (`:214`) → original CSV is replaced by transformed rows; no copy, no warning, source unrecoverable in-session. `STATE.md:140` ("export sheet tetap aman (source protection P2)") is therefore **false**.

**Required fix:** carry the origin `sourceURL` into `ExportContext` for every node (walk to the upstream input node(s); when multiple sources, block export to *any* of them) and/or let `DataEngine.exportCSV` reject destinations matching any resident/known source path; add a regression test that a pipeline export to the source path is refused by UI *and* engine. Also fix the two unconditional "source is not affected" strings for the nil-source case.

**Verified sound (no finding):** normal export of an input node is protected twice — `destinationMatchesSource` canonical/symlink compare (`ExportDraft.swift:101-104,284-286`) and `DataEngine.exportCSV:643`; folder guard exists in UI (`:109-113,182-185`) and engine (`:648-652`); overwrite is two-step, engine is never called with `.overwrite` before confirmation (`:130,204-214,226-227,251-253,653-655`). Exporter only reads `ds.frame` (`DataEngine.swift:706-713`), so a normal export leaves the source resident and unchanged.

## 2. Findings

| ID | Sev | Finding | Evidence | Required fix |
|---|---|---|---|---|
| G1C-01 | **blocking** | Pipeline/transformed result can overwrite the original source CSV (above) | `WorkspaceModel.swift:880`; `ExportDraft.swift:101-104,164-176,204-214`; `DataEngine.swift:245,643`; `ExportSheetView.swift:152,430`; `STATE.md:140` | Propagate/derive origin source URL(s); engine-side deny-list; regression test (UI+engine) |
| G1C-02 | major | Editing during a run is possible; snapshot outcome is then applied over the mutated graph. `canApply`/`canPreview` have no `runPhase` guard (`:321-332`), inspector Apply is disabled only by `!canApply` (`WorkspaceInspectorView.swift:448-455`; Apply&Run *does* guard at `:463`). `applyDraft` mutates `graph` + calls `markStale`→`execution.invalidate` (`:634-638,825-838`) while `execute` holds the same cache; the completion then writes old-graph results/statuses and `stale.remove(nodeID)` (`:772-781`). Net: the new config is shown as fresh/green with the pre-edit result; a cache entry may be unpinned/removed mid-run, failing nodes spuriously | same lines; `ExecutionEngine.swift:164-183,703-714,826-830` | Guard mutations/apply/preview/connect/delete with `runPhase != .running` (or queue + reconcile); re-stale edits whose signature changed after the snapshot; apply status per node only if its snapshot signature still matches |
| G1C-03 | major | `applyDraft` marks **only** the edited node stale (`:638`), although `configurationChanged` is defined as node+downstream (`FlowGraph.swift:202-209`). Downstream results stay "fresh" and exportable. `applyDraft(runAfter:true)` → `run(targets:[node])` (`:645,718-731`) runs only that node, so the downstream is never refreshed even by the button — silent stale data | `WorkspaceModel.swift:638,645,718-731`; `FlowGraph.swift:202-209` | `markStale(nodes: graph.dirtySet(for:.configurationChanged(id)), change: …)`; Apply&Run must expand targets like Run (`downstream`) |
| G1C-04 | minor | `deleteNode` never calls `ExecutionEngine.invalidate` for the removed node, so its cached entry keeps an **owned** handle pinned and resident forever (leak; `release` only unpins on invalidation, `:826-830`) | `WorkspaceModel.swift:537-558`; `ExecutionEngine.swift:703-714,826-830` | `Task { await execution.invalidate(nodes: [id]) }` in delete (and in any node-removal/duplicate-replace path) |
| G1C-05 | minor | Cancel arriving after the last node sets `cancelled = true` unconditionally, so a fully completed run is reported as "Run stopped after N of N steps" and `runPhase == .cancelled` | `ExecutionEngine.swift:494-499`; `WorkspaceModel.swift:781,791-797` | Only report cancellation if at least one planned node ended `.cancelled` |
| G1C-06 | minor | `connect` stales only the target (`:471`), not downstream, so the stale badge/Run count understate the dirty set (Run itself expands, so data converges after a full Run) | `WorkspaceModel.swift:471`; `FlowGraph.swift:206-209` | Use `downstream(from: target).union([target])` |
| G1C-07 | minor | A **disabled** node with no input reports `.idle` + `inputs.missing` instead of `.disabled` (D10 says status `disabled`); its downstream then blocks | `ExecutionEngine.swift:247-251` | Status `.disabled` first, keep the warning only as a diagnostic |
| G1C-08 | minor | Ad-hoc preview handles are only released on the next preview of the same node or `invalidate`; deselecting/closing the inspector leaks one pinned dataset per previewed node | `ExecutionEngine.swift:556-562`; `WorkspaceModel.swift:572-577` | Release on selection change / a bounded LRU of ad-hoc handles |
| G1C-09 | minor | Claim mismatch: TASKS card says **17** UI tests (`TASKS.md:59`), STATE says **18** (`STATE.md:50`). Actual = **18** test funcs across 3 test files (17 in `WorkspaceModelTests` + 1 `testModuleLoads` in `WorkspaceSmokeTests`) | `grep -c "func test" Tests/WorkspaceUITests` | Fix TASKS to 18 (or state "17 model + 1 smoke") |
| G1C-10 | minor | STATE's pipeline-export safety claim (`STATE.md:140`) is contradicted by G1C-01; the "safe (P2 protection)" wording must be withdrawn even after the fix | `STATE.md:140` | Reword after fix; add the new regression test to the card |

## 3. Execution semantics (item 3) — spot check

- **Cache signature correct:** `computeSignatures`/`operationSignature` (`ExecutionEngine.swift:749-785`) include nodeID, kind, `isEnabled`, canonical sorted-key JSON operation and the ordered upstream signatures; **position/title/selection are absent** (comment `:11-17`; tests `ExecutionGraphTests.swift:128` position, `:154` config+downstream). Edge change/order changes upstream list → invalidates; enabled state invalidates. No bug found.
- **Disabled bypass / output pass-through:** both borrow the upstream handle and are `ownsHandle: false` (`:295-300,380-385`); `release` never unpins borrowed handles (`:826-830`) — correct. Tests `:415`, `:453`.
- **Cancellation:** checked only between nodes, no partial node result, completed results kept (`:164-168,494-505`); tests `:481`, `:500`. Only G1C-05 caveat.
- **Missing inputs (`.idle` + warning), upstream failure (`.stale` + `upstream.failed`, root attribution):** `:305-348,834-863`; tests `:287,:333,:354`. Sound.
- **Pin/unpin:** op outputs pinned (`:448,554`) and owned; delete path is the leak (G1C-04). Cache invalidation itself is ownership-correct.

## 4. UI semantics (item 4) — per claim

| Claim | Verdict | Evidence |
|---|---|---|
| Preview does not commit | PASS | `WorkspaceModel.swift:648-694`; `WorkspaceModelTests.swift:148-159` asserts graph unchanged |
| Apply does not run | PASS, but stales too little | `:616-646`; test `:135-146` (asserts no result) — does not assert downstream |
| Run executes stale + downstream | PASS | `:718-731`; test `:291-307` |
| Move does not stale | PASS | `:497-502`; test `:175-186` |
| Connect rejects cycle/capacity/duplicate | PASS | `FlowGraph.swift:96-135`; test `:188-195` (cycles/dup only; capacity covered by `ExecutionGraphTests.swift:305` + Domain tests) |
| Delete/disable stale downstream | PASS | `:537-558,560-570`; tests `:197-215`; (delete misses cache invalidation → G1C-04) |
| Apply & Run refreshes downstream | **FAIL** | G1C-03 |
| No edits while running | **FAIL** | G1C-02 |

## 5. Layer separation / claims

- **PASS:** no `DataFrame`/`TabularData` in `Sources/Domain` or in any `@Published`; `WorkspaceUI`/`ExploreUI` expose only `ResultHandle` + value types (`WorkspaceModel.swift:108-131`). `TabularData` appears only in `Sources/Execution/ExecutionTable.swift:14` (bridge to `DataEngine.dataset`), not in Domain/UI.
- **PASS:** no disk I/O in `Sources/Execution` (no `FileManager`, no file reads; `import Foundation` only).
- **Claims:** Execution **59** tests confirmed (20 `ExecutionGraphTests` + 39 `OperationExecutorTests`) — matches `TASKS.md:58`/`STATE.md:49`. PNG **16** confirmed (`docs/phase-3/ui-evidence`, README index 01–16). UI-test count mismatch = G1C-09. Verify count 322/322 = lead-reported, **PARTIAL/NOT VERIFIED** by me (not rerun, per instruction).

## 6. Exit criteria (contract subset)

- [ ] C1 Pipeline result cannot overwrite an original source — **FAIL (G1C-01)**
- [x] C2 Input-node export leaves source unchanged; folder + overwrite guards — PASS
- [ ] C3 Apply cannot corrupt a running computation / results stay truthful — **FAIL (G1C-02)**
- [x] C4 Cache signature (config/edge/enabled invalidate; position/title do not) — PASS
- [x] C5 Disabled bypass, output pass-through, cancel-between-nodes without partial results — PASS (G1C-05 minor)
- [ ] C6 Apply/Apply&Run propagate staleness to downstream — **FAIL (G1C-03)**
- [x] C7 Graph invariants: cycle, duplicate, over-capacity rejected — PASS
- [ ] C8 Handle ownership/leaks on node deletion — **PARTIAL (G1C-04)**
- [ ] C9 Claim accuracy (59/16 OK; UI 18 vs 17; STATE:140 false) — **PARTIAL (G1C-09/10)**
- [x] C10 No DataFrame in Domain/@Published; no disk I/O in Execution — PASS

## 7. Evidence used

`git log -1`/`git status` (clean at `31ee50e`); `read`/`grep` over `Sources/WorkspaceUI/*`, `Sources/ExploreUI/{ExportDraft,ExportSheetView}.swift`, `Sources/DataEngine/DataEngine.swift`, `Sources/Execution/*.swift`, `Sources/Domain/*.swift`, `Tests/{WorkspaceUITests,ExecutionTests}/*`, `docs/{design/FROZEN.md,implementation/TASKS.md,implementation/STATE.md,phase-3/ui-evidence/README.md}`; `grep -c "func test"`, `ls *.png | wc -l`. No build/test executed. Note: an untracked `Tests/WorkspaceUITests/TempSourceSafetyProbe.swift` appeared and vanished during this review (concurrent agent activity) — it is **not** part of commit `31ee50e` and no claim here depends on it.

## 8. Independence

I did not implement TASK-P3-001/002 or any file reviewed here; this gate was run in a separate agent session (`gate-contract-2`) under a read-only mandate, writing only this report. Verdict is based on code inspection of commit `31ee50e` plus the cited existing tests; dynamic behavior beyond those tests is marked PARTIAL/NOT VERIFIED.
