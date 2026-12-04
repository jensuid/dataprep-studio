# TASK-P5-006 — Guided challenges + validators

> **Status: DONE (2026-12-04)** · **Design contract:** `docs/design/FROZEN.md`
> §P5 Addendum (P5-A1…P5-A4, FROZEN 2026-12-04) + `docs/design/p5/addendum/`
> (`challenge-content.md`, `flow-copy.md`, `state-inventory.md`,
> `a11y-keyboard.md`). · **Baseline:** `0749b58`.
>
> **No `docs/design/` or token change.** Project schema is **v5** because
> P5-007 added right/full joins; P5-006 itself adds no schema vocabulary.
> The panel is a bottom in-flow tray (never an overlay/modal), does not open or
> run automatically, and never disables the workspace while a check runs.

---

## 1. Scope delivered

| DoD | Result |
|---|---|
| 3 curated challenges | C1 `clean the retail orders` (Phase 0 `dirty.csv`, repaired to 20,000 valid duplicate rows by the challenge loader — owner GATE-P5-C1), C2 `match orders to customers` (Phase 0 `orders_400` + `customers`), C3 `monthly expenses` (owner Q-C1 data-only 12 × 14 fixture, no longer pending). Objective/expected outcome/hints/copy follow the addendum; C3 hint 1 keeps `expense_id` + `team` (see caveat §6). |
| Validator = output only | New `Challenges` target: declarative checks over `Execution.ResultSnapshot` (row/column count, names, types, unique, NULLs, sums in exact cents, value/key sets, group counts/sums/order). It cannot read graph, node names, operation kind or click history. Two different valid orderings of the same table both pass (`testRetailChallengeOrderIndependence`). |
| Panel/entry | `flag.checkered` 24×24 in the Flow Outline header (+ status dot) and `Learn ▸ Guided challenges…` (`⌘⇧G`). Bottom tray: 32 pt header, expanded tray (header + body) ≤ 40 % of the 1100×700 minimum, scrolls internally; canvas/inspector stay visible. |
| Lifecycle | Empty → loading → ready (Not checked) → checking → passed / not yet / cancelled / result changed; collapsed keeps state; close keeps the challenge and the flag badge; Change returns to the picker without touching the flow; Finish closes on C3. |
| Start/Reset | Replace the flow as **one undo step**; native confirmation alerts (`Replace the current flow?`, `Reset this challenge?`) with the FROZEN copy and Cancel default. No auto-start, auto-apply or auto-run. |
| Hints | 3 progressive, session-only, no timer, no per-hint dismiss; header `Hints (n of 3)` and body `Show hint n of 3`; reset clears them. |
| Epoch honesty | A check captures `resultEpoch`; a graph/config/run change during the check discards the report and shows `Check again`; after a pass, any later flow edit also shows `Check again` instead of a stale `Passed`. |
| A11y/keyboard | Stable AX ids/labels/values for entry, panel, status, hints, check/cancel, Change/Reset/Collapse/Close, Next/Finish, check rows. Esc closes only from inside the tray; no `accessibilityViewIsModal`; every target ≥ 24×24. Native AX audit includes a challenge pass (passed state + check rows). |

## 2. Validator contract

`ChallengeValidator.validate(snapshot:challenge:)` returns per-check
`{title, expected, actual, passed}` + `passedCount/totalCount/allPassed`:

- Exact decimal arithmetic in **cents** (`Int((value * 100).rounded())`), no
  tolerance, canonical `1,234.56` formatting.
- `nullCount` distinguishes NULL from `""`; `keySet` proves no rows were
  dropped or invented; `valueCounts` compares exact distributions.
- Missing columns, non-numeric sums and count mismatches fail with an actual
  string; validator errors never become `Passed` (the UI shows
  `Could not check this result.`).
- No trimming/casting or auto-fix.

## 3. Challenge content (verified against the fixtures)

| | C1 `retail-clean` | C2 `orders-customers` | C3 `monthly-expenses` |
|---|---|---|---|
| Dataset | `dirty.csv`, 20,000 raw / **19,024 imported** | `orders_400.csv` 400×12 + `customers.csv` 180×8 | `monthly_expenses.csv` **12×14** |
| Starting graph | one input | two inputs, unconnected | one input |
| Checks | row 19,024; 19,024 distinct ids; apple 14,336 / banana 4,688; num decimal · 1,938 NULL · sum 849,040.38; date · 6,394 NULL; first-occurrence id set | row 400; 19 columns · `customer_id` once; 153 matched; 7 right columns 247 NULL; all 400 order ids; 400 distinct customer ids | 12 rows; `month`/`sum_amount`/`count_amount` types; month order; 12 per month; monthly totals 7,197.87…7,752.08; grand total 76,458.22 |
| Hints | 3 | 3 | 3 |

C2 numbers are also asserted by the P5-007 engine/UI tests; C3 totals are
asserted from the checked-in CSV in `ChallengeValidatorTests`.

## 4. Implementation map

| File | Change |
|---|---|
| `Sources/Execution/ResultSnapshot.swift` | **New** public typed `ResultCell`/`ResultSnapshot` (the only full-table read path; keeps `ExecutionTable` internal). |
| `Sources/Execution/ExecutionEngine.swift` | `snapshot(for:)` full typed output. |
| `Sources/Challenges/ChallengeModels.swift` | Challenge/check/assertion/report value types. |
| `Sources/Challenges/ChallengeCatalog.swift` | 3 definitions, objectives/expected/hints, import configs, checks. |
| `Sources/Challenges/ChallengeFixtures.swift` | Deterministic orders/customers/monthly writers; bundled C1 bytes; first-occurrence id set. |
| `Sources/Challenges/ChallengeValidator.swift` | Output-only evaluator + exact formatting. |
| `Sources/Challenges/Resources/dirty.csv` | Bundled Phase 0 bytes (C1 imports the file, not a regeneration). |
| `Sources/WorkspaceUI/ChallengeSession.swift` | Session value: open/collapsed, active id, load/check state, hints, report, previous report, target, epoch. |
| `Sources/WorkspaceUI/WorkspaceModel+Challenges.swift` | start/reset/next/picker/hints/check/cancel; target resolution; fixture directory fallback; announcements. |
| `Sources/WorkspaceUI/WorkspaceModel.swift` | `challenge`/`resultEpoch` state, epoch bumps, `replaceFlowForChallenge` (one undo step, old handles stay in history). |
| `Sources/WorkspaceUI/ChallengePanelViews.swift` | Tray, empty/active/result/hints/collapsed layouts, native confirmation alerts, AX ids. |
| `Sources/WorkspaceUI/WorkspaceSidebarView.swift` | Entry flag + status dot/value. |
| `Sources/WorkspaceUI/WorkspaceRootView.swift` | In-flow tray below the four regions. |
| `Sources/WorkspaceUI/FlowCanvasView.swift` | `WX.challenge*` identifiers. |
| `Sources/DataPrepApp/main.swift` | `Learn ▸ Guided challenges…` (`⌘⇧G`), `--p5-challenge-snapshots`. |
| `Sources/WorkspaceUI/WorkspaceP5ChallengeSnapshotRunner.swift` | **New** 18-capture evidence runner (+ reset-alert replica for offscreen evidence). |
| `Sources/WorkspaceUI/WorkspaceAccessibilityAudit.swift` | Challenge pass (start C2, left join, check, passed-state AX). |
| `Tests/ChallengesTests/ChallengeValidatorTests.swift` | **New** 10 validator/fixture tests. |
| `Tests/WorkspaceUITests/ChallengeSliceTests.swift` | **New** 8 lifecycle/undo/check tests. |
| `spikes/fixtures/monthly_expenses.csv` | **New** owner Q-C1 data-only fixture (12×14). |

## 5. Tests & verification

`ChallengeValidatorTests` (11): dirty bytes match Phase 0 **and** the repaired
challenge file is 20,000 valid rows / 19,024 ids; monthly fixture is 12×14 with
exact totals; C1 pass; C1 order independence; C1 fails without dedupe
(20,000 rows); C1 fails when dates are not converted; C1 fails when category is
not normalised; C2 pass with left join; C2 fails with right (180) and full
(427); C3 pass with unpivot+aggregate; C3 fails without aggregate (144 rows).

`ChallengeSliceTests` (8): C2 start loads two inputs and is one undo step; hints
progressive/capped/cleared by Change without touching the flow; left join passes
and right join becomes `Not yet` + `Check again` after an apply; disabled
reasons (input/no result); cancel keeps the flow and re-check works; reset
restores two inputs/clears hints+report and is one undo step; start never runs;
C3 starts with the 12×14 fixture.

Evidence:

- **24 PNG** `docs/phase-5/ui-evidence/challenges/` — empty (light/dark/1100),
  C2 ready (light/dark/1100), 2 hints / all hints, checking, loading, load error,
  passed (light/dark/1100), result changed, not-yet (light/dark), cancelled,
  collapsed, reset confirmation (light/dark), C3 ready, start confirmation,
  C1 active (20,000-row repaired fixture).
- Native AX: `--a11y-audit` challenge ready + passed passes; panel/title/status/
  check/next/check-again/check-row labels present; overall **899 AX nodes /
  98 identified / PASS**.
- `bash scripts/verify.sh`: **497/497** (36 card tests + 2 HANG-1 regression tests).

## 6. Caveats (honest deviations)

1. **C1 duplicate mechanism (owner-remediated).** Phase 0 `dirty.csv` encodes
   its 976 duplicate rows as *malformed* 6-field lines. Gate P5 found that
   importing with `.skip` already removed them, making dedupe a no-op and hint 2
   inaccurate. Owner decision **GATE-P5-C1**: the challenge loader repairs those
   lines to their first five fields (exactly the repeated row; values unchanged),
   so the starting table is **20,000 valid rows**, import uses `.fail`, and
   keep-first dedupe really removes 976 rows. Hint 2 is now “976 rows repeat an
   earlier id…”. Raw Phase 0 bytes stay bundled/unchanged and are still covered
   by the byte-parity test.
2. **C3 12×14 vs 3 identifiers (owner-ratified).** FROZEN/Q-C1 say 12×14, while
   the addendum prose lists `expense_id, team, region` + 12 months (= 15
   columns) and a 144×5 long table. Owner decision **GATE-P5-C3** ratifies
   **12×14 with `expense_id` + `team`**: long table **144×4**, aggregate
   **12×3**, hint 1 keeps 2 identifiers. Totals and final shape are unchanged;
   `FROZEN.md` is not edited.
3. **Native alerts in evidence.** Start/Reset use native `.alert`s; the headless
   reset/start-confirmation frames are an evidence-only replica of the exact
   FROZEN title/message/buttons (never product UI). Native alert Tab-trapping
   cannot be captured headlessly; this remains an accepted gate caveat.
4. **Checking/Cancelled evidence frames** render the real session state for the
   capture; the transitions are covered by `ChallengeSliceTests` (state
   assertions) and the real checker run.
5. **Panel height** caps the whole expanded tray (32 pt header + 247 pt body +
   1 pt divider = 280 pt) at 40 % of the 1100×700 minimum; long check lists
   scroll inside the columns. 1100 uses 2 columns + full-width hints (P5-A1).
6. **Packaging:** the bundled C1 bytes live in
   `Contents/Resources/DataPrepStudio_Challenges.bundle`; `build-app.sh` copies
   SwiftPM resource bundles there before signing, and `ChallengeFixtures` uses
   an explicit lookup (not `Bundle.module`) so the `.app` code signature stays
   sealed. `build-app.sh` re-run after gate remediation: **PASS** (self-check
   project v5; bundled `--a11y-audit` PASS).
