# Workspace UI evidence — TASK-P3-002

> **Card:** TASK-P3-002 `[UI]` · **Design:** TASK-P3-DESIGN FROZEN 2026-12-02 (D10/D13 ratified)
> **Execution:** TASK-P3-001 (`Execution` target, 59 tests) · **Screenshots:** 16 PNG via
> `scripts/workspace-snapshots.sh` · **Verify:** `scripts/verify.sh` (see STATE.md for the count).
>
> The screenshots are rendered from the **real SwiftUI views** offscreen (`NSHostingView` +
> `cacheDisplay`) at 1:1 logical pixels, light/dark, 1280×820 and 1100×700. The fixture is
> `SnapshotFixture` with **2,000 order rows** (8 malformed skipped → 1,998 loaded) and 180 customers.

## 1. How to reproduce

```bash
bash scripts/workspace-snapshots.sh
# or: swift run DataPrepApp --workspace-snapshots --output /tmp/evidence
```

The runner builds the same app, imports the fixtures through `DataEngine`, constructs the flow
(`orders.csv → Filter → Select → Join customers → Output`), configures the join key
(`customer_id = customer_id`), **runs the real execution engine**, then captures the states below.

## 2. Real numbers in this evidence set

| Step | Rows × columns |
|---|---|
| orders.csv | 1,998 × 12 (2,000 read, 8 malformed skipped) |
| Filter Rows (`status = paid`) | **1,199** × 12 |
| Select / Remove Columns (keep all) | 1,199 × 12 |
| customers.csv | 180 × 8 |
| Join customers (Inner, `customer_id`) | **451** × 14 |
| Output | 451 × 14 |

Join diagnostics (real): left 1,199 · right 180 · matched 451 · unmatched left 748 · unmatched right 72 ·
duplicate key groups **288 / 0** (right keys unique → **no many-to-many**); output 451. The prototype's
many-to-many warning is a separate example (WF-04), not claimed for this fixture.

## 3. Screenshot index

| # | File | State | Proves |
|---|---|---|---|
| 01 | `01-empty-1280x820-light.png` | Empty flow | single primary Add Data; Add Step/Run/Export visibly disabled; no inspector content |
| 02 | `02-empty-1280x820-dark.png` | Empty flow, dark | dark parity |
| 03 | `03-flow-config-1280x820-light.png` | Filter selected, dirty draft (`refunded`) | staged config, **Unapplied changes**, Last run is the applied `paid` result; Preview/Apply/Revert distinct |
| 04 | `04-flow-config-1280x820-dark.png` | same, dark | dark parity, node/outline/status colours |
| 05 | `05-before-after-light.png` | **Preview changes** (draft, not committed) | 1,998 → 400 rows, −1,598, 12 → 12; aggregate + lineage label; sample table |
| 06 | `06-result-preview-light.png` | Committed result preview | 1,199 rows; preview bounded; source unchanged |
| 07 | `07-join-config-light.png` | Join selected, both inputs | join type, key pair, second-input picker, Ready validation |
| 08 | `08-join-diagnostics-light.png` | Join preview | exact left/right/matched/unmatched, duplicate **key groups**, output 451, no-expansion note |
| 09 | `09-diagnostics-light.png` | Filter Diagnostics | severity word + code + message; no colour-only state |
| 10 | `10-stale-disabled-light.png` | Stale + disabled | stale badge on node/outline; disabled node opacity + `disabled` badge; bypass copy in inspector/a11y label |
| 11 | `11-running-light.png` | Running + queued | running strip "Running N of M" + Cancel; queued nodes (state-only frame; engine is too fast to catch) |
| 12 | `12-connect-mode-light.png` | Connect mode | "Click a target input port · Esc to cancel"; accent ring on source |
| 13 | `13-minimum-1100x700-light.png` | Minimum window | canvas usable with inspector collapsed; toolbar unclipped |
| 14 | `14-minimum-1100x700-dark.png` | Minimum window, dark | dark/light parity at minimum |
| 15 | `15-empty-result-light.png` | Filter matches nothing | 1,199 → 0 with "No rows match this step"; not an error |
| 16 | `16-flow-1280x820-dark.png` | Full flow, dark | node colours/status/counters in dark |

## 4. What is real vs. rendered state

- **Real engine data:** imports, filter/select/join results, diagnostics and join metrics are produced
  by `DataEngine` + `Execution`; nothing is hard-coded.
- **State-only frame:** 11 sets node statuses/run phase through snapshot helpers because the run is
  sub-second; the views are production views and the numbers above come from the real run.
- **Not shown:** the Add Step menu (native menu not rendered by `cacheDisplay`), project save/open,
  undo/redo, full profile (Explore), row-level diff.
- **Focus rings:** offscreen windows have no key focus; focus styling is unit-checked in the design
  tokens/`focusRing` modifier and covered by Explore evidence 16/17/32. A live key-window focus
  capture remains a P4 item (same residual as F-21).

## 5. A11y pass

See `a11y-checklist.md` for A1–A12 status. The Flow Outline is the keyboard-complete alternative
(row buttons + inspector **Step actions** menu; the row context menu is pointer-only); node/outline labels include title, kind, status and counts; statuses are
icon + text; targets are 24×24; light/dark contrast is the FROZEN token set.

## 6. Known residuals (not claimed as fixed)

- Live VoiceOver speech and key-window focus capture (P4, F-21 precedent).
- Undo/redo, save/open, autosave, unified Explore↔Workspace shell, row lineage/cell diff, full profile
  in Workspace (P4/future).
- Large-graph performance: fit/join of very large graphs is not benchmarked in this slice.
