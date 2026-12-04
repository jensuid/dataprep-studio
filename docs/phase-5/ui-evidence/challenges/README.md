# P5 Guided Challenges UI evidence — TASK-P5-006

> **Contract:** `docs/design/FROZEN.md` §P5 Addendum (P5-A1…P5-A4) +
> `docs/design/p5/addendum/` (`state-inventory.md` GC-01…GC-19,
> `flow-copy.md`, `a11y-keyboard.md`). **Report:**
> `docs/phase-5/p5-006-guided-challenges.md`.
>
> Gate P5 remediation included: empty header chrome, whole-tray ≤40 % height,
> focus handoff, start-confirmation/result-changed frames, C1 repaired fixture.

## Reproduce

```bash
swift run --disable-sandbox DataPrepApp --p5-challenge-snapshots
# writes this directory; uses /tmp/dataprep-p5-challenge-fixtures (removed after)
swift run --disable-sandbox DataPrepApp --a11y-audit \
  --output docs/phase-5/ui-evidence/a11y
```

Real C2 fixtures (`orders_400` 400×12 + `customers` 180×8), real left/right
join runs, real validator. C1 uses the Phase 0 bytes repaired by the challenge
loader to 20,000 valid rows (owner GATE-P5-C1); C3 uses the ratified
`monthly_expenses.csv` 12×14 (Q-C1, `expense_id` + `team`).

## Snapshots (24 PNG)

| # | File | State |
|---|---|---|
| 01 | `01-empty-1280x820-light.png` | Empty picker; only title/meta + Close (no status/hints/reset chrome) |
| 02 | `02-empty-1280x820-dark.png` | Empty, dark |
| 03 | `03-empty-1100x700-light.png` | Empty at 1100×700 |
| 04 | `04-ready-c2-1280x820-light.png` | C2 ready, `Not checked`, objective/dataset/expected |
| 05 | `05-ready-c2-1280x820-dark.png` | C2 ready, dark |
| 06 | `06-ready-c2-1100x700-light.png` | C2 ready at 1100×700 (2 columns + hints full width) |
| 07 | `07-hints-1280x820-light.png` | Two hints shown, `Show hint 3 of 3` |
| 07b | `07b-all-hints-1280x820-light.png` | All hints shown + `All hints shown.` |
| 08 | `08-checking-1280x820-light.png` | `Checking` + `Cancel check` (state rendered for capture) |
| 09 | `09-loading-1280x820-light.png` | `Loading orders_400.csv…` + Cancel |
| 09b | `09b-load-error-1280x820-light.png` | `Could not load` + Retry / Choose another challenge |
| 10 | `10-passed-c2-1280x820-light.png` | Real check: `Passed`, 6/6, primary `Next challenge`, secondary `Check again` |
| 11 | `11-passed-c2-1280x820-dark.png` | Passed, dark |
| 12 | `12-passed-c2-1100x700-light.png` | Passed at 1100×700 (tray ≤ 40 %) |
| 13 | `13-result-changed-1280x820-light.png` | Pass then kind applied: exact `Result changed during the check. Check again.` |
| 14 | `14-not-yet-c2-1280x820-light.png` | Right join run: `Not yet`, failed row count visible |
| 15 | `15-not-yet-c2-1100x700-dark.png` | Not yet, 1100 dark |
| 16 | `16-cancelled-c2-1280x820-light.png` | `Cancelled` + `Previous result` |
| 17 | `17-collapsed-1280x820-light.png` | 32 pt collapsed header: title/status/hints/Change/expand/close (no progress/Reset) |
| 18 | `18-reset-confirmation-1280x820-light.png` | Reset alert copy (evidence replica; native alert in app) |
| 19 | `19-reset-confirmation-1100x700-dark.png` | Reset copy at 1100 dark |
| 20 | `20-ready-c3-1280x820-light.png` | C3 real 12×14 fixture ready |
| 21 | `21-start-confirmation-1280x820-light.png` | Start alert copy (evidence replica) |
| 22 | `22-ready-c1-1280x820-light.png` | C1 active: repaired Phase 0 fixture, 20,000 rows |
