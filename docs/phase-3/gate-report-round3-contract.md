# P3 Gate — Round 3 Contract Verification (delta) — independent

Commit: `bd80f35` ("P3/gate: round 2 PASS-WITH-CAVEATS + post-review fixes (330/330)")
Scope: round-2 caveat fixes only (no milestone re-audit). Read-only; only this file written.

## Verdict: PASS-WITH-CAVEATS

No delta fix is wrong; no round-1/2 blocking or major finding reopens. Caveats are
test-strength / narrow-residual only, not behavioural failures.

## Findings

| ID | Status | Evidence |
|---|---|---|
| G3C-01 pre-run cancel deterministic | PASS | `ExecutionEngine.swift:141-150` consumes the flag before any data work → all planned `.cancelled`, `cancelled: true`. `testCancelBeforeRunIsDeterministic` asserts exactly this. |
| G3C-02 mid-run cancel keeps `cancelled == true` | PASS (code) / CAVEAT (test) | Loop-top check sets `cancelled = true` then `break` (l.165-167); post-loop `cancelled = cancelled \|\| plan.contains { statuses[$0] == .cancelled }` (l.498) and nil statuses are filled `.cancelled` (l.501). **The test still masks it**: `testCancelDuringRunKeepsCompletedResults` (Tests/ExecutionTests/ExecutionGraphTests.swift:503-542) asserts `cancelled \|\| results.count < nodes.count \|\| statuses.contains(.cancelled)`. If `cancelled` regressed to `false`, the break still leaves `results.count < 41` → test passes. Only the pre-cancel test is deterministic; the mid-run contract has no deterministic assertion. |
| G3C-03 after-last cancel does not cancel a completed run | PASS | A cancel after the final node is never observed: the loop-top check has already run for every node, `cancelled` stays `false`, and no `.cancelled` status can exist from this run — `.cancelled` is assigned only at l.142/l.501, and cache entries can never carry it (only `succeeded`/diagnostic statuses, l.375-380). Generic completion path returned unchanged. |
| G3C-04 `addInput` returns nil while running | PASS | `WorkspaceModel.addInput` now `async -> NodeID?` with `guard guardNotRunning() else { return nil }` before `pin` (l.374-375); warning status message set. All call sites updated: `WorkspaceSnapshotRunner.swift:73,75` (`guard let … else { throw SnapshotError.noNode }`), tests use `XCTUnwrap`. |
| G3C-05 toolbar Add Data / ⌘O guarded | PASS | Button `.disabled(model.runPhase == .running)` + running-specific `.help` (WorkspaceRootView.swift:103-107); `openImport()` refuses with a warning message (l.271-277). `testAddInputIsBlockedDuringRun` exists (WorkspaceModelTests.swift:482-494) and asserts nil + `sources.isEmpty`, then not-nil after `.idle`. |
| G3C-06 normal import when idle; 26 UI tests | PASS | Local run: `WorkspaceModelTests` 25 tests + `WorkspaceSmokeTests` 1 = **26**, 0 failures; guard only trips on `.running` and the test proves the idle path still accepts. |
| G3C-07 preview race releases ad-hoc handle, no stale outcome | PASS / minor residual | On completion, `if self.draftNodeID != nodeID { Task { await executionEngine.releasePreview(nodeID: nodeID) }; return }` before assigning `previewOutcome` (l.736-743) — release precedes any store, so the moved-selection case is fixed; `releasePreview` unpins + removes (`ExecutionEngine.swift:529-533`). Residual: no generation token, so select-away-select-back (ABA) before an in-flight preview completes can still store that stale outcome (and `previewTask?.cancel()` does not abort the awaited body). No test covers this race. |
| G3C-08 export copy no longer names an unknown source | PASS / minor residual | `ExportSheetView.swift:152` "— source files are never modified or overwritten."; overwrite dialog l.430 "Original source files are never modified or overwritten." No `sourcePathDisplay` interpolation remains. `sourcePathDisplay` falls back to the protected URL, then "N source files (protected)", then "Unknown source (recorded at import)". Blocking intact: `protectedSourcePaths.contains(destination)` then per-dataset `sourceURL` canonical equality (DataEngine.swift:647-653), UI `destinationMatchesSource`/`sourceBlocked` (ExportDraft.swift:107-112,182-184). Residual: "never" is still absolute; if no URL was recorded (`sourceURL == nil`, no protected paths) a same-path destination is undetectable, so the claim is not provable in that state. No unit test for the new `sourcePathDisplay` branches. |
| G3C-09 G1 regressions (spot check) | PASS | G1C-01: `testPipelineExportCannotOverwriteSourceByUIOrEngine` passes; session-wide deny-list + per-dataset check present. G1C-03: `testRunStaleAlsoRunsDownstreamNodes` passes; `markStale` unions downstream. G1V-02: ⌘O `.keyboardShortcut("o", modifiers: .command)` intact, run `.keyboardShortcut("r")`, ⌘⇧A/⌘./⌘E unchanged. |
| G3C-10 suite + tree | PASS | `bash scripts/verify.sh` exit 0: "Executed 330 tests, with 0 failures" (135.2 s). Locally reproduced, not merely the lead's claim. |

## Commands (all in repo root)

```
git rev-parse HEAD            -> bd80f353f3fb18b4f02e573caee5991cdb08218b
git status --porcelain        -> (empty)
bash scripts/verify.sh        -> Executed 330 tests, with 0 failures (exit 0)
grep -c "func test" Tests/WorkspaceUITests/WorkspaceModelTests.swift -> 25
git show bd80f35 -- Sources/ Tests/WorkspaceUITests/WorkspaceModelTests.swift (delta read)
```

## Independence

I did not implement P3/REM-1 or the post-round-2 fixes. Verified from source, tests and the
suite only; I wrote exactly `docs/phase-3/gate-report-round3-contract.md` and nothing else.
Round-2 visual findings were not re-audited (out of scope for this delta).
