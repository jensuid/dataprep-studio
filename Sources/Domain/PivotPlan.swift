// DataPrep Studio — Domain: pivot plan (P6, TASK-P6-002).
// Spec references: DPS-SSD-001 §4.7 (Pivot/Unpivot), §6.4 (type/null semantics),
// §4.4 (deterministic operations).
//
// Pure planning only: no execution, no DataFrame, no file I/O. The contract
// below was ratified as DEC-BRIEF-28 (2026-12-05):
//
//   SHAPE          One output row per distinct combination of `keyColumns`
//                  (1..n, configured order) and one output column per distinct
//                  **non-NULL** pivot value. A pivot with no key row is invalid
//                  and a pivot with no usable pivot value is an error.
//   ROW ORDER      First appearance of the key combination in input row order
//                  (identical to Aggregate: hashing never decides order).
//   COLUMN ORDER   Ascending by pivot value using the pivot column's type:
//                  integer/decimal numeric, date chronological, boolean
//                  false → true, string lexicographic. NULL is excluded (D3),
//                  so values are unique and the order is total.
//   CELLS          The single `measure` aggregated over every input row with
//                  that (key, pivot value) combination. A combination with no
//                  rows is NULL (never 0 / ""), so counts are NULL too (D5).
//   NAMES          The pivot value's display text (`ExecutionValueCodec`
//                  rendering); the empty string becomes `(empty)`. A name
//                  already used by a key column or an earlier derived column
//                  gets `_2`, `_3`, … (same suffix rule as Aggregate/Unpivot)
//                  and is reported once as `pivot.renamedColumns` (D7).
//   TYPES          Every derived column has the measure's output type
//                  (`AggregatePlan.resultType`) and is nullable. Key columns
//                  keep their input spec unchanged.
//   NULLS          Key NULL → its own row + `pivot.nullKeys` warning (D4).
//                  Pivot NULL → row excluded + `pivot.nullPivotValues` (D3).
//                  Value NULL → the measure's null rules (Aggregate contract).
//   LIMITS         Warning `pivot.wideOutput` above 50 columns or 10,000,000
//                  cells; error above 1,000 columns or 100,000,000 cells (D8).
//   EMPTY          0 input rows → 0 output rows, key-only schema, info
//                  `pivot.emptyInput`. Rows but no usable pivot value → error
//                  `pivot.noPivotValues` (D9).
//
// Unlike Aggregate/Unpivot, the derived column list depends on **data** (the
// distinct values), not only on the schema. `PivotPlan` therefore owns the
// structural/schema validation, the measure output type and the naming rules;
// the executor resolves the value list and the final specs after its scan.

import Foundation

// MARK: - Errors

/// Structural or schema-level pivot problems. Messages are short, user-facing
/// imperative sentences (the UI can show them verbatim).
public enum PivotPlanError: Error, Equatable, Sendable {
    case noKeyColumns
    case emptyColumnName
    case duplicateKeyColumn(String)
    case emptyPivotColumn
    case invalidValueColumn(AggregateFunction)
    case columnNotFound(String)
    case unsupportedType(function: AggregateFunction, column: String, type: ColumnType)
    case noPivotValues(column: String, rows: Int)
    case tooManyColumns(Int)
    case tooManyCells(rows: Int, columns: Int)

    public var message: String {
        switch self {
        case .noKeyColumns:
            return "Choose at least one column to keep as a row key."
        case .emptyColumnName:
            return "Column names must not be empty."
        case .duplicateKeyColumn(let column):
            return "Key column '\(column)' is listed more than once."
        case .emptyPivotColumn:
            return "Choose a column whose values become the new columns."
        case .invalidValueColumn(let function):
            if function == .countStar {
                return "count(*) does not take a value column; every other aggregation needs one."
            }
            return "Choose a value column for \(function.displayName)."
        case .columnNotFound(let column):
            return "Column not found: \(column)"
        case .unsupportedType(let function, let column, let type):
            switch function {
            case .sum, .average:
                return "\(function.displayName.capitalized) needs a number column; '\(column)' is \(type.rawValue)."
            case .min, .max:
                return "\(function.displayName.capitalized) cannot aggregate column '\(column)' of type \(type.rawValue)."
            default:
                return "\(function.displayName) cannot aggregate column '\(column)' of type \(type.rawValue)."
            }
        case .noPivotValues(let column, let rows):
            return "Every row has a NULL value in the pivot column '\(column)'; "
                + "there is nothing to pivot (\(rows) row(s) affected)."
        case .tooManyColumns(let count):
            return "The pivot column has \(count) distinct values; at most "
                + "\(PivotPlan.maximumColumnCount) columns are supported. "
                + "Filter the pivot column or aggregate first."
        case .tooManyCells(let rows, let columns):
            return "The pivot would produce \(rows) rows × \(columns) columns; at most "
                + "\(PivotPlan.maximumCellCount) cells are supported. "
                + "Filter the data or choose a lower-cardinality pivot column."
        }
    }
}

// MARK: - Plan

/// Fully resolved pivot configuration against a concrete input schema.
///
/// The derived column list is resolved by the executor (it needs the distinct
/// values); this plan fixes the keys, the pivot/value columns, the measure and
/// the derived column type, and provides the shared naming/limit rules.
public struct PivotPlan: Hashable, Sendable {
    /// Key columns in configured order (input specs, names unchanged).
    public let keyColumns: [ColumnSpec]
    /// Column whose distinct non-NULL values become output columns.
    public let pivotColumn: ColumnSpec
    /// Aggregated column; nil only for `count(*)`.
    public let valueColumn: ColumnSpec?
    /// The single cell aggregation.
    public let measure: AggregateMeasure
    /// Type shared by every derived column (nullable at the output).
    public let measureType: ColumnType

    public init(
        keyColumns: [ColumnSpec],
        pivotColumn: ColumnSpec,
        valueColumn: ColumnSpec?,
        measure: AggregateMeasure,
        measureType: ColumnType
    ) {
        self.keyColumns = keyColumns
        self.pivotColumn = pivotColumn
        self.valueColumn = valueColumn
        self.measure = measure
        self.measureType = measureType
    }

    // MARK: Limits (DEC-BRIEF-28 D8)

    /// Warning threshold: wider than this is "wide output" (UI/reading).
    public static let warningColumnCount = 50
    /// Warning threshold: more cells than this deserve a preview warning.
    public static let warningCellCount = 10_000_000
    /// Hard limit on derived columns (UI/CSV sanity).
    public static let maximumColumnCount = 1_000
    /// Hard limit on output cells (≈1.6 GB at 16 B/cell; > the 1 GiB budget).
    public static let maximumCellCount = 100_000_000

    // MARK: - Construction

    /// Structural (schema-independent) validation shared by the execution
    /// engine's `configurationError`, the planner and the inspector.
    /// Empty result = structurally valid.
    public static func structuralError(
        keyColumns: [String],
        pivotColumn: String,
        valueColumn: String?,
        measure: AggregateMeasure
    ) -> PivotPlanError? {
        if keyColumns.isEmpty { return .noKeyColumns }
        if keyColumns.contains(where: { $0.isEmpty }) { return .emptyColumnName }
        var seen: [String] = []
        for column in keyColumns {
            if seen.contains(column) { return .duplicateKeyColumn(column) }
            seen.append(column)
        }
        if pivotColumn.isEmpty { return .emptyPivotColumn }

        switch measure.function {
        case .countStar:
            if let valueColumn, !valueColumn.isEmpty {
                return .invalidValueColumn(.countStar)
            }
        default:
            guard let valueColumn, !valueColumn.isEmpty else {
                return .invalidValueColumn(measure.function)
            }
        }
        return nil
    }

    /// Resolves `keyColumns` + `pivotColumn` + `valueColumn` + `measure` against
    /// `inputSchema`.
    public static func make(
        keyColumns: [String],
        pivotColumn: String,
        valueColumn: String?,
        measure: AggregateMeasure,
        inputSchema: [ColumnSpec]
    ) throws -> PivotPlan {
        if let error = structuralError(
            keyColumns: keyColumns,
            pivotColumn: pivotColumn,
            valueColumn: valueColumn,
            measure: measure
        ) {
            throw error
        }

        // First occurrence wins for duplicate schema entries (same convention as
        // AggregatePlan and the execution table loader).
        var specsByName: [String: ColumnSpec] = [:]
        for spec in inputSchema where specsByName[spec.name] == nil {
            specsByName[spec.name] = spec
        }

        var keys: [ColumnSpec] = []
        for name in keyColumns {
            guard let spec = specsByName[name] else {
                throw PivotPlanError.columnNotFound(name)
            }
            keys.append(spec)
        }

        guard let pivotSpec = specsByName[pivotColumn] else {
            throw PivotPlanError.columnNotFound(pivotColumn)
        }

        let measureType: ColumnType
        var resolvedValueColumn: ColumnSpec?
        if measure.function == .countStar {
            measureType = .integer
        } else {
            guard let name = valueColumn, let spec = specsByName[name] else {
                throw PivotPlanError.columnNotFound(valueColumn ?? "")
            }
            guard let type = AggregatePlan.resultType(
                function: measure.function,
                input: spec.type
            ) else {
                throw PivotPlanError.unsupportedType(
                    function: measure.function,
                    column: spec.name,
                    type: spec.type
                )
            }
            resolvedValueColumn = spec
            measureType = type
        }

        return PivotPlan(
            keyColumns: keys,
            pivotColumn: pivotSpec,
            valueColumn: resolvedValueColumn,
            measure: measure,
            measureType: measureType
        )
    }

    // MARK: - Naming rules

    /// Base column name for one pivot value's display text. The empty string is
    /// a value (empty ≠ NULL) and becomes `(empty)`.
    public static func columnBaseName(forDisplayText text: String) -> String {
        text.isEmpty ? "(empty)" : text
    }

    /// Applies the shared `_2`, `_3`, … suffix rule. `used` grows by the
    /// returned name.
    public static func uniqueName(_ base: String, used: inout Set<String>) -> String {
        guard used.contains(base) else {
            used.insert(base)
            return base
        }
        var suffix = 2
        while used.contains("\(base)_\(suffix)") {
            suffix += 1
        }
        let name = "\(base)_\(suffix)"
        used.insert(name)
        return name
    }

    /// Output schema for key columns plus the resolved derived names.
    public func schema(derivedNames: [String]) -> [ColumnSpec] {
        keyColumns + derivedNames.map { name in
            ColumnSpec(name: name, type: measureType, originalName: name, nullable: true)
        }
    }

    // MARK: - Limits

    /// Hard-limit error for a would-be output, or nil when it is allowed.
    /// Column count is the number of derived (pivot-value) columns; cells is
    /// `rows × all output columns`.
    public static func limitError(
        rowCount: Int,
        derivedColumnCount: Int,
        keyColumnCount: Int
    ) -> PivotPlanError? {
        if derivedColumnCount > maximumColumnCount {
            return .tooManyColumns(derivedColumnCount)
        }
        let columns = keyColumnCount + derivedColumnCount
        let cells = rowCount * max(0, columns)
        if cells > maximumCellCount {
            return .tooManyCells(rows: rowCount, columns: columns)
        }
        return nil
    }

    /// Wide-output warning rule (not an error).
    public static func isWideOutput(
        rowCount: Int,
        derivedColumnCount: Int,
        keyColumnCount: Int
    ) -> Bool {
        if derivedColumnCount > warningColumnCount { return true }
        return rowCount * (keyColumnCount + derivedColumnCount) > warningCellCount
    }
}
