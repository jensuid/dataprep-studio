# P5 join-kind UI evidence — TASK-P5-007

> **Contract:** `docs/design/FROZEN.md` §P5 Addendum (P5-A5/P5-A6) +
> `docs/design/p5/addendum/join-selector.md`, `flow-copy.md`,
> `state-inventory.md` (J-01…J-16). **Report:** `docs/phase-5/p5-007-join-kinds.md`.

## Reproduce

```bash
swift run --disable-sandbox DataPrepApp --p5-join-snapshots
# writes this directory; uses /tmp/dataprep-p5-join-fixtures (removed after)
swift run --disable-sandbox DataPrepApp --a11y-audit \
  --output docs/phase-5/ui-evidence/a11y
```

Real `SnapshotFixture` orders 400 × 12 + customers 180 × 8; real
`WorkspaceModel`, `DataEngine` import and `ExecutionEngine`. Key is
`customer_id = customer_id`.

## Snapshots (11 PNG)

| # | File | State |
|---|---|---|
| 01 | `01-inner-baseline-1280x820-light.png` | Inner baseline (unchanged FROZEN WF-04) |
| 02 | `02-inner-baseline-1100x700-light.png` | Inner at 1100×700 |
| 03 | `03-left-baseline-1280x820-light.png` | Left baseline (400 rows, unchanged copy) |
| 04 | `04-right-1280x820-light.png` | Right selected: selector 4 options, helper + nullability, 180 rows |
| 05 | `05-right-preview-1280x820-light.png` | Right preview: 8 stats, `Output rows (all right)`, formula, NULL-key sentence |
| 06 | `06-right-1100x700-dark.png` | Right at 1100×700 dark |
| 07 | `07-full-1280x820-light.png` | Full selected (427 rows) |
| 08 | `08-full-preview-1280x820-light.png` | Full preview: 8 stats, `Output rows (both sides)` |
| 09 | `09-full-1100x700-dark.png` | Full at 1100×700 dark |
| 10 | `10-right-draft-dirty-1280x820-light.png` | Staged kind change (`Unapplied changes`), node/result unchanged |
| 11 | `11-right-empty-left-1100x700-light.png` | Right join with a real 0-row left input (`filter` yields 0 rows) |

Inner/left are deliberately not restyled: the only selector change is the two
new segments on the right (`join-selector.md` J-01/J-02, A-B7).
