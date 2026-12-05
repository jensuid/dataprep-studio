// DataPrep Studio — Workspace (P3): staged operation draft.
//
// The inspector edits a draft; nothing is written to the FlowGraph until Apply
// (spec §3.4 “changing a control MUST NOT trigger a full pipeline run”). The
// draft knows how to validate itself against the upstream schema and how to
// build the typed `Operation` (Domain) the execution engine consumes.

import Foundation
import Domain

public enum ColumnSelectionMode: String, CaseIterable, Sendable {
    case keep = "Keep selected"
    case remove = "Remove selected"
}

public enum NullHandlingMode: String, CaseIterable, Sendable {
    case keep = "Keep NULL"
    case replace = "Replace with value"
    case removeRows = "Remove rows with NULL"
}

public struct OperationDraft: Equatable, Sendable {
    public var kind: NodeKind

    // filter
    public var column: String = ""
    public var filterOperator: FilterOperator = .equals
    public var value: String = ""

    // select columns
    public var columnMode: ColumnSelectionMode = .keep
    public var selectedColumns: Set<String> = []

    // string cleanup
    public var cleanupModes: Set<CleanupMode> = [.trim]

    // null handling
    public var nullMode: NullHandlingMode = .keep
    public var replacementValue: String = ""

    // dedupe
    public var dedupeAllColumns: Bool = true
    public var keyColumns: Set<String> = []
    public var keep: KeepStrategy = .first

    // type conversion
    public var targetType: ColumnType = .string
    public var invalidPolicy: InvalidValuePolicy = .convertToNull
    public var dateFormat: String = ""

    // split column
    public var delimiter: String = ","
    public var outputNames: String = ""

    // join
    public var joinKind: JoinKind = .inner
    public var joinKeys: [JoinKeyPair] = []
    public var rightInputID: NodeID?

    // union
    public var matchByNameExact: Bool = true

    // aggregate (P5, TASK-P5-001 engine; UI in TASK-P5-005)
    /// Group By columns in configured order. Empty means “not configured yet”.
    public var groupBy: [String] = []
    /// Measures in configured order (`count(*)` first is the common default).
    public var measures: [AggregateMeasure] = []

    // unpivot (P5, TASK-P5-002 engine; UI in TASK-P5-005)
    /// Selected columns for the long shape. Reuses `selectedColumns` because a
    /// draft belongs to exactly one node kind; `unpivotColumnOrder` preserves
    /// the configured order saved in the project (the engine's row order is
    /// configuration order, not alphabetic order).
    public var unpivotColumnOrder: [String] = []
    public var nameColumn: String = "name"
    public var valueColumn: String = "value"

    public init(kind: NodeKind) {
        self.kind = kind
    }

    // MARK: - Factory

    public static func make(for node: FlowNode, schema: [ColumnSpec]) -> OperationDraft {
        var draft = OperationDraft(kind: node.kind)
        draft.column = defaultColumn(for: node.kind, schema: schema)
        if node.kind == .selectColumns {
            draft.selectedColumns = Set(schema.map(\.name))
        }
        if node.kind == .dedupe {
            draft.dedupeAllColumns = true
        }
        if node.kind == .aggregate {
            // A new Aggregate step starts runnable instead of “Unknown step”:
            // group by the first text column (fallback: first column) and count
            // every row. The user can clear either list; validation then blocks
            // Apply until the configuration is valid.
            if let first = defaultGroupColumn(schema: schema) {
                draft.groupBy = [first]
                draft.measures = [AggregateMeasure(function: .countStar)]
            }
        }
        if node.kind == .unpivot {
            // A new Unpivot step selects one column so the default operation is
            // real (and saveable); additional columns are opt-in.
            if let first = defaultGroupColumn(schema: schema) {
                draft.selectedColumns = [first]
                draft.unpivotColumnOrder = [first]
            }
        }
        if let operation = node.operation {
            draft.apply(operation)
        }
        return draft
    }

    /// First text column (otherwise the first column). Shared by the aggregate
    /// group-by and unpivot defaults so both new steps are immediately valid.
    private static func defaultGroupColumn(schema: [ColumnSpec]) -> String? {
        schema.first(where: { $0.type == .string })?.name ?? schema.first?.name
    }

    private static func defaultColumn(for kind: NodeKind, schema: [ColumnSpec]) -> String {
        switch kind {
        case .stringCleanup, .splitColumn, .filter:
            // Prefer a text column for text operations; fall back to the first.
            return schema.first(where: { $0.type == .string })?.name
                ?? schema.first?.name ?? ""
        default:
            return schema.first?.name ?? ""
        }
    }

    // MARK: - Load / save

    public mutating func apply(_ operation: Domain.Operation) {
        switch operation {
        case .filter(let column, let op, let value):
            self.column = column
            self.filterOperator = op
            self.value = value
        case .selectColumns(let columns):
            self.selectedColumns = Set(columns)
        case .stringCleanup(let column, let modes):
            self.column = column
            self.cleanupModes = Set(modes)
        case .nullHandling(let column, let policy):
            self.column = column
            switch policy {
            case .keep:
                self.nullMode = .keep
            case .replace(let value):
                self.nullMode = .replace
                self.replacementValue = value
            case .removeRows:
                self.nullMode = .removeRows
            }
        case .dedupe(let keys, let keep):
            self.keyColumns = Set(keys)
            self.dedupeAllColumns = keys.isEmpty
            self.keep = keep
        case .typeConversion(let column, let target, let invalid, let format):
            self.column = column
            self.targetType = target
            self.invalidPolicy = invalid
            self.dateFormat = format ?? ""
        case .splitColumn(let column, let delimiter, let names):
            self.column = column
            self.delimiter = delimiter
            self.outputNames = names.joined(separator: ", ")
        case .join(let kind, let keys):
            self.joinKind = kind
            self.joinKeys = keys
        case .union(let exact):
            self.matchByNameExact = exact
        case .aggregate(let groupBy, let measures):
            self.groupBy = groupBy
            self.measures = measures
        case .unpivot(let columns, let nameColumn, let valueColumn):
            self.selectedColumns = Set(columns)
            self.unpivotColumnOrder = columns
            self.nameColumn = nameColumn
            self.valueColumn = valueColumn
        case .pivot:
            // Pivot editing is a separate design/UI card. The engine operation
            // cannot be created from this build (not offered in Add Step), so
            // the draft keeps its defaults instead of inventing a partial form.
            break
        case .calculatedField:
            // Expression editing is a separate design/UI card (DEC-BRIEF-26
            // D1/D9); the engine operation exists since TASK-P6-011 but is not
            // offered in Add Step, so the draft keeps its defaults.
            break
        }
    }

    /// Builds the typed operation. Returns `nil` when the draft is incomplete;
    /// call `validate` for user-facing reasons.
    public func buildOperation(schema: [ColumnSpec], rightSchema: [ColumnSpec]?) -> Domain.Operation? {
        switch kind {
        case .filter:
            guard !column.isEmpty else { return nil }
            return .filter(column: column, op: filterOperator, value: value)
        case .selectColumns:
            let names = orderedColumns(schema: schema)
            guard !names.isEmpty else { return nil }
            return .selectColumns(columns: names)
        case .stringCleanup:
            guard !column.isEmpty, !cleanupModes.isEmpty else { return nil }
            let ordered = CleanupMode.allCases.filter { cleanupModes.contains($0) }
            return .stringCleanup(column: column, modes: ordered)
        case .nullHandling:
            guard !column.isEmpty else { return nil }
            switch nullMode {
            case .keep: return .nullHandling(column: column, policy: .keep)
            case .replace: return .nullHandling(column: column, policy: .replace(value: replacementValue))
            case .removeRows: return .nullHandling(column: column, policy: .removeRows)
            }
        case .dedupe:
            guard dedupeAllColumns || !keyColumns.isEmpty else { return nil }
            let keys = dedupeAllColumns ? [] : orderedColumnNames(schema: schema, subset: keyColumns)
            return .dedupe(keyColumns: keys, keep: keep)
        case .typeConversion:
            guard !column.isEmpty else { return nil }
            return .typeConversion(
                column: column,
                targetType: targetType,
                invalidPolicy: invalidPolicy,
                dateFormat: dateFormat.trimmingCharacters(in: .whitespaces).isEmpty
                    ? nil : dateFormat.trimmingCharacters(in: .whitespaces)
            )
        case .splitColumn:
            let names = parsedOutputNames
            guard !column.isEmpty, !delimiter.isEmpty, !names.isEmpty else { return nil }
            return .splitColumn(column: column, delimiter: delimiter, outputNames: names)
        case .join:
            guard !joinKeys.isEmpty, joinKeys.allSatisfy({ !$0.leftColumn.isEmpty && !$0.rightColumn.isEmpty }) else {
                return nil
            }
            return .join(kind: joinKind, keys: joinKeys)
        case .union:
            return .union(matchByNameExact: matchByNameExact)
        case .aggregate:
            guard !groupBy.isEmpty, !measures.isEmpty else { return nil }
            guard AggregatePlan.structuralError(groupBy: groupBy, measures: measures) == nil else {
                return nil
            }
            return .aggregate(groupBy: groupBy, measures: measures)
        case .unpivot:
            let columns = orderedUnpivotColumns(schema: schema)
            let name = trimmedName(nameColumn)
            let value = trimmedName(valueColumn)
            guard !columns.isEmpty, !name.isEmpty, !value.isEmpty, name != value else {
                return nil
            }
            return .unpivot(columns: columns, nameColumn: name, valueColumn: value)
        case .pivot:
            // No UI configuration yet (see DEC-BRIEF-28 / TASK-P6-002 non-goals).
            return nil
        case .calculatedField:
            // No UI configuration yet (see DEC-BRIEF-26 / TASK-P6-011 non-goals).
            return nil
        case .input, .output:
            return nil
        }
    }

    public var parsedOutputNames: [String] {
        outputNames
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    public func orderedColumns(schema: [ColumnSpec]) -> [String] {
        switch columnMode {
        case .keep:
            return schema.map(\.name).filter { selectedColumns.contains($0) }
        case .remove:
            return schema.map(\.name).filter { !selectedColumns.contains($0) }
        }
    }

    private func orderedColumnNames(schema: [ColumnSpec], subset: Set<String>) -> [String] {
        schema.map(\.name).filter { subset.contains($0) }
    }

    /// Selected unpivot columns in configured order. `unpivotColumnOrder`
    /// preserves the order saved in the project; newly checked columns are
    /// appended in schema order so the result stays deterministic.
    public func orderedUnpivotColumns(schema: [ColumnSpec]) -> [String] {
        var result = unpivotColumnOrder.filter { selectedColumns.contains($0) }
        for spec in schema where selectedColumns.contains(spec.name)
            && !result.contains(spec.name) {
            result.append(spec.name)
        }
        return result
    }

    private func trimmedName(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Reshape previews (single source of truth: Domain planners)

    /// Planned aggregate output (names, types, collision suffixes) exactly as
    /// the engine will produce it. `nil` when the draft is not resolvable.
    public func aggregatePlan(schema: [ColumnSpec]) -> AggregatePlan? {
        guard !groupBy.isEmpty, !measures.isEmpty, !schema.isEmpty else { return nil }
        return try? AggregatePlan.make(groupBy: groupBy, measures: measures, inputSchema: schema)
    }

    /// Planned unpivot output (kept columns, name/value suffixes, string
    /// fallback) exactly as the engine will produce it.
    public func unpivotPlan(schema: [ColumnSpec]) -> UnpivotPlan? {
        let columns = orderedUnpivotColumns(schema: schema)
        guard !columns.isEmpty, !schema.isEmpty else { return nil }
        return try? UnpivotPlan.make(
            columns: columns,
            nameColumn: trimmedName(nameColumn),
            valueColumn: trimmedName(valueColumn),
            inputSchema: schema
        )
    }

    /// Info messages (never errors) for auto-suffixed aggregate output names.
    /// The planner resolves the suffix; the UI only reports it before Apply.
    public func aggregateNameNotes(schema: [ColumnSpec]) -> [String] {
        guard let plan = aggregatePlan(schema: schema) else { return [] }
        var notes: [String] = []
        for output in plan.measureColumns {
            let base = AggregatePlan.baseName(for: output.measure)
            if output.spec.name != base {
                notes.append("Output name “\(base)” is taken; it will be saved as \(output.spec.name).")
            }
        }
        return notes
    }

    /// Info messages for auto-suffixed unpivot name/value columns (B23).
    public func unpivotNameNotes(schema: [ColumnSpec]) -> [String] {
        guard let plan = unpivotPlan(schema: schema) else { return [] }
        var notes: [String] = []
        let requestedName = trimmedName(nameColumn)
        let requestedValue = trimmedName(valueColumn)
        if plan.nameColumn.name != requestedName {
            notes.append("Output name “\(requestedName)” is taken; it will be saved as \(plan.nameColumn.name).")
        }
        if plan.valueColumn.name != requestedValue {
            notes.append("Output name “\(requestedValue)” is taken; it will be saved as \(plan.valueColumn.name).")
        }
        return notes
    }

    /// Types of the selected unpivot source columns, in configured order.
    public func unpivotSelectedSpecs(schema: [ColumnSpec]) -> [ColumnSpec] {
        orderedUnpivotColumns(schema: schema).compactMap { name in
            schema.first { $0.name == name }
        }
    }

    /// Distinct source types when they differ (mixed-type copy), otherwise
    /// empty. Order follows the selected columns so the warning names the types
    /// in the same order the user sees them.
    public func unpivotMixedTypes(schema: [ColumnSpec]) -> [ColumnType] {
        var types: [ColumnType] = []
        for type in unpivotSelectedSpecs(schema: schema).map(\.type) where !types.contains(type) {
            types.append(type)
        }
        return types.count > 1 ? types : []
    }

    // MARK: - Validation

    /// User-facing validation against the left input schema (and right schema
    /// for join). Empty result = valid. Errors are short imperative sentences.
    public func validate(schema: [ColumnSpec], rightSchema: [ColumnSpec]? = nil) -> [String] {
        var errors: [String] = []
        if schema.isEmpty {
            errors.append("Connect an input before configuring this step.")
            return errors
        }
        let byName = Dictionary(schema.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })

        switch kind {
        case .filter:
            guard let spec = byName[column] else {
                errors.append("Choose a column.")
                break
            }
            if filterOperator.requiresValue,
               value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                errors.append("Enter a comparison value.")
            }
            if [.greaterThan, .greaterThanOrEqual, .lessThan, .lessThanOrEqual].contains(filterOperator),
               !value.isEmpty, !isNumericValue(value, type: spec.type) {
                errors.append("This operator needs a number or date value.")
            }
        case .selectColumns:
            if orderedColumns(schema: schema).isEmpty {
                errors.append(columnMode == .keep
                    ? "Keep at least one column."
                    : "Removing every column is not allowed.")
            }
        case .stringCleanup:
            guard let spec = byName[column] else {
                errors.append("Choose a column.")
                break
            }
            if spec.type != .string { errors.append("Clean Strings needs a text column.") }
            if cleanupModes.isEmpty { errors.append("Choose at least one cleanup.") }
        case .nullHandling:
            if byName[column] == nil { errors.append("Choose a column.") }
            if nullMode == .replace,
               replacementValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                errors.append("Enter a replacement value.")
            }
        case .dedupe:
            if !dedupeAllColumns && keyColumns.isEmpty { errors.append("Choose at least one key column.") }
        case .typeConversion:
            if byName[column] == nil { errors.append("Choose a column.") }
            if targetType == .date || targetType == .datetime {
                if !dateFormat.isEmpty && !dateFormat.contains("y") && !dateFormat.contains("d") {
                    errors.append("Date format looks invalid (expected yyyy-MM-dd).")
                }
            }
        case .splitColumn:
            if let spec = byName[column], spec.type != .string {
                errors.append("Split Column needs a text column.")
            } else if byName[column] == nil {
                errors.append("Choose a column.")
            }
            if delimiter.isEmpty { errors.append("Enter a delimiter.") }
            let names = parsedOutputNames
            if names.isEmpty { errors.append("Name at least one output column.") }
            if Set(names).count != names.count { errors.append("Output column names must be unique.") }
            if names.contains(where: { byName[$0] != nil && $0 != column }) {
                errors.append("An output name already exists in the input.")
            }
        case .join:
            if joinKeys.isEmpty { errors.append("Add at least one key pair.") }
            guard let rightSchema else {
                errors.append("Connect a second input.")
                break
            }
            let rightByName = Dictionary(rightSchema.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
            for pair in joinKeys {
                guard let left = byName[pair.leftColumn] else {
                    errors.append("Left key “\(pair.leftColumn)” does not exist.")
                    continue
                }
                guard let right = rightByName[pair.rightColumn] else {
                    errors.append("Right key “\(pair.rightColumn)” does not exist.")
                    continue
                }
                if left.type != right.type {
                    errors.append("Key types differ: \(pair.leftColumn) is \(left.type.rawValue), \(pair.rightColumn) is \(right.type.rawValue).")
                }
            }
        case .union:
            if rightSchema == nil { errors.append("Connect a second input.") }
        case .aggregate:
            if groupBy.isEmpty {
                errors.append("Choose at least one column to group by.")
            }
            var seenGroupColumns: Set<String> = []
            for name in groupBy {
                if name.isEmpty {
                    errors.append("Group by column names cannot be empty.")
                    continue
                }
                if byName[name] == nil {
                    errors.append("Column “\(name)” is not in the input schema.")
                }
                if !seenGroupColumns.insert(name).inserted {
                    errors.append("Group by “\(name)” is listed more than once.")
                }
            }
            if measures.isEmpty {
                errors.append("Add at least one measure.")
            }
            var seenMeasures: Set<String> = []
            for measure in measures {
                let key = "\(measure.function.rawValue)\u{1F}\(measure.column ?? "")"
                if !seenMeasures.insert(key).inserted {
                    errors.append("This measure is already configured.")
                    continue
                }
                switch measure.function {
                case .countStar:
                    if measure.column != nil {
                        errors.append("count(*) does not take a column.")
                    }
                default:
                    guard let column = measure.column, !column.isEmpty else {
                        errors.append("Choose a column for \(measure.function.displayName).")
                        continue
                    }
                    guard let spec = byName[column] else {
                        errors.append("Column “\(column)” is not in the input schema.")
                        continue
                    }
                    if AggregatePlan.resultType(function: measure.function,
                                                input: spec.type) == nil {
                        switch measure.function {
                        case .sum, .average:
                            errors.append("\(measure.function.displayName) needs a numeric column; “\(column)” is \(spec.type.rawValue).")
                        case .min, .max:
                            errors.append("\(measure.function.displayName.capitalized) cannot aggregate a boolean column.")
                        default:
                            errors.append("\(measure.function.displayName.capitalized) cannot aggregate column “\(column)”.")
                        }
                    }
                }
            }
        case .unpivot:
            if selectedColumns.isEmpty {
                errors.append("Select at least one column to turn into rows.")
            }
            for name in selectedColumns.sorted() where byName[name] == nil {
                errors.append("Column “\(name)” is not in the input schema.")
            }
            let name = trimmedName(nameColumn)
            let value = trimmedName(valueColumn)
            if name.isEmpty { errors.append("Enter a name column.") }
            if value.isEmpty { errors.append("Enter a value column.") }
            if !name.isEmpty, !value.isEmpty, name == value {
                errors.append("The name and value columns need different names.")
            }
        case .pivot:
            errors.append("Pivot editing is not available in this build.")
        case .calculatedField:
            errors.append("Calculated field editing is not available in this build.")
        case .input, .output:
            break
        }
        return errors
    }

    private func isNumericValue(_ text: String, type: ColumnType) -> Bool {
        switch type {
        case .integer: return Int(text.trimmingCharacters(in: .whitespaces)) != nil
        case .decimal: return Double(text.trimmingCharacters(in: .whitespaces)) != nil
        case .date, .datetime: return true // date parsing happens in the engine
        case .boolean: return ["true", "false", "yes", "no"].contains(text.lowercased())
        case .string: return true
        }
    }

    // MARK: - Copy

    /// One-line summary on the node card (never the only source of meaning).
    public func summary(schema: [ColumnSpec]) -> String {
        switch kind {
        case .filter:
            if filterOperator.requiresValue {
                return "\(column) \(filterOperator.compactSymbol) \(value)"
            }
            return "\(column) \(filterOperator.compactSymbol)"
        case .selectColumns:
            let count = orderedColumns(schema: schema).count
            return columnMode == .keep ? "Keep \(count) of \(schema.count)" : "Remove \(schema.count - count) of \(schema.count)"
        case .stringCleanup:
            let names = CleanupMode.allCases.filter { cleanupModes.contains($0) }
                .map(\.compactLabel).joined(separator: " · ")
            return names.isEmpty ? "Choose a cleanup" : "\(column): \(names)"
        case .nullHandling:
            switch nullMode {
            case .keep: return "\(column): keep NULL"
            case .replace: return "\(column) → \(replacementValue)"
            case .removeRows: return "Drop rows with NULL in \(column)"
            }
        case .dedupe:
            let scope = dedupeAllColumns ? "all columns" : "\(keyColumns.count) key column(s)"
            return "\(keep == .first ? "Keep first" : "Keep last") · \(scope)"
        case .typeConversion:
            return "\(column) → \(targetType.rawValue)"
        case .splitColumn:
            let names = parsedOutputNames
            return names.isEmpty ? "Choose output names" : "\(column) → \(names.count) column(s)"
        case .join:
            let keys = joinKeys.map { $0.leftColumn }.joined(separator: ", ")
            let keyText = keys.isEmpty ? "choose keys" : keys
            switch joinKind {
            case .inner: return "Inner · \(keyText)"
            case .left: return "Left · \(keyText)"
            case .right: return "Right · \(keyText)"
            case .full: return "Full · \(keyText)"
            }
        case .union:
            return "Append by exact column name"
        case .aggregate:
            guard !groupBy.isEmpty else { return "Choose a column to group by" }
            let count = measures.count
            let names = groupBy.joined(separator: ", ")
            return "Group \(names) · \(count) measure\(count == 1 ? "" : "s")"
        case .unpivot:
            let columns = orderedUnpivotColumns(schema: schema)
            guard !columns.isEmpty else { return "Select columns to unpivot" }
            let name = trimmedName(nameColumn)
            let value = trimmedName(valueColumn)
            return "\(columns.count) column\(columns.count == 1 ? "" : "s") → \(name.isEmpty ? "name" : name)/\(value.isEmpty ? "value" : value)"
        case .pivot:
            return "Pivot (not available)"
        case .calculatedField:
            return "Calculated field (not available)"
        case .input:
            return "Source file"
        case .output:
            return "Final result"
        }
    }
}

// MARK: - Presentation helpers

public extension FilterOperator {
    var compactSymbol: String {
        switch self {
        case .equals: return "="
        case .notEquals: return "≠"
        case .contains: return "contains"
        case .startsWith: return "starts"
        case .endsWith: return "ends"
        case .greaterThan: return ">"
        case .greaterThanOrEqual: return "≥"
        case .lessThan: return "<"
        case .lessThanOrEqual: return "≤"
        case .isNull: return "is NULL"
        case .isNotNull: return "is not NULL"
        case .isEmpty: return "is empty"
        case .isNotEmpty: return "is not empty"
        }
    }
}

public extension CleanupMode {
    var compactLabel: String {
        switch self {
        case .trim: return "trim"
        case .collapseWhitespace: return "collapse"
        case .uppercase: return "upper"
        case .lowercase: return "lower"
        case .titleCase: return "title"
        }
    }
}
