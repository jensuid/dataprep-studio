# Gate P2 — UI Explore, round 3 (contract/architecture review)

- **Date:** 2026-12-02 (Asia/Jakarta)
- **Reviewer:** independent agent `gate-contract` (fresh round-3 role; did not write the code under review)
- **Baseline:** `ffd7339` (REM-6, which also carries the REM-5 remediation after history rewrite) + ledger `8984ff1`, on top of `05a2dad`
- **Nature:** read-only for product/tests/Package/design. Only this report was written. Probes ran in a disposable `/tmp` copy (extra `ProbeTests` target, public API only).
- **Verdict:** **PASS-WITH-CAVEATS** — 0 blocking, 0 major, 12 minor/backlog. **P3 may start after the owner ratifies the caveats** (same model as the engine gate).

---

## 1. Commands and exact results

| Command | Exact result |
|---|---|
| `./scripts/verify.sh` | **exit 0**; head: `verify: sandbox-exec unavailable — falling back to --disable-sandbox`, `verify: swift build`; tail: `Test Suite 'All tests' passed … Executed 245 tests, with 0 failures (0 unexpected) in 43.741 (43.804) seconds` |
| `git log --oneline -4` | `8984ff1` ledger, `ffd7339` REM-6, `05a2dad`, `4891ca4`; no `be9c524`/`18ee58f` |
| `git ls-files \| grep -c '\.build'` | **0** |
| `git ls-files \| grep -Ec '(^\|/)\.build\|/build/\|DerivedData\|\.o$\|\.app/\|\.swiftmodule$'` | **0** |
| `git rev-list --all --objects \| grep -c '\.build'` | **0** |
| `git cat-file -e be9c524^{commit}` / `18ee58f` | both **fatal: Not a valid object name** (rewritten history objects gone); `.git` = 25 MB |
| `.gitignore` | contains `/.build*/` (line 23) |
| `git diff --stat a82a543..HEAD -- docs/design` | empty |
| `git diff --stat 05a2dad..HEAD -- Sources/DataEngine` | `DataEngine.swift`, **+5 lines only** (no engine test file changed) |
| `git diff --numstat 05a2dad..HEAD -- Tests/ExploreUITests` | **254 insertions, 0 deletions** (no weakened prior test) |
| `grep -h "func test" Tests/ExploreUITests/*.swift \| wc -l` | **41** (37 + 4 REM-6) |
| `ls docs/phase-2/ui-evidence/*.png \| wc -l` | **33** |
| `/tmp/dp-probe3`: `swift test --disable-sandbox --filter ProbeTests` | **9/9 pass** (B1, B2, C1, C2, D, H, I, J, K) |
| `/tmp/dp-probe3`: `ReadOnlyExportProbe` | pass: read-only parent → `error=Could not write…`, `artifact=nil`, no leftovers |

Working tree at review start: clean. I wrote only this report.

---

## 2. Criteria and round-2 remediation status

| Round-2 item | Status | Evidence |
|---|---|---|
| **B-01 folder destination** — UI and engine must reject a directory; no `replaceItemAt` on a folder; regression test | **PASS** | `ExportDraft.destinationIsDirectory` + validation/canExport/export guards (`ExportDraft.swift:105-115`, `179-208`); engine guard before any write (`DataEngine.swift:648-652`); probe J: `isDir=true, canExport=false, validation msg, existingInfo=nil, awaiting=false, artifact=nil`, engine `invalidOperation`, folder preserved and empty; test `testFolderDestinationIsRejected` |
| **M-02R** — evicted switch and reload reset filters/sort/search/profile; regression test | **PASS** | evicted branch resets search/filters/sort/hidden/profile/running (`ExploreModel.swift:412-431`); probe C2: `phase=evicted filters=0 sort=nil running=false` then `phase=resident error=nil page=true`; test `testEvictedSwitchAndReloadResetFilters` (would fail on old code) |
| **M-06** — build tree purged from index and history; ignored | **PASS** | 0 tracked build files; `git rev-list --all --objects` 0 `.build`; old commits invalid; `.gitignore /.build*/`; `.git` 25 MB |
| Profile-state reset (`isProfileRunning`/progress) | **PASS** | `adopt` and both `select` branches set false/nil (`ExploreModel.swift:322-334`, `380-395`, `416-421`); probe K: `running=false progress=nil`; test `testProfileRunningStateResetsOnSwitch`. Note: flag reset does not cancel the old `profileTask` (m-01) |
| Evidence 30 real write failure | **PASS (state)** | `SnapshotRunner` uses a `/tmp` parent with `0o555`; independent probe reproduces the exact state: error banner, no artifact, no partial temp, source unchanged. I could not view the PNG (model has no image input); visual ownership remains with the other reviewer |
| Evidence 31/33 policies/types, 26 empty-string | **PASS (code)** | `31`/`33` use `demoScrollAnchor` `form-malformed`/`form-types` (`SnapshotRunner.swift`); `26` selects the first `.emptyString` cell via `page.cells` (`SnapshotRunner.swift:279-292`). Image contents are the visual reviewer's scope |
| M-01 non-active reload isolation | **PASS** | probes B1/B2: active `b.csv`, phase `.resident`, active page preserved, warning status on failure; non-active success does not steal active |
| M-03 auto budget eviction visible | **PASS** | probe H: UI `isResident=false` = engine; select → `.evicted`, page nil |
| M-04 Cancel during full import | **PASS (code)** | Cancel disabled while `isFullRunning` + `requestClose` guard (`ImportSheetView.swift:877-878`, `910-916`); no automated test (m-11) |
| M-05 partial export | **PASS** | probe I: `isPartial=true`, `rowsRead=10`, warning, artifact 4 rows; UI banners/header (`ExportContext`, `ExportSheetView`) |
| Stop-waiting offset, custom delimiter, invalid policy, error focus, toolbar title | **PASS** | probe D offset 0; probe K custom `^`; picker `EX-IMP-INVALID-POLICY`; error focus wiring; title "Explore" |
| Engine guard limited; existing engine behavior/tests unaffected | **PASS-with-caveat** | 5-line guard only; full 245-test suite incl. all engine tests passes; no engine test file changed. Caveat m-01: change is post-`p2-engine-gate` and not recorded in the ledger |
| Verify / tests / boundaries | **PASS** | 245/245; 41 UI; design diff empty; no prior test weakened; no tracked artifacts |

---

## 3. Findings

### BLOCKING / MAJOR
None.

### MINOR

- **m-01 — Engine changed after the engine gate without a ledger/decision entry.** `DataEngine.swift` now contains the directory guard (5 lines), but `STATE.md:38` still records the engine gate at code `67b7164` / 196/196 and does not mention this post-gate delta. The change is correct and covered by the full suite, but the tag `p2-engine-gate` no longer describes HEAD’s engine. Record the delta (decision log/STATE) or re-ratify the engine scope. Also, the regression check lives in `ExploreUITests` (`testFolderDestinationIsRejected`), not `Tests/DataEngineTests`; acceptable coverage, but the engine suite does not own its guard.
- **m-02 — Low-level `CSVExport.export` is still unguarded for directories.** `CSVExport.export` remains public and still chooses `replaceItemAt` when the path exists (`CSVExport.swift:111-118`); only `DataEngine.exportCSV` has the new directory guard. The app path is safe; a direct caller could still hit the visual B-01 data-loss behavior. Add the same guard in the writer (or make it internal).
- **m-03 — Directory/overwrite TOCTOU remains.** The engine checks the destination early, but a file/folder appearing between that check and the final `replaceItemAt` is still replaced silently (same class as the pre-existing `.failIfExists` race, `DataEngine.swift:642-650`, `CSVExport.swift:111-121`). Narrow, engine-owned; keep in backlog.
- **m-04 — Late import-preview result guard is unchanged.** `ImportDraft.runPreview` checks token/isCancelled once after `importCSV`, before pin/apply (`ImportDraft.swift:259-281`); “Stop waiting” can still apply a late preview in a narrow window. No regression test.
- **m-05 — Partial-dataset profile wording still misleading.** “Quick profile samples the full dataset” (`Formatting.swift:528`) and “Row count is exact” (`InspectorView.swift:396`) do not distinguish a 5,000/5,500 preview dataset.
- **m-06 — `PreviewPage.limit` is still ignored.** Pager shows `previewPageSize` and `totalPages` divides by it (`PreviewGridView.swift:663`, `ExploreModel.swift:253-263`), contrary to prototype-hooks §4.1 when `maxPreviewRows < 100`.
- **m-07 — Sidebar still offers Reload on source-changed/missing tombstones.** Context menu Reload is enabled for any non-resident source (`ExploreRootView.swift:464-466`), while the lifecycle view correctly offers only Re-import; repeated reloads without cause explanation remain possible.
- **m-08 — Announcements still incomplete.** Import-preview completion is now announced, but evict, source changed/missing and full-import success remain silent (`ExploreModel.swift` evict/reload/adopt paths).
- **m-09 — Cancel focus target.** Import sheet `onDismiss` always requests grid focus (`ExploreRootView.swift:49`); state-inventory S1 cancel says focus should return to Add Data. Harmless when no grid exists.
- **m-10 — Reload `isActive` is captured before awaits without revalidation.** A dataset switch during a reload could write the reloaded dataset’s schema into a newly active view (`ExploreModel.swift:492-512`). Not reproducible because `select`’s actor hops queue behind `engine.reload`; residual race.
- **m-11 — Remaining test gaps.** No automated test for M-04 (cancel during full import), late import-preview guard, announcements, or error focus; the new profile test uses the snapshot setter and does not cover task cancellation. The new M-02R/B-01 tests are real behavior tests (old code would fail).
- **m-12 — Native a11y evidence remains P4.** A1 is now honestly “implementation; live walkthrough P4”; A3/A4/A5/A10/A2 native key-window/VoiceOver checks are still headless. F-21 allows this, but the checklist’s “PASS” remains code-level for those items.

---

## 4. Overclaim audit

| Claim | Verdict | Evidence |
|---|---|---|
| `verify 245/245`; 41 UI tests; 33 PNG | **TRUE** | my run; 41 test functions; 33 files |
| Build tree purged from index and history; `/.build*/` ignored | **TRUE** | 0 tracked/tree objects; old commits invalid; `.git` 25 MB |
| “UI and engine regression tests” for B-01 | **MOSTLY TRUE** | one combined test (`testFolderDestinationIsRejected`) checks UI + engine; no new `Tests/DataEngineTests` test |
| Snapshot 30 real read-only write failure | **TRUE (state)** | independent probe reproduced error/no artifact/no leftovers; image not inspected (no image input) |
| Snapshot 31/33 policies/types; 26 empty-string | **CODE-LEVEL TRUE** | anchors/scroll and `.emptyString` selection verified in code; visual content owned by the other reviewer |
| Evicted switch/reload reset; profile reset | **TRUE** | probes C2/K and new tests |
| Engine change limited to directory guard | **TRUE** | +5 lines; full suite green; no engine test diff |
| Engine gate record still current | **FALSE** | STATE still says engine code `67b7164`; guard added in `ffd7339` (m-01) |
| A1/A3/A7 a11y PASS | **CODE-LEVEL** | A1 wording improved; native walkthrough/VoiceOver remains P4; A7 now says “documented pairs” and no pair fails |
| “No new tracked artifacts” | **TRUE** | 0 build/binary/object files |

---

## 5. Verdict and gate recommendation

**VERDICT: PASS-WITH-CAVEATS.** All blocking and major findings from rounds 1–2 are independently confirmed fixed: folder destinations are rejected in UI and engine (folder preserved, no artifact), evicted switch/reload resets view state, auto-eviction is visible, partial export is labelled, non-active reload is isolated, profile running state resets, and the 157 MB build tree is fully purged from index and history. 245/245 green, 41 UI tests, design/prior engine tests untouched.

The caveats are non-blocking: the 5-line engine guard was added after `p2-engine-gate` and is not recorded in the ledger (m-01); the low-level `CSVExport` writer and the check/write races remain engine backlog (m-02/m-03); and the remaining minors are the previously known UI/polish items (m-04..m-12). If the owner wants a completely unqualified PASS, m-01 should be recorded/ratified first; otherwise this gate can close as PASS-WITH-CAVEATS.

**Can P3 start? Yes, after owner ratification of these caveats.** No product blocking/major remains; P3 is no longer gated by an open UI defect. Recommended close-out: record the engine post-gate delta and the m-02..m-12 backlog in STATE/TASKS/decision log, then tag the UI gate.

---

## 6. Residual risks / manual checks

- Visual evidence 30/31/33/26 was not inspected here (the reviewer model has no image input); the other reviewer owns visual truth. Code/state paths for those images were verified.
- Native VoiceOver, key-window focus and keyboard-only walkthrough (A1/A3/A4/A5/A10) need a desktop session; F-21 defers them to P4.
- The engine directory guard is a post-engine-gate change; verify the owner agrees with the scope/record. `CSVExport` direct use and the check/write races stay in the engine backlog.
- `reload`’s stale `isActive` race (m-10) and the late import-preview guard (m-04) are static residuals not reproduced in probes; keep them in the backlog.
- Probe package and read-only fixture live under `/tmp` only and were not committed; the workspace remains clean except this report.
