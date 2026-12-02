# Gate P2 — UI Explore, round 1 (contract/architecture review)

- **Date:** 2026-12-02 (Asia/Jakarta)
- **Reviewer:** independent agent `gate-contract` — did not write the reviewed code, fresh context (§7 review)
- **Reviewed commit:** `4891ca4` (code/evidence), ledger `05a2dad`; base `a82a543` (handoff)
- **Nature:** read-only. The only file written is this report. Adversarial probes ran in a `/tmp` copy of the repo (extra `ProbeTests` target, public API only); the workspace tree was not modified.
- **Verdict:** **FAIL** — 0 blocking, 5 major, 13 minor. P3 should not start until at least M-01..M-05 are remediated and re-reviewed.

---

## 1. Scope and commands

Scope: `Sources/DataPrepApp/`, `Sources/ExploreUI/`, `Tests/ExploreUITests/`, `Package.swift`, `scripts/verify.sh`, `scripts/ui-snapshots.sh`, evidence claims in `docs/phase-2/ui-evidence/`. Engine sources read only.

| Command | Exact result |
|---|---|
| `git log --oneline -3` | `05a2dad` ledger, `4891ca4` UI, `a82a543` handoff |
| `git diff --stat a82a543..HEAD -- docs/design` | empty (0 lines) |
| `git diff --stat a82a543..HEAD -- Sources/DataEngine Tests/DataEngineTests Tests/DomainTests Tests/PersistenceTests Sources/Domain Sources/Persistence` | empty (0 lines) |
| `grep -h "func test" Tests/ExploreUITests/*.swift \| wc -l` | **32** (14 model + 13 formatting + 5 token) |
| `ls docs/phase-2/ui-evidence/*.png \| wc -l` | **24** |
| `./scripts/verify.sh` | **exit 0**; tail: `Executed 236 tests, with 0 failures (0 unexpected) in 28.540 (28.576) seconds`; build precedes test under `set -euo pipefail`; `.build/debug/DataPrepApp` exists |
| `sandbox-exec -p '(version 1)(allow default)' true` | exit **71** → the new fallback path in `scripts/verify.sh:14-24` is the path that ran |
| `/tmp/dp-probe/repo`: `swift test --disable-sandbox --filter ProbeTests` | 7 probes; **A/E/F/G pass, B/C/D/H fail** (details below) |
| `git status --short` (after this review) | only untracked gate reports (mine + the separate visual reviewer's); no product/test/design changes by me |

---

## 2. Exit criteria

| Criterion | Status | Evidence |
|---|---|---|
| App target + 4-region shell builds | **PASS** | `Package.swift:35-38`; `swift build` green; app binary built |
| Golden path import→preview→profile→export | **PASS** | `ExploreModelTests` golden path; probes E/F/G |
| State P0/P1 per `state-inventory.md` | **PARTIAL** | evicted/source states implemented, but auto-eviction tombstone stale (M-03), cancel-during-full-load broken (M-04), partial export undisclosed (M-05) |
| No DataFrame in view/model state | **PASS** | grep: no `DataFrame`/`TabularData` in UI; `ExploreModel` stores handles/metadata/`PreviewPage`/`ProfileResult`/settings only (`ExploreModel.swift:1-7`) |
| Pin contract DEC-BRIEF-9 | **PASS** | pin-new-before-unpin-old (`ExploreModel.swift:286-293`, `350-355`, `479-483`); active pinned; Unpin active disabled (`425-433`, `ExploreRootView.swift:455-458`, `168-172`); evict active rejected (`404-422`). Order itself is not test-proven (m-13) |
| Preview contract (cells/rowIDs/filter/sort/search/offset/debounce/cancel) | **PARTIAL** | null/empty/invalid, rowIDs and preview-only sort pass (`ExploreModelTests:95-162`); filter leak on switch (M-02), cancel offset (m-01), `page.limit` ignored (m-08) |
| Import contract (§4.2, 5,000 draft lifecycle, replay, report) | **PARTIAL** | probe F (no handle leak) and G (limit cleared) pass; cancel during full load broken (M-04); "Other" delimiter/invalid-value policy gaps (m-09) |
| Profile contract (basis, progress/cancel, top values) | **PARTIAL** | sampled/exact tests pass (`ExploreModelTests:185-207`); partial wording, stale profile during switch, cancel-mode restore (m-06/m-07) |
| Export contract (inherit, source protection, overwrite, artifact) | **PARTIAL** | probe E source protection pass; overwrite two-step pass (`ExploreModelTests:299-335`); partial disclosure missing (M-05); engine TOCTOU (m-10) |
| Lifecycle (evict/reload/source changed/missing) | **FAIL** | M-01 (reload of non-active corrupts active), M-03 (auto-evict not reflected) |
| A11y A1–A12 | **PARTIAL** | identifiers/labels/progress value exist; A1 keyboard-only and A3 error-focus not demonstrated; native roles/VoiceOver deferred (F-21, allowed) |
| 32 tests assert state/values, deterministic | **PARTIAL** | tests assert real counts/cells; temp dirs + teardown; no weakened existing tests. Gaps: no test for M-01/M-02/M-03/M-04, cancel offset, Stop waiting; "pinned first" comment unproven |
| `./scripts/verify.sh` green | **PASS** | exit 0, 236/236 (204 pre-existing + 32 new) |
| Design frozen / prior work untouched | **PASS** | both diffs empty; only new UI files, `Package.swift`, scripts, docs |
| D6 "Export anyway" absent | **PASS** | no UI string/action; a comment at `ExportDraft.swift:7` only (overclaim wording, m-15) |

---

## 3. Findings

### MAJOR

**M-01 — Reloading a non-active dataset mutates the active dataset's phase/page; success also steals active.**
Evidence: `ExploreModel.reload(handle:)` has no `handle == activeHandle` guard (`ExploreModel.swift:466-521`): on failure it sets global `phase = .sourceChanged/.sourceMissing/.evicted` (`498-519`) and clears `page`/`profileResult` (`513-514`); on success it sets `activeHandle = handle` unconditionally (`484`) and unpins the old active.
Repro (probe B, `/tmp/dp-probe/repo/Tests/ProbeTests`): active `b.csv` resident; evict non-active `a.csv`, delete `a.csv`, `await model.reload(a)` →
`phase=sourceMissing(".../a.csv")`, `active=b.csv`, `b` still resident, preview page discarded. Test assertions "phase == .resident" and "page != nil" failed.
Requirement: `state-inventory.md` §4 (source changed/missing is the active dataset's banner), `prototype-hooks.md` §8, card DoD "pin/evict/reload contract benar".
Impact: after right-click → Reload on another tombstone, the active dataset's grid disappears and the UI claims the active source is missing; a successful reload silently switches datasets without resetting filters/profile.
Fix: restrict Reload to the active handle (or track per-source state); only mutate `phase`/`page`/`profileResult` when `handle == activeHandle`; never reassign `activeHandle` in reload unless it is already active.

**M-02 — View state (filters/sort/search/hidden columns) survives `select(handle:)`; switching to a schema without those columns blanks the preview.**
Evidence: `adopt` resets `sort/filters/searchText/hiddenColumns` (`ExploreModel.swift:328-334`), but `select` does not (`356-373`); `makeQuery()` always forwards `filters/sort` (`594-604`); engine throws `columnNotFound` (`PreviewQuery.swift:131,154`).
Repro (probe C): import `orders.csv` (has `status`), import `other.csv` (no `status`), select orders, add filter `status = paid`, select other → `filters=["status"]`, `previewError="status"`, `page=nil` ("Preview failed" with a blank grid).
Requirement: `prototype-hooks.md` §4 (view-only state, offset/query contract), `state-inventory.md` S2; normal dataset switching is a P0 path.
Impact: a common flow (filter, then switch dataset) leaves a valid dataset unreadable until the user clears the view.
Fix: clear view state in `select` (as `adopt` does) or validate filters/sort/projection against the new schema and drop invalid ones.

**M-03 — Engine budget auto-eviction is not reflected in `sources`; the row stays "resident", cannot be selected, and Reload is disabled.**
Evidence: engine auto-evicts unpinned datasets during import/unpin (`DataEngine.swift:161` `evictIfNeeded`, `734-736`); the UI only refreshes the old active (`ExploreModel.swift:290-293`) and the evicted handle (`404-422`), never all sources.
Repro (probe H, 3 MB budget, 150k-row import): `sources` shows `a.csv:true` while `engine.runtimeMetadata` says `isResident=false`; `select(a)` sets status "Dataset was evicted" but leaves `a.csv` marked resident and does not show the tombstone (phase stays `.resident` of `b.csv`).
Requirement: `state-inventory.md` §2/§4 (evicted tombstone, Reload), DoD "pin/evict/reload contract".
Impact: after memory-pressure auto-eviction the sidebar lies; selecting the dataset fails; Reload is disabled because the UI still thinks it is resident. Only an accidental no-op `Evict` refreshes it.
Fix: refresh all source metadata after import/unpin/evict (or on select failure); on `pin` failure for a resident-looking source, refresh it and enter `.evicted`.

**M-04 — Cancel during "Load full file" does not cancel the import; the dataset is adopted after "Discard", which promises the project is unchanged.**
Evidence: the sheet's Cancel is not disabled while `draft.isFullRunning` (`ImportSheetView.swift:814-826`); `requestClose` only discards the preview (`858-866`); `loadFull()` starts an untracked `Task` and unconditionally calls `onFinished` on success (`886-896`); `onFinished` adopts the handle (`ExploreRootView.swift:52-55`); `ImportDraft.cancelAndCleanup` only cancels the *preview* task (`ImportDraft.swift:340-350`). Alert copy: "The project is unchanged" (`ImportSheetView.swift:96`).
Requirement: `state-inventory.md` §6.3 "Cancel bersifat atomik"; S1 cancel copy; D5.
Impact: user discards a long full load, sheet closes, then the dataset appears in the workspace anyway; the cancel contract and copy are false.
Fix: disable Cancel while full import runs (like Export), or hold/cancel the full-import Task and gate `onFinished`/adopt on a token or `Task.isCancelled`; adjust the alert copy.

**M-05 — A partial (preview-limited) dataset is exported without any partial disclosure, under a "counts exact" chip.**
Evidence: `ExportContext` carries `report` but no `isPartial`/`rowsRead` (`ExploreModel.swift:1081-1116`); `ExportDraft.warningLine` only uses diagnostics (`ExportDraft.swift:128-130`); `ExportSheetView` header always renders `StatusChip("counts exact")` (`ExportSheetView.swift:67`) and "Rows to export" = loaded count (`314-320`); `ExportContext.report` is not used to warn about `isPartial`.
Requirement: `flow.md` §1 names "export tampak 'lengkap' padahal partial" as a top failure mode; `state-inventory.md` §4 partial ("never claim 5,000 rows represent the population").
Impact: 5,000 of e.g. 5,500 rows can be exported and shipped as if complete; the only partial evidence was the grid banner on the previous screen.
Fix: carry `isPartial`/`rowsRead` in `ExportContext`; show "preview dataset — 5,000 loaded of 5,500 read (500 not loaded)"; label the row count as loaded rows; optionally require confirmation.

### MINOR

- **m-01 — "Stop waiting" leaves the pager advanced while the old page is still shown.** `cancelPreviewLoad` only cancels and clears loading (`ExploreModel.swift:731-735`); `nextPage` already set `offset=100` before the query (`747-754`). Probe D: `offset=100`, `pageFirst=0`, pager range "Rows 101–200 of 250". Requirement: `state-inventory.md` S2 cancel ("no permanent offset change"). Fix: snapshot/restore offset+page on cancel.
- **m-02 — Import-preview late result is guarded before pin/apply, not at apply time.** `runPreview` checks token/isCancelled once after `importCSV`, then pins and assigns without re-checking (`ImportDraft.swift:244-265`); cancellation between the check and assignment can still show a "cancelled" preview. Also the old task's catch writes `isPreviewRunning=false` even if a newer preview is running (`266-270`). Requirement: `prototype-hooks.md` §11 ("Stop waiting discards late results"). Fix: re-check token at apply; tag running state with the token.
- **m-03 — A3 error focus is not wired.** `ImportDraft.present` only sets a banner and announces (`366-383`); `ErrorPresentation.field` is only used for `.file` (`370`); no focus moves to `EX-IMP-ERROR`/the offending field. Requirement: `state-inventory.md` S1 error ("fokus pindah ke error summary"), `prototype-hooks.md` §9. The a11y checklist's A3 "PASS (implementation)" overclaims this.
- **m-04 — Required announcements are missing.** `onPreviewAnnounce` is declared (`ImportDraft.swift:42`) and invoked (`265`) but never assigned by the sheet/root → import-preview completion is never announced; evict, source changed/missing and full-import success do not announce either (`ExploreModel.swift:404-422`, `498-521`, `279-338`). Requirement: `prototype-hooks.md` §9 announcement list.
- **m-05 — Focus restore to the grid is requested before the sheet is dismissed.** `onFinished` calls `model.requestGridFocus()` while the sheet is still presented (`ExploreRootView.swift:52-56`); `dismiss()` follows (`ImportSheetView.swift:891`). No `onDismiss` re-request exists, so AppKit may restore the Add Data button instead. Requirement: `prototype-hooks.md` §9 ("Setelah sheet sukses: fokus ke grid"). Unverifiable headless; re-check natively.
- **m-06 — Profile state is not reset on dataset switch.** `select` does not clear `profileResult`/`isProfileRunning`/`profileProgress` (`ExploreModel.swift:342-400`); the previous dataset's statistics are rendered under the new schema during the awaited quick profile. `runFullProfile` cancellation restores `profileResult=previous` but forces `profileMode=.quick` even if previous was full (`864-873`); if the completion handler ever sees a different `activeHandle` it returns without resetting `isProfileRunning` (`856-881`), leaving a spinner with a no-op Cancel (probe A did not reproduce the race, so this is a residual risk, not a confirmed defect).
- **m-07 — Partial dataset wording in Profile.** "Quick profile samples the full dataset" (`Formatting.swift:525-527`) and "Row count is exact" (`InspectorView.swift:406-412`) are misleading for a 5,000/5,500 preview dataset; the engine basis only covers loaded rows.
- **m-08 — `PreviewPage.limit` is ignored.** The pager renders the hardcoded `previewPageSize` ("100 / page", `PreviewGridView.swift:656-661`) and `totalPages` divides by it (`ExploreModel.swift:257-260`). Contract §4.1 says display `page.limit` from the result; with a non-default `maxPreviewRows < 100` pagination/row-range labels would be wrong.
- **m-09 — Import settings gaps.** The "Other" delimiter button is a no-op (`ImportDraft.swift:71-76`, `ImportSheetView.swift:361-377`), so an arbitrary delimiter cannot be selected; the conversion warning tells the user to change the "invalid-value policy" (`ImportSheetView.swift:601`) but no such control exists (`invalidValuePolicy` has no UI; `EX.importInvalidPolicy` is unused). Requirement: `prototype-hooks.md` §3 (`EX-IMP-INVALID-POLICY`), §4.2 dialog.
- **m-10 — Export `.failIfExists` has a TOCTOU window (engine-owned).** `DataEngine` checks `fileExists` then `CSVExport.export` later writes the temp file and calls `replaceItemAt` if the path now exists, without re-reading the policy (`DataEngine.swift:642-650`, `CSVExport.swift:111-121`). A file created between check and write is silently replaced. UI correctly sends `.failIfExists` first; fix belongs in the engine (`O_EXCL`/re-check at rename).
- **m-11 — Native a11y roles/row index are not explicit.** Root/sidebar/grid use `.contain` + labels; there is no table/row/cell role, no row index and no dialog role (`Accessibility.swift`, `PreviewGridView.swift:459-469`). F-21 defers native evidence to P4, so this is a contract caveat, not a blocker. Also `DesignTokenTests.testContrastPairsMeetAA` measures the dark selection composite at 12% tint, while the actual `accentMuted` is 22% (`DesignTokens.swift:131-132`, `227-234`); recomputation gives 4.87:1 (still AA), but the test does not measure the rendered pair.
- **m-12 — Fixture/copy leakage and dead IDs.** The toolbar title is hardcoded `"Q1 Orders — Explore"` for every dataset (`ExploreRootView.swift:86`); `EX.query`, `EX.cellDetail`, `EX.importScope`, `EX.importInvalidPolicy`, `EX.dsRemove`, `EX.sourcePin` are defined but unused.
- **m-13 — Test/ledger claims that overstate coverage.** `testEvictReloadAndSourceSafetyStates` comments "Switching pinned the new dataset first" but only asserts final pinned flags (`ExploreModelTests:238-240`); the DataFrame audit is a top-level Mirror only (`85-90`); no tests cover M-01/M-02/M-03/M-04, preview-cancel offset, Stop-waiting or the auto-eviction path. `DesignTokenTests` is not evidence of "no new colours" beyond the sampled values.
- **m-14 — Sidebar still offers Reload on source-changed/missing tombstones.** The main lifecycle view correctly shows only Re-import (`ExploreRootView.swift:573-592`), but the context menu enables Reload for any non-resident source (`ExploreRootView.swift:463-466`), contradicting "jangan menawarkan Reload berulang" (`state-inventory.md` §4).

---

## 4. Overclaim audit

| Claim | Verdict | Evidence |
|---|---|---|
| "verify 236/236" (STATE/TASKS/README) | **TRUE** | my run: exit 0, 236/236 |
| "32 test UI baru" | **TRUE** | 32 test functions; 204 pre-existing unchanged |
| "tidak ada DataFrame di state" | **TRUE** | grep + value types |
| "D6 Export anyway tidak diimplementasi" | **TRUE in UI** | no action; the string exists in a comment (`ExportDraft.swift:7`), so README "string does not exist in the implementation" is strictly FALSE |
| "A11y A1–A12" | **PARTIAL** | A1 keyboard-only walkthrough and A3 error-focus are not demonstrated; A4/A5 live VoiceOver deferred to P4 (F-21 allows) |
| a11y checklist A1 "PASS (implementation)" | **OVERCLAIM** | no keyboard-only end-to-end run; only code paths |
| a11y checklist A3 "error banner … announced" | **OVERCLAIM** | state inventory requires focus move; code only announces and never focuses the banner/field |
| README image 09 "cancelled … quick profile restored" | **FALSE for the artifact** | snapshot sets `profileNotice=.cancelled` but leaves `profileResult` full/exact and `profileMode=.full` (`SnapshotRunner.swift:96-101`); the image shows exact stats under a "quick profile" banner |
| README image 05 "toolbar wraps (flow layout)" | **FALSE** | main toolbar is an `HStack` (`ExploreRootView.swift:83-152`); only the grid toolbar uses `FlowLayout` (`PreviewGridView.swift:216-317`) |
| README "every dataset/report/profile … comes from DataEngine" | **MOSTLY TRUE** | partial/evicted/changed/missing states are real; image 20 is a synthetic `present(ImportError.malformedRow(...))` after a successful preview (`SnapshotRunner.swift:201-209`), not a real failed import — not disclosed in §3 |
| "No mock Export anyway" | **TRUE in UI** | comment-only occurrence |
| "pin new before unpin old" in test comment | **UNPROVEN** | final state asserted only |
| "A7 contrast pairs measured" | **PARTIAL** | dark 22% selection composite is not measured by the test (still passes by recomputation) |

---

## 5. Verdict and gate recommendation

**VERDICT: FAIL (round 1).** 0 blocking, 5 major, 13 minor. The architecture boundary, source protection and core import/preview/profile/export wiring are real and mostly sound: no DataFrame leaks, all data through the `DataEngine` actor, source bytes unchanged, symlink/dot-dot destinations blocked, preview draft cleanly removed on cancel and partial upgrade, 236/236 green.

The gate cannot pass because the lifecycle contract fails in reachable, reproducible paths (M-01, M-03), dataset switching breaks the primary grid when a filter is active (M-02), Cancel during a full load adopts the dataset anyway (M-04), and a partial dataset can be exported as complete (M-05). These are not style; they contradict `state-inventory.md`/`prototype-hooks.md` and the card's "pin/evict/reload contract benar" DoD.

**Recommendation:** do **not** start P3. Open a remediation card (P2-REM-5) for M-01..M-05 plus m-01/m-03/m-04, with regression tests that fail before the fix:
1. reload non-active (failure + success) keeps the active dataset's phase/page;
2. select with a filter/sort from another schema yields a usable preview (or clears invalid view state);
3. budget auto-eviction updates the sidebar and lands on the evicted tombstone;
4. Cancel during full load prevents adoption (or is disabled);
5. partial dataset export shows loaded/read/not-loaded and cannot claim completeness.
Then re-run `./scripts/verify.sh` and re-review this gate round 2. If the owner chooses to ratify M-05 as a caveat, M-01..M-04 still require remediation.

---

## 6. Residual risks / manual checks

- Native VoiceOver, key-window focus and a true keyboard-only walkthrough (A1/A3/A4/A5/A10) are not verifiable in this headless session; F-21 accepts P4 evidence, but the A1/A3 wording must be downgraded until then.
- Focus restore after sheet dismissal (m-05) and the overwrite initial-focus behavior need a live desktop check.
- Visual: screenshot 09 (cancel state) and 20 (synthetic error) do not represent the states their captions claim; main toolbar at 1100 and date/decimal cell copy are for the visual reviewer/owner.
- Engine TOCTOU in `.failIfExists` (m-10) is narrow but is a destination data-safety gap; owner should decide whether to fix in the engine before claiming the §4.8 overwrite guarantee.
- Tests are deterministic (temp dirs, teardown, no sleeps in `ExploreUITests`); the probe package used `/tmp` only and is disposable. The profile-switch race (m-06) was not reproduced under the tested timing and remains a static risk.
