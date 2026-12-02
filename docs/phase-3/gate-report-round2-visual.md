# P3 Gate Review — Round 2 (Visual / UX / Accessibility)

**Commit:** `2cec3b3` · **Reviewer:** independent (did not implement P3 or the remediation) · **Date:** 2026-12-02
**Scope:** round-1 findings G1V-01/02/03/04/05/07 + regenerated `docs/phase-3/ui-evidence/`.
**Verdict: PASS-WITH-CAVEATS** — round-1 blocking/major findings are fixed; residuals are the
documented `Shift+F10` gap, compact-label deviation (needs owner ratification), and unverified
runtime keyboard/VoiceOver behaviour.

## Limitation & independence
No rendered-image perception: OCR only (03, 08, 11, 13; full-frame text) + source/doc reading.
OCR helper hardcodes 1280×820, so 1100×700 x is rescaled by 1100/1280 (13: `Output` 1128→969,
`Redo` 1089→936). Nothing was built, tested, or run; no file other than this report was written.
Pixel-level look (colour/contrast/alignment), 14-dark parity and 01/02/05/06/07/09/10/12/15/16
frames were **not** OCR-inspected — judged by size/README/source only.

## Round-1 findings (re-verification)
| ID | Status | Evidence |
|---|---|---|
| **G2V-01** (G1V-01) title under badge | **FIXED** | Badge moved off the top-right overlay into the card's bottom row (`FlowCanvasView.swift:517-520`); title is its own full-width line (`:496-500`). OCR 13 at 1100: titles at y≈365 raw (`Filter Rows`, `Select / Remove`, `Join`, `Output`), counts/badge at y≈398 — separate rows, no overpaint. Titles truncate (long “Select / Remove Columns”) but never sit under the badge. Compact labels `ok/run/stale/queue/off` (`NodeStyle.swift:100-118`, `FlowCanvasView.swift:588`) are a reasonable, recorded C2 deviation (`gate-report-round1-response.md:19,42-45`); full status remains in outline (OCR 13: `succeeded`, `stale` at x≈184), inspector (OCR 11: `Filter Rows • running`), card a11y label (`FlowCanvasView.swift:656-663`) and help (`:576`, `:597`). |
| **G2V-02** (G1V-02) keyboard | **FIXED (subset; caveats)** | Inspector header **Step actions** menu exposes Configure, Run from here, Rename, Duplicate, Disable/Enable, Connect to…, Delete (`WorkspaceInspectorView.swift:136-176`, invoked `:95`). Outline: `@FocusState focusedNode` (`WorkspaceSidebarView.swift:19,228`), ↑/↓ `onMoveCommand` (`:229-235` → `WorkspaceModel.moveSelection:603-615`), focus+selection ring (`:236`). `⌘E` (`WorkspaceRootView.swift:251`); `⌘O/⌘⇧A/⌘R/⌘./⌘↩` present (`:104,200,217,231`; inspector `:521`). A1/A9 rewritten and `Shift+F10` explicitly marked not implemented (`a11y-checklist.md:9,17`); A2 now PARTIAL (`:10`). A keyboard user can reach every node action through outline selection → Tab into the inspector menu; however there are no per-action shortcuts, `Shift+F10` is still absent, and Enter/“Configure” only selects (does not force the Config tab; `selectNode` `WorkspaceModel.swift:643-646`). |
| **G2V-03** (G1V-03) resize refit | **FIXED** | `performFit()` now runs on `geo.size` change (`FlowCanvasView.swift:68-70`, fit at `:405-419`). OCR 13: rightmost node title `Output` at raw x1128 → **x≈969** (card right ≈1097), toolbar `Redo` → x≈936; inside 1100, no clipping. |
| **G2V-04** (G1V-04) running count | **FIXED** | `runningDescription` counts done+running over non-idle/non-disabled statuses (`WorkspaceModel.swift:353-366`). OCR 11 reads **“Running 3 of 6”** (raw x270,y71), consistent with the 6-node outline (`Flow Outline 6`). |
| **G2V-05** (G1V-05) stale while running | **FIXED** | Inspector stale text/banner guarded by `status != .running/.queued` (`WorkspaceInspectorView.swift:117`, `:300-302`). OCR 11 header shows `Filter Rows • running` with no “stale — run to update” (round 1 had it at the same y≈96). Canvas/outline still show stale only on genuinely stale nodes (`Select … stale`). |
| **G2V-07** (G1V-07) README wording | **FIXED** | `README.md:50`: “disabled node opacity + `disabled` badge; bypass copy in inspector/a11y label” — no longer claims a card bypass label. |
| **Evidence** | **PASS (with limits)** | 16 PNG; `sips`: 14×1280×820, 13/14 1100×700, dark 02/04/14/16. No blank frame in OCR’d 03/08/11/13. Numbers: `1,998 × 12` (OCR “1.998 x 12”), `180 × 8` (OCR “189” — misread), 08 shows `1,199`, `451`, `-748`, left `1.199`, right `189`; matches README §2 (join 451, unmatched-left 748). 03/11 captions/“Unapplied changes” present. |

## Remaining caveats (non-blocking)
1. **`Shift+F10` not implemented** (documented deviation, `gate-report-round1-response.md:46-48`); FROZEN key map S-3 still shows it. Keyboard parity is via Tab→Step actions, not the designed shortcut; owner should ratify.
2. **Compact card labels** need owner ratification as the recorded C2 deviation; full words are available in outline/inspector/a11y/help, so no information loss.
3. **A9 wording**: “Enter configures the focused row” is imprecise (Enter selects; Config is a tab) and “Tab … → canvas” overstates canvas focusability (nodes are not focus stops; the outline is the alternative). Minor, checklist-level.
4. **README §5** still says the outline is keyboard-complete via “row buttons + context menu”; the context menu is pointer-only — the actual keyboard path is the inspector actions menu. Wording only.
5. Keyboard reachability of the SwiftUI `Menu` and focus ring were **source-verified, not runtime-verified** (no build/key-window capture; P4 residual, as the checklist declares).

**Conclusion:** no round-1 blocking/major finding remains. PASS-WITH-CAVEATS pending owner acceptance of the
compact-label C2 deviation and the `Shift+F10`/shortcut residual; live keyboard + VoiceOver capture stays P4.
