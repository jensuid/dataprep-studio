# Workspace P3 — Response to Independent Review (Round 1)

> Scope: `design-review-round1.md` (UX, R1-01..R1-13) and
> `design-review-round1-visual.md` (visual/token, RV-01..RV-14). Both reviewers are
> separate agents that did not author the artifacts (§7). This response records the revision;
> no finding is silently dismissed.

## 1. Verdict after revision

**Target: PASS-WITH-CAVEATS → FROZEN requested.** All blocking/major findings are addressed in the
artifacts listed below. Remaining minors are either fixed or explicitly accepted as document chrome
(not product UI) / implementation notes.

## 2. UX findings

| ID | Status | Fix / evidence |
|---|---|---|
| R1-01 | **FIXED** | Clean-config P0 state drawn as supporting inspector crop **S-1** in `prototype.html` (Ready banner, Apply/Revert disabled, Preview enabled). State index WF-02 no longer claims ST-23 and points to S-1. `state-inventory.md` ST-23 updated. |
| R1-02 | **FIXED** | Prototype Config now shows **Last run** only (applied `status = paid`), with the explicit note that the `refunded` draft has *not* been previewed and Preview changes computes its summary. Pre-preview numbers removed. |
| R1-03 | **FIXED** | Join screen is now internally consistent with its canvas: left input Select columns **4,795 × 7**, right customers **180 × 8**, join **Inner on customer_id**, output **4,795 × 14**; "needs 2 inputs" badge/banner replaced by succeeded/Ready. |
| R1-04 | **FIXED** | Metric defined in `review-checklist.md` D12 and `state-inventory.md` ST-30: `duplicateLeftKeys/RightKeys` = number of **key groups** with >1 row on that side; many-to-many only when one group has >1 on **both** sides. Prototype now shows `180 / 0` and an info banner "right keys are unique"; WF-04 labels the 180/0 value and the untriggered example. |
| R1-05 | **FIXED** | Union §4.6 drawn as supporting inspector crop **S-2**: two inputs, exact-name, `_source`, missing column = NULL, and a real type-conflict error (`region` string vs integer). `state-inventory.md` adds ST-36. |
| R1-06 | **FIXED** | `_source` contract unified everywhere: **values `input_1..n` in input order**, unique suffix `_source_2` if the name exists. README N2, checklist D13, hooks §3, S-2 copy. |
| R1-07 | **FIXED** | Flow Outline parity drawn as **S-3**: row context menu (Configure, Run from here, Rename, Duplicate, Disable, Connect to…, Delete) + focus order/key map (Tab order, ↑/↓, Enter, Shift+F10, Esc, ⌘⇧A, ⌘R). A1/A9/D21 and hooks S-05 updated. |
| R1-08 | **FIXED** | Cancel semantics unified: **cooperative between nodes; the in-flight node finishes, no partial result is published, completed results kept**. Flow §5, state-inventory §3, WF-05 copy updated; the crop now shows Filter succeeded / Select cancelled-before-start. |
| R1-09 | **FIXED** | `:focus-visible` added for `.src`, `.input`, `.check`, icon buttons; prototype copy no longer overclaims. |
| R1-10 | **FIXED** | Outline count 6; join screen keeps **Config** tab selected (no all-unselected tab strip). |
| R1-11 | **FIXED** | English labels declared authoritative in `token-mapping.md` §3; Indonesian prose in `tokens.md` §3 flagged as description, to be corrected at next token re-freeze. |
| R1-12 | **FIXED** | `state-inventory.md` §4 added: node/join numbers exact after Run; preview bounded (not sampled); partial sources labelled with read/imported/omitted counts. |
| R1-13 | **FIXED** | Prototype frame is `role="group"` (not `role="img"`), so tabs/buttons are not flattened. |

## 3. Visual / token findings

| ID | Status | Fix / evidence |
|---|---|---|
| RV-01 | **FIXED** | Prototype node is fixed `height:72px` with reduced padding so the card matches D3/tokens; edge coordinates remain valid. |
| RV-02 | **FIXED** | Badge space reserved (`padding-right:76px`, badge max-width 72px) and missing-input badge abbreviated; title no longer paints under the badge for the drawn states. |
| RV-03 | **FIXED (product)** | Product type inside the frames snapped to 16/13/11/12-mono (node title 13, sub 11, counts 12, badge/outline/status 11, tab counter 11, mono codes 11). Document-chrome sizes (index/annotation) remain editorial metadata, not product UI. |
| RV-04 | **FIXED (major)/ACCEPTED (minor)** | Radii 3→4 and the main spacing snapped to the 4/8/12 scale in product components. Residual 1–2px hairlines are borders/optical offsets, not spacing tokens. |
| RV-05 | **FIXED** | Diagnostics severity is no longer colour-only: each issue carries an explicit `Warning`/`Info`/`Error` word plus code and message; the dot remains a secondary cue. |
| RV-06 | **FIXED** | Outline status variants use `success-text`/`warning-text`/`error-text` and a glyph (`✓`/`↻`/`×`), not uniform secondary text. |
| RV-07 | **FIXED** | NULL cell uses `text-secondary` + `⊘` (6.35/6.39:1), not `text-tertiary`; mapping §4 corrected. |
| RV-08 | **FIXED** | Wireframe node cards use `surface`; selected fill is `accent-muted` (12/22% via token), not 12% in both themes. |
| RV-09 | **FIXED** | Unratified icon chip fills and tinted flag pills removed; node = surface + 3px bar + coloured icon + label, matching tokens §2. Status flag is text + glyph only. |
| RV-10 | **FIXED** | Selected-node glow and inset accent bars removed; selection is border 2px accent + `accent-muted` fill. |
| RV-11 | **FIXED** | Counts 12 mono, badge dot 8px, node icon glyph 15px in the 22px box; prototype/wireframes aligned. |
| RV-12 | **FIXED** | Grid dot opacity 0.40. |
| RV-13 | **ACCEPTED** | Union symbol substitution `arrow.triangle.branch` is the verified macOS 13 symbol (rule A1); wireframe placeholder glyph is illustrative only. Implementation uses the verified symbol and a test asserts it exists. |
| RV-14 | **FIXED** | Join screen keeps Config active; no tabless inspector state. |

## 4. Contrast (reviewer measurements, reproduced)

All required text pairs remain AA: secondary/surface 6.35/6.39; accent-text/accent-muted 4.97/5.02;
success-text/tint 5.99/7.65; warning-text/tint 5.65/7.67; error-text/tint 5.11/6.05; white on
accent-control 5.59/5.13. `text-tertiary` (2.87/3.64) is now used only for empty/idle dots, never for
meaningful NULL text.

## 5. Caveats carried into FROZEN (owner ratification)

1. **D10 / N1** — disabled node = bypass (output = first input, `.disabled` status, `disabled.bypass`
   diagnostic). Spec is silent; implementation follows this rule.
2. **D13 / N2** — union adds `_source` with `input_1..n` (unique suffix). Spec requires provenance but
   does not name the column.
3. N4 save/open, N5 unified Explore shell, N6 undo/redo, N7 row lineage, N8 error-severity export
   source remain P4/future and are labelled as such.

## 6. Re-verification

- HTML parsed with a strict tag-balance check: 0 unclosed tags in both files.
- No hard-coded hex outside the token blocks (whole-file scan).
- All 12 wireframe frames present; 3 supporting crops (S-1/S-2/S-3) present in the prototype.
- Findings R1-01..R1-13 and RV-01..RV-14 are each addressed or explicitly accepted above.

Independence: the reviews were performed by separate agents that did not author the artifacts.
