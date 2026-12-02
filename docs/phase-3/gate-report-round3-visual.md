# P3 Gate Review — Round 3 (Visual / Evidence Delta)

**Commit:** `bd80f35` · **Reviewer:** independent (did not implement P3, REM-1 or the post-round-2 fixes) · **Date:** 2026-12-02
**Scope:** post-round-2 delta only — regenerated `docs/phase-3/ui-evidence/`, toolbar Add Data guard, docs wording.
**Verdict: PASS-WITH-CAVEATS** — no round-1/2 blocking or major finding reopens; evidence is consistent
with README/source. Remaining caveats are the unchanged owner-facing ones (compact labels C2, `Shift+F10`,
live keyboard/VoiceOver in P4).

## Limitation & independence
No rendered-image perception: OCR only (tesseract, psm 4/6/11; at most 4 frames: 03, 08, 11, 13) + `sips` +
source/doc reading. Pixel look (colour, contrast, alignment), dark parity (02/04/14/16) and the other 12
frames were **not** OCR-inspected — judged by size, README and source. Nothing built or run; only this file written.
Screenshots are 1:1 logical pixels, so OCR x is already in native space; the 1280-based helper convention
(x·1100/1280) is reported alongside for continuity.

## Findings (delta)
| ID | Status | Evidence |
|---|---|---|
| **G3V-01** title vs badge (C2 layout) | **PASS** | Badge is no longer an overlay: card body is `HStack(icon, VStack{title, summary, HStack{counts, warning, statusBadge}})` and badge sits in that third row (`FlowCanvasView.swift:490-540`); title is its own full-width line (`:496-500`). OCR 03: titles y≈383 (`orders.csv` x300, `Select/Remove` x561, `Join` x715, `Output` x854), badge/counts y≈395-407 (`warn` x302…) — disjoint rows. OCR 13: titles y≈313, counts+badge `ok`/`stale` y≈340. Titles truncate, never overlap the badge. |
| **G3V-02** screenshot 11 running state | **PASS** | OCR 11 (psm 4/11) reads **“Running 3 of 6”** (x276,y73), not “3 of 3”. Inspector header `Filter Rows • running`; **no** “stale — run to update” or “update” text anywhere in the frame — `stale` appears only as outline rows at x205,y397/449 (`Select/Remove`, `Output`, genuinely downstream-stale). Source guard: `WorkspaceInspectorView.swift:117,300-302` suppresses the stale line/banner for `.running`/`.queued`. Add Data is dimmed-able: `.disabled(model.runPhase == .running)` (`WorkspaceRootView.swift:103`) and `openImport()` guarded (`:271-277`) — matches the dimmed toolbar in 11. |
| **G3V-03** min-window 13 inside 1100 | **PASS** | Native 1100 OCR: rightmost canvas card text `Output` x974..1008 and count `451.` x974..996; toolbar rightmost `O` x1036..1049 — all ≤1100 (1280-space equivalents ≈1134/1220; ×1100/1280 ≈ 974/1049, inside with ~50-90 px margin). No clipped/edge-truncated token; `Select / Remove..`/`Catal` truncate by design. |
| **G3V-04** README/a11y wording | **PASS** | `README.md:72-73` now names the **inspector Step actions menu** and states the row context menu is pointer-only. `a11y-checklist.md` A1 (`:9`) and A9 (`:17`) state `Shift+F10` is **not implemented** and the Actions menu is the keyboard path; A2 (`:10`) is **PARTIAL** (live key-window capture P4). No remaining claim of a keyboard context menu. Note only: README §5’s phrase “keyboard-complete” is unqualified by the `Shift+F10`/A2 residuals, but it is immediately qualified by the Actions-menu path and defers status to the checklist — wording nit, not an overclaim of a feature. |
| **G3V-05** README numbers vs evidence | **PASS** | OCR 03/11: `1.998 x 12`, `180 x 8`; OCR 08: `451`, left `1.199`/`1199`, unmatched-left `748`, right `180`, dup groups `288 / 0`, output `451`; OCR 13: `1.19.`, `451.`. Matches README §2 (1,998×12, 180×8, 1,199, join 451; −748 unmatched). Join 451 confirmed. |
| **G3V-06** state-only frames (minor, non-blocking) | **NOTE** | 11/13 carry helper-injected statuses, so they show combinations the engine cannot produce (13: `Select/Remove` stale upstream of a succeeded `Join`; 11: `Output` stale beside queued `Join`). README §4 discloses 11 as state-only but 13/14 inherit the same statuses unlabelled. These frames prove layout only; do not read status semantics from them. No round-1/2 finding depends on this. |

## Source / 26-test delta
`bd80f35` touches no view layout (only `.disabled`/`.help` on Add Data, export-sheet copy, model guards).
`addInput` now returns `NodeID?` + `guardNotRunning()` (`WorkspaceModel.swift:374`, `:422`, `:485`) and the
snapshot runner/`XCTUnwrap` tests adapt; the one new test (`testAddInputIsBlockedDuringRun`) asserts the
block. No visual regression introduced by the delta.

## Caveats (unchanged, explicit, owner-facing — acceptable)
1. **Compact card labels C2** (`ok/warn/stale/queue/off`) — recorded deviation; full status remains in outline,
   inspector, a11y label and help. Needs owner ratification.
2. **`Shift+F10` not implemented** (docs say so explicitly); keyboard parity is Tab → inspector Step actions.
3. **Live keyboard/VoiceOver** capture remains P4 (A2/A10 PARTIAL) — source-verified only.

**Conclusion:** PASS-WITH-CAVEATS. No blocking/major finding reopens; evidence is not misleading.
