# P3 Gate — Round 2 (consolidated)

> **Commit under review:** `2cec3b3` · **Date:** 2026-12-02 · **Gate card:** TASK-P3-GATE
> **Reviewers:** two new independent sessions (§7), read-only:
> `gate-report-round2-contract.md`, `gate-report-round2-visual.md`.
> **Baseline:** `scripts/verify.sh` → **329/329, EXIT 0** (reviewer contract reran it).

## Verdict: **PASS-WITH-CAVEATS**

No round-1 blocking/major finding remains open. Both halves pass with caveats; a **new regression**
found in round 2 (mid-run cancel) was fixed after the review and is verified in round 3.

| # | Sev | Finding | Status |
|---|---|---|---|
| **G2C-01** | blocking (r1) | Pipeline export overwriting an original source | **FIXED** — engine deny-list + protected URLs + UI block + regression; second source/symlink/reload falsification attempts failed. |
| **G2C-02** | major (r1) | Editing during run | **FIXED** for all enumerated paths; residual `addInput`/Add Data unguarded at review time → **fixed post-review** (return nil while running, toolbar disabled, test). |
| **G2C-03** | major (r1) | Apply does not stale downstream; Apply&Run skips it | **FIXED** — `downstream ∪ node`; `runAfter` calls `run()`; test. |
| **G2C-04** | minor | Delete cache leak | **FIXED** — invalidate + test. |
| **G2C-05** | **regression** | Mid-run Cancel overwritten to `cancelled=false`; unexecuted nodes stay queued | **FIXED post-review** — `cancelled = cancelled || anyStatusCancelled`; after-last still not reported cancelled. Full suite green. |
| **G2C-06** | minor | Connect stales only target | **FIXED** — target ∪ downstream. |
| **G2C-07** | minor | Disabled no-input `.idle` | **FIXED** — `.disabled` first. |
| **G2C-08** | minor | Preview handle leak (race) | **FIXED** — release on selection change + post-completion release when selection moved; race documented. |
| **G2C-09/10** | minor | Ledger counts / STATE claim | **FIXED** — 26 UI tests / 330 total; STATE claim corrected. |
| **G2V-01** | major (r1) | Title under badge | **FIXED** — badge moved to bottom row; OCR titles separate. Compact labels are a recorded C2 deviation (full text in outline/inspector/a11y/help). |
| **G2V-02** | blocking (r1) | Keyboard path absent | **FIXED (subset)** — Step actions menu, outline ↑/↓ + focus ring, ⌘E; A1/A9 no longer overclaim; `Shift+F10` documented not implemented. |
| **G2V-03..05/07** | minor | Refit, running count, stale-while-running, README | **FIXED** — refit on resize; “Running 3 of 6”; stale suppressed while running; README wording. |

## Caveats requiring owner acceptance

1. **Compact node-card status labels** (`ok/run/stale/queue/off/...`) — C2 deviation from the full-word
   badge, needed to keep the FROZEN 168×72 card and avoid title overpaint. Full words remain in outline,
   inspector, accessibility label and tooltip.
2. **`Shift+F10` is not implemented.** Keyboard path is the inspector **Step actions** menu; the FROZEN
   S-3 key map still shows Shift+F10 and should be re-worded at the next design touch.
3. Live keyboard/VoiceOver/key-window evidence remains P4 (F-21 precedent).
4. Cancellation test remains intentionally loose; the regression fix is code-verified, not timing-tested.

## Post-round-2 delta (round 3 input)

- Add Data/addInput guarded while running (+ test) → 26 UI tests.
- Mid-run cancel regression fixed.
- Preview-handle race closed.
- Export sheet source copy made generic (“source files are never modified or overwritten”).
- A11y/README wording aligned to the actual keyboard path.
- Evidence regenerated; **`scripts/verify.sh` → 330/330, EXIT 0**.

## Independence

Round 2 was performed by two separate agent sessions that did not implement P3/REM-1 and wrote only
their reports. The lead consolidated the verdict; caveats are explicit, not silently accepted.
