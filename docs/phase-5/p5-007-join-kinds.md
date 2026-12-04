# TASK-P5-007 — Right / Full outer join

> **Status: DONE (2026-12-04)** · **Design contract:** `docs/design/FROZEN.md`
> §P5 Addendum (P5-A5/P5-A6, FROZEN 2026-12-04) + `docs/design/p5/addendum/`
> (`join-selector.md`, `flow-copy.md`, `state-inventory.md`, `a11y-keyboard.md`).
> · **Baseline:** `0749b58` (P5-006/P5-007 cards opened by the FROZEN addendum).
>
> **No `docs/design/` or token change.** `JoinKind` gains `right`/`full`, the
> project schema is bumped **v4 → v5** with the existing recoverable-backup
> migration, and the inspector selector/copy/diagnostics follow the FROZEN
> addendum. `Inner` and `Left` semantics, labels, 7-stat grid and footer are
> unchanged.

---

## 1. Scope delivered

| DoD | Result |
|---|---|
| `JoinKind` extension | `case inner, left, right, full` (persisted vocabulary; raw values unchanged for the old two). |
| Executor semantics | `right` keeps every right row (matched pairs + right-only rows); `full` keeps matched pairs, unmatched left rows in left order, then right-only rows in right order (**Q-C5 deterministic order**). NULL keys never match; duplicate keys still expand pairs; collision rules unchanged (`_right`, right join key dropped when the left has the same name). |
| Diagnostics | `JoinDiagnostics` fields unchanged. Right/full derive `Matched left = leftRows − unmatchedLeftRows` and `Matched right = rightRows − unmatchedRightRows` (Q-C12, no new engine field). `NodeExecutionResult.joinKind` records the kind that produced the result so a staged draft kind cannot relabel a stale result. |
| UI selector | Segmented **Inner / Left / Right / Full** (`Join type`; AX values `Inner join`, `Left join`, `Right join`, `Full outer join`), 24 pt target, full inspector width, staged draft only (no auto-preview/auto-run). |
| UI copy | Right/full helper + nullability lines; numbers shown only when the displayed result belongs to the draft kind and is not stale (never hard-coded fixture values). Right/full diagnostics use 8 rows and `Output rows (all right)` / `Output rows (both sides)`; inner/left keep the FROZEN 7 rows and `Output rows`. |
| Persistence | **Schema v5** (`ProjectSchema.current = 5`); v4 packages open unchanged with a sibling `.pre-migration-v4-*` backup; v5 round-trips right/full. |
| Source safety/export | Untouched: join never writes a source, export is a new file, protected-source rules unchanged. |

## 2. Semantics (locked in `JoinRightFullTests`)

| Kind | Kept rows | NULL columns | C2 fixture |
|---|---|---|---:|
| `inner` | matched pairs only | — | 153 |
| `left` | matched pairs + unmatched left (left order) | right columns for left-only | 400 |
| `right` | matched pairs + right-only (right order) | left columns for right-only | 180 |
| `full` | matched pairs + unmatched left (left order) + right-only (right order) | both directions | 427 |

C2 diagnostics: 400 left, 180 right, 153 matched left, 247 unmatched left,
27 unmatched right, 0/0 duplicate groups. Output column count 19 (12 left + 8
right − colliding `customer_id`).

## 3. Implementation map

| File | Change |
|---|---|
| `Sources/Domain/Models.swift` | `JoinKind.right/.full` + contract comment. |
| `Sources/Execution/OperationExecutor.swift` | `(left: Int?, right: Int?)` pair construction; unmatched-left inclusion for `full`; right-only tail; optional left values; summary base row by kind; deterministic order comment. |
| `Sources/Execution/ExecutionModels.swift` | `NodeExecutionResult.joinKind` (non-persisted). |
| `Sources/Execution/ExecutionEngine.swift` | Carries the join kind into graph/run and preview results. |
| `Sources/WorkspaceUI/OperationDraft.swift` | Node subtitle for all four kinds (`Right · customer_id`, `Full · customer_id`); inner/left unchanged. |
| `Sources/WorkspaceUI/OperationEditorView.swift` | Segmented 4-option selector, AX label/value, right/full semantic + nullability helper, edge-case copy (empty side, all-NULL keys), stale-aware numbers. |
| `Sources/WorkspaceUI/WorkspaceInspectorView.swift` | `JoinDiagnosticsView(diagnostics:kind:)`: inner/left grid untouched; right/full 8-row grid, output labels, formula helper, NULL-key sentence, `Applies to right and full joins too.` |
| `Sources/WorkspaceUI/FlowCanvasView.swift` | `WX.joinKind`. |
| `Sources/Persistence/ProjectModels.swift` | Schema v5 comment + `current = 5`. |
| `Sources/WorkspaceUI/WorkspaceP5JoinSnapshotRunner.swift` | **New** `--p5-join-snapshots` evidence runner (11 captures). |
| `Sources/WorkspaceUI/WorkspaceAccessibilityAudit.swift` | Join-types pass + challenge pass (see P5-006 report). |
| `Tests/ExecutionTests/JoinRightFullTests.swift` | **New** 9 engine tests. |
| `Tests/PersistenceTests/SchemaV5Tests.swift` | **New** 4 migration/round-trip tests. |
| `Tests/WorkspaceUITests/JoinSliceTests.swift` | **New** 3 UI/model contract tests. |
| Schema v3/v4 expectations | Updated from 4 → 5 where they assert the *current* schema (A4 note); historical migrations keep their v3/v4 assertions. |

## 4. Tests

`JoinRightFullTests` (9): right keeps every right row in right order; right with
empty left; all-NULL keys; full left-driven + right-only order; full both empty;
full all-NULL keys; right/full many-to-many warning; right different key name +
`_right` collision; C2 fixture parity (153/400/180/427, 19 columns,
`summary.rowsAdded`).

`SchemaV5Tests` (4): current is v5; v5 round-trips right/full; v4 inner/left +
aggregate/unpivot migrates to v5 with one byte-identical pre-migration-v4
backup and no second migration; plain v4 without joins opens.

`JoinSliceTests` (4): real model/engine fixture counts for all four kinds and
`joinKind` (including a **cache-hit run** preserving kind/diagnostics); staged
kind change does not run or mutate the applied node; full/right copy equations
(many-to-many and all-NULL fallbacks); node subtitles + `JoinKind.allCases`.

Plus the C2 challenge validator tests use right/full as negative cases
(`ChallengesTests.testOrdersCustomersFailsWithRightOrFullJoin`),
proving the shared semantics across cards.

## 5. Evidence

- **11 PNG** `docs/phase-5/ui-evidence/join/` (1280×820 / 1100×700, light/dark):
  inner baseline, inner 1100, left baseline, right config, right preview
  (8 stats + `Output rows (all right)`), right 1100 dark, full config, full
  preview (`Output rows (both sides)`), full 1100 dark, staged dirty right
  draft, right join with a real 0-row left input.
- Native AX (`--a11y-audit`): `ws.join.kind` is an `AXRadioGroup` with
  `Inner / Left / Right / Full` radio children and value `Right join` /
  `Left join`; see `docs/phase-5/ui-evidence/a11y/` (**899 AX / 98 identified
  / PASS** after gate remediation).
- `bash scripts/verify.sh`: **497/497** tests pass (P5-006 + P5-007 + HANG-1 regression).

## 6. Caveats / residual

- **A-B7 exactness:** inner/left keep the implementation's existing
  `Matched left rows` label and 7-row grid rather than renaming it to
  `Matched rows`; the FROZEN rule "inner/left do not change" wins.
- **`_right` visual example:** fixture C2 only exercises the dropped right join
  key (no non-key collision). `_right` is covered by
  `testRightKeepsDifferentKeyNameAndCollisionSuffix`; gate accepts the lack of
  a visual frame (R1-08).
- **Inner/left netral:** `Matched left rows` label and 7-row grid are the
  baseline implementation, not renamed to the addendum's `Matched rows`; gate
  accepts A-B7 (inner/left unchanged) over the prose mismatch.
- **No owner notice for schema v5:** per Q-C10, saving a project with right/full
  uses v5 silently; migration/backup is covered by tests, not a modal.
- **Cross join / fuzzy join / compare mode** remain non-goals.
