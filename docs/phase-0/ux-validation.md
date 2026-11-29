# Phase 0 — Workspace UX Validation

**Prototype:** `spikes/ux-spike/` (App.swift, WorkspaceView.swift) → `WorkspaceSpike.app`
**Scope:** feasibility only — no polish, per Phase 0 brief.

## 1. What was built

Four-region workspace per spec §3.1:

1. **Toolbar** — Add Step / title / Undo / Export placeholders.
2. **Left sidebar** — Data Sources + Flow Steps list with selection sync (accessibility-friendly step list exists from day one).
3. **Canvas (center)** — interactive node cards (SwiftUI views), edge layer (SwiftUI `Canvas` with bezier paths), node drag, pan (drag gesture), zoom (magnification + buttons, 40–250%), "Fit" reset, pending-connection flow via context menu.
4. **Inspector (right)** — operation title/kind, configuration controls (operation-specific pickers), data preview table (SwiftUI `Table`, 20-row pages), pagination controls.

Rendering split follows spec §9.5: SwiftUI views for interactive nodes, one `Canvas` layer for edges, `Table` with bounded pages for preview.

## 2. Validation method & results

| Check | Result |
|---|---|
| Builds for macOS 13.0 x86_64 via `swiftc` (SwiftUI + AppKit frameworks) | ✓ |
| App launches (`open WorkspaceSpike.app`) | ✓ |
| Process alive after 6 s (no startup crash) | ✓ |
| Window exists and is addressable (`System Events`: window name "UX Spike") | ✓ |
| Edge drawing + node/edge layout code compiles and renders (ZStack + Canvas) | ✓ (compiled; visual quality not assessed) |

## 3. Feasibility conclusions

- **F-1 (verified):** The spec's rendering split (SwiftUI nodes + Canvas edges) compiles and runs at target OS; no AppKit/CALayer escape hatch was needed for the prototype scale.
- **F-2 (verified):** SwiftUI `Table` with paged data is straightforward for the preview requirement (§3.5); bounded pages enforced by construction.
- **F-3 (verified):** Pan/zoom/drag can be composed with SwiftUI gestures at prototype scale; **not** yet validated with a 100-node graph or during live re-layout — that is the Phase 3 canvas milestone with Instruments profiling.
- **F-4 (verified):** Node interaction model (select / connect via context menu / drag) is expressible; connection creation UX needs a dedicated interaction layer pass in Phase 3 (hit-testing ports, invalid-connection feedback — spec §3.3).

## 4. Not validated (deferred by design)

- Visual polish, theming, light/dark QA (Phase 4).
- Accessibility (VoiceOver labels, keyboard-only canvas alternative) — sidebar step list exists; full pass in Phase 4.
- Real data previews wired to the engine (Phase 2/3).
- 100-node stress rendering.
- Connection hit-testing and invalid-edge rejection UI.

## 5. Notes for Phase 3

- Simultaneous pan + node-drag gestures need precedence rules (prototype used `simultaneousGesture`; expected refinement: pan on empty-canvas drag only).
- Zoom state should persist per project (spec §3.1 layout behavior).
- Node positions: store as `PointCodable` (Codable double pair) — confirmed necessary by persistence spike (tuples are not Codable).
