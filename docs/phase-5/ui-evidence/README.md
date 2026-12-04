# P5 UI evidence — Aggregate / Unpivot slice (TASK-P5-005)

> **Card:** TASK-P5-005 · **Design contract:** `docs/design/FROZEN.md` §P5 (FROZEN
> 2026-12-03) + `docs/design/p5/` (README, flow, state-inventory, a11y-keyboard,
> review-checklist). **Baseline:** commit `baabd5b` (verify 434/434 before this card).
> **Implementation:** `Sources/WorkspaceUI/` (OperationDraft, OperationEditorView,
> NodeStyle, WorkspaceModel, WorkspaceAccessibilityAudit, WorkspaceP5SnapshotRunner)
> and `Tests/WorkspaceUITests/ReshapeSliceTests.swift`.
>
> **No new design tokens and no `docs/design/` change.** Aggregate/Unpivot use the
> FROZEN `text-secondary` token because Q1 (dedicated node colour) is still pending
> (FROZEN §P5 P5-D3). `tokens.md` was not modified.

## 1. How to reproduce

```bash
# 25 PNG (real model + real DataEngine import + real Execution engine)
swift run --disable-sandbox DataPrepApp --p5-snapshots

# Native AX tree, Aggregate + Unpivot inspector passes
swift run --disable-sandbox DataPrepApp --a11y-audit \
  --output docs/phase-5/ui-evidence/a11y

# Official verification
bash scripts/verify.sh
```

The runner writes into `docs/phase-5/ui-evidence/` and uses
`/tmp/dataprep-p5-fixtures` (removed afterwards). It imports the real
`SnapshotFixture.orders.csv` fixture with 8,000 written rows → **7,992 imported
rows × 12 columns** (8 malformed rows skipped by the fixture policy), exactly the
P5 FROZEN prototype basis (C4). Recovery is redirected to the temporary fixture
directory so the captures never show a headless `Application Support` autosave
error.

> **Catatan regenerasi 2026-12-04 (gate P5):** `a11y/` sekarang berasal dari
> audit terbaru seluruh P5 (Learning + Aggregate/Unpivot + Join + Guided
> Challenges): **903 AX nodes / 100 identified / PASS**. Angka 215/52 di bawah
> adalah bukti historis card P5-005, bukan angka terkini.

## 2. Snapshot list (25 PNG)

| # | File | State | Size / theme |
|---|---|---|---|
| 01 | `01-aggregate-empty-1280x820-light.png` | Aggregate, no Group by/measure (validation error, Apply disabled) — staged draft | 1280×820 light |
| 02 | `02-aggregate-empty-1280x820-dark.png` | same | 1280×820 dark |
| 03 | `03-aggregate-config-1280x820-light.png` | Group by `channel`, `status`; measures `count(*)`, `sum(total)`, `avg(total)`; output column names/types | 1280×820 light |
| 04 | `04-aggregate-config-1280x820-dark.png` | same | 1280×820 dark |
| 05 | `05-aggregate-config-1100x700-light.png` | same | 1100×700 light |
| 06 | `06-aggregate-config-1100x700-dark.png` | same | 1100×700 dark |
| 07 | `07-aggregate-preview-1280x820-light.png` | real Preview changes: **7,992 → 9 rows**, **12 → 5 columns**, 8 of 9 groups sampled | 1280×820 light |
| 08 | `08-aggregate-preview-1280x820-dark.png` | same | 1280×820 dark |
| 09 | `09-aggregate-preview-1100x700-light.png` | same | 1100×700 light |
| 09b | `09b-aggregate-preview-1100x700-dark.png` | same | 1100×700 dark |
| 10 | `10-aggregate-null-warning-1280x820-dark.png` | preview grouping by `discount`: real `aggregate.nullGroupKeys` warning (1,765 rows with a NULL key) | 1280×820 dark |
| 11 | `11-aggregate-null-warning-1100x700-light.png` | same | 1100×700 light |
| 12 | `12-unpivot-config-1280x820-light.png` | `sum_total` + `avg_total` → `metric`/`value`; kept `channel`, `status`, `count`; output **9 → 18 rows · 5 columns** | 1280×820 light |
| 13 | `13-unpivot-config-1280x820-dark.png` | same | 1280×820 dark |
| 14 | `14-unpivot-config-1100x700-light.png` | same | 1100×700 light |
| 14b | `14b-unpivot-config-1100x700-dark.png` | same | 1100×700 dark |
| 15 | `15-unpivot-type-conflict-1280x820-light.png` | `count` (integer) + `sum_total` (decimal) selected: **string fallback warning**, Apply enabled | 1280×820 light |
| 16 | `16-unpivot-type-conflict-1280x820-dark.png` | same | 1280×820 dark |
| 17 | `17-unpivot-type-conflict-1100x700-light.png` | same | 1100×700 light |
| 18 | `18-unpivot-result-1280x820-light.png` | run result: **9 → 18 rows**, **5 → 5 columns**, `metric` name column, NULL vs `""` distinguished | 1280×820 light |
| 19 | `19-unpivot-result-1280x820-dark.png` | same | 1280×820 dark |
| 20 | `20-unpivot-result-1100x700-light.png` | same | 1100×700 light |
| 20b | `20b-unpivot-result-1100x700-dark.png` | same | 1100×700 dark |
| 21 | `21-flow-reshape-nodes-1280x820-light.png` | whole flow with neutral labelled Aggregate + Unpivot cards (not “Unknown step”) | 1280×820 light |
| 22 | `22-flow-reshape-nodes-1280x820-dark.png` | same | 1280×820 dark |

Key numbers are engine output, not estimates: `7992 → 9` (channel × status),
`9 → 18` (two unpivoted columns), `12 → 5` / `5 → 5` columns.

## 3. Accessibility (native AX)

Command and artifacts:

```text
swift run DataPrepApp --a11y-audit --output docs/phase-5/ui-evidence/a11y
docs/phase-5/ui-evidence/a11y/a11y-native-report.md
docs/phase-5/ui-evidence/a11y/ax-tree.json
```

Result of the recorded run (2026-12-03):

| Item | Value |
|---|---|
| AX nodes (2 passes: Aggregate inspector, then Unpivot inspector) | **215** |
| Identified elements | **52** |
| Focused element (key-window focus evidence) | `ws.projectMenu` (`AXPopUpButton`) |
| Required P4 controls | PASS (unchanged set) |
| Required P5 reshape controls | PASS — group list/add/remove/reorder, measures, output columns, NULL disclosure; unpivot search, select all/clear, column rows, name/value, value type, output count |
| Verdict | **PASS** (exit 0) |

New identifiers (examples read from the AX tree): `ws.aggregate.groupBy`,
`ws.aggregate.groupBy.up.0`, `ws.aggregate.groupBy.down.0`,
`ws.aggregate.groupBy.remove.0`, `ws.aggregate.addColumn`,
`ws.aggregate.addMeasure`, `ws.aggregate.measure.function.1`,
`ws.aggregate.measure.column.1`, `ws.aggregate.measure.output.1`,
`ws.aggregate.nullSemantics`, `ws.aggregate.output`, `ws.unpivot.search`,
`ws.unpivot.selectAll`, `ws.unpivot.clear`, `ws.unpivot.columns`,
`ws.unpivot.column.sum_total`, `ws.unpivot.name`, `ws.unpivot.value`,
`ws.unpivot.valueType`, `ws.unpivot.output`.

### Checklist (abridged; full plan in `docs/design/p5/a11y-keyboard.md`)

| # | Check | Result |
|---|---|---|
| A1 | Every reshape action has a keyboard path | PASS — group reorder/remove and measure add/remove are real buttons (Tab + Space); search/name/value are text fields; checkbox list is Tab/Space; footer Apply keeps ⌘↩ |
| A2 | Labels/values read by AX | PASS — rows announce `Group by channel, string, position 1 of 2`; measures announce `Measure 2 of 3: Sum … output sum_total`; unpivot rows announce `Column … selected/not selected`; output count announces the full sentence |
| A3 | Target ≥ 24×24 | PASS — icon/action buttons use `DesignTokens.Control.minHitTarget`; rows are 28 px |
| A4 | Colour is not the only signal | PASS — node uses neutral `text-secondary` + `sum` / `rectangle.split.3x1` symbol + title; mixed types use icon + text + affected list |
| A5 | Warning is not hidden by scroll | PASS — when the unpivot selection becomes mixed, the form scrolls the warning into view; Apply stays enabled |
| A6 | Focus not stolen on preview/run | PASS — no focus change in `previewChanges`/`run`; announcements remain the existing status messages |
| A7 | Light/dark + 1100×700 | PASS — 25 captures cover both themes and both window sizes; no clipping of the footer |
| A8 | Live VoiceOver audio | **Not recorded** (headless session); the native AX `description`/`value` tree is the evidence, same residual as P4-005 |

## 4. Layout notes / deviations (recorded, not improvised)

1. **Q1 pending** — Aggregate/Unpivot are neutral (`text-secondary`) with labels and
   verified SF Symbols (`sum`, `rectangle.split.3x1`). No slate/plum proposal colour,
   no token table change.
2. **Name/Value fields are side by side** and the per-measure output name sits on a
   second caption line; this keeps Group by, Measures, Output columns and the footer
   visible at 1280×820 without changing the FROZEN order. The full form still
   scrolls internally at 1100×700.
3. **Null semantics disclosure** is collapsed by default (one row, 24 px) and expands
   in-flow; it is scroll-reachable, like the FROZEN inspector pattern.
4. **No learning layer** in this card — concept cards/hints are TASK-P5-004 and were
   deliberately not implemented here.

## 5. P5-004 learning evidence (separate card)

TASK-P5-004 adds the Learner Mode layer (concept card, quality hint, Learn-more
sheet) on top of this reshape slice. Its separate evidence set is
`docs/phase-5/ui-evidence/learning/` (**18 PNG** + README) and the regenerated
native AX report in `docs/phase-5/ui-evidence/a11y/` (**519 AX nodes / 67
identified / PASS**, now with two Learning passes and a Learn-more sheet pass).
The 25 reshape captures above remain the P5-005 card evidence; the P5-004
captures intentionally start from the same real model/engine fixture.
