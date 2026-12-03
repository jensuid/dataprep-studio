# P5 learning UI evidence — concept card + quality hint (TASK-P5-004)

> **Card:** TASK-P5-004 · **Design contract:** `docs/design/FROZEN.md` §P5
> (P5-D4/P5-D6, FROZEN 2026-12-03) + `docs/design/p5/` (flow §4.1–§4.2,
> state-inventory ST-34…ST-41, a11y-keyboard §2.3/§5, copy deck §5.4–§5.5).
> **Implementation:** `Sources/WorkspaceUI/LearningPanelViews.swift`,
> `WorkspaceModel.swift`, `WorkspaceInspectorView.swift`, `WorkspaceRootView.swift`,
> `WorkspaceP5LearningSnapshotRunner.swift` and
> `Tests/WorkspaceUITests/LearningSliceTests.swift`.
>
> **No new design tokens and no `docs/design/` change.** The card/hint use the
> FROZEN `surface-muted`, `border`, `text-primary/secondary`, `accent`,
> `warning-text` and `error-text` tokens. **No schema change** (project schema
> stays **v4**); `LearningState` is session-only and never Codable.

## 1. How to reproduce

```bash
# 18 PNG (real WorkspaceModel + real DataEngine import + real Execution engine)
swift run --disable-sandbox DataPrepApp --p5-learning-snapshots

# Native AX tree, Aggregate + Unpivot + Learning + Learn-more sheet passes
swift run --disable-sandbox DataPrepApp --a11y-audit \
  --output docs/phase-5/ui-evidence/a11y

# Official verification
bash scripts/verify.sh
```

The runner writes into `docs/phase-5/ui-evidence/learning/` and uses
`/tmp/dataprep-p5-learning-fixtures` (removed afterwards). It imports the real
`SnapshotFixture.orders.csv` fixture with **400 rows × 12 columns** (the
fixture's malformed rows occur at every 997th index, so this shorter range has
none), filters `status = paid`, then aggregates `Group by discount` +
`count(*)`. Because `discount` contains NULL
tokens, the **real engine** returns `aggregate.nullGroupKeys`; the suite fails
if that code is absent instead of inventing a warning.

## 2. Snapshot list (18 PNG)

| # | File | State | Size / theme |
|---|---|---|---|
| 01 | `01-learner-off-1280x820-light.png` | default **Learner Mode OFF**; card + hint hidden; header **Learn** and toolbar toggle present | 1280×820 light |
| 02 | `02-learner-off-1280x820-dark.png` | same | 1280×820 dark |
| 03 | `03-learner-off-1100x700-light.png` | same at the FROZEN minimum window; toolbar still fits | 1100×700 light |
| 04 | `04-card-collapsed-hint-1280x820-light.png` | Learner Mode ON; card **collapsed one line** (`What Aggregate does · 40 sec`); real warning hint in the header slot | 1280×820 light |
| 05 | `05-card-collapsed-hint-1100x700-dark.png` | same | 1100×700 dark |
| 06 | `06-card-expanded-1280x820-light.png` | card expanded: what / why / before→after / caution / **Learn more** + **Dismiss**; in-flow above Config, not modal | 1280×820 light |
| 07 | `07-card-expanded-1100x700-dark.png` | same at 1100×700; body scrolls internally, actions pinned (40% min-window cap) | 1100×700 dark |
| 08 | `08-card-dismissed-1280x820-light.png` | card dismissed for the session; **Learn** stays in the header; warning hint still visible | 1280×820 light |
| 09 | `09-hint-warning-1280x820-light.png` | quality hint row: severity/title, engine message verbatim, explanation, `Basis: exact scan`, **Show details** + **Dismiss** | 1280×820 light |
| 10 | `10-hint-warning-1100x700-dark.png` | same | 1100×700 dark |
| 11 | `11-hint-dismissed-chip-1280x820-light.png` | hint dismissed: row hidden, header chip **`Hints (1)`**; node badge + Diagnostics unchanged | 1280×820 light |
| 12 | `12-hint-dismissed-chip-1100x700-dark.png` | same | 1100×700 dark |
| 13 | `13-hint-reopened-1280x820-dark.png` | hint reopened from the chip; the chip action never turns Learner Mode on | 1280×820 dark |
| 14 | `14-learn-more-sheet-1280x820-light.png` | **Learn more** sheet with title / reference / body from `ConceptCard.LearnMore`; Close + Esc | 1280×820 light |
| 15 | `15-learn-more-sheet-1100x700-dark.png` | same | 1100×700 dark |
| 16 | `16-generic-card-1280x820-light.png` | per-kind **generic fallback** card on a Filter node (`concept.generic.filter`) | 1280×820 light |
| 17 | `17-generic-card-1100x700-dark.png` | same | 1100×700 dark |
| 18 | `18-unpivot-card-1280x820-light.png` | **Unpivot**-specific concept card on a real Unpivot node | 1280×820 light |

The Learn-more captures host the **real** `LearningLearnMoreSheet` view over the
workspace with the same dimmed backdrop a macOS sheet presents. The production
`.sheet(item: $model.learnMoreCard)` presentation is wired in
`WorkspaceRootView`; the offscreen capture isolates the exact sheet content
because a separate sheet window is not composited by `cacheDisplay`.

## 3. Accessibility (native AX)

Command and artifacts:

```text
swift run DataPrepApp --a11y-audit --output docs/phase-5/ui-evidence/a11y
docs/phase-5/ui-evidence/a11y/a11y-native-report.md
docs/phase-5/ui-evidence/a11y/ax-tree.json
```

Result of the recorded run (2026-12-03, after this card):

- AX nodes across all passes: **519**
- Identified elements: **67**
- Verdict: **PASS**
- Passes: Aggregate (113 nodes), Unpivot (106), Learning (146), Learning hint
  dismissed (140), Learn-more sheet (14).
- Learning identifiers in the tree: `ws.learning.toggle`, `ws.learning.learn`,
  `ws.learning.card`, `ws.learning.card.toggle`, `ws.learning.card.dismiss`,
  `ws.learning.learnMore`, `ws.learning.hint`, `ws.learning.hint.details`,
  `ws.learning.hint.dismiss`, `ws.learning.hintsChip`, `ws.learning.sheet`,
  `ws.learning.sheet.reference`, `ws.learning.sheet.body`,
  `ws.learning.sheet.close`.

Keyboard path (design `a11y-keyboard.md` §2.3/§3):

- `⌘⇧L` toggles Learner Mode without stealing focus.
- Header **Learn** is a normal Button; `Return`/`Space` opens the card.
- Card header is a disclosure Button (`Return`/`Space` collapse/expand); `Esc`
  closes the card and an explicit `onExit` closure returns focus to **Learn**.
- **Learn more** opens the sheet; **Close** and `Esc` dismiss it and focus returns
  to **Learn more** (`@FocusState` on the source button).
- Hint **Show details** moves to the Diagnostics tab; **Dismiss** hides only the
  hint row; `Esc` intentionally does not dismiss a hint (no lost context).
- All targets are `DesignTokens.Control.minHitTarget` (24×24) or taller.

## 4. Contract notes

| Question | Decision in this card |
|---|---|
| Learner Mode default | **OFF** (Q6). Toggle is icon-only (`graduationcap`) with `accessibilityLabel("Learner Mode")`, value `on/off` and `.isSelected` when on, so it fits 1100×700. |
| Learn vs mode | **Learn** is a one-shot bypass: it reopens/expands the card, switches to the Config tab so the card is visible, and **never** changes Learner Mode. Learner Mode off hides card + hint automatically; Learn stays. |
| Dismissal scope | Session-only (`LearningState`), not persisted, not in project/schema. New/Open keeps mode + dismissals (session), clears only transient sheet/expansion state. |
| Card position | In-flow at the top of Config, above the form. Not a modal/overlay; collapsed one line by default; expanded body capped at 40% of the minimum window with internal scroll and pinned actions. |
| Hint source | Exactly one hint per node, mapped from the real `ExecutionDiagnostic` of the last result via `QualityDiagnostic` → `QualityHintMapper` (`error > warning > info`, engine order otherwise). `Basis: exact scan`; message is verbatim. |
| Hint actions | **Show details** sets the existing Diagnostics tab; **Dismiss** only records a session dismissal; chip `Hints (1)` appears only for a dismissed hint of the selected node. None of these change the operation, the graph, or trigger a run. |
| Node coverage | Aggregate/Unpivot get their specific cards; every other kind gets the catalog's per-kind generic fallback; no selected node → no card/hint. |
| Schema/design | Schema stays **v4**; `docs/design/` and tokens untouched. |
