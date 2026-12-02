# P3 Gate Round 2 — Post-review Fixes (delta for round 3)

> **Base:** `2cec3b3` (round 2 PASS-WITH-CAVEATS) → **fix commit** (this commit).
> **Verification:** `scripts/verify.sh` → **330/330, EXIT 0**; evidence regenerated (16 PNG).

Round 2 found no open round-1 blocking/major, but it found a **new regression** and two residuals. They
are addressed here so the final gate is not passing over a known defect.

| ID | Round-2 finding | Fix | Evidence |
|---|---|---|---|
| G2C-02 residual | `addInput`/Add Data still allowed during a run | `addInput` now returns `NodeID?` and refuses while `.running`; toolbar Add Data/⌘O disabled and `openImport` guarded | `testAddInputIsBlockedDuringRun`; `WorkspaceRootView.openImport` / toolbar `.disabled` |
| **G2C-05 regression** | mid-run Cancel was overwritten to `cancelled=false`, leaving unexecuted nodes queued | `cancelled = cancelled || plan.contains { statuses[$0] == .cancelled }`; after-last cancel still not reported as stopped | `ExecutionEngine.swift` cancel block; ExecutionTests 59/59 |
| G2C-08 race | a preview completing after selection moved could leak its ad-hoc handle | after `executeOperation`, if `draftNodeID` moved, call `releasePreview` for the old node before returning | `WorkspaceModel.previewChanges` |
| G2C-01 copy | “source is not affected” unconditional for nil-source pipeline drafts | generic copy “source files are never modified or overwritten”; `sourcePathDisplay` shows protected-source count | `ExportSheetView.swift`, `ExportDraft.sourcePathDisplay` |
| G2V-02 caveat wording | A9 “Enter configures” / “Tab → canvas” imprecise; README still said context menu is the keyboard path | A9/README now say Enter selects and the inspector Step actions menu is the keyboard path | `a11y-checklist.md`, `ui-evidence/README.md` |

## Still owner-facing (unchanged caveats)

1. Compact node-card status labels (`ok/run/stale/queue/off/...`) as a recorded C2 deviation; full words
   remain in outline/inspector/a11y/help.
2. `Shift+F10` is not implemented; the Step actions menu is the keyboard equivalent. FROZEN S-3 key map
   should be re-worded at the next design touch.
3. Live keyboard/VoiceOver/key-window evidence remains P4.
4. Cancellation is code-fixed; the existing timing-loose test is not strengthened in this round.

## Counts

- UI tests: 26 (25 model + 1 smoke) · Execution 59 · P2 245 → **330 total**.
- Evidence: 16 PNG, 1280×820 / 1100×700, light/dark; README numbers unchanged (1,998×12, 180×8,
  filter 1,199, join 451).
