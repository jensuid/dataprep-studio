# TASK-P6-002 — Pivot engine (Release 1.x) + schema v7

> **Status: DONE (2026-12-05)** · **Contract:** `DEC-BRIEF-28` (owner-ratified
> 2026-12-05, `docs/phase-6/dec-brief-28-pivot-semantics.md`) · **Baseline:**
> `d875faf` · **UI:** **not included** — engine + persistence vocabulary only;
> the inspector/Add-Step surface waits for a design addendum.
>
> **No UI/design or token change.** Pivot is not offered in “Add Step”; the
> node style is a neutral placeholder so a v7 project that already contains a
> pivot node stays renderable.

---

## 1. Scope delivered

| Card DoD | Result |
|---|---|
| `Operation.pivot` deterministic (key + pivot + aggregation, reuse aggregate semantics) | `case pivot(keyColumns:pivotColumn:valueColumn:measure:)`; one measure; `count(*)` without a value column. |
| Deterministic result-column names + unique suffix | Value display text, `""` → `(empty)`, `_2`/`_3` on collision with a key or earlier derived column; reported as `pivot.renamedColumns`. |
| Safe result types | Every derived column = measure output type (`AggregatePlan.resultType`), nullable; key columns keep their input spec. |
| Explicit NULL rules for key / pivot / value | Key NULL → own row + `pivot.nullKeys`; pivot NULL → row excluded + `pivot.nullPivotValues`; value NULL → measure null rules (Aggregate contract). |
| Row count + diagnostics | `OperationSummary` (input/output rows+columns, `rowsRemoved`) + the five diagnostic codes below; quantities in messages. |
| Cache signature | No new cache field: the `Operation` hash is the signature, so a pivot config change invalidates the step and downstream (graph test). |
| **Schema v7** + v6→v7 migration backup tested | `ProjectSchema.current = 7`; the generic migration rewrites the manifest and keeps a byte-identical `.pre-migration-v6-*` sibling; v7/pivot round-trip tested. |

## 2. Contract (ratified DEC-BRIEF-28, D1–D10)

| # | Decision | Implementation |
|---|---|---|
| D1 | Keys **1..n**, configured order | `keyColumns` validated (non-empty, unique, non-empty names); key columns appear first unchanged. |
| D2 | Derived columns **sorted ascending by value, typed** | integer/decimal numeric, date chronological, boolean `false→true`, string lexicographic; implemented with a per-type comparator (≤ 1.000 values). |
| D3 | Pivot NULL **excluded** + count | Excluded rows do not create key rows either; `pivot.nullPivotValues` names the count and column. |
| D4 | Key NULL **own row** + count | `pivot.nullKeys`; empty string is a value, not NULL. |
| D5 | Missing cell **NULL** (never 0/`""`) | No accumulator → `nil`; holds for `count(*)` too (documented). |
| D6 | **Exactly one measure**; `count(*)` without value | Structural validation mirrors `AggregatePlan`; cell aggregation reuses the shared `MeasureAccumulator` (null rules + integer overflow). |
| D7 | Names from **value text** (+ `(empty)`, suffix) | `PivotPlan.columnBaseName` / `uniqueName`; types from the measure. |
| D8 | Guardrails | Warning `pivot.wideOutput` at **> 50 columns or > 10.000.000 cells**; hard error at **> 1.000 columns or > 100.000.000 cells** (batas dihitung dari kolom turunan / `rows × all columns`). |
| D9 | Empty input vs all-NULL | 0 rows → 0 rows + key-only schema + info `pivot.emptyInput`; rows but no non-NULL pivot value → error “there is nothing to pivot (n rows)”. |
| D10 | Schema **v7** + backup | v6 packages open unchanged, are rewritten to v7 with a `.pre-migration-v6-*` backup; v7 containing pivot is rejected cleanly by older builds (version gate). |

**Diagnostic codes:** `pivot.nullPivotValues` (warning), `pivot.nullKeys`
(warning), `pivot.renamedColumns` (warning), `pivot.wideOutput` (warning),
`pivot.emptyInput` (info). Hard failures (`noPivotValues`, `tooManyColumns`,
`tooManyCells`) surface as validation errors with the same user-facing text,
consistent with aggregate's plan errors.

## 3. Implementation map

| File | Change |
|---|---|
| `Sources/Domain/Models.swift` | `Operation.pivot`, `NodeKind.pivot` (+ `requiredInputCount = 1`) |
| `Sources/Domain/PivotPlan.swift` | **New** — contract comment, `PivotPlanError`, structural/schema validation, measure type, naming, limits |
| `Sources/Execution/PivotExecutor.swift` | **New** — distinct-value scan, typed sort, key grouping, per-cell accumulation, diagnostics, summary |
| `Sources/Execution/OperationExecutor.swift` | `.pivot` dispatch, kind mapping, structural `configurationError` |
| `Sources/Execution/AggregateExecutor.swift` | `MeasureAccumulator` made module-internal (reused; one aggregation implementation) |
| `Sources/WorkspaceUI/NodeStyle.swift` | Neutral placeholder style (not offered in Add Step) |
| `Sources/WorkspaceUI/OperationDraft.swift` | Compile-surface: `apply` no-op, `buildOperation` nil, validate message, summary |
| `Sources/WorkspaceUI/WorkspaceModel.swift` | Expected schema for pivot = `[]` (data-dependent output) |
| `Sources/WorkspaceUI/OperationEditorView.swift` | Empty form + explanatory footer |
| `Sources/Learning/ConceptCard.swift` | `kind(for:)` + `displayName` cases (generic fallback card) |
| `Sources/Persistence/ProjectModels.swift` | **schema v7** + comment |
| Tests | `PivotPlanTests` (7), `PivotOperationTests` (17), `SchemaV7Tests` (4) |

## 4. Tests

`PivotPlanTests` (7): structural rejection matrix; measure output types;
unsupported-type/missing-column errors; `(empty)` + suffix naming; schema order
and nullability; hard limits; wide-output thresholds at the exact boundaries.

`PivotOperationTests` (17): shape/order/cells/summary; **sorted columns vs first
appearance** (numeric `1,2,10`, not `1,10,2`); first-appearance rows; NULL pivot
excluded + warning; a key with only NULL-pivot rows does not appear; NULL key
row + warning; all-NULL error; empty input (key-only, info); duplicate-cell
aggregation (sum + count\*); missing cell is NULL even for count\*; `(empty)`
column; key-name collision suffix + warning; derived type from average; wide
warning at 51 columns; >1.000 columns error; repeated runs deterministic; graph
cache hit + config change invalidates only the pivot and downstream.

`SchemaV7Tests` (4): current = 7; pivot node round-trips (`workflow.json`
contains `pivot`/`keyColumns`/`pivotColumn`); `count(*)` pivot without a value
column round-trips; v6→v7 migration keeps a byte-identical `.pre-migration-v6-*`
backup, no second migration.

**A4 notes (assertions adjusted, never loosened):**
1. `WorkspaceModelTests` / `ReshapeSliceTests`: the “Add Step offers every kind
   except input” assertion now excludes `.pivot` as well — pivot UI only opens
   after its design addendum is FROZEN (same rule as P5).
2. Current-schema assertions moved `6 → 7` in `SchemaV3/V4/V5/V6Tests`,
   `ReshapeSliceTests`, `LearningSliceTests`, and `LearningBoundaryTests`
   (`"schemaVersion":6` → `7`). Historical fixtures still author v3/v4/v5/v6 and
   assert their migration/backup contents unchanged.

## 5. Persistence

`ProjectSchema.current = 7`. The migration path is the existing generic one:
copy the package to `.‹name›.pre-migration-v6-‹uuid›`, rewrite the manifest
version, save atomically. No field was added or removed, so a v6 workflow with
filter/aggregate opens byte-compatible and is rewritten once. A v7 package with
a pivot step fails cleanly on older builds through `unsupportedSchemaVersion`.

## 6. Limits / open items

- **UI not available:** not in Add Step; the inspector shows “Pivot editing is
  not available in this build.”; a loaded pivot node renders with a neutral
  style. Needs a design addendum (C1/C5) before `[UI]`.
- **Output schema is data-dependent:** unlike Aggregate/Unpivot, the derived
  columns need the distinct values, so the workspace’s expected-schema preview
  returns `[]` until the node runs. A UI planner will need the engine’s value
  scan (noted in `PivotPlan`).
- **String columns sort lexicographically** (`feb < jan < mar`); dates are
  chronological only when the column is typed date/datetime. Documented, not a
  bug; a UI “sort columns” control can be added later.
- **Guard constants** (50 / 10M / 1.000 / 100M) are ratified policy values, not
  measured hardware claims; a dedicated benchmark can refine them later.
- **No top-N “Other” bucket, no multi-measure pivot, no out-of-core.** Rejected
  in DEC-BRIEF-28.
- **Performance not measured** for 1M-row pivots; the existing
  `DataEngineBench` can gain a pivot scenario in a later benchmark card.

## 7. Evidence

- Contract & decision: `docs/phase-6/dec-brief-28-pivot-semantics.md`,
  `docs/plan/decision-log.md` (DEC-BRIEF-28, 2026-12-05).
- Code: `Sources/Domain/PivotPlan.swift`, `Sources/Execution/PivotExecutor.swift`
  (+ files in §3).
- Tests: `Tests/DomainTests/PivotPlanTests.swift`,
  `Tests/ExecutionTests/PivotOperationTests.swift`,
  `Tests/PersistenceTests/SchemaV7Tests.swift`.
- Verification: `bash scripts/verify.sh` — **565/565** (537 sebelumnya + 28
  test baru), exit 0.
