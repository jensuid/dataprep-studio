# TASK-P5-008 — JSON import/export (Release 1.x, engine)

> **Status: DONE (2026-12-04)** · **Contract:** owner **DEC-BRIEF-22**
> (`docs/plan/decision-log.md`, ratified 2026-12-04) · **Baseline:** `2d40110`
> (P5 closed, tag `p5-gate`). **Schema v5 → v6.**
>
> **Stream B only.** No JSON import/export chrome is added: the FROZEN P5
> design has no JSON UI contract, and C1/C2 forbid inventing one. The engine,
> persistence, project-open/reload replay and export APIs are delivered; an
> interactive `[UI]` card would need a design addendum first (backlog).

---

## 1. Scope delivered

| DoD (TASK-P5-008) | Result |
|---|---|
| Array-of-objects contract | Top-level **`.json` array of objects**. A top-level object or JSON Lines document is rejected cleanly (`jsonTopLevelNotArray`); invalid text raises `invalidJSON`. |
| Nested policy explicit | Owner policy is `NestedValuePolicy.compactJSONString` (single documented case). Objects/arrays become **compact JSON strings** (sorted keys) in a string column, with the warning code **`json.nestedValue`** once per column. No flattening, no relational modeling. |
| Schema inference | Explicit JSON kinds drive types: integer → `integer`; decimal (or integer+decimal) → `decimal`; boolean → `boolean`; string → `string`, upgraded to `date`/`datetime` only when **every** value is ISO-8601 (or a recorded `dateFormats` parse). `"00123"` stays a string — numeric-looking strings are never re-parsed. Incompatible kinds → string + `json.mixedTypes`. |
| Replayable settings | `CSVImportConfig` (the replayable import object) gains `format` (`csv`/`tsv`/`json`) and `nestedValuePolicy`; every imported dataset records `format == .json`. Reload/eviction replay/project open dispatch through `DataEngine.importSource`. |
| Malformed policy | Non-object array elements honour `fail` / `skip` / `quarantine` with counted, bounded issues (`jsonRowNotObject` on fail). `[]` and `[{}]` fail as empty; preview limit is counted and accounted for. |
| Export parity | `DataEngine.exportJSON` writes a top-level array of objects in **dataset column order**: `null` → JSON null, `""` stays `""`, booleans native, integers/decimals JSON numbers, dates/datetimes **ISO-8601** strings. CSV and JSON exports of the same dataset re-import to identical schemas/cells. |
| Persistence | **Schema v6**: `SourceFormat.json` + `ImportConfiguration.nestedValuePolicy`. v5 packages migrate with a byte-identical `.pre-migration-v5-*` sibling backup. |
| Source safety | JSON export reuses the shared destination guard: never a source file, never an existing file without explicit overwrite, never a directory; atomic temp + `RENAME_EXCL`. |
| Verify | `bash scripts/verify.sh` **517/517** green. |

## 2. Import semantics (locked in `JSONContractTests`)

| JSON value | Stored as | Warning |
|---|---|---|
| `null` / absent key | null cell | — |
| `""` | empty string (never null) | — |
| string | string; ISO date/datetime only when all values parse | — |
| integer (Int64) | `integer` | — |
| integer outside Int64 | exact digit **string** (e.g. `12345678901234567890`) | `json.numberOutOfRange` |
| decimal / exponent | `decimal` (canonical non-exponent source text) | — |
| integer + decimal column | `decimal` (numeric widening) | — |
| boolean | `boolean` | — |
| object / array | compact JSON string, sorted keys | `json.nestedValue` |
| mixed kinds | string representation | `json.mixedTypes` |
| non-object element | skipped/quarantined/count or clean fail | `json.malformedRow` |

Column order is the **source file order** (a small scanner preserves top-level
key order because `JSONSerialization` returns unordered dictionaries). This is
what makes `JSON export → import` keep the dataset column order. Duplicate keys
follow JSONSerialization (last value wins) and appear once.

`missingValueTokens` and `emptyStringPolicy` are CSV concepts and do **not**
apply to JSON: a JSON string `"NA"` stays the string `NA`, and `""` stays an
empty string. Only explicit `null` or an absent key is null.

## 3. Implementation map

| File | Change |
|---|---|
| `Sources/DataEngine/JSONImport.swift` | **New** parser: document validation, column discovery, nested stringify, kind inference, ISO date inference, malformed policy, bounded report, preflight sniff. |
| `Sources/DataEngine/JSONKeyOrder.swift` | **New** read-only top-level key-order scanner over already-validated JSON (fallback: alphabetical). |
| `Sources/DataEngine/JSONExport.swift` | **New** writer: array of objects, native types, ISO dates, RFC 8259 escaping, non-finite rejection, atomic write. |
| `Sources/DataEngine/DataEngineModels.swift` | `ImportFileFormat`, `NestedValuePolicy`, `CSVImportConfig.format/.nestedValuePolicy`, JSON issue kinds. |
| `Sources/DataEngine/DataEngine.swift` | `importJSON`, `importSource`, shared `storeImported`, JSON preflight, format-aware reload, JSON diagnostic namespace, `exportJSON` + shared destination guard. |
| `Sources/DataEngine/CSVImport.swift` | Shared `IssueCollector`/`append`; JSON malformed error cases. |
| `Sources/DataEngine/ColumnConverter.swift` | Shared `canonicalDecimalText`/`expandExponent` (CSV export now delegates). |
| `Sources/Persistence/ProjectModels.swift` | `SourceFormat.json`, `ImportNestedValuePolicy`, v6 docs + `current = 6`. |
| `Sources/Persistence/ProjectStore.swift` | Migration docs (v5→v6 reuses the backup path). |
| `Sources/WorkspaceUI/ProjectDocument.swift` | Format/nested-policy bridge; `.json` URL detection. |
| `Sources/WorkspaceUI/WorkspaceModel.swift` | Project open/apply/reload use `importSource`; relink updates the persisted format; locate picker allows `.json`. |
| `Sources/WorkspaceUI/WorkspaceInspectorView.swift` | JSON sources show `Format — JSON array of objects` instead of a meaningless delimiter; source-relink copy generalized. |
| `Sources/ExploreUI/Formatting.swift` | Error copy for the three new JSON import errors. |

## 4. Tests

`JSONContractTests` (13): array-of-objects types/nulls/empty/nested/date; explicit
string type (`"00123"`) preserved; mixed types + Int64 overflow; malformed
document/row policies + bounded preview; native-type export + column order +
round-trip; empty-dataset export; destination safety; CSV↔JSON parity;
settings recorded/replayed on evict+reload; `importCSV` rejects `.json`;
numeric exponents; empty/colliding keys; large-file preflight heuristic.

`SchemaV6Tests` (4): current is v6; JSON source + nested policy round-trip;
absent nested key defaults; v5→v6 migration with one byte-identical backup and
no second migration.

`JSONProjectSliceTests` (3): engine↔persistence config round-trip for JSON;
relink across formats switches the replay vocabulary; a saved JSON project opens
and reloads through the JSON contract (schema/order/rows preserved).

Version assertions updated for the bump (A4 notes): `SchemaV3Tests`,
`SchemaV4Tests`, `SchemaV5Tests`, `LearningBoundaryTests`, `LearningSliceTests`,
`ReshapeSliceTests`, and the "every engine field" config fixture in
`ProjectLifecycleTests` (which now carries the new `format` field instead of
weakening the assertion).

## 5. Evidence

- `.json` source written/read in temp directories only; no source file is
  modified by import/export tests.
- `bash scripts/verify.sh`: **517/517** tests pass (497 pre-card + 20 new).
- No screenshot/AX evidence: the card adds no UI surface (stream B). The one
  inspector row for JSON sources is text-only and is covered by the project
  open test; a JSON import/export UI must bring its own design addendum and
  visual/AX evidence.

## 6. Caveats / residual

- **No interactive JSON import/export (stream B, C1/C2).** The Explore import
  sheet still offers CSV/TSV only. A `TASK-P5-008-UI` card needs a FROZEN
  design addendum (format selector, nested-policy copy, export format choice).
  Until then JSON is reachable programmatically, through a project that
  references a `.json` source, and through relink/locate.
- **JSON Lines / huge streaming arrays** are explicit non-goals (DEC-BRIEF-22).
  Import reads the document into memory; the existing preflight for files
  > 1 MB is a heuristic estimate (rows ≈ bytes/128, columns unknown).
- **Number precision:** integers beyond Int64 are preserved as exact digit
  strings with `json.numberOutOfRange`; decimals use `Double` (same precision
  contract as the P2 engine). JSON numbers beyond Double precision are
  therefore not arbitrary-precision.
- **Duplicate object keys:** `JSONSerialization` keeps the last value; the file
  is valid JSON but duplicate names are not a supported schema feature.
- **Dates:** JSON export always writes ISO-8601 (DEC-BRIEF-22), so sub-second
  precision is truncated like the CSV ISO export; import infers ISO only when
  every value in the column parses. Recorded custom `dateFormats` remain
  authoritative for JSON import.
- **Non-finite decimals** (`nan`/`inf`) cannot be JSON numbers; export throws
  `invalidOperation` instead of writing invalid JSON.
- **Diagnostic vocabulary:** `json.nestedValue` is the owner-decided code;
  `json.mixedTypes` and `json.numberOutOfRange` are card-scoped additions for
  deterministic schema inference, and the Learning mapper's unknown-code
  fallback still renders them (generic copy).
