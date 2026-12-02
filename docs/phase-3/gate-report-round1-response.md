# P3 Gate Round 1 — Response / Remediation Evidence

> **Card:** TASK-P3-REM-1 · **Baseline reviewed:** `31ee50e` · **After:** see the fix commit
> **Gate reports:** `gate-report-round1.md` (consolidated), `-contract.md`, `-visual.md`
> **Verification after fixes:** `bash scripts/verify.sh` → **329/329, EXIT 0** (245 P2 + 59 Execution
> + 25 Workspace); evidence regenerated (16 PNG).

## 1. Blocking findings

| ID | Status | Fix | Regression evidence |
|---|---|---|---|
| **G1C-01** pipeline export can overwrite an original source CSV | **FIXED** | (a) `DataEngine` keeps a session **deny-list of every imported source path** and `exportCSV` rejects a destination matching any of them, regardless of the handle’s own `sourceURL`; (b) `ExportContext` carries `protectedSourceURLs` (all workspace sources), so `ExportDraft.destinationMatchesSource` pre-blocks the UI and shows the error; (c) no behavior change for input-node export. | `WorkspaceModelTests.testPipelineExportCannotOverwriteSourceByUIOrEngine`: UI `sourceBlocked`/`canExport == false`; direct engine call throws; source bytes unchanged (the gate probe previously destroyed 34→24 bytes). |
| **G1V-02** keyboard-complete W4/A1/A9 absent | **FIXED (implemented subset)** | Every step action is now in the inspector header **Step actions** menu (Configure, Run from here, Rename, Duplicate, Disable/Enable, Connect to…, Delete), keyboard-reachable via Tab/Enter; Export gets `⌘E`; outline rows are buttons with **↑/↓ `onMoveCommand`** selection and `@FocusState`-driven focus ring; Esc/⌘⇧A/⌘R/⌘. remain. The design’s `Shift+F10` pointer-context shortcut is **not** implemented; the Actions menu is the keyboard equivalent and `a11y-checklist` now says so instead of overclaiming. | Code paths in `WorkspaceInspectorView.actionsMenu`, `WorkspaceSidebarView` (`focusedNode`, `onMoveCommand`), `WorkspaceRootView` (`⌘E`). A2 downgraded to PARTIAL (system focus ring outside outline; native evidence P4). |

## 2. Major findings

| ID | Status | Fix | Evidence |
|---|---|---|---|
| **G1V-01** node title under status badge | **FIXED** | Status moved out of the title line into the bottom row (counts · warning · compact status), title gets full width; compact card labels (`ok`, `warn`, `fail`, `stale`, `run`, `queue`, `cancel`, `off`) keep the 168×72 card; full labels remain in outline/inspector/accessibility/help. | Regenerated screenshot 13 OCR: `Filter Rows`, `Select / Remove`, `Join` no longer overpainted; badge is a separate bottom-row element. This is a recorded C2 deviation for the 168 pt card (compact card label). |
| **G1C-02** edit/apply during run | **FIXED** | `canApply`/`canPreview` require `runPhase != .running`; `applyDraft`, `previewChanges`, `connect`, `disconnect`, `deleteNode`, `toggleEnabled`, `duplicateNode`, `addStep` are guarded by `guardNotRunning()` (info banner, flow unchanged). Position/title remain allowed (display-only). | `testApplyDuringRunIsBlockedAndDoesNotMutateGraph`. |
| **G1C-03** Apply stales only the node; Apply&Run skips downstream | **FIXED** | `applyDraft` marks `graph.downstream(node) ∪ node` stale; `applyDraft(runAfter:)` calls `run()` so the stale set (node + downstream) is executed. | `testApplyStalesDownstreamAndApplyAndRunRefreshesIt` (downstream output refreshed, stale empty). |

## 3. Minor findings

| ID | Status | Fix |
|---|---|---|
| G1C-04 cache leak on delete | **FIXED** | `deleteNode` calls `ExecutionEngine.invalidate(nodes:)`; test `testDeleteNodeReleasesExecutionCache`. |
| G1C-05 cancel after last node | **FIXED** | `cancelled` is true only if a planned node actually ended `.cancelled`; a completed run stays completed. |
| G1C-06 connect stales only target | **FIXED** | `connect` stales `downstream(target) ∪ target`; test `testConnectStalesTargetAndDownstream`. |
| G1C-07 disabled node without input `.idle` | **FIXED** | Engine sets `.disabled` first, keeps missing-input as diagnostic; `testDisabledNodeWithoutInputStaysDisabled`. |
| G1C-08 preview handle leak | **FIXED** | `ExecutionEngine.releasePreview(nodeID:)`; `WorkspaceModel.selectNode` releases the previous node’s ad-hoc preview handle. |
| G1C-09 test-count mismatch | **FIXED** | TASKS/STATE/evidence now say **25 UI tests** (24 model + 1 smoke); total 329. |
| G1C-10 false STATE export claim | **FIXED** | STATE backlog entry now records gate G1C-01 and the engine deny-list fix, not “safe (P2 protection)”. |
| G1V-03 resize does not refit | **FIXED** | `FlowCanvasView` calls `performFit()` on canvas size change (plus existing Fit/100 %/zoom). |
| G1V-04 running strip count | **FIXED** | `runningDescription` counts relevant (non-idle/disabled) steps; evidence 11 now reads **Running 3 of 6**. |
| G1V-05 running + stale contradiction | **FIXED** | Inspector stale banner/label suppressed while the node is `.running`/`.queued`; reappears when stale and idle. |
| G1V-06 ledger count | **FIXED** | Same as G1C-09. |
| G1V-07 README “bypass on card” | **FIXED** | README says opacity + `disabled` badge; bypass copy is inspector/a11y only. |

## 4. Deviations / needs owner awareness

1. **Compact node status labels** (`ok/warn/fail/stale/run/queue/cancel/off`) instead of full words on
   the card. Reason: full labels + 168 pt card caused G1V-01; full words remain in the outline,
   inspector, accessibility label and tooltip. Recorded as a C2 implementation deviation; no token
   changes.
2. **`Shift+F10` context menu is not implemented.** Keyboard path is the inspector Step actions menu.
   The FROZEN key map S-3 still shows Shift+F10; this should be re-worded at the next design touch or
   accepted as a documented implementation deviation.
3. P4 residuals unchanged: native VoiceOver/key-window evidence, undo/save/unified shell, row
   lineage, large-graph benchmark.

## 5. What was not changed

Design tokens/FROZEN layout (except the recorded compact-label deviation), P2 Explore behavior,
Domain/Operation vocabulary, engine operation semantics. No source file is written by Execution.
