# P3 Gate — Round 1 (consolidated)

> **Commit under review:** `31ee50e` · **Date:** 2026-12-02 · **Gate card:** TASK-P3-GATE
> **Reviewers:** two independent sessions (§7), read-only, did not implement P3:
> `docs/phase-3/gate-report-round1-contract.md` (contract/correctness/security) and
> `docs/phase-3/gate-report-round1-visual.md` (visual/UX/a11y).
> **Baseline:** `bash scripts/verify.sh` → **322/322, EXIT 0**.

## Verdict: **FAIL**

Two independent blocking findings — the gate cannot pass as-is. No design re-open is needed; both are
implementation/remediation issues within the frozen P3 contract.

| # | Sev | Finding | Owner |
|---|---|---|---|
| **G1C-01** | **blocking** | A transformed/pipeline result can be exported **over the original source CSV**. `WorkspaceModel.exportContext` only sets `sourceURL` for input nodes; `ExportDraft.destinationMatchesSource` is false when nil; `DataEngine.exportCSV` only checks the handle’s own source URL, and pipeline handles have `sourceURL == nil`. The “Replace” panel even says the original source is not affected. Confirmed by a temporary probe: 34 bytes → 24 bytes, source destroyed. | TASK-P3-REM-1 |
| **G1V-02** | **blocking** | FROZEN W4 / A1 / A9 keyboard-complete outline is **not implemented**: no `onMoveCommand`/`onKeyPress`/focusable outline, actions only via pointer `.contextMenu`, Export without shortcut, focus ring driven by selection not key focus. `a11y-checklist.md` marks A1/A9 PASS (overclaim). | TASK-P3-REM-1 |
| **G1V-01** | major | Node title paints under the status badge (only 8 pt trailing reserved, badge ~60–66 pt absolute). FROZEN #2 “label never overlaps indicator” fails; OCR shows `Select / Rem• stale`. | TASK-P3-REM-1 |
| **G1C-02** | major | Editing/Apply/Preview/connect/delete are possible while `runPhase == .running`; the snapshot outcome is then applied over the mutated graph (new config shown green with old result; cache may be invalidated mid-run). | TASK-P3-REM-1 |
| **G1C-03** | major | `applyDraft` marks only the edited node stale (not downstream); Apply&Run runs only that node, so downstream stays silently stale/exportable. | TASK-P3-REM-1 |
| G1C-04 | minor | `deleteNode` never invalidates the execution cache → owned handle pinned forever. | TASK-P3-REM-1 |
| G1C-05 | minor | Cancel arriving after the last node reports a completed run as “stopped after N of N”. | TASK-P3-REM-1 |
| G1C-06 | minor | `connect` stales only the target, not downstream (Run expands later). | TASK-P3-REM-1 |
| G1C-07 | minor | Disabled node without input reports `.idle` instead of `.disabled` (D10). | TASK-P3-REM-1 |
| G1C-08 | minor | Ad-hoc preview handles leak until the next preview of the same node/invalidate. | TASK-P3-REM-1 |
| G1C-09 | minor | TASKS says 17 UI tests, STATE says 18; actual 18. | TASK-P3-GATE (ledger) |
| G1C-10 | minor | STATE’s “pipeline export safe (P2 protection)” claim is false. | TASK-P3-GATE (ledger) |
| G1V-03 | minor | Resize 1280→1100 does not refit pan/zoom (Fit control recovers; screenshot itself is not clipped). | REM-1 |
| G1V-04 | minor | Running strip “3 of 4” vs 6-node graph; injected state not engine-reachable. | REM-1 |
| G1V-05 | minor | Node shows `running` and `stale — run to update` simultaneously; also reproducible in a real run. | REM-1 |
| G1V-06 | minor | Ledger test count (same as G1C-09). | Gate ledger |
| G1V-07 | minor | README says “disabled node opacity + bypass label” on the card; bypass text is inspector/a11y only. | REM-1 |

## Verified sound

- Evidence: 16 PNG, 1280×820/1100×700, light/dark; OCR checked 03/08/10/11/13; caption numbers match
  README after correcting the OCR helper’s hard-coded 1280/820 scale (13 is **not** clipped).
- Input-node export protection, folder guard, two-step overwrite; normal export leaves source unchanged.
- Cache signature: config/edge/enabled invalidate; position/title do not. Disabled bypass and output
  pass-through borrow handles (`ownsHandle:false`). Cancel between nodes, missing input, upstream
  failure, cycle/duplicate/over-capacity.
- Preview does not commit; Apply does not run; Run expands stale+downstream; move does not stale.
- No DataFrame in Domain/`@Published`; no disk I/O in Execution.
- 59 Execution tests, 18 UI tests, 16 PNG confirmed (ledger text fixed separately).

## Required before round 2

1. **G1C-01** engine-level deny-list of all imported source paths + propagated origin URLs in
   `ExportContext` + UI pre-block + regression test (pipeline export to source refused, bytes unchanged).
2. **G1V-02** implement the keyboard action path (outline/keyboard actions, focus-driven ring) **or**
   re-scope W4 with the owner; evidence checklist must match reality.
3. **G1V-01** put the status badge in flow or reserve enough space; add an OCR/layout assertion.
4. **G1C-02** guard all graph mutations/apply/preview with `runPhase != .running`.
5. **G1C-03** stale `node ∪ downstream` on Apply; Apply&Run expands targets like Run.
6. Minors G1C-04..08, G1V-03..05, G1V-07.

Then: regenerate evidence, run `scripts/verify.sh`, and run **round 2** with fresh independent
reviewers.

## Independence

Round 1 was performed by two separate agent sessions that did not implement P3 and wrote only their
reports. The lead consolidated the verdict; no reviewer finding was downgraded without evidence.
