# Gate P2 — UI Explore, round 2 (contract/architecture review)

- **Date:** 2026-12-02 (Asia/Jakarta)
- **Reviewer:** independent agent `gate-contract` (fresh round-2 role; did not write the code under review)
- **Baseline reviewed:** `be9c524` (REM-5) + ledger `18ee58f`, on top of `4891ca4`
- **Nature:** read-only for product/tests/Package/design. The only file written is this report. Probes ran in a separate `/tmp` copy (`ProbeTests`, public API only).
- **Verdict:** **FAIL** — 0 blocking, 2 major (1 residual + 1 new repository hygiene), 12 minor. P3 remains blocked.

---

## 1. Verification commands

| Command | Exact result |
|---|---|
| `./scripts/verify.sh` | **exit 0**; head: `verify: sandbox-exec unavailable — falling back to --disable-sandbox`, `verify: swift build`; tail: `Test Suite 'All tests' passed … Executed 241 tests, with 0 failures (0 unexpected) in 201.035 (201.134) seconds` |
| `git diff --stat a82a543..HEAD -- docs/design` | empty |
| `git diff --stat 4891ca4..be9c524 -- Sources/DataEngine Tests/DataEngineTests Tests/DomainTests Tests/PersistenceTests Sources/Domain Sources/Persistence` | empty |
| `grep -h "func test" Tests/ExploreUITests/*.swift \| wc -l` | **37** (32 previous + 5 new) |
| `ls docs/phase-2/ui-evidence/*.png \| wc -l` | **32** |
| `git diff 4891ca4..be9c524 -- Tests/ExploreUITests` | +139 lines only (no weakened/removed existing tests) |
| `/tmp/dp-probe2/repo: swift test --disable-sandbox --filter ProbeTests` | **9 probes, 1 failure (C2)**; details §3 |
| `/tmp/dp-probe2`: `ExportDirectoryProbe` | pass: directory destination → `awaitingOverwrite=true`, `error=nil`, `artifact=nil` |

---

## 2. Round-1 criteria and remediation status

| Round-1 item | Status | Evidence |
|---|---|---|
| M-01 non-active reload must not disturb active view | **PASS** | `reload` now captures `isActive` and only mutates phase/page/pin in the active branch (`ExploreModel.swift:481-558`); probe B1: active `b.csv`, phase `.resident`, page rowIDs unchanged, warning status; probe B2: non-active success keeps `b.csv` active and `a.csv` resident |
| M-02 dataset switch resets filters/sort/search/profile | **FAIL (partial)** | resident switch works (probe C1/K, new test `testSelectResetsFilterFromPreviousSchema`); **evicted switch does not reset** — probe C2 fails (§3) |
| M-03 auto budget eviction visible in sidebar/tombstone | **PASS** | `refreshAllSources` after import/select/evict/pin/reload/upgrade; probe H: UI `isResident=false` matches engine; select shows `.evicted`, page nil; new test |
| M-04 Cancel during full import | **PASS** | Cancel `.disabled(draft.isFullRunning)` + `requestClose` guard (`ImportSheetView.swift:877-878`, `910-916`); no adoption-after-discard path remains. No automated test |
| M-05 partial dataset export labelled | **PASS** | `ExportContext.isPartial/rowsRead` (`ExploreModel.swift:993-1000`, `1147-1179`); header chip, form/success banners (`ExportSheetView.swift:67-72`, `353-363`, `528-533`); probe I: warning present, artifact rowCount 4 of 10 read, file = header + 4 rows |
| m-01 Stop-waiting offset restore | **PASS** | `if let page { offset = page.offset }` (`ExploreModel.swift:785-790`); probe D: offset 0, page 1 |
| m-03 error focus | **PASS (code)** | banner is focusable with `.focused(.error)` + `onChange(banner)` (`ImportSheetView.swift:64-100`); native focus not verified headless |
| m-04 announcements | **PARTIAL** | `onPreviewAnnounce` now wired (`ExploreRootView.swift:275-278`); evict, source changed/missing, full-import success still announce nothing |
| m-05 focus restore to grid | **PASS (code)** | sheet `onDismiss` requests grid focus (`ExploreRootView.swift:49`); cancel path may target grid instead of Add Data (m-08) |
| m-06 profile-state reset | **PARTIAL** | resident branch resets result/mode/notice/progress, but **not `isProfileRunning`**; evicted branch does not reset profile mode/notice/progress; cancel now restores previous mode (`ExploreModel.swift:924-927`) |
| m-09 custom delimiter / invalid-value policy | **PASS** | `usesCustomDelimiter`/`setCustomDelimiter` (`ImportDraft.swift:28,73-94`); picker `EX-IMP-INVALID-POLICY` (`ImportSheetView.swift:544-566`); probe J; new test |
| m-12 hardcoded title / dead IDs | **PARTIAL** | title now "Explore" (`ExploreRootView.swift:86`); several `EX.*` IDs still unused (query/cellDetail/dsRemove/sourcePin) |
| Build + tests, design/prior code untouched | **PASS** | 241/241; both diffs empty; only UI files/tests/evidence/ledger changed |

---

## 3. Findings

### MAJOR

**M-02R (residual of round-1 M-02) — switching to an evicted dataset keeps the previous filter/sort/search; reloading it then fails.**
Evidence: `select`'s resident branch resets `searchTask/searchText/filters/sort` (`ExploreModel.swift:367-383`), but the evicted branch (`:414-431`) only clears `page/previewError/profileResult/offset/selection`; `reload`'s active-success branch (`:500-512`) does not reset them either. `makeQuery()` forwards them (`:650-660`), and the engine throws `columnNotFound` (`PreviewQuery.swift:131,154`).
Repro (probe C2): import `a.csv` (`id,a,b`), import `b.csv` (`order_id,status,total`), select `b`, evict `a`, add filter `status=paid`, `select(a)` (evicted) then `reload(a)` →
`PROBE C2a: phase=evicted filters=["status"]`; `PROBE C2b: phase=resident filters=["status"] error=Optional("status") page=false`.
Requirement: `prototype-hooks.md` §4 (view-only query state), `state-inventory.md` S2, and the ledger's own "filter/sort direset saat ganti dataset".
Impact: after switching to a tombstone and reloading it, the grid shows "Preview failed: Column not found: status" and no rows until the user clears the view; it is a designed navigation path (sidebar → Reload).
Fix: use one reset helper for both `select` branches and `reload` success (or validate filters/sort/projection against the new schema and drop invalid ones). Add a regression test for the evicted → reload path; the current new M-02 test only covers resident→resident.

**M-06 (new, repository hygiene) — REM-5 committed a 157.5 MB SwiftPM build directory (`.build-dsh2/`, 2,385 files) into git.**
Evidence: `git ls-tree -r -l be9c524 .build-dsh2` → **2,385 files / 165,129,148 bytes**; contains compiled `DataPrepApp` (11.3 MB), the test bundle (14.3 MB), ModuleCache `.pcm` files, `build.db`, and `.d`/link files with absolute host paths (`/Volumes/JensData/...`, `/Users/jensu/...`). `.gitignore` still ignores only `.build/` (`.gitignore:5`). `git status` is clean because the tree is tracked.
Requirement: repo baseline hygiene (`.gitignore` intent; the official verify path uses `.build/`); no build artifacts belong in a milestone commit.
Impact: 157.5 MB bloat per clone, machine-specific paths leaked, noisy diffs for every future change, and a misleading baseline for the next phase. It does not change test results (`verify.sh` uses `.build`).
Fix: `git rm -r --cached .build-dsh2`, add `.build-dsh2/` (or `/.build*/`) to `.gitignore`, commit. History rewrite if the owner wants the size gone; otherwise record it as a known history cost.

### MINOR

- **m-01 — Evidence image 30 is not a write failure.** `SnapshotRunner` sets the destination to a directory (`SnapshotRunner.swift` "30" block); `ExportDraft.export` gets `exportDestinationExists` and sets `awaitingOverwrite` (probe: `awaitingOverwrite=true, error=nil, artifact=nil`), so the PNG shows the overwrite panel, not a write error. README claims "write error". Product gap exposed: a directory destination is confirmed as "Replace existing file?"; validate `isDirectory` and show a field error before the destructive step.
- **m-02 — Profile-state reset is incomplete.** `adopt` and both `select` branches do not reset `isProfileRunning` (`ExploreModel.swift:136`, only set in `runFullProfile`/snapshot setter); `select`'s evicted branch also leaves `profileMode/profileNotice/profileProgress`. A switch during a full profile can leave the running strip on another dataset; the completion guard then returns without clearing it (`:915-933`).
- **m-03 — Round-1 late-result guard is unchanged.** `ImportDraft.runPreview` still checks token/isCancelled only once after `importCSV`, before pin/apply (`ImportDraft.swift:259-281`); "Stop waiting" can still apply a late preview in the narrow post-check window. No regression test.
- **m-04 — Partial profile wording is still misleading.** "Quick profile samples the full dataset" (`Formatting.swift:528`) and "Row count is exact" (`InspectorView.swift:396`) do not distinguish a 5,000-of-5,500 preview dataset.
- **m-05 — `PreviewPage.limit` is still ignored.** Pager displays `previewPageSize` and `totalPages` divides by it (`PreviewGridView.swift:663`, `ExploreModel.swift:253-263`); contract §4.1 says show the result's `limit`, which matters if `maxPreviewRows < 100`.
- **m-06 — Sidebar still offers Reload on source-changed/missing tombstones.** `Button("Reload")` is enabled for every non-resident source (`ExploreRootView.swift:464-466`), while the active lifecycle view correctly offers only Re-import; this permits repeated reloads without a cause explanation.
- **m-07 — Announcements still incomplete.** `onPreviewAnnounce` is wired, but evict, source changed/missing and full-import success do not call `accessibilityAnnounce` (`ExploreModel.swift:404-558`, `270-340`); prototype-hooks §9 lists them.
- **m-08 — Cancel focus target.** Import sheet `onDismiss` always requests grid focus (`ExploreRootView.swift:49`); the state inventory says cancel should return focus to Add Data. Harmless when no grid exists, but not the specified behavior.
- **m-09 — A11y claims remain stronger than the evidence.** The checklist marks A1/A3 PASS "implementation" without a keyboard-only walkthrough or native focus check; A7 says all used pairs are measured, but `DesignTokenTests` still measures the dark selection at 12% while `accentMuted` is 22% (`DesignTokens.swift:131-132`; recomputation 4.87:1, still AA). F-21 permits native deferral, but the PASS wording should say code-level.
- **m-10 — `reload` captures `isActive` before awaits without revalidation.** If the active dataset is switched during a reload (possible from the sidebar), the success branch would write the reloaded dataset's schema into the new active view (`ExploreModel.swift:481-512`). I could not reproduce it because `select`'s actor hops queue behind `engine.reload`; record as a residual race.
- **m-11 — Export `.failIfExists` TOCTOU is unchanged (engine).** `DataEngine.exportCSV` checks `fileExists`, then `CSVExport.export` silently `replaceItemAt` if the path appears later (`DataEngine.swift:642-650`, `CSVExport.swift:111-121`). UI correctly sends `.failIfExists` first; fix belongs in the engine.
- **m-12 — New regression tests are real but incomplete.** The 5 tests assert state (old code fails/compiles-red): reload non-active failure, resident filter reset, auto-eviction visibility, partial export, custom delimiter. Gaps: M-04 has no test; M-02 has no evicted-path test (C2); M-01 success is only probed here; the M-02 test sets `sort: nil`, so its `XCTAssertNil(model.sort)` is trivial. No test for error focus/announcements/offset stop-waiting.

---

## 4. Overclaim audit

| Claim | Verdict | Evidence |
|---|---|---|
| `verify 241/241`, 37 UI tests, 32 PNG | **TRUE** | my run; 32+5 test functions; 32 files |
| "filter/sort direset saat ganti dataset" (STATE) | **PARTIAL** | resident path only; evicted path fails (M-02R) |
| "profile-state reset" (remediation summary) | **PARTIAL** | `profileResult/mode/notice/progress` reset; `isProfileRunning` and evicted-branch profile state not |
| "write-failure" snapshot (STATE/README) | **FALSE** | destination is a directory → overwrite panel, not write error (m-01) |
| "refreshAllSources setelah auto-eviction" | **MOSTLY TRUE** | import/select/evict/pin/reload/upgrade covered; `remove`/draft cleanup unpin paths uncovered (no repro) |
| A1/A3 "PASS" a11y | **OVERCLAIM** | code-level only; no live keyboard walkthrough/native focus in this headless review (F-21 allows deferral, wording should match) |
| A7 "all used pairs measured" | **PARTIAL** | dark 22% selection composite not measured; actual 4.87:1 passes |
| D6 not implemented; only a comment mentions it | **TRUE** | `ExportDraft.swift:7` comment; no UI |
| "24×24 targets" | **TRUE for code** | `DSButtonStyle` clamps 24; icon/targets raised (visual ownership separate) |
| No build artifacts / clean commit | **FALSE** | `.build-dsh2` 2,385 files / 157.5 MB tracked (M-06) |
| Design frozen / prior code untouched | **TRUE** | both diffs empty |

---

## 5. Verdict and gate recommendation

**VERDICT: FAIL (round 2).** 0 blocking / 2 major / 12 minor. Four of the five round-1 majors (M-01, M-03, M-04, M-05) are genuinely fixed and verified by probes; the resident-dataset M-02 path is fixed. The gate cannot close because:

1. **M-02R residual:** the same view-state leak still breaks the evicted → reload path (probe C2), and the ledger claims a complete filter/sort reset.
2. **M-06 new:** 157.5 MB of build artifacts, binaries and absolute host paths were committed in `be9c524`; this is a repo-integrity regression unrelated to the UI behavior but part of the delivery.

**Can P3 start? No.** P3 remains blocked until a short REM-6 closes M-02R (evicted branch + reload, with a failing regression test) and M-06 (`git rm --cached`, extend `.gitignore`), then a round-3 confirmation. If the owner explicitly ratifies the narrow evicted-path M-02R as a caveat, the product is otherwise close; M-06 should still be cleaned before closing the milestone.

---

## 6. Residual risks / manual checks

- Native VoiceOver, key-window focus, keyboard-only walkthrough (A1/A3/A4/A5/A10) and the new error-focus behavior remain unverified in this headless session; F-21 permits P4 evidence but the checklist should not say PASS.
- Visual ownership (disabled-state contrast, banner `.contain`, 24×24 hit areas, toolbar geometry at 1100) is the other reviewer's scope; I did not read the visual round-2 report.
- The error-focus target is the banner container with `.focusable()`; confirm on a real key window that focus lands there and does not add a confusing extra stop around the Dismiss button.
- `reload`'s stale-`isActive` race (m-10) and the export `.failIfExists` TOCTOU (m-11) are residual but not reproduced; keep them in the backlog.
- The 5 new tests are deterministic (temp dirs, teardown, no sleeps in ExploreUITests). The /tmp probe package is disposable and does not affect the workspace.
