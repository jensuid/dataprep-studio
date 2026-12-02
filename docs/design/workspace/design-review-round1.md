# Workspace Design Spike — Independent UX Review (Round 1)

> Card: TASK-P3-DESIGN · Scope: §7 UX review of `docs/design/workspace/` · Evidence: README, flow,
> directions, state-inventory, prototype-hooks, review-checklist, tokens §3–§6, P3 card, 12 wireframe
> frames + captions + supporting states, 3 prototype screens. No browser/Playwright/image inspection.

## Verdict

**PASS-WITH-CAVEATS.** The spike covers every required surface and the core staged semantics
(Preview → Apply → Run → stale) are coherent across flow, state-inventory, hooks and the visible
controls. No blocking issue and no required P0 screen is missing, but eight major evidence defects
(one P0 state never drawn, contradictory prototype states/numbers, an undefined join metric, and the
undrawn union/outline-keyboard contracts) must be corrected before FROZEN because the owner would
otherwise ratify D10/D13 against inconsistent evidence.

## Findings

| ID | Severity | Finding and evidence | Required fix |
|---|---|---|---|
| R1-01 | major | **P0 ST-23 (clean config, Apply disabled) is never drawn.** State index credits WF-02 with ST-23 (`wireframes.html` L1390), but WF-02 is the dirty state: "Unapplied changes", Apply enabled, Revert enabled (L1748–1785). No frame or supporting crop shows a clean draft. | Add a supporting crop: clean config, Apply disabled, Preview enabled, Revert disabled; or move ST-23 out of P0 and correct the index. |
| R1-02 | major | **Prototype Config shows before/after before Preview changes.** Screen 1 renders "Preview summary 7,992 → 4,795 · −3,197" and "Validation … 7,992 input rows" (`prototype.html` L394–403) although Preview has not been pressed; WF-02 correctly shows only "Last run 5,104 × 12" and "The draft is previewed separately" (`wireframes.html` L1770–1779). This reintroduces implied auto-preview. | Until Preview changes runs, show last-run/stale values with a "Preview to compute" note; mirror WF-02 exactly. |
| R1-03 | major | **Prototype join screen cannot be true.** Join is badged "needs 2 inputs" (node L344–354; outline L284) while the right port is wired and the inspector lists both cards and 7,932 predicted rows (L301, L441–458). Its left input is the Select columns node (7 cols, 4,795 rows, L325–333), yet diagnostics say 7,992 left rows and the node says 19 columns; 7 left + (8−1) right = 14. | Use the WF-04 4-node join branch (orders + customers → join) and update badges/counts, or recompute to 4,795 rows / 14 columns and drop "needs 2 inputs". |
| R1-04 | major | **"Duplicate keys L/R 0/0" is undefined and arithmetically doubtful.** 7,932 matched left rows against 177 matched right rows (180−3) implies ~45 left rows per customer, i.e. duplicated left keys; WF-04 prints 0/0 and says the warning is not triggered (L2106–2118), while the prototype shows it as active with 0/0 and "1 left × 3 right keys" (L457–460). | Define the metric explicitly (per-side duplicate keys vs many-to-many key pairs), show non-zero per-side duplicates where they exist, and drive the warning copy from diagnostics (or label every instance "example, not triggered"). |
| R1-05 | major | **Union §4.6 is not designed.** Union exists only as an enabled Add Step item (WF-12 L3204); there is no union inspector, `_source` column, collision suffix, missing-column NULL or type-conflict state. The document itself admits "no union inspector is drawn" (L3458). Consequently the "added" side of §3.6 is also unproven. | Draw one union inspector frame (two+ inputs, exact-name, `_source`, missing column = NULL, type conflict = error) or explicitly de-scope union from P3 with an owner decision. |
| R1-06 | major | **The `_source` contract the owner must ratify contradicts itself.** `README.md` §6 N2 says the value is the input node title; `review-checklist.md` D13 says `input_1..n`; `prototype-hooks.md` §3 says only "fixed, copy". | Pick one definition for name, values and collision suffix, state it in D13 + flow + prototype note, and show it in the union frame. |
| R1-07 | major | **Flow Outline completeness is asserted, not designed.** D21/A1 promise rename, duplicate, disable, delete, run-from-here and connect-to via keyboard; only selection + Enter is specified (hooks S-05 L51; A9 L65), and the only visual hint is prose in WF-08 (L2644). No context menu, shortcut map or focus order is drawn. | Draw the outline row context menu and add a short key map + focus order (row → menu → inspector), then cite it from A1/A9/D21. |
| R1-08 | major | **Cancel semantics conflict.** Flow §5 says "Stop after the current node", state-inventory §3 says stop *between* nodes with completed results kept, and TASK-P3-001 says "cancel antar-node"; the ST-10 crop instead shows Filter Rows "stopped mid-step" with "partial" counts and a cancelled badge alongside "Stopped after 2 of 4 steps" (L3354–3384). | Keep cooperative between-node cancel and redraw the crop (node queued/cancelled, no partial result), or amend the engine contract and all copy. |
| R1-09 | minor | Prototype claims "Tab through the frame: focus rings are visible" (L234), but `.src` and `.input` are focusable (`tabindex=0`, L265–271, L386–390) while the focus rule covers only `.btn/.tab/.node/.outline-row` (L59). Source rows and fields get no ring. | Add `:focus-visible` for `.src`, `.input` and checkbox labels; verify the tab order matches the stated walkthrough. |
| R1-10 | minor | Prototype count/IA slips: "Flow Outline 5" with six rows and six node cards (L278–285, L306–363); the join screen clears every tab (`aria-selected=false`) while showing a non-tab join pane (L508–514), contradicting D17. | Derive the count from the model; keep join configuration inside the Config tab with Config selected. |
| R1-11 | minor | Status-label language drift: `tokens.md` §3 requires Indonesian labels ("perlu dijalankan ulang", "nonaktif", L90–91) while D15/flow copy require English ("stale — run to update", "disabled"). | Record the English labels as the authoritative mapping in the workspace docs and flag the tokens prose for the next token re-freeze. |
| R1-12 | minor | The P2 sampled-vs-exact contract is not carried into Workspace: the only hint is "partial preview" (`prototype.html` L275), and no rule states which counts/diagnostics are exact. | Add one sentence: counts and join diagnostics are exact after Run; preview is bounded, not sampled; a partial source is labelled with its basis. |
| R1-13 | minor | The prototype's interactive frame is `role="img"` (`prototype.html` L238), which flattens its tabs and buttons for assistive tech. | Use a labelled region/group with subregions instead of `role="img"` on the interactive frame. |

## What is already correct

- **§3.3 canvas/node:** 168×72 cards, one status badge + one warning icon + mono counts, typed left bar,
  bezier edges, fit/zoom 25–200 %, selection styling, and the zoom-clamp supporting crop (ST-14).
- **Staged semantics:** Preview does not commit, Apply commits and marks node + downstream stale without
  running, Run executes stale + downstream, and stale keeps the old result visibly labelled
  (WF-03, WF-07; flow §3; hooks I-04/I-05/I-06). Filter numbers reconcile: 7,992 − 3,197 = 4,795.
- **§3.6 honesty:** aggregate summary, sample-only rows, explicit "cell-level diff needs stable row
  lineage", and distinct NULL / empty / invalid cells; WF-03 even distinguishes freshly previewed
  numbers from the still-stale node result.
- **§4.5 join:** two visible input cards, per-column key pairs, NULL-key sentence, and the exact
  left/right/matched/unmatched fields — genuinely not a Venn diagram (the duplicate-key metric itself
  is R1-04).
- **§3.8 baseline:** status is icon + text, 24 px targets and 2 px focus ring are specified, dark and
  1100×700 are drawn (WF-11), and the outline is structurally present as the alternative.
- **P0 failure states:** error banner + blocked downstream (WF-06), running + Cancel (WF-05), connect
  invalid + reason (WF-08), empty result as valid (WF-09), diagnostics list/empty (WF-10), and preview
  in flight (supporting ST-26) all exist; no Save affordance, Undo/Redo visibly disabled, and
  disabled = bypass is shown in WF-07 with the N1/D10 note.

## Required before FROZEN

- **R1-01** add the clean-config P0 crop (Apply disabled).
- **R1-02** remove pre-preview numbers from the prototype Config screen.
- **R1-03** repair the prototype join state and counts (or branch it like WF-04).
- **R1-04** define the duplicate-key metric and make the 0/0 / warning evidence consistent.
- **R1-05** draw the union inspector (or de-scope union with an owner decision).
- **R1-06** unify the `_source` value contract before asking for D13 ratification.
- **R1-07** design the outline keyboard parity (menu, shortcuts, focus order).
- **R1-08** make the cancellation crop match between-node cancel semantics.

Independence: this review was performed by a separate agent that did not author the artifacts.
