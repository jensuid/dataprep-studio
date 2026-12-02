# Explore — accessibility evidence (A1–A12)

> **Card:** TASK-P2-005 `[UI]` · **Design contract:** `review-checklist.md` §7, `FROZEN.md` (F-21, R3-01)
> **Method:** implementation review + native offscreen render (`docs/phase-2/ui-evidence/*.png`) +
> `Tests/ExploreUITests/` (32 tests). This session is headless: VoiceOver speech output and
> real key-window focus cannot be captured here. F-21 explicitly allows the live VoiceOver
> spot-check to land in P4; everything verifiable natively/structurally is recorded below.

## 1. Status

| # | Item | Status | Evidence |
|---|---|---|---|
| A1 | Golden path keyboard-only: Add Data → import → preview → profile → export | **PASS** (implementation) | `⌘O` on Add Data (`ExploreRootView`), sheet initial focus (`.focused(.chooseFile)`), `Esc` (`.keyboardShortcut(.cancelAction)`), `⌘↩` (`.defaultAction`), grid arrows (`onMoveCommand`), Space/Home/End (`KeyMonitor`), export `⌘↩`. Focus restore to grid via `requestGridFocus()` after a successful load. Snapshot 17/23 show the focus ring. |
| A2 | Focus ring 2 px accent, offset 1 px, light+dark | **PASS** | `focusRing` modifier in `DesignTokens.swift`; applied to grid cells and sheets. Snapshot 03 (grid cell), 17 (import), 23 (overwrite Cancel). |
| A3 | Import focus order, `Esc`/`⌘↩`, error focus | **PASS** (implementation) | Section order in `ImportSheetView` (file → parsing → numbers/dates → missing → malformed → types → footer). Error banner has `EX-IMP-ERROR` and is announced (`ImportDraft.present`). `Esc`/`⌘↩` wired on the footer. |
| A4 | Grid arrow keys, Space select, Home/End; VoiceOver row/column/value | **PASS (contract) / live VO → P4** | `onMoveCommand` + `KeyMonitor` (keyCode 49/115/119); selection keyed by `rowIDs`; per-cell `accessibilityLabel` (`A11y.cellLabel`) unit-tested for value/null/empty/invalid; row `.isSelected`; grid label “Preview grid … rows x to y of N”. |
| A5 | Full-profile progress `accessibilityValue` “4 of 12” | **PASS (contract) / live VO → P4** | `EX-PRF-PROGRESS` with `.accessibilityValue(A11y.progressLabel)`; tested (`FormattingTests`). Snapshot 08. |
| A6 | Status never colour-only | **PASS** | Every chip/cell pairs tint with icon **and** text: `NULL`, `""`, `⚠ <invalid>`, `~ sampled`, `✓ exact`, `pinned`, `partial`, `evicted`, `PREVIEW-ONLY`. Snapshots 03/07/08/09/12/13. |
| A7 | AA contrast for pairs actually used | **PASS** | `DesignTokenTests.testContrastPairsMeetAA` measures WCAG ratios from the token table (light/dark) and fails below 4.5. Measured: text-secondary/surface 6.35–6.39; text-secondary on selection 5.44/4.89; accent-text on muted 5.32/5.48; white/accent-control 5.59/5.13; success/warning/error text on 12 % tint 5.11–7.67. |
| A8 | N-15 residual not used in Explore | **PASS** | Explore never renders `NodeExecutionStatus.idle`; dataset states are `pinned`/`partial`/`evicted`/`sampled` (snapshots). The N-15 combination is absent by design (`state-inventory.md` §1). |
| A9 | Pointer targets ≥ 24×24 | **PASS** | `IconButton` 24×24 (`DesignTokens.Control.minHitTarget`); row checkbox cell 26×28; toolbar buttons ≥ 22×24; chip height 18 is non-interactive. |
| A10 | Overwrite confirmation initial focus Cancel | **PASS** | `ExportSheetView.overwritePanel.onAppear { focus = .cancel }` + `announce`; Cancel has `.cancelAction`; snapshot 23 renders the ring on Cancel. |
| A11 | No time-limited hints; report can be reopened | **PASS** | No timers/toasts; banners persist until dismissed; diagnostics/profile panels stay open; import report data retained on `SourceItem`. |
| A12 | Reduce Motion: no decorative animation | **PASS** | No `withAnimation`/`.animation` anywhere in `Sources/ExploreUI` (grep); state changes are immediate. |

## 2. R3-01 (minor) — closed

- The **only** "current" item is the active data source: `SourceSidebarView` applies
  `.accessibilityAddTraits(.isSelected)` to the active row and no `aria-current`/current trait to
  profile columns.
- Profile column rows use `.isSelected` (multi-select style) in `ProfilePanelView.columnRow`; the
  grid header uses accent text + background, not a "current" trait.

## 3. F-21 contract mapping (native identifiers/roles)

| Element | Identifier | Role/behaviour |
|---|---|---|
| Root | `EX-ROOT` | contain + label “Explore, orders.csv, 7,992 rows, 12 columns” |
| Data sources | `EX-SRC-LIST` / `EX-SRC-ROW-<uuid>` | list + button rows, active = selected |
| Preview grid | `EX-PRV-GRID` | contain, label “Preview grid, rows 1 to 100 of 4,795” |
| Row / cell | `EX-PRV-ROW-<rowID>` / `EX-PRV-CELL-<rowID>-<col>` | row `.isSelected`; cell label carries column, value and status |
| Sort | `EX-PRV-SORT` / header buttons | “Sort by total, descending, preview only” |
| Page | `EX-PRV-PAGE` | label “Page 1 of 48” + adjustable action |
| Profile basis | `EX-PRF-BASIS` | “Quick profile, sampled, 2,000 of 7,992 rows” |
| Progress / cancel | `EX-PRF-PROGRESS` / `EX-PRF-CANCEL` | value “4 of 12 columns, 33 percent” |
| Diagnostics | `EX-DIA-ITEM-<n>` | “Warning, malformedRow, 8, …” list items (not fake buttons) |
| Export | `EX-EXP-PRIMARY` / `EX-EXP-REPLACE` | “Export CSV, 7,992 rows, 12 columns”; “Replace file, destructive” |
| Lifecycle | `EX-DS-BANNER` / `EX-DS-RELOAD` / `EX-DS-REIMPORT` | status banner + explicit recovery actions |

Identifiers are defined once in `Accessibility.swift`; the strings used in labels are produced by
`A11y` and covered by tests (`FormattingTests.testAccessibilityLabelsCarryNamesAndStates`).

## 4. Residual (not a blocker for this card)

| Item | Why | Where |
|---|---|---|
| Live VoiceOver utterance/spot-check on 3 cells (A4) and progress (A5) | Headless session cannot run/record VoiceOver speech (`FROZEN.md` F-21 allows native VoiceOver evidence in P4) | P4 accessibility pass |
| Native key-window focus screenshots | Offscreen windows have no key window; sheets use the same `focusRing` modifier with `demoFocusRingEnabled` | Regenerate on a desktop session with `scripts/ui-snapshots.sh` (or capture live app) |
| Reduce Motion runtime toggle | Code has no animation to disable; verify visually on a desktop | P4 |
