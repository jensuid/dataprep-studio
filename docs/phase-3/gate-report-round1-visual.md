# P3 Gate Review — Round 1 (Visual / UX / Accessibility)

**Commit:** `31ee50e` · **Reviewer:** independent (did not implement P3) · **Date:** 2026-12-02
**Scope:** FROZEN P3 D1–D25/W1–W10, `docs/phase-3/` evidence, `Sources/WorkspaceUI/`.
**Verdict: FAIL** — one blocking a11y finding (G1V-02: FROZEN W4 “keyboard-complete outline” is not
implemented, yet `a11y-checklist.md` marks A1/A9 **PASS**). Visual findings are major/minor, no data-loss.

## Limitation & independence
No rendered-image perception: inspection was OCR (5 of 16 PNGs: 03, 08, 10, 11, 13) + source/doc
reading; visual judgments about pixels I could not OCR are labelled PARTIAL, not invented.
Independent: I wrote no WorkspaceUI code, tests, design, or evidence. Read-only session; the only file
written is this report. Numbers cross-checked against `ui-evidence/README.md` (not re-run; no builds).

## Evidence authenticity (task 1)
- All 16 PNGs exist; `sips` sizes: 14×1280×820, 2×1100×700 (13/14) — matches README. Dark variants
  02/04/14/16 present. OCR found no blank frame; 03/08/11 captions and numbers match README
  (`1,998 × 12`, customers `180 × 8`, Filter out `1,199`, `12 → 12`, “Unapplied changes”).
- **Screenshot 13 “Output @ x≈1128” is a false alarm.** The supplied OCR helper `/tmp/ocr2.swift`
  hardcodes `*1280 / *820`; on a 1100×700 image that inflates x by 1.164. Rescaled, “Output” is at
  **x≈969** (node right edge ≤1097) — inside the 1100 window. Toolbar last item “Redo” OCR x≈936;
  no clipping. Fit occurs because the snapshot builds a fresh 1100-wide `NSHostingView`
  (`WorkspaceSnapshotRunner.swift:196-217`), not because resize refits.
- Dark/light parity at minimum: PARTIAL (14 not OCR'd; dims/theme confirmed only).

## Findings
**G1V-02 — blocking (a11y; FROZEN W4, A1, A2, A9).** The keyboard contract is absent, not partial:
`grep` over `Sources/WorkspaceUI` finds **no** `onMoveCommand`, `onKeyPress`, `focusable`, or
`Shift+F10` handler. Outline rows are plain `Button`s with a pointer-only `.contextMenu`
(`WorkspaceSidebarView.swift:225`, items `:246+`); Rename/Duplicate/Disable/Connect-to/Delete therefore
have **no keyboard path**, Export has no `keyboardShortcut` (`WorkspaceRootView.swift:240-254`), canvas
nodes are `.onTapGesture` only (`FlowCanvasView.swift:557`), and `focusRing` is selection-driven, never
key-focus-driven (`DesignTokens.swift:290-297`, called with `isActive: isSelected`,
`FlowCanvasView.swift:574`). A9’s “↑/↓ move selection · Enter configures · Shift+F10 row menu” and A1’s
“every action has a keyboard path” are **overclaims**; A2 should be PARTIAL at best. A keyboard-only
user cannot rename, duplicate, disable, delete, or connect-to from the outline, and sees no focus ring.
**G1V-01 — major (visual; FROZEN #2 “label never overlaps indicator”; RV-02 regression).** FROZEN fix
was applied to the HTML prototype only. In `NodeCardView` the title HStack reserves just 8 pt trailing
(`FlowCanvasView.swift:515`) while the status badge is an absolute top-right overlay (`:519`, `:582-597`)
whose capsule is ~60–66 pt wide on a 168 pt card. The title is laid out to x≈160 and painted **under**
the badge; the badge’s 0.92-opacity surface hides the tail and the ellipsis. OCR 13 shows the effect:
`Filter Rc• succeeded`, `Select / Rem• stale`, `orders.c• succeeded` instead of the full titles. Long
titles (“Join customers”, “Select / Remove Columns”) fail the FROZEN guarantee; it does not hold even
for short ones. Fix: reserve ≈76 pt trailing (RV-02 value) or put the badge in the HStack flow.
**G1V-03 — minor (resize robustness).** `onChange(of: geo.size)` merely stores `canvasSize`
(`FlowCanvasView.swift:68-70`); fit runs only on appear, fit-request, or node-count change (`:64-71`,
`:404`). A live 1280→1100 resize keeps the old pan/zoom and can push nodes off-canvas; the Fit control
exists, so recovery is one click and screenshot 13 is not clipped. Not a minimum-window failure.
**G1V-04 — minor (state honesty).** `runningDescription` computes `done+running` of
`done+running+queued` and excludes stale nodes (`WorkspaceModel.swift:336-343`), hence “Running 3 of 4”
while the outline says 6. Screenshot 11 is state-only (README §4 discloses it) but the injected state —
Join queued while its downstream Select/Output are stale — is not reachable from the engine, and “3 of 4”
reads as a 6-node graph contradiction.
**G1V-05 — minor (copy contradiction).** Screenshot 11 shows the same node as `Filter Rows • running`
and `stale — run to update` (OCR y≈96). The inspector header reads `model.stale`
(`WorkspaceInspectorView.swift:98-104`), and `run()` never clears stale until outcome application
(`WorkspaceModel.swift:724-737`, `:776-780`) — so this also happens in a real run. Telling the user to
run a step that is running is contradictory; suppress the stale label while status is queued/running.
**G1V-06 — minor (ledger).** TASKS claims “17 test UI”; STATE claims “18”. Tracked count at HEAD is
**18** (17 `WorkspaceModelTests` + 1 `WorkspaceSmokeTests` via `git grep -c`). TASKS is stale, not
STATE. An untracked `Tests/WorkspaceUITests/TempSourceSafetyProbe.swift` exists in the worktree and
must not be counted against commit `31ee50e`.
**G1V-07 — minor (README wording).** “disabled node opacity + bypass label” (README §3): the card shows
opacity 0.55 + `disabled` badge; “disabled · bypass” is inspector/a11y text only
(`FlowCanvasView.swift:615`, `WorkspaceInspectorView.swift:96-100`). Present but not on the card.

## Exit-criteria checklist (visual/UX/a11y subset)
| Criterion | Status | Note |
|---|---|---|
| Evidence set complete, correct sizes/themes | PASS | 16 PNG, 1280/1100, light+dark |
| Captions/numbers honest vs README | PASS (03/11) · PARTIAL (08/10/15) | join exact numbers not OCR-legible |
| Min 1100×700: no clipping, toolbar whole, canvas usable | PASS | after correcting OCR scale; see G1V-03 |
| Node card 168×72, surface+3px bar+icon+counts+badge | PASS (structure) | dimensions/source verified |
| FROZEN #2 label never overlaps indicator | **FAIL (major)** | G1V-01 |
| State coverage (empty, dirty, before/after, join, diagnostics, stale/disabled, running, connect, empty result, min) | PASS (presence) · PARTIAL (honesty 10/11) | synthetic frames disclosed |
| Copy: stale / running / “3 of 4” not contradictory | PARTIAL | G1V-04, G1V-05 |
| A1 every action keyboard-reachable | **FAIL (blocking)** | G1V-02 |
| A9 key map / focus order / Shift+F10 | **FAIL (blocking)** | G1V-02 |
| A2 visible focus ring | PARTIAL | selection-driven only; no key-window capture |
| A3/A4/A5 labels & icon+text status | PASS | source-verified |
| A6 24×24, A7 token AA | PASS (source/token) · not re-measured | A8/A10 PARTIAL as declared |
| Test ledger consistent | PARTIAL | G1V-06 |

**Conclusion:** do not freeze/sign off as-is. Fix G1V-01 (small layout change) and either implement
W4 keyboard parity (↑/↓/Enter/Shift+F10, shortcuts for Export/Rename/Duplicate/Disable/Delete/Connect,
focus-driven ring) or correct A1/A2/A9 to PARTIAL and re-scope W4 with the owner. G1V-03/04/05/06/07
can ride into the fix round.
