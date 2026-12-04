# P5 Guided Challenges UI evidence — TASK-P5-006

> **Contract:** `docs/design/FROZEN.md` §P5 Addendum (P5-A1…P5-A4) +
> `docs/design/p5/addendum/` (`state-inventory.md` GC-01…GC-19,
> `flow-copy.md`, `a11y-keyboard.md`). **Report:**
> `docs/phase-5/p5-006-guided-challenges.md`.

## Reproduce

```bash
swift run --disable-sandbox DataPrepApp --p5-challenge-snapshots
# writes this directory; uses /tmp/dataprep-p5-challenge-fixtures (removed after)
swift run --disable-sandbox DataPrepApp --a11y-audit \
  --output docs/phase-5/ui-evidence/a11y
```

Real C2 fixtures (`orders_400` 400×12 + `customers` 180×8), real left/right
join runs, real validator. C3 uses the owner-approved
`spikes/fixtures/monthly_expenses.csv` 12×14 (Q-C1).

## Snapshots (20 PNG)

| # | File | State |
|---|---|---|
| 01 | `01-empty-1280x820-light.png` | Empty picker, 3 challenges, helper + Start |
| 02 | `02-empty-1280x820-dark.png` | Empty, dark |
| 03 | `03-empty-1100x700-light.png` | Empty at 1100×700 |
| 04 | `04-ready-c2-1280x820-light.png` | C2 ready, `Not checked`, objective/dataset/expected |
| 05 | `05-ready-c2-1280x820-dark.png` | C2 ready, dark |
| 06 | `06-ready-c2-1100x700-light.png` | C2 ready at 1100×700 |
| 07 | `07-hints-1280x820-light.png` | Two hints shown, `Show hint 3 of 3` |
| 08 | `08-checking-1280x820-light.png` | `Checking` + `Cancel check` (state rendered for capture) |
| 09 | `09-loading-1280x820-light.png` | `Loading dirty/orders…` + Cancel (state rendered for capture) |
| 09b | `09b-load-error-1280x820-light.png` | `Could not load` + Retry / Choose another challenge |
| 10 | `10-passed-c2-1280x820-light.png` | Real check: `Passed`, 6/6 checks, Next/Check again |
| 11 | `11-passed-c2-1280x820-dark.png` | Passed, dark |
| 12 | `12-passed-c2-1100x700-light.png` | Passed at 1100×700 |
| 13 | `13-not-yet-c2-1280x820-light.png` | Right join run: `Not yet`, failed row-count visible |
| 14 | `14-not-yet-c2-1100x700-dark.png` | Not yet, 1100 dark |
| 15 | `15-cancelled-c2-1280x820-light.png` | `Cancelled` + `Previous result` |
| 16 | `16-collapsed-1280x820-light.png` | 32 pt collapsed header keeps challenge/status/hints |
| 17 | `17-reset-confirmation-1280x820-light.png` | Reset alert copy (evidence replica; native alert in app) |
| 18 | `18-reset-confirmation-1100x700-dark.png` | Reset copy at 1100 dark |
| 19 | `19-ready-c3-1280x820-light.png` | C3 real 12×14 fixture ready (not pending) |

08 captures the checking state; 09/09b cover the loading and load-error states;
then the real check runs and is captured as 10.
