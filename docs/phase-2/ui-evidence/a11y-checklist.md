# Explore — accessibility evidence (A1–A12)

> **Card:** TASK-P2-005 · **Contract:** `review-checklist.md` §7, `FROZEN.md` (F-21, R3-01).
> **Method:** implementation review + native offscreen render (`docs/phase-2/ui-evidence/`) +
> `Tests/ExploreUITests` (41 tests). Gate round 1 and 2 findings were remediated in
> TASK-P2-REM-5 / REM-6.
> Live VoiceOver speech cannot be recorded in this headless session; F-21 allows that
> specific native spot-check in P4. Everything structural is verifiable below.

## 1. Status

| # | Item | Status | Evidence |
|---|---|---|---|
| A1 | Golden path keyboard-only | **PASS (implementation; live walkthrough P4)** | `⌘O`, `Esc`, `⌘↩`, Tab order; sheet initial focus; error focus to banner (`ImportSheetView.onChange(banner)`), focus returns to grid on sheet `onDismiss` (`requestGridFocus`); grid arrows (`onMoveCommand`) + Space/Home/End (`KeyMonitor`). Snapshots 17/23/32. |
| A2 | Focus ring 2 px accent offset 1, light+dark | **PASS** | `focusRing` modifier; sheets use `demoFocusRingEnabled || focus == .chooseFile/.cancel` (real focus in-app). Grid cell ring in 03; import ring 17/32; Cancel ring 23. |
| A3 | Import focus order, Esc/⌘↩, error focus | **PASS** | Section order; `Esc`/`⌘↩`; blocking errors move focus to `EX-IMP-ERROR` and announce. |
| A4 | Grid arrow/Space/Home/End; VO row/column/value | **PASS (contract) / live VO → P4** | Keys implemented; cell labels from `A11y.cellLabel` unit-tested for value/null/empty/invalid; row `.isSelected`; grid label. |
| A5 | Progress `accessibilityValue` “4 of 12” | **PASS (contract) / live VO → P4** | `EX-PRF-PROGRESS` + `A11y.progressLabel`; snapshot 08. |
| A6 | Status never colour-only | **PASS** | NULL, `""`, `⚠ invalid`, `~ sampled`, `✓ exact`, `pinned`, `partial`, `evicted`, `PREVIEW-ONLY` all carry text + icon. |
| A7 | AA contrast for pairs actually used | **PASS** | `text-tertiary` is now only disabled text and decorative separators; meaningful labels/glyphs use `text-secondary`. `DesignTokenTests` measures the documented pairs (light/dark) — no measured pair fails; tertiary remains documented out of AA for placeholder/disabled. |
| A8 | N-15 residual not used | **PASS** | No `idle` state in Explore; dataset chips are pinned/partial/evicted/sampled. |
| A9 | Pointer target ≥ 24×24 | **PASS** | `DSButtonStyle` clamps height to 24; icon buttons 24; pager/dismiss/search-clear/filter-sort remove 24; checkboxes 26×28; delimiter/segment 24; over-budget menu min height 24. |
| A10 | Overwrite initial focus Cancel | **PASS** | `onAppear { focus = .cancel }` + cancelAction; ring 23. |
| A11 | No time-limited hints | **PASS** | No timers/toasts; banners and reports persist. |
| A12 | Reduce Motion | **PASS** | No `withAnimation`/`.animation`/`.transition` in `Sources/ExploreUI`. |

## 2. R3-01 closure

Only the active data source is exposed as selected/current
(`SourceSidebarView`). Profile column rows use `.isSelected` only
(`ProfilePanelView.columnRow`); no `aria-current`/current trait is used on the
profile column. Fixed in TASK-P2-005 and retained after remediation.

## 3. Native identifier contract (F-21)

| Element | Identifier | Role/behaviour |
|---|---|---|
| Root | `EX-ROOT` | contain, label with dataset/rows/columns |
| Sources | `EX-SRC-LIST` / `EX-SRC-ROW-<uuid>` | list + button rows, active selected |
| Grid | `EX-PRV-GRID` | contain, label “rows 1 to 100 of N” |
| Row / cell | `EX-PRV-ROW-<id>` / `EX-PRV-CELL-<id>-<col>` | row selected trait; cell label carries type + null/empty/invalid |
| Sort / page | `EX-PRV-SORT` / `EX-PRV-PAGE` | “preview only”; adjustable page value |
| Profile | `EX-PRF-BASIS` / `EX-PRF-PROGRESS` / `EX-PRF-CANCEL` | sampled/exact label; progress value; cancel |
| Diagnostics | `EX-DIA-ITEM-<n>` | list items, not fake buttons |
| Export | `EX-EXP-PRIMARY` / `EX-EXP-REPLACE` | “Export CSV, N rows, C columns”; destructive Replace |
| Lifecycle | `EX-DS-BANNER` / `EX-DS-RELOAD` / `EX-DS-REIMPORT` | status + recovery actions |

Banner/no-match/empty-workspace containers use `.accessibilityElement(children:
.contain)` so action buttons remain reachable (gate round 1 M-02 fix).

## 4. Gate round 1 → remediation mapping (TASK-P2-REM-5)

| Finding | Status | Fix |
|---|---|---|
| B-01 disabled buttons looked enabled | FIXED | `DSButtonStyle` reads `isEnabled` (tertiary text, muted surface, border); snapshot 22 |
| B-02 fabricated import numbers | FIXED | chip/sample header derive from `ImportReport` (`partial` only when `isPartial`); snapshot 16/18 |
| M-01 cancel copy said “quick” with exact panel | FIXED | copy says “previous profile is unchanged”; cancel keeps previous mode; 09 |
| M-02 banner actions unreachable | FIXED | `.contain` for banners/no-match/empty/reading card |
| M-03 focus ring demo-only | FIXED | sheets drive the ring from real `@FocusState`; dark snapshot 32 |
| M-04 missing P0/P1 evidence | FIXED | snapshots 25–31 (quarantine, `""`, diagnostics empty, over budget, reload running, write failure, lower form) |
| M-05 targets < 24×24 | FIXED | min hit target 24 across icon/text controls |
| M-06 meaningful `text-tertiary` | FIXED | meaningful labels/glyphs → `text-secondary`; tertiary only disabled/decorative separators |
| R2 B-01 folder destination data loss | FIXED (REM-6) | `validate`/`canExport`/engine reject `isDirectory`; snapshot 30 uses a real read-only parent |
| R2 M-01 write-failure evidence | FIXED (REM-6) | snapshot 30 is a real Cocoa write error, no artifact |
| R2 M-02 policy evidence | FIXED (REM-6) | snapshot 31 (policies) + 33 (types) |
| R2 loading-strip actions | FIXED (REM-6) | loading strip uses `.contain`; loading placeholder replaces empty state |

## 5. Residual (P4, per FROZEN F-21)

1. Live VoiceOver utterances on three cells (null/empty/invalid), progress, and
   banner actions — structural labels/values exist, speech not recordable here.
2. Native key-window focus screenshot (offscreen windows have no key window);
   the app uses the same focus-driven modifier.
3. Reduce Motion runtime toggle (no animation exists to disable).
