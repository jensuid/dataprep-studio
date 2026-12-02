# Workspace — Accessibility checklist (TASK-P3-002)

> Design contract: `docs/design/workspace/review-checklist.md` A1–A12 (FROZEN 2026-12-02),
> Spek §3.8. Status **PASS** = implemented + test/evidence; **PARTIAL** = implemented, native
> evidence deferred to P4; **N/A** = not in this slice.

| # | Contract | Status | Evidence |
|---|---|---|---|
| A1 | Every action has a keyboard path | **PASS** | Toolbar buttons/menus; Flow Outline rows are `Button`s (Enter/Space); every row action is also in the inspector header **Step actions** menu (Tab → Enter): Configure, Run from here, Rename, Duplicate, Disable, Connect to…, Delete. `⌘O` Add Data, `⌘⇧A` Add Step, `⌘R` Run, `⌘E` Export, `⌘.` Cancel, `⌘↩` Apply. The `Shift+F10` pointer-context-menu shortcut from the design key map is **not** implemented; the Actions menu is the keyboard path. |
| A2 | Visible focus ring, preserved across tabs | **PARTIAL** | Outline rows now use `@FocusState` + 2px accent ring on key focus; inspector/native controls use the system focus ring. Canvas nodes are not focus stops (the outline is the alternative). Live key-window capture remains P4. |
| A3 | Node/outline label = title, kind, status, counts | **PASS** | `NodeCardView.accessibilityLabel` and `outlineLabel()` include title, kind, status, counts; disabled adds "disabled, bypassed"; outline adds inputs. `WorkspaceModelTests.testEveryNodeStyleSymbolExistsOnMacOS13` covers icon existence. |
| A4 | Canvas has a concise label; detail via outline | **PASS** | `WorkspaceRootView`/`FlowCanvasView` labels ("Flow canvas, N steps…"); the outline is a separate accessible list. |
| A5 | Status never colour-only | **PASS** | Every status = SF Symbol + text label; diagnostics carry an explicit "Error/Warning/Info" word; stamps are dot + label. |
| A6 | Hit targets ≥24×24 | **PASS** | `DesignTokens.Control.minHitTarget` = 24 used by icon buttons, ports (24 hit area / 9 visual), row menu, toggles. |
| A7 | AA contrast in light + dark | **PASS (token-verified)** | FROZEN token pairs measured in design review: secondary 6.35/6.39, accent-text on muted 4.97/5.02, success/warning/error text on 12% tints ≥5.11, white on accent-control 5.59/5.13. NULL uses secondary, not tertiary. |
| A8 | Reduce Motion respected | **PARTIAL** | The slice uses no decorative animation; run indicators use system `ProgressView`. An explicit `accessibilityReduceMotion` branch is not needed yet (no custom animation); noted for P4 when transitions are added. |
| A9 | Key map / focus order | **PASS (implemented subset)** | Tab order toolbar → sidebar (sources → outline) → canvas controls → inspector (canvas nodes are not focus stops; the outline is the alternative); ↑/↓ move outline selection via `onMoveCommand`, Enter selects the focused row (configure via the inspector), Esc clears/cancels connect, `⌘⇧A/⌘R/⌘E/⌘.` shortcuts. `Shift+F10` is not implemented; use the inspector **Step actions** menu. |
| A10 | Status changes announced | **PARTIAL** | `WorkspaceModel` exposes run/stale/status state and the canvas shows a running strip; live VoiceOver announcements are not captured headlessly (P4, same residual as P2 F-21). |
| A11 | Preview table cells distinguishable by label | **PASS** | `PreviewTableView` renders `NULL` (minus + label), `""` (quoted empty), `⚠ original` (invalid) as distinct text; no reliance on colour. |
| A12 | No time-limited hints; diagnostics re-openable | **PASS** | Diagnostics tab persists after run; banners are manually dismissable; no auto-hiding toast. |

## Native evidence deferred (P4)

- Live VoiceOver speech output and key-window focus capture (headless session cannot render it).
- Reduce Motion verification once custom transitions exist.
- Full a11y audit of the native menu bar (Add Step/Export sheets reuse P2 evidence 16/17/32).
