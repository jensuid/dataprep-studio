// DataPrep Studio — Domain: unpivot plan (P5, TASK-P5-002).
// Spec references: DPS-SSD-001 §4.7 (Pivot/Unpivot), §6.4 (type/null semantics),
// §4.4 (deterministic operations).
//
// Pure planning only: no execution, no DataFrame, no file I/O. The planner is
// the single source of truth for the unpivot contract that both the execution
// engine and the workspace's expected-schema preview consume:
//
//   OUTPUT COLUMNS  Every unselected input column (identifier) first, in the
//                   input schema's original order. Then `nameColumn`, then
//                   `valueColumn`.
//   OUTPUT ROWS     For each input row (input order), one output row per
//                   selected column (configuration order). Row order is
//                   therefore deterministic: input row, then selected column.
//   PROVENANCE      `nameColumn` holds the originating source column name.
//                   Deliberately NO extra `_source` column is added: the name
//                   column already carries column provenance, and the TASKS row
//                   asks for provenance without a duplicate column.
//   NULL / EMPTY    NULL stays NULL; the empty string stays "". Neither is
//                   rendered as text unless the value column falls back to
//                   string because of mixed types.
//   VALUE TYPE      All selected columns share a type → that exact type
//                   (string, integer, decimal, boolean, date, datetime).
//                   Mixed types → string fallback plus an explicit
//                   `unpivot.mixedTypes` warning from the executor (never a
//                   silent lossy conversion). String rendering goes through
//                   `ExecutionValueCodec.render`: dates as ISO 8601 in UTC,
//                   booleans as `true`/`false`, decimals without locale.
//   NAME COLLISION  `nameColumn`/`valueColumn` are unique against every input
//                   column name (selected or not) and against each other by
//                   appending `_2`, `_3`, … in that order. Empty names,
//                   duplicate source columns, an empty selection and identical
//                   requested name/value names are configuration errors.

import Foundation

// MARK: - Errors

/// Structural or schema-level unpivot problems. Messages are short, user-facing
/// imperative sentences (the UI can show them verbatim).
public enum UnpivotPlanError: Error, Equatable, Sendable {
    case noColumns
    case emptyColumnName
    case duplicateColumn(String)
    case emptyNameColumn
    case emptyValueColumn
    case nameAndValueConflict
    case columnNotFound(String)

    public var message: String {
        switch self {
        case .noColumns:
            return "Choose at least one column to unpivot."
        case .emptyColumnName:
            return "Column names must not be empty."
        case .duplicateColumn(let column):
            return "Column '\(column)' is listed more than once."
        case .emptyNameColumn:
            return "The name column needs a non-empty name."
        case .emptyValueColumn:
            return "The value column needs a non-empty name."
        case .nameAndValueConflict:
            return "The name and value columns need different names."
        case .columnNotFound(let column):
            return "Column not found: \(column)"
        }
    }
}

// MARK: - Planned output

/// Fully resolved unpivot configuration against a concrete input schema.
public struct UnpivotPlan: Hashable, Sendable {
    /// Unselected input columns, in the input schema's original order. They are
    /// repeated for every emitted row so the output keeps its identity.
    public let identifierColumns: [ColumnSpec]
    /// Selected columns, in configured order. Their values become `valueColumn`.
    public let selectedColumns: [ColumnSpec]
    /// Column that records the originating source column name (provenance).
    public let nameColumn: ColumnSpec
    /// Column that records the selected value.
    public let valueColumn: ColumnSpec
    /// True when the selected columns do not all share one type; the value
    /// column is then `.string` and the executor warns.
    public let usesStringFallback: Bool

    public init(
        identifierColumns: [ColumnSpec],
        selectedColumns: [ColumnSpec],
        nameColumn: ColumnSpec,
        valueColumn: ColumnSpec,
        usesStringFallback: Bool
    ) {
        self.identifierColumns = identifierColumns
        self.selectedColumns = selectedColumns
        self.nameColumn = nameColumn
        self.valueColumn = valueColumn
        self.usesStringFallback = usesStringFallback
    }

    /// Complete output schema: identifiers, name column, value column.
    public var schema: [ColumnSpec] { identifierColumns + [nameColumn, valueColumn] }

    public var outputNames: [String] { schema.map(\.name) }

    public var selectedColumnNames: [String] { selectedColumns.map(\.name) }

    // MARK: - Construction

    /// Structural (schema-independent) validation shared by the execution
    /// engine's `validate` and the planner. Empty result = structurally valid.
    public static func structuralError(
        columns: [String],
        nameColumn: String,
        valueColumn: String
    ) -> UnpivotPlanError? {
        if columns.isEmpty { return .noColumns }
        if columns.contains(where: { $0.isEmpty }) { return .emptyColumnName }

        var seenColumns: [String] = []
        for column in columns {
            if seenColumns.contains(column) { return .duplicateColumn(column) }
            seenColumns.append(column)
        }

        if nameColumn.isEmpty { return .emptyNameColumn }
        if valueColumn.isEmpty { return .emptyValueColumn }
        if nameColumn == valueColumn { return .nameAndValueConflict }
        return nil
    }

    /// Resolves `columns` + output names against `inputSchema`.
    public static func make(
        columns: [String],
        nameColumn: String,
        valueColumn: String,
        inputSchema: [ColumnSpec]
    ) throws -> UnpivotPlan {
        if let error = structuralError(
            columns: columns,
            nameColumn: nameColumn,
            valueColumn: valueColumn
        ) {
            throw error
        }

        // First occurrence wins for duplicate schema entries (same convention as
        // AggregatePlan and the execution table loader). Keeping the first
        // occurrence also makes identifier order deterministic.
        var specsByName: [String: ColumnSpec] = [:]
        var uniqueSchema: [ColumnSpec] = []
        for spec in inputSchema where specsByName[spec.name] == nil {
            specsByName[spec.name] = spec
            uniqueSchema.append(spec)
        }

        var selectedColumns: [ColumnSpec] = []
        selectedColumns.reserveCapacity(columns.count)
        for name in columns {
            guard let spec = specsByName[name] else {
                throw UnpivotPlanError.columnNotFound(name)
            }
            selectedColumns.append(ColumnSpec(
                name: spec.name,
                type: spec.type,
                originalName: spec.originalName,
                nullable: spec.nullable
            ))
        }

        let selectedNames = Set(columns)
        let identifierColumns = uniqueSchema.filter { !selectedNames.contains($0.name) }

        // Name/value uniqueness is checked against every input name (selected
        // columns are consumed but still count as occupied names), then against
        // one another, exactly in name-then-value allocation order.
        var usedNames = Set(uniqueSchema.map(\.name))
        let resolvedNameColumn = uniqueName(nameColumn, used: &usedNames)
        let resolvedValueColumn = uniqueName(valueColumn, used: &usedNames)

        let selectedTypes = selectedColumns.map(\.type)
        let usesStringFallback = Set(selectedTypes).count > 1
        let valueType = usesStringFallback ? ColumnType.string : (selectedTypes.first ?? .string)

        return UnpivotPlan(
            identifierColumns: identifierColumns,
            selectedColumns: selectedColumns,
            nameColumn: ColumnSpec(
                name: resolvedNameColumn,
                type: .string,
                originalName: resolvedNameColumn,
                nullable: false
            ),
            valueColumn: ColumnSpec(
                name: resolvedValueColumn,
                type: valueType,
                originalName: resolvedValueColumn,
                nullable: true
            ),
            usesStringFallback: usesStringFallback
        )
    }

    // MARK: - Naming rules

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
