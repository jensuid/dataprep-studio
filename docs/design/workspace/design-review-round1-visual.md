# Workspace P3 — Independent Visual / Token Review (Round 1)

Reviewer: `visual-review-2` (did not author artifacts) · Sources: `tokens.md` (FROZEN), `FROZEN.md`, `token-mapping.md`, `review-checklist.md`, `prototype.html`, `wireframes.html` (token block + 12 frame captions) · Method: CSS/token source audit + WCAG 2.1 luminance computation; no browser, no image viewing.

**Verdict: PASS-WITH-CAVEATS** — token parity is exact and contrast passes; caveats are prototype node geometry, off-scale type/spacing, and two wireframe deviations from the locked node-card mapping.

## Findings

| ID | Severity | Evidence | Required fix |
|---|---|---|---|
| RV-01 | major | `prototype.html:114-115` node is `width:168px;min-height:72px` with padding `10px 10px 8px 12px`; content = 22 (head) + 3 + 14.85 (summary) + 5 + 14.85 (counts) + 18 + 2 ≈ **80px**, not the D3/token 168×72; edge SVG coords assume 72. | Use fixed `height:72px` and trim a line/padding, or re-open D3 and re-measure edges. |
| RV-02 | major | `prototype.html:119` reserves `padding-right:34px` for the absolute badge (`124`), but join badge “needs 2 inputs” at 10px is ≈80–83px wide incl. 7px dot → spans from x≈77 while the title box runs to x≈126; badge paints over the ellipsised “Join customers”. Violates FROZEN #2 “label never overlaps indicator”. | Reserve ≥84px, or move status into the counts row as `wireframes.html` does. |
| RV-03 | major | Type outside 16/13/11/12-mono. Prototype: 10px `.outline-row .st` (104), `.node .badge` (124), `.kpi .l` (179), `.tab .n` (152), `.joincard .m` (194), `.issue .code` (202), 9px `.chev/.box`, 20px doc h1. Wireframes: 12.5 `.node-title` (628), 10.5 `.node-sub/.node-counts` (630/636), 9.5 `.nbadge/.node-flag/.orow .ost` (646/659/553), 9 `.orow .num` (533), 8.5 `.orow .og/.tab .tn/.cell-null` (537/868/1081), 7.5–8 elsewhere. | Map to 11/13/12-mono; if 168×72 cannot hold an 11px caption, raise the card size with owner rather than invent 9.5/8.5px. |
| RV-04 | minor | Spacing/radius off-scale: prototype gaps 2/6/10, margins 3/5/6/7/9/10, `padding:5px 9px`; wireframes gaps 1/2/3/5/6/7/9, padding 7/9/10/11; `border-radius:3px` at prototype:171 (`.box`) and wireframes:533/1081/1082 — 3 is not 4/6/10/999. | Snap to 4/8/12/16/24/32 and 4/6/10/999 (3→4). |
| RV-05 | major | Colour-only severity in prototype Diagnostics: `.sev` (204) and `.sev.info` (205) are identical 7px circles differing only in hue; issues (431-432) carry code+message but no severity word or distinct shape. Violates tokens.md §3.8 / A5. | Give each severity a distinct icon shape plus a “Warning/Info/Error” label. |
| RV-06 | minor | Prototype Flow Outline status is uniformly `text-secondary` (`:104`, all `.st`), while `token-mapping.md` §3 assigns `success-text`/`warning-text`/`error-text` per status; stale and succeeded look identical and outline rows carry no status icon. | Add `.st.ok/.warn/.err` variants (as wireframes `.ost`, 550-555) and a status dot/icon. |
| RV-07 | minor | Prototype NULL cell uses `text-tertiary` (`:185`) = **2.87:1** light / 3.64:1 dark for a meaningful data value; mapping §4 mandates tertiary, contradicting tokens.md §1 (tertiary only for placeholder/disabled/decorative). | Use `text-secondary` (6.35/6.39) and keep the ⊘ icon; or record a ratified exception. |
| RV-08 | major | Wireframes node cards use `background: var(--ds-surface-elevated)` (`:591`) instead of `surface` per mapping §2, and selected fill is `color-mix(accent 12%, surface-elevated)` (`:601`) — 12% in both themes, while `accent-muted` is 12% light / **22% dark**. Dark cards sit one step lighter than spec and selection is under-tinted in dark. | Card → `surface`; selected fill → `var(--ds-accent-muted)` over `surface`. |
| RV-09 | major | Wireframes adds unratified treatments: 22px icon chips filled `color-mix(node-color 14%)` (`:612-621`) and 16px status flag pills tinted 16%/14% (`:659-676`). tokens.md §2 defines card = surface + 3px bar + tinted icon + label; no chip fill or pill exists. Adds 11 colour fills and changes the card silhouette. | Drop the chip fill (icon colour on surface) / convert the flag to the mapped badge, or add tokens + owner approval. |
| RV-10 | minor | Shadow role exceeded: prototype selected node adds glow `box-shadow:0 0 0 3px var(--ds-accent-muted)` (`:117`); wireframes selected source/outline rows use `inset 2px 0 0 var(--ds-accent)` (`:499`, `:532`). tokens.md §5 allows only one `0 1px 3px` and no glow; selection token is border + fill. | Rely on border/fill; delete the glow and inset accent bars. |
| RV-11 | minor | Size drift vs mapping §2: prototype counts mono 11px (`:124`; expected 12), badge dot 7px (`:125`; expected 8); wireframes badge dot 6px (`:636`), counts 10.5 (`:636`), icon glyph 13px inside the 22px box (`:625` — box correct, glyph small). | Align to mapping or amend mapping with measured values. |
| RV-12 | minor | Prototype canvas grid `opacity:.55` (`:108`) vs token-mapping §1 “@ 40%”. (The `radial-gradient` here is a dot pattern, not a colour gradient — accepted.) | Set `.40`. |
| RV-13 | minor | Union glyph: the accepted `arrow.triangle.branch` substitution is not drawn. WF-12 uses three equal horizontal lines (`#i-union`, `:1286`) at 10×10 (`:3204`), which reads as a menu/list icon and barely differentiates union from other line icons. **The substitution itself is accepted, not a defect.** | At implementation use the accepted symbol; optionally make the menu placeholder more distinct. |
| RV-14 | minor | Prototype screen 3 shows the Join pane with all tabs `aria-selected="false"` (`:509-510`) — no active tab while tab content is replaced; visually the tab strip appears entirely inactive. | Keep Join reachable from a tab, or mark the join state on the tab strip. |

## Contrast (WCAG 2.1, computed from token hex)

| Foreground | Background | Light | Dark | Ratio L / D | Claim |
|---|---|---|---|---|---|
| text-secondary | surface | #5F5F64 | #A8A8AD | 6.35 / 6.39 | text — AA |
| accent-text | accent-muted (12%/22% over surface) | #0062CC | #5CB0FF | 4.97 / 5.02 | text — AA |
| success-text | success 12% tint | #1A6B2B | #7BE39A | 5.99 / 7.65 | text — AA |
| warning-text | warning 12% tint | #8F5200 | #FFC46E | 5.65 / 7.67 | text — AA |
| error-text | error 12% tint | #C21F14 | #FF8F88 | 5.11 / 6.05 | text — AA |
| white | accent-control | #FFFFFF | #FFFFFF | 5.59 / 5.13 | text (button label) — AA |
| text-secondary | accent-muted (row selection) | #5F5F64 | #A8A8AD | 5.44 / 4.89 | text — AA (matches tokens.md) |
| text-tertiary | surface | #98989D | #7C7C81 | **2.87 / 3.64** | text — FAIL for meaningful use (RV-07); only valid for idle dot/icon |

Raw `success`/`warning`/`error` appear only as 6–8px dots/icons in both files — icon claim, not text; no numeric text claim is made for them.

## What is already correct

- **Token parity is exact.** Every `--ds-*` light and dark value in `prototype.html:9-40` and `wireframes.html:13-112` matches `tokens.md` §1/§2/§5, including `accent-muted` alphas `.12/.22` and union `#41B7E8/#70D7FF`; no hex/rgb/hsl value exists outside either token block (full-file scan).
- **Node colours**: all 11 node-type colours match §2; join/union are distinguished by colour + label; the documented `arrow.triangle.branch` substitution is noted as accepted.
- **Status tokens**: badges use `success-text`/`warning-text`/`error-text` for words and raw `success`/`warning`/`error` for dots (prototype 126-127, wireframes 640-645) — no node status is colour-only; each has dot + text.
- **Geometry**: 1280×820 frames, toolbar 52, sidebar 240, inspector 320, node 168×72 (wireframes), min 1100×700 with 648 canvas — all correct; inspector footer is `flex:none` below a scrolling body and stays inside bounds in both files.
- **Contrast**: all six required pairs ≥ 4.5 in both themes; values reproduce the frozen claims (4.97/5.02 accent on muted, 5.59/5.13 white on control), lowest text pair 4.89 (dark secondary on selection).
- **Discipline in wireframes**: severity chips carry ✓/↻/× glyphs (no colour-only severity), 12 frames each have measured captions, and WF-11 declares the 1100×700 minimum honestly.
- **Scope honesty**: no charts, no save affordance, Undo/Redo visibly disabled; counts use mono in both files.

Independence: this review was performed by a separate agent that did not author the artifacts.
Limitation: reviewer could not view rendered images; visual claims are based on CSS/token values and source review.
