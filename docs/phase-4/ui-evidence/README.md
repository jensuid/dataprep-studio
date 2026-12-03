# P4 — QA visual evidence

> **Card:** TASK-P4-006 · **Generated:** 2026-12-03 · **Command:**
> `swift run DataPrepApp --p4-snapshots`
> Output: light/dark 1280×820 and 1100×700 from the **real** `WorkspaceModel` +
> real `DataEngine`/`Execution` + real `.dataprep` packages (no mock views).
> Design contract: FROZEN tokens (`docs/design/tokens.md`, `FROZEN.md`); P4 adds
> no token or colour literal.

## Images (24)

| # | File | State | Proves |
|---|---|---|---|
| 01 | `01-empty-1280x820-light.png` | Empty project, light | Toolbar project/status + New/Open/Save affordance; Undo/Redo disabled; empty canvas/sidebar/inspector. |
| 02 | `02-empty-1280x820-dark.png` | Empty project, dark | Theme parity for the new toolbar controls. |
| 03 | `03-saved-1280x820-light.png` | Saved project, clean | Save status `Saved …`; full 5-node flow; inspector config. |
| 04 | `04-saved-1280x820-dark.png` | Saved project, dark | Dark parity. |
| 05 | `05-unsaved-undo-available-light.png` | Dirty after Apply | `Unsaved changes` + Undo enabled + stale node. |
| 06 | `06-autosaved-light.png` | Recovery copy written | `Autosaved … · unsaved changes`; no false "saved" claim. |
| 07 | `07-undo-redo-enabled-light.png` | After Undo | Both Undo and Redo enabled; node is stale (results require re-run). |
| 08 | `08-saved-again-light.png` | Saved after undo/redo | Recovery cleared from the status display. |
| 09 | `09-recovery-banner-1280x820-light.png` | Startup recovery prompt | Banner with Recover/Discard, project name + autosave time. |
| 10 | `10-recovery-banner-1280x820-dark.png` | Same, dark | Theme parity for the recovery banner. |
| 11 | `11-recovered-project-light.png` | Recovered project | Sources re-imported; `Recovered — not saved`; flow restored. |
| 12 | `12-source-changed-light.png` | Source modified on disk | Warning banner + Reload action after open; node loaded from current file. |
| 13 | `13-source-missing-light.png` | Source deleted | Error banner + Locate… action; node stays visible/unbound. |
| 14 | `14-minimum-1100x700-light.png` | Minimum window, light | Toolbar/flow usable at the supported minimum; inspector collapsed. |
| 15 | `15-minimum-1100x700-dark.png` | Minimum window, dark | Theme parity at minimum size. |
| 16 | `16-long-session-light.png` | 11-step flow | Long-session canvas readability; no toolbar/status truncation. |
| 17 | `17-running-1280x820-light.png` | Running | Queued/running badges, Cancel affordance, running strip (state-only snapshot). |
| 18 | `18-running-1280x820-dark.png` | Running, dark | Theme parity for running state. |
| 19 | `19-open-error-1280x820-light.png` | Open error | Native package missing → error banner; no fabricated project state. |
| 20 | `20-open-error-1280x820-dark.png` | Open error, dark | Theme parity for error banner. |
| 21 | `21-unsaved-1100x700-light.png` | Dirty at minimum | Save status + Undo enabled at 1100×700. |
| 22 | `22-recovery-1100x700-light.png` | Recovery at minimum | Recover/Discard banner fits the minimum window. |
| 23 | `23-source-missing-1280x820-dark.png` | Missing source, dark | Missing-source banner/actions in dark theme. |
| 24 | `24-long-session-1280x820-dark.png` | Long session, dark | Long flow + toolbar/status parity in dark. |

## Manual review checklist (executed for this evidence)

- [x] All new P4 controls use FROZEN tokens; no colour/typography/spacing literal.
- [x] Save status is text, never colour-only; `Autosaved` and `Recovered` are distinct words.
- [x] Undo/Redo are disabled when unavailable; enabled state is visible (not just colour).
- [x] Recovery/source banners expose their action buttons (contained a11y group).
- [x] Minimum 1100×700: toolbar shows Project, Add Data, Add Step, Run/Export, Undo/Redo, toggles.
- [x] Light + dark for every state; 24 frames cover running, open error, minimum dirt/recovery, missing-source dark, long-session dark.
- [x] No fabricated numbers: status text comes from the model timestamps; import counts come from `ImportReport`.

## Notes

- Headless capture cannot show native file panels; Open/Save dialogs are covered by
  the `--a11y-audit` AX tree and the packaging self-check, not by a screenshot.
- Long-session frame uses 11 steps and 55% zoom to fit; it is a layout/readability
  frame, not a performance benchmark.
