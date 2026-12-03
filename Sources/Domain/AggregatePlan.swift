// DataPrep Studio — Domain: aggregate plan (P5, TASK-P5-001).
// Spec references: DPS-SSD-001 §4.7 (Aggregate), §6.4 (type/null semantics),
// §4.4 (deterministic operations).
//
// Pure planning only: no execution, no DataFrame, no file I/O. The planner is
// the single source of truth for the aggregate contract that both the
// execution engine and the workspace's expected-schema preview consume:
//
//   OUTPUT ORDER   Group By columns in configured order, then measures in
//                  configured order. Nothing is alphabetized.
//   OUTPUT NAMES   count(*) → `count`; otherwise `<prefix>_<column>`
//                  (`count_total`, `count_distinct_region`, `sum_total`,
//                  `avg_total`, `min_total`, `max_total`). A name that is
//                  already taken by a Group By column (or an earlier measure)
//                  gets `_2`, `_3`, … so the output is always unique.
//   OUTPUT TYPES   count(*) / count / count distinct → integer.
//                  sum(integer) → integer, sum(decimal) → decimal.
//                  average(integer|decimal) → decimal (never integer).
//                  min / max → same type as the input column.
//   NULL GROUP KEY Group By values that are NULL form their own group; an
//                  empty string is a value and stays distinct from NULL.
//   NULL MEASURES  count(*) counts every row. count/count distinct ignore NULL.
//                  sum/average/min/max ignore NULL; when a group has no
//                  non-NULL value the result is NULL (never 0).

import Foundation

// MARK: - Errors

/// Structural or schema-level aggregate problems. Messages are short,
/// user-facing imperative sentences (the UI can show them verbatim).
public enum AggregatePlanError: Error, Equatable, Sendable {
    case noGroupColumns
    case emptyGroupColumn
    case duplicateGroupColumn(String)
    case noMeasures
    case invalidMeasureColumn(AggregateFunction)
    case duplicateMeasure(AggregateFunction, String?)
    case columnNotFound(String)
    case unsupportedType(function: AggregateFunction, column: String, type: ColumnType)

    public var message: String {
        switch self {
        case .noGroupColumns:
            return "Choose at least one Group By column."
        case .emptyGroupColumn:
            return "Group By column names must not be empty."
        case .duplicateGroupColumn(let column):
            return "Group By column '\(column)' is listed more than once."
        case .noMeasures:
            return "Add at least one aggregation."
        case .invalidMeasureColumn(let function):
            if function == .countStar {
                return "count(*) does not take a column; every other aggregation needs one."
            }
            return "Choose a column for \(function.displayName)."
        case .duplicateMeasure(let function, let column):
            return "Aggregation \(function.displayName)(\(column ?? "")) is listed more than once."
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
        }
    }
}

// MARK: - Planned output

/// One planned aggregate output column: the configured measure plus the exact
/// `ColumnSpec` the executor will produce (deterministic name and type).
public struct AggregateOutputColumn: Hashable, Sendable {
    public let measure: AggregateMeasure
    public let spec: ColumnSpec

    public init(measure: AggregateMeasure, spec: ColumnSpec) {
        self.measure = measure
        self.spec = spec
    }
}

/// Fully resolved aggregate configuration against a concrete input schema.
public struct AggregatePlan: Hashable, Sendable {
    /// Group By columns in configured order (input specs, names unchanged).
    public let groupColumns: [ColumnSpec]
    /// Aggregate outputs in configured order.
    public let measureColumns: [AggregateOutputColumn]

    public init(groupColumns: [ColumnSpec], measureColumns: [AggregateOutputColumn]) {
        self.groupColumns = groupColumns
        self.measureColumns = measureColumns
    }

    /// Complete output schema: group columns first, then measures.
    public var schema: [ColumnSpec] { groupColumns + measureColumns.map(\.spec) }

    public var outputNames: [String] { schema.map(\.name) }

    // MARK: - Construction

    /// Structural (schema-independent) validation shared by the execution
    /// engine's `validate` and the planner. Empty result = structurally valid.
    public static func structuralError(
        groupBy: [String],
        measures: [AggregateMeasure]
    ) -> AggregatePlanError? {
        if groupBy.isEmpty { return .noGroupColumns }
        if groupBy.contains(where: { $0.isEmpty }) { return .emptyGroupColumn }

        var seenGroupColumns: [String] = []
        for column in groupBy {
            if seenGroupColumns.contains(column) {
                return .duplicateGroupColumn(column)
            }
            seenGroupColumns.append(column)
        }

        if measures.isEmpty { return .noMeasures }

        var seenMeasures: [String] = []
        for measure in measures {
            switch measure.function {
            case .countStar:
                if measure.column != nil { return .invalidMeasureColumn(.countStar) }
            default:
                guard let column = measure.column, !column.isEmpty else {
                    return .invalidMeasureColumn(measure.function)
                }
            }
            let key = "\(measure.function.rawValue)\u{1F}\(measure.column ?? "")"
            if seenMeasures.contains(key) {
                return .duplicateMeasure(measure.function, measure.column)
            }
            seenMeasures.append(key)
        }
        return nil
    }

    /// Resolves `groupBy` + `measures` against `inputSchema`.
    public static func make(
        groupBy: [String],
        measures: [AggregateMeasure],
        inputSchema: [ColumnSpec]
    ) throws -> AggregatePlan {
        if let error = structuralError(groupBy: groupBy, measures: measures) {
            throw error
        }

        // First occurrence wins for duplicate schema entries (same convention as
        // the execution table loader).
        var specsByName: [String: ColumnSpec] = [:]
        for spec in inputSchema where specsByName[spec.name] == nil {
            specsByName[spec.name] = spec
        }

        var groupColumns: [ColumnSpec] = []
        for name in groupBy {
            guard let spec = specsByName[name] else {
                throw AggregatePlanError.columnNotFound(name)
            }
            groupColumns.append(ColumnSpec(
                name: spec.name,
                type: spec.type,
                originalName: spec.originalName,
                nullable: spec.nullable
            ))
        }

        var usedNames = Set(groupColumns.map(\.name))
        var outputColumns: [AggregateOutputColumn] = []
        outputColumns.reserveCapacity(measures.count)

        for measure in measures {
            let baseName = baseName(for: measure)
            let outputName = uniqueName(baseName, used: &usedNames)

            let type: ColumnType
            if measure.function == .countStar {
                type = .integer
            } else {
                guard let column = measure.column,
                      let inputSpec = specsByName[column] else {
                    throw AggregatePlanError.columnNotFound(measure.column ?? "")
                }
                guard let resolved = resultType(function: measure.function, input: inputSpec.type) else {
                    throw AggregatePlanError.unsupportedType(
                        function: measure.function,
                        column: column,
                        type: inputSpec.type
                    )
                }
                type = resolved
            }

            outputColumns.append(AggregateOutputColumn(
                measure: measure,
                spec: ColumnSpec(
                    name: outputName,
                    type: type,
                    originalName: outputName,
                    nullable: isNullable(measure.function)
                )
            ))
        }

        return AggregatePlan(groupColumns: groupColumns, measureColumns: outputColumns)
    }

    // MARK: - Naming / typing rules

    /// Base output name before collision suffixes are applied.
    public static func baseName(for measure: AggregateMeasure) -> String {
        switch measure.function {
        case .countStar:
            return "count"
        default:
            return "\(measure.function.outputPrefix)_\(measure.column ?? "")"
        }
    }

    /// Result type for a measure over an input column type, or nil when the
    /// combination is not supported (sum/average of text, min/max of boolean).
    public static func resultType(
        function: AggregateFunction,
        input: ColumnType
    ) -> ColumnType? {
        switch function {
        case .countStar, .count, .countDistinct:
            return .integer
        case .sum:
            switch input {
            case .integer: return .integer
            case .decimal: return .decimal
            default: return nil
            }
        case .average:
            switch input {
            case .integer, .decimal: return .decimal
            default: return nil
            }
        case .min, .max:
            switch input {
            case .boolean: return nil
            default: return input
            }
        }
    }

    private static func isNullable(_ function: AggregateFunction) -> Bool {
        switch function {
        case .countStar, .count, .countDistinct: return false
        case .sum, .average, .min, .max: return true
        }
    }

    private static func uniqueName(_ base: String, used: inout Set<String>) -> String {
        if used.insert(base).inserted { return base }
        var index = 2
        while used.contains("\(base)_\(index)") {
            index += 1
        }
        let name = "\(base)_\(index)"
        used.insert(name)
        return name
    }
}
