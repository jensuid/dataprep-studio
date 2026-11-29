# DataPrep Studio — Evaluation & Recommendations (Pre-Phase 0)

**Author:** Coding agent review
**Date:** 2025-11-29 (session)
**Inputs:** `DataPrep_Studio_Improved_Software_Specification_v2.md` (DPS-SSD-001 v2.0), `Phase 0 Technical Validation.md`
**Status:** Advisory — no product decisions changed without owner approval.

---

## 1. Environment inspection (verified)

| Item | Value | Verdict vs. spec |
|---|---|---|
| Xcode | 15.2 (15C500b) | ✓ Swift 5.9+ requirement met |
| Swift | 5.9.2 (swiftlang-5.9.2.2.56) | ✓ |
| macOS SDK | 13.x | ✓ matches minimum OS (DPS-DEC-01: macOS 13+) |
| Host OS | macOS 13.7.8 (22H730) | ✓ |
| CPU arch | x86_64 (Intel) | Spec targets Intel + Apple Silicon; Apple Silicon coverage deferred until hardware available |
| Repository state | Empty (2 symlinked docs only) | Greenfield |

## 2. Evaluation of the specification (DPS-SSD-001)

### Strengths
1. **Governance is unusually complete** — normative MUST/SHOULD/MAY language, an explicit decision register (DPS-DEC-01..12), and a coding-agent operating contract (§14). This protects against silent scope reinterpretation.
2. **MVP boundary is sharp** — "import CSV/TSV → inspect → clean → join/union → save → export CSV" with an explicit out-of-scope list (§2.1).
3. **The three biggest technical traps are already mapped** (§5.3–5.5):
   - DataFrames must not live in persistent graph models or SwiftUI-observed state.
   - No `@unchecked Sendable` without a written safety argument.
   - ExecutionCoordinator with dirty propagation, cache keys, and execution generations.
4. **Correctness details usually missed are covered** — null vs empty string, null join keys, many-to-many warnings, sampled-vs-exact statistical labeling, stable row lineage, atomic result publication.

### Weaknesses / gaps
1. **Over-specification for an MVP** — Learning layer (§7.3) and charting (§3.7) occupy large spec real estate while being post-MVP. Treat them as appendix-level priority.
2. **Performance targets are aspirational** (§9.2 acknowledges this). They must not be used as acceptance criteria until Phase 0 establishes a measured baseline.
3. **No effort estimates.** Realistic single-agent MVP estimate: 3–5 effective months.
4. **Two unanswered decisions that affect day-one design:**
   - Swift 5 mode vs Swift 6 strict concurrency mode (recommend: Swift 5 mode for MVP, minimal-concurrency annotations designed in from the start).
   - Distribution model: App Store (sandbox + security-scoped bookmarks mandatory) vs Developer ID. This changes persistence design (§8.3) and must be decided before Phase 1.

## 3. Evaluation of the Phase 0 brief

### Strengths
- Correct ordering: validate engine → execution → UX → persistence before production work.
- Explicit prohibition on UI polish and on proceeding without report review.
- Benchmarks required for every performance claim.

### Recommended amendments
1. **Add spike exit conditions (time-boxing):** e.g. Data Engine spike is "done" when the medium fixture (100k × 20) completes correctly; >2 days without progress on a spike is itself a documented finding, not a reason to keep iterating.
2. **Quantify Go/No-Go now** (see §4).
3. **Add a missing spike:** type inference / date parsing behavior — the most common TabularData failure point; decides whether a custom parsing layer is required.
4. **Keep the UX spike strictly a feasibility check** (Canvas + pan/zoom + edge drawing at ~100 nodes), not a design exercise.

## 4. Proposed Go/No-Go criteria (recommendation — requires owner confirmation)

| Verdict | Condition |
|---|---|
| **Go** | TabularData loads medium fixture (100k × 20) < 3 s with peak memory < 3× file size; join/dedupe/type-conversion can be implemented correctly (verified against expected outputs); no blocking concurrency issue. |
| **Conditional Go** | Above holds except one axis (e.g. join needs a custom hash-join adapter, or date parsing needs a custom layer). Proceed with the specified adapter work itemized. |
| **No-Go** | Any core operation (join correctness, dedupe, type conversion) cannot be implemented correctly, or memory/time scaling makes in-memory processing unusable at the medium fixture. |

## 5. Execution order recommendation

1. Confirm DPS-DEC decisions (DEC-01 resolved by environment check: macOS 13 ✓; DEC-02/03/04/09 recommended as baseline).
2. Execute Phase 0 as an isolated spike workspace — **no production UI**.
3. Phase 1: domain models + project package + graph validation — buildable and testable **without UI**.
4. Phase 2: engine + Explore (import/preview/profile/export) — a useful app even without canvas.
5. Phase 3: canvas + transformations only after engine correctness is proven.
6. Learning layer stays post-MVP as specified.

**Strategic advice:** correctness of the data engine is the product; canvas is its interface. Build engine-first.
