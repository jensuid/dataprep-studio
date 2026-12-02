# P3 Gate — Final (Round 3)

> **Commit under review:** `bd80f35` · **Date:** 2026-12-02 · **Card:** TASK-P3-GATE
> **Reviewers (round 3, independent/read-only):** `gate-report-round3-contract.md`,
> `gate-report-round3-visual.md`. **Prior:** round 1 FAIL (`gate-report-round1*.md`), round 2
> PASS-WITH-CAVEATS (`gate-report-round2*.md`), post-round-2 fixes (`-round2-response.md`).
> **Verification:** `bash scripts/verify.sh` → **330/330, EXIT 0** (reproduced by the round-3
> contract reviewer, not accepted from the lead).

## Verdict: **PASS-WITH-CAVEATS** — gate closed, tag `p3-gate`

No round-1/2 blocking or major finding reopens. The two blocking findings are closed with executable
evidence:

| Finding | Closure |
|---|---|
| **G1C-01** pipeline export could overwrite an original source CSV | Engine session deny-list of every imported path + `ExportContext.protectedSourceURLs` + UI pre-block; regression proves UI block, direct engine refusal and unchanged bytes; second-source/symlink/reload falsification failed. |
| **G1V-02** keyboard-complete outline absent | Inspector **Step actions** menu exposes every node action via Tab/Enter; outline ↑/↓ + `@FocusState` ring; `⌘E` Export; A1/A9 corrected, A2 PARTIAL, `Shift+F10` explicitly documented as not implemented. |
| **G1C-02/03** edit-during-run, downstream stale | Mutations/apply/preview guarded while running (incl. `addInput`/Add Data post-review); Apply stales node∪downstream; Apply&Run expands and refreshes. |
| **G1V-01** badge overlap | Badge moved to the card’s bottom row; titles have their own full-width line; OCR confirms disjoint rows. |
| **G2C-05** mid-run cancel regression | `cancelled = cancelled || anyCancelledStatus`; after-last cancel still does not rewrite a completed run; pre-run cancel remains deterministic. |
| Minors | delete cache invalidate, connect downstream, disabled status, preview release/race, export copy, running count “3 of 6”, stale-while-running suppression, refit on resize, README/a11y wording, 26 UI/330 totals. |

## Owner-ratified caveats (DEC-BRIEF-20)

- **C-01 (C2 deviation):** node card uses compact status labels (`ok/warn/fail/stale/run/queue/cancel/off`);
  full status remains in the outline, inspector, accessibility label and help. Accepted for the
  FROZEN 168×72 card; re-word the design key map/copy at the next design touch.
- **C-02 (a11y):** `Shift+F10` is not implemented. Keyboard parity is Tab → inspector **Step actions**
  menu; no per-action shortcuts. Live key-window/VoiceOver evidence stays P4 (A2/A10 PARTIAL).
- **C-03 (evidence):** frames 11/13 are state-only layout evidence; do not read engine status semantics
  from them. README §4 already discloses 11; 13/14 inherit injected statuses.
- **C-04 (test strength):** mid-run cancel is code-verified but the existing timing-loose test does not
  assert `cancelled == true` deterministically; strengthening it is backlog/P4.
- **C-05 (minor residuals):** preview select-away-select-back (ABA) can still store an in-flight stale
  outcome (handle is released); export copy says “never” even when no source URL was recorded (blocking
  is unprovable only in that state). Both documented, non-blocking.

## Exit criteria (P3)

| Criterion | Status |
|---|---|
| Canvas + inspector + at least one MVP operation end-to-end (preview → apply → run → before/after) | PASS — Filter + Select + Join + Output; 330 tests; evidence 03–08 |
| Join diagnostics (§4.5) | PASS — exact left/right/matched/unmatched, duplicate key groups, many-to-many only both sides |
| States / keyboard alternative | PASS — empty/running/cancel/stale/failed/disabled/missing/empty-result; outline + Step actions menu (C-02 caveat) |
| Source safety (§4.1/§4.8) | PASS — deny-list + UI block; regression test; normal export leaves source untouched |
| Design FROZEN + review (§7) | PASS — FROZEN 2026-12-02 (D10/D13), design reviews, gate r1→r3 independent |
| `./scripts/verify.sh` | PASS — 330/330, EXIT 0 |
| Tag | `p3-gate` |

## Independence

Rounds 1–3 were performed by separate agent sessions that did not implement P3, REM-1 or the post-review
fixes; each wrote only its report. The lead consolidated verdicts and did not downgrade a finding without
code/test evidence. Owner ratification of the caveats is recorded as DEC-BRIEF-20.

## Residuals carried forward (P4/P6)

Live keyboard/VoiceOver/key-window evidence; compact-label design re-word; `Shift+F10` re-scope; undo/redo,
save/open/autosave, unified Explore↔Workspace shell, panel-size persistence; row lineage/cell diff;
large-graph/1M-row benchmarks; deterministic mid-run cancel test; preview ABA token; case-folded/inode
source-protection hardening.
