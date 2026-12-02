# P3 Gate Round 2 — Contract / Correctness / Security (independent)

- **Commit:** `2cec3b3` (`P3/gate: round 1 FAIL + REM-1 remediation`) · **Date:** 2026-12-02 · **Card:** TASK-P3-GATE (round 2)
- **Scope:** verify the round-1 findings only (`gate-report-round1*.md`, `-contract.md`, `gate-report-round1-response.md`); no full re-audit.
- **Mode:** read-only. I wrote only this file. `git status` clean at start; `scripts/verify.sh` writes only build artifacts.

## Verdict: **PASS-WITH-CAVEATS**

The round-1 **blocking** finding (G1C-01 source overwrite) is genuinely closed at all three layers and holds
for a second join source; both **major** findings are closed for the operations they named (G1C-02) and for
the stale/Apply&Run contract (G1C-03). No round-1 blocking/major is unfixed, so this is not a FAIL.
Caveats: one unguarded graph mutation (`addInput`) during a run, a **new cancellation regression** introduced
by the G1C-05 fix, and two stale “source is not affected” strings.

| ID | Round-1 finding | Status | Evidence |
|---|---|---|---|
| **G2C-01** | G1C-01 pipeline export overwrites source (blocking) | **FIXED** | Engine session deny-list `DataEngine.swift:83,111,647-650`; `ExportContext.protectedSourceURLs` `WorkspaceModel.swift:940`; UI pre-block `ExportDraft.swift:103-105,175-178,210-212`; regression `WorkspaceModelTests.swift:346` (UI `sourceBlocked`/`canExport==false`, direct engine throws, source bytes unchanged). |
| **G2C-02** | G1C-02 edit/apply/preview during run (major) | **PARTIAL** | All enumerated paths guarded: `canApply`/`canPreview` `WorkspaceModel.swift:321-330`; `guardNotRunning` `:339-350`; addStep `:420`, connect `:483`, disconnect `:512`, duplicate `:539`, delete `:561`, toggle `:587`, applyDraft `:666`, preview `:700`; test `:377`. **Residual:** `addInput` (`:369-401`) is unguarded and the toolbar “Add Data” button (`WorkspaceRootView.swift:95`, ⌘O) stays enabled while `runPhase == .running`, so a new input node can still be added mid-run (new node only — it cannot receive the snapshot result; the round-1 corruption path itself is closed). |
| **G2C-03** | G1C-03 Apply stales only node; Apply&Run skips downstream (major) | **FIXED** | `applyDraft` stales `downstream(node) ∪ node` `WorkspaceModel.swift:684-686`; `runAfter` calls `run()` `:695`, which expands stale ∪ downstream `:777-786`; test `WorkspaceModelTests.swift:392` (downstream output refreshed, `stale.isEmpty`). |
| **G2C-04** | G1C-04 delete leaves cache pinned | **FIXED** | `WorkspaceModel.swift:578-579` invalidates `[nodeID]`; test `WorkspaceModelTests.swift:414` (cache nil after delete, green). |
| **G2C-05** | G1C-05 cancel after last node reported cancelled | **PARTIAL / REGRESSION** | After-last case is fixed (`ExecutionEngine.swift:497-503`). But `cancelled = plan.contains { statuses[$0] == .cancelled }` **overwrites** the mid-run signal set at `:165-167`, so a Cancel that lands between nodes now returns `cancelled == false` and leaves unexecuted plan nodes with **no status** (nil): `WorkspaceModel.applyOutcome` then keeps them `.queued`, sets `runPhase = .idle` and suppresses the “Run stopped…” message (`WorkspaceModel.swift:830-846`). The existing test accepts this by design (“cancelled **or** partial run”, `ExecutionGraphTests.swift:505-539`), so 329/329 stays green while the user-visible cancel state is wrong. |
| **G2C-06** | G1C-06 connect stales only target | **FIXED** | `WorkspaceModel.swift:495-496` `graph.downstream(from: target).union([target])`; tests `:433`, `:462`. |
| **G2C-07** | G1C-07 disabled+no-input reports idle | **FIXED** | `ExecutionEngine.swift:245-258` sets `.disabled` first, keeps missing-input as diagnostic; test `WorkspaceModelTests.swift:448`. |
| **G2C-08** | G1C-08 preview handle leak | **FIXED (race remains)** | `releasePreview` `ExecutionEngine.swift:530-535`; `selectNode` releases previous draft node `WorkspaceModel.swift:617-621`. Residual race: a preview task that finishes after the selection moved stores `adHocHandles[old]` after that release, so the handle can still leak until the old node is re-previewed; no test covers it (minor). |
| **G2C-09** | G1C-09/10 ledger (25 UI / 329 total, STATE claim) | **FIXED** | `grep -c "func test"` = 24 `WorkspaceModelTests` + 1 `WorkspaceSmokeTests` = **25 UI**; `TASKS.md:59,61`, `STATE.md:50,53` say 25 UI / 329. `STATE.md:144` now records G1C-01 + deny-list instead of “safe (P2 protection)”. No stale 17/18 claims outside the round-1 reports. |

## G1C-01 falsification attempts (none succeeded)

- **Second source / join:** deny-list is per imported path, not per handle, so every imported source (including the
  right side of a join) is protected; `ExportContext` carries `sources.compactMap(\.sourceURL)` (all input nodes).
- **Derived handles:** `storeDataset` creates `sourceURL: nil` (`DataEngine.swift:235-262`), which is exactly why
  the engine-level set is required — and it is consulted before any write (`:647-650`), independent of `ds.sourceURL`.
- **Canonicalization / symlink:** both sides use `standardizedFileURL.resolvingSymlinksInPath()` (`:987-989`,
  `ExportDraft.canonical`), and a destination symlink resolves to the source path → blocked. `CSVExport` only writes
  to a temp file then `replaceItemAt(url)` (`CSVExport.swift:111-116`), after the guard.
- **Reload/eviction:** `reload` re-reads the tombstone’s `sourceURL` and never writes (`DataEngine.swift:771-830`);
  it does not re-add the path, but the original `importCSV` already inserted it for the session (same engine instance).
- **Residual (not a path to source loss in normal use):** path compare is not case-folded (case-insensitive APFS
  typing a different case) and hardlinks are not inode-compared. Both need unusual user action; documented, not blocking.
- **Copy:** `ExportSheetView.swift:152` and `:430` still say the original source “is not affected” unconditionally;
  `:430` reads oddly for a nil-source pipeline draft (“Unknown source (recorded at import)”). Cosmetic, requirement not addressed.

## Regression check

- `bash scripts/verify.sh` → `Executed 329 tests, with 0 failures` · **EXIT 0** (build OK; test phase 172.2 s).
  UI suites: `WorkspaceModelTests` 24/24, `WorkspaceSmokeTests` 1/1. Full run, not PARTIAL.
- Normal Apply / Run / preview unaffected: the new `runPhase` guards only trigger when `.running`
  (`WorkspaceModel.swift:321-330,339-350`); tests `:135,:148,:161,:175,:291,:392` all green. Position/title
  edits remain allowed by design (`:520-537`) and `moveNode` still does not invalidate (`:175` test).
- Regression found: G2C-05 mid-run cancel state (above). Not covered by a green test because the test is deliberately loose.

## Commands run

- `git log --oneline -3` → HEAD `2cec3b3`, tree clean; `git status --short` empty.
- `grep -c "func test" Tests/WorkspaceUITests/*.swift` → `24`, `1`.
- `bash scripts/verify.sh` → 329/329, 0 failures, EXIT 0.
- Static inspection only for the guards/deny-list (no repo edits, no /tmp probe needed; the in-repo regression test
  already exercises the destroyed-source path and passed).

## Independence

I did not implement P3, TASK-P3-001/002, or TASK-P3-REM-1, and I modified nothing except this report.
Findings come from reading commit `2cec3b3` plus the existing tests; the only executable check was
`scripts/verify.sh` (build artifacts only). No claim here depends on work by the implementing agent beyond the committed code.
