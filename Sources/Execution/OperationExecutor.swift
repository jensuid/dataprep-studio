// DataPrep Studio — Execution (P3): TASK-P3-001.
// Deterministic MVP operation executor (spec §4.4 clean operations, §4.5 join,
// §4.6 union).
//
// Semantics that are contracts for the UI (documented decisions):
// - Filter comparisons are case-sensitive. NULL never matches a value
//   comparison (including notEquals/contains/ordering); use isNull/isNotNull.
//   `isEmpty` matches only the empty String; it is distinct from NULL.
// - selectColumns always receives the final projection (keep/remove is a UI
//   concern); the executor projects names in the given order.
// - stringCleanup applies modes in the canonical order trim → collapse →
//   upper → lower → title, regardless of array order.
// - dedupe treats NULL keys as equal; join treats NULL keys as never matching.
// - typeConversion starts from each value's string rendering and uses the
//   strict parser in ExecutionValueCodec. `valuesChanged` counts every
//   non-NULL value whose stored typed value changed, including failures
//   converted to NULL; `conversionFailures` is a subset of that count.
// - splitColumn drops extra segments with a warning; empty segments stay "".
// - join output is deterministic: left rows in left order, matching right rows
//   in right order. Right join-key columns are dropped only when a left column
//   with the same name exists. Other right name collisions get `_right`.
// - union output columns follow first-input order, then first-seen extras;
//   missing values are NULL-filled. A `_source` provenance column is added.

import Foundation
import Domain

// MARK: - Result

struct OperationRunOutput {
    let table: ExecutionTable
    let summary: OperationSummary
    let diagnostics: [ExecutionDiagnostic]
    let joinDiagnostics: JoinDiagnostics?
}

// MARK: - Executor

enum OperationExecutor {

    static func execute(
        operation: Domain.Operation,
        inputs: [ExecutionTable],
        nodeID: NodeID
    ) throws -> OperationRunOutput {
        switch operation {
        case .filter(let column, let op, let value):
            let input = try unary(inputs, nodeID: nodeID)
            return try filter(input, column: column, op: op, value: value, nodeID: nodeID)

        case .selectColumns(let columns):
            let input = try unary(inputs, nodeID: nodeID)
            return try selectColumns(input, columns: columns, nodeID: nodeID)

        case .stringCleanup(let column, let modes):
            let input = try unary(inputs, nodeID: nodeID)
            return try stringCleanup(input, column: column, modes: modes, nodeID: nodeID)

        case .nullHandling(let column, let policy):
            let input = try unary(inputs, nodeID: nodeID)
            return try nullHandling(input, column: column, policy: policy, nodeID: nodeID)

        case .dedupe(let keyColumns, let keep):
            let input = try unary(inputs, nodeID: nodeID)
            return try dedupe(input, keyColumns: keyColumns, keep: keep, nodeID: nodeID)

        case .typeConversion(let column, let targetType, let invalidPolicy, let dateFormat):
            let input = try unary(inputs, nodeID: nodeID)
            return try typeConversion(
                input,
                column: column,
                targetType: targetType,
                invalidPolicy: invalidPolicy,
                dateFormat: dateFormat,
                nodeID: nodeID
            )

        case .splitColumn(let column, let delimiter, let outputNames):
            let input = try unary(inputs, nodeID: nodeID)
            return try splitColumn(
                input,
                column: column,
                delimiter: delimiter,
                outputNames: outputNames,
                nodeID: nodeID
            )

        case .join(let kind, let keys):
            guard inputs.count == 2 else {
                throw ExecutionError.missingInput(node: nodeID, required: 2, found: inputs.count)
            }
            return try join(kind: kind, keys: keys, left: inputs[0], right: inputs[1], nodeID: nodeID)

        case .union(let matchByNameExact):
            guard inputs.count >= 2 else {
                throw ExecutionError.missingInput(node: nodeID, required: 2, found: inputs.count)
            }
            return try union(inputs, matchByNameExact: matchByNameExact, nodeID: nodeID)

        case .aggregate(let groupBy, let measures):
            let input = try unary(inputs, nodeID: nodeID)
            return try AggregateExecutor.execute(
                groupBy: groupBy,
                measures: measures,
                input: input,
                nodeID: nodeID
            )

        case .unpivot(let columns, let nameColumn, let valueColumn):
            let input = try unary(inputs, nodeID: nodeID)
            return try UnpivotExecutor.execute(
                columns: columns,
                nameColumn: nameColumn,
                valueColumn: valueColumn,
                input: input,
                nodeID: nodeID
            )

        case .pivot(let keyColumns, let pivotColumn, let valueColumn, let measure):
            let input = try unary(inputs, nodeID: nodeID)
            return try PivotExecutor.execute(
                keyColumns: keyColumns,
                pivotColumn: pivotColumn,
                valueColumn: valueColumn,
                measure: measure,
                input: input,
                nodeID: nodeID
            )

        case .calculatedField(let name, let expression):
            let input = try unary(inputs, nodeID: nodeID)
            return try CalculatedFieldExecutor.execute(
                name: name,
                expression: expression,
                input: input,
                nodeID: nodeID
            )
        }
    }

    // MARK: Filter

    private static func filter(
        _ input: ExecutionTable,
        column: String,
        op: FilterOperator,
        value: String,
        nodeID: NodeID
    ) throws -> OperationRunOutput {
        guard let index = input.columnIndex(named: column) else {
            throw ExecutionError.columnNotFound(column)
        }
        let source = input.columns[index]
        let sourceType = source.spec.type
        let isNullFamily = op == .isNull || op == .isNotNull || op == .isEmpty || op == .isNotEmpty

        // Comparison value is parsed once per operation, not per row.
        let stringExpected = value
        let numericExpected: Double? = (sourceType == .integer || sourceType == .decimal)
            ? ExecutionValueCodec.parseDecimal(value)
            : nil
        let booleanExpected: Bool? = (sourceType == .boolean)
            ? ExecutionValueCodec.parseBoolean(value)
            : nil
        let dateExpected: Date? = (sourceType == .date || sourceType == .datetime)
            ? DateParser(additionalFormat: nil).parse(value)
            : nil

        if !isNullFamily {
            switch sourceType {
            case .integer, .decimal:
                guard numericExpected != nil else {
                    throw ExecutionError.invalidComparison(column: column, value: value)
                }
            case .boolean:
                guard booleanExpected != nil else {
                    throw ExecutionError.invalidComparison(column: column, value: value)
                }
                if op != .equals && op != .notEquals {
                    throw ExecutionError.invalidComparison(column: column, value: value)
                }
            case .date, .datetime:
                guard dateExpected != nil else {
                    throw ExecutionError.invalidComparison(column: column, value: value)
                }
            case .string:
                if op == .greaterThan || op == .greaterThanOrEqual
                    || op == .lessThan || op == .lessThanOrEqual
                    || op == .contains || op == .startsWith || op == .endsWith
                    || op == .equals || op == .notEquals {
                    break
                }
            }
            if (op == .contains || op == .startsWith || op == .endsWith) && sourceType != .string {
                throw ExecutionError.invalidComparison(column: column, value: value)
            }
        }

        var keep: [Int] = []
        keep.reserveCapacity(input.rowCount)
        var nullCount = 0

        for row in 0..<input.rowCount {
            let cell = source.values[row]
            let matches: Bool
            switch op {
            case .isNull:
                matches = cell == nil
            case .isNotNull:
                matches = cell != nil
            case .isEmpty:
                matches = cell?.isEmptyString ?? false
            case .isNotEmpty:
                matches = cell.map { !$0.isEmptyString } ?? false
            default:
                if cell == nil {
                    nullCount += 1
                    matches = false
                    break
                }
                switch sourceType {
                case .string:
                    guard let text = cell.flatMap(\.stringValue) else { matches = false; break }
                    switch op {
                    case .equals: matches = text == stringExpected
                    case .notEquals: matches = text != stringExpected
                    case .contains: matches = text.contains(stringExpected)
                    case .startsWith: matches = text.hasPrefix(stringExpected)
                    case .endsWith: matches = text.hasSuffix(stringExpected)
                    case .greaterThan: matches = text > stringExpected
                    case .greaterThanOrEqual: matches = text >= stringExpected
                    case .lessThan: matches = text < stringExpected
                    case .lessThanOrEqual: matches = text <= stringExpected
                    default: matches = false
                    }
                case .integer, .decimal:
                    guard let number = cell.flatMap(\.numericValue), let expected = numericExpected else {
                        matches = false
                        break
                    }
                    switch op {
                    case .equals: matches = number == expected
                    case .notEquals: matches = number != expected
                    case .greaterThan: matches = number > expected
                    case .greaterThanOrEqual: matches = number >= expected
                    case .lessThan: matches = number < expected
                    case .lessThanOrEqual: matches = number <= expected
                    default: matches = false
                    }
                case .boolean:
                    guard let flag = cell.flatMap(\.booleanValue), let expected = booleanExpected else {
                        matches = false
                        break
                    }
                    switch op {
                    case .equals: matches = flag == expected
                    case .notEquals: matches = flag != expected
                    default: matches = false
                    }
                case .date, .datetime:
                    guard let date = cell.flatMap(\.dateValue), let expected = dateExpected else {
                        matches = false
                        break
                    }
                    switch op {
                    case .equals: matches = date == expected
                    case .notEquals: matches = date != expected
                    case .greaterThan: matches = date > expected
                    case .greaterThanOrEqual: matches = date >= expected
                    case .lessThan: matches = date < expected
                    case .lessThanOrEqual: matches = date <= expected
                    default: matches = false
                    }
                }
            }
            if matches { keep.append(row) }
        }

        var diagnostics: [ExecutionDiagnostic] = []
        if !isNullFamily && nullCount > 0 {
            diagnostics.append(diagnostic(
                nodeID: nodeID,
                severity: .warning,
                code: "filter.nullKeys",
                message: "\(nullCount) row(s) have a null value in column '\(column)' and never match the comparison.",
                column: column
            ))
        }

        let output = input.selecting(rows: keep)
        return OperationRunOutput(
            table: output,
            summary: OperationSummary(
                inputRows: [input.rowCount],
                inputColumns: [input.columnCount],
                outputRows: output.rowCount,
                outputColumns: output.columnCount,
                rowsRemoved: input.rowCount - output.rowCount,
                rowsAdded: nil,
                valuesChanged: 0,
                conversionFailures: 0,
                duplicateRowsRemoved: nil
            ),
            diagnostics: diagnostics,
            joinDiagnostics: nil
        )
    }

    // MARK: Projection

    private static func selectColumns(
        _ input: ExecutionTable,
        columns: [String],
        nodeID: NodeID
    ) throws -> OperationRunOutput {
        guard !columns.isEmpty else {
            throw ExecutionError.invalidConfiguration("selectColumns requires at least one column.")
        }
        var seen: [String] = []
        var projected: [ExecutionColumn] = []
        for name in columns {
            guard !name.isEmpty else {
                throw ExecutionError.invalidConfiguration("selectColumns received an empty column name.")
            }
            guard !seen.contains(name) else {
                throw ExecutionError.invalidConfiguration("selectColumns received duplicate column '\(name)'.")
            }
            seen.append(name)
            guard let index = input.columnIndex(named: name) else {
                throw ExecutionError.columnNotFound(name)
            }
            let source = input.columns[index]
            projected.append(ExecutionColumn(
                spec: ColumnSpec(
                    name: source.name,
                    type: source.spec.type,
                    originalName: source.spec.originalName,
                    nullable: true
                ),
                values: source.values
            ))
        }
        let output = ExecutionTable(columns: projected, rowCount: input.rowCount)
        return OperationRunOutput(
            table: output,
            summary: OperationSummary(
                inputRows: [input.rowCount],
                inputColumns: [input.columnCount],
                outputRows: output.rowCount,
                outputColumns: output.columnCount
            ),
            diagnostics: [],
            joinDiagnostics: nil
        )
    }

    // MARK: String cleanup

    /// Canonical application order (the enum's declaration order is UI order).
    private static let cleanupOrder: [CleanupMode] = [
        .trim, .collapseWhitespace, .uppercase, .lowercase, .titleCase
    ]

    private static func stringCleanup(
        _ input: ExecutionTable,
        column: String,
        modes: [CleanupMode],
        nodeID: NodeID
    ) throws -> OperationRunOutput {
        guard let index = input.columnIndex(named: column) else {
            throw ExecutionError.columnNotFound(column)
        }
        guard input.columns[index].spec.type == .string else {
            throw ExecutionError.invalidConfiguration(
                "stringCleanup requires a string column; '\(column)' is \(input.columns[index].spec.type.rawValue)."
            )
        }

        var changed = 0
        let values: [TypedValue?] = input.columns[index].values.map { value in
            guard let value, case .string(let original) = value else { return value }
            var text = original
            for mode in cleanupOrder where modes.contains(mode) {
                text = apply(mode, to: text)
            }
            if text != original { changed += 1 }
            return .string(text)
        }

        let spec = ColumnSpec(
            name: column,
            type: .string,
            originalName: input.columns[index].spec.originalName,
            nullable: true
        )
        let output = input.replacingColumn(at: index, with: ExecutionColumn(spec: spec, values: values))
        return OperationRunOutput(
            table: output,
            summary: OperationSummary(
                inputRows: [input.rowCount],
                inputColumns: [input.columnCount],
                outputRows: output.rowCount,
                outputColumns: output.columnCount,
                valuesChanged: changed
            ),
            diagnostics: [],
            joinDiagnostics: nil
        )
    }

    private static func apply(_ mode: CleanupMode, to text: String) -> String {
        switch mode {
        case .trim:
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        case .collapseWhitespace:
            var result = ""
            var previousWasWhitespace = false
            for character in text {
                if character.isWhitespace {
                    if !previousWasWhitespace { result.append(" ") }
                    previousWasWhitespace = true
                } else {
                    result.append(character)
                    previousWasWhitespace = false
                }
            }
            return result
        case .uppercase:
            return text.uppercased()
        case .lowercase:
            return text.lowercased()
        case .titleCase:
            // Locale-independent: capitalize the first character of each
            // whitespace-separated word and lowercase the rest.
            var result = ""
            var atWordStart = true
            for character in text {
                if character.isWhitespace {
                    result.append(character)
                    atWordStart = true
                } else if atWordStart {
                    result.append(contentsOf: String(character).uppercased())
                    atWordStart = false
                } else {
                    result.append(contentsOf: String(character).lowercased())
                }
            }
            return result
        }
    }

    // MARK: Null handling

    private static func nullHandling(
        _ input: ExecutionTable,
        column: String,
        policy: NullPolicy,
        nodeID: NodeID
    ) throws -> OperationRunOutput {
        guard let index = input.columnIndex(named: column) else {
            throw ExecutionError.columnNotFound(column)
        }
        let source = input.columns[index]

        switch policy {
        case .keep:
            return OperationRunOutput(
                table: input,
                summary: OperationSummary(
                    inputRows: [input.rowCount],
                    inputColumns: [input.columnCount],
                    outputRows: input.rowCount,
                    outputColumns: input.columnCount,
                    valuesChanged: 0
                ),
                diagnostics: [],
                joinDiagnostics: nil
            )

        case .replace(let rawValue):
            guard let parsed = ExecutionValueCodec.parse(rawValue, as: source.spec.type) else {
                throw ExecutionError.invalidConfiguration(
                    "Value '\(rawValue)' cannot be parsed as \(source.spec.type.rawValue) for column '\(column)'."
                )
            }
            var replaced = 0
            let values: [TypedValue?] = source.values.map { value in
                guard value == nil else { return value }
                replaced += 1
                return parsed
            }
            let output = input.replacingColumn(
                at: index,
                with: ExecutionColumn(spec: source.spec, values: values)
            )
            return OperationRunOutput(
                table: output,
                summary: OperationSummary(
                    inputRows: [input.rowCount],
                    inputColumns: [input.columnCount],
                    outputRows: output.rowCount,
                    outputColumns: output.columnCount,
                    valuesChanged: replaced
                ),
                diagnostics: [],
                joinDiagnostics: nil
            )

        case .removeRows:
            var keep: [Int] = []
            keep.reserveCapacity(input.rowCount)
            for row in 0..<input.rowCount where source.values[row] != nil {
                keep.append(row)
            }
            let output = input.selecting(rows: keep)
            return OperationRunOutput(
                table: output,
                summary: OperationSummary(
                    inputRows: [input.rowCount],
                    inputColumns: [input.columnCount],
                    outputRows: output.rowCount,
                    outputColumns: output.columnCount,
                    rowsRemoved: input.rowCount - output.rowCount
                ),
                diagnostics: [],
                joinDiagnostics: nil
            )
        }
    }

    // MARK: Dedupe

    private enum DedupeKeyPart: Hashable {
        case null
        case value(TypedValue)
    }

    private static func dedupe(
        _ input: ExecutionTable,
        keyColumns: [String],
        keep: KeepStrategy,
        nodeID: NodeID
    ) throws -> OperationRunOutput {
        let keyIndices: [Int]
        if keyColumns.isEmpty {
            keyIndices = Array(0..<input.columnCount)
        } else {
            var indices: [Int] = []
            for name in keyColumns {
                guard let index = input.columnIndex(named: name) else {
                    throw ExecutionError.columnNotFound(name)
                }
                indices.append(index)
            }
            keyIndices = indices
        }

        func key(for row: Int) -> [DedupeKeyPart] {
            keyIndices.map { index in
                guard let value = input.columns[index].values[row] else { return .null }
                return .value(value)
            }
        }

        let outputIndices: [Int]
        switch keep {
        case .first:
            var seen = Set<[DedupeKeyPart]>()
            var rows: [Int] = []
            for row in 0..<input.rowCount {
                if seen.insert(key(for: row)).inserted {
                    rows.append(row)
                }
            }
            outputIndices = rows
        case .last:
            var lastIndex: [[DedupeKeyPart]: Int] = [:]
            for row in 0..<input.rowCount {
                lastIndex[key(for: row)] = row
            }
            outputIndices = (0..<input.rowCount).filter { lastIndex[key(for: $0)] == $0 }
        }

        let output = input.selecting(rows: outputIndices)
        return OperationRunOutput(
            table: output,
            summary: OperationSummary(
                inputRows: [input.rowCount],
                inputColumns: [input.columnCount],
                outputRows: output.rowCount,
                outputColumns: output.columnCount,
                duplicateRowsRemoved: input.rowCount - output.rowCount
            ),
            diagnostics: [],
            joinDiagnostics: nil
        )
    }

    // MARK: Type conversion

    private static func typeConversion(
        _ input: ExecutionTable,
        column: String,
        targetType: ColumnType,
        invalidPolicy: InvalidValuePolicy,
        dateFormat: String?,
        nodeID: NodeID
    ) throws -> OperationRunOutput {
        guard let index = input.columnIndex(named: column) else {
            throw ExecutionError.columnNotFound(column)
        }
        let source = input.columns[index]
        let parser = DateParser(
            additionalFormat: (targetType == .date || targetType == .datetime) ? dateFormat : nil
        )

        func parseRendered(_ text: String) -> TypedValue? {
            switch targetType {
            case .string:
                return .string(text)
            case .integer:
                return ExecutionValueCodec.parseInteger(text).map(TypedValue.integer)
            case .decimal:
                return ExecutionValueCodec.parseDecimal(text).map(TypedValue.decimal)
            case .boolean:
                return ExecutionValueCodec.parseBoolean(text).map(TypedValue.boolean)
            case .date, .datetime:
                return parser.parse(text).map(TypedValue.date)
            }
        }

        var converted: [TypedValue?] = []
        converted.reserveCapacity(source.values.count)
        var failures = 0
        var changed = 0

        for value in source.values {
            guard let value else {
                converted.append(nil)
                continue
            }
            let rendered = ExecutionValueCodec.render(value)
            if let parsed = parseRendered(rendered) {
                converted.append(parsed)
                if parsed != value { changed += 1 }
            } else {
                failures += 1
                changed += 1 // a non-NULL value that becomes NULL has changed
                converted.append(nil)
            }
        }

        switch invalidPolicy {
        case .rejectOperation:
            if failures > 0 {
                throw ExecutionError.conversionRejected(column: column, failures: failures)
            }

        case .keepOriginal:
            if failures > 0 {
                let warning = diagnostic(
                    nodeID: nodeID,
                    severity: .warning,
                    code: "typeConversion.failures",
                    message: "\(failures) value(s) could not be converted to \(targetType.rawValue); column '\(column)' kept its original values.",
                    column: column
                )
                return OperationRunOutput(
                    table: input,
                    summary: OperationSummary(
                        inputRows: [input.rowCount],
                        inputColumns: [input.columnCount],
                        outputRows: input.rowCount,
                        outputColumns: input.columnCount,
                        valuesChanged: 0,
                        conversionFailures: failures
                    ),
                    diagnostics: [warning],
                    joinDiagnostics: nil
                )
            }

        case .convertToNull:
            break
        }

        // No failures (keepOriginal falls through) or convertToNull: the
        // conversion applies normally. keepOriginal only unwinds the column
        // when at least one value failed (handled above).
        let appliedType = targetType
        let spec = ColumnSpec(
            name: column,
            type: appliedType,
            originalName: source.spec.originalName,
            nullable: true
        )
        let output = input.replacingColumn(
            at: index,
            with: ExecutionColumn(spec: spec, values: converted)
        )

        var diagnostics: [ExecutionDiagnostic] = []
        if failures > 0 {
            diagnostics.append(diagnostic(
                nodeID: nodeID,
                severity: .warning,
                code: "typeConversion.failures",
                message: "\(failures) value(s) could not be converted to \(targetType.rawValue) and were set to NULL.",
                column: column
            ))
        }

        return OperationRunOutput(
            table: output,
            summary: OperationSummary(
                inputRows: [input.rowCount],
                inputColumns: [input.columnCount],
                outputRows: output.rowCount,
                outputColumns: output.columnCount,
                valuesChanged: changed,
                conversionFailures: failures
            ),
            diagnostics: diagnostics,
            joinDiagnostics: nil
        )
    }

    // MARK: Split

    private static func splitColumn(
        _ input: ExecutionTable,
        column: String,
        delimiter: String,
        outputNames: [String],
        nodeID: NodeID
    ) throws -> OperationRunOutput {
        guard let index = input.columnIndex(named: column) else {
            throw ExecutionError.columnNotFound(column)
        }
        guard !delimiter.isEmpty else {
            throw ExecutionError.invalidConfiguration("splitColumn requires a non-empty delimiter.")
        }
        guard !outputNames.isEmpty else {
            throw ExecutionError.invalidConfiguration("splitColumn requires at least one output name.")
        }
        guard input.columns[index].spec.type == .string else {
            throw ExecutionError.invalidConfiguration(
                "splitColumn requires a string column; '\(column)' is \(input.columns[index].spec.type.rawValue)."
            )
        }

        var seen: [String] = []
        for name in outputNames {
            guard !name.isEmpty else {
                throw ExecutionError.invalidConfiguration("splitColumn received an empty output name.")
            }
            guard !seen.contains(name) else {
                throw ExecutionError.invalidConfiguration("splitColumn received duplicate output name '\(name)'.")
            }
            seen.append(name)
            if name != column && input.columnIndex(named: name) != nil {
                throw ExecutionError.invalidConfiguration(
                    "splitColumn output name '\(name)' collides with an existing column."
                )
            }
        }

        var newValues = Array(repeating: [TypedValue?](), count: outputNames.count)
        for i in 0..<outputNames.count {
            newValues[i].reserveCapacity(input.rowCount)
        }
        var extraSegments = 0

        for value in input.columns[index].values {
            guard let value, case .string(let text) = value else {
                for i in 0..<outputNames.count { newValues[i].append(nil) }
                continue
            }
            let segments = text.components(separatedBy: delimiter)
            if segments.count > outputNames.count {
                extraSegments += segments.count - outputNames.count
            }
            for i in 0..<outputNames.count {
                if i < segments.count {
                    newValues[i].append(.string(segments[i]))
                } else {
                    newValues[i].append(nil)
                }
            }
        }

        var columns: [ExecutionColumn] = []
        for existing in 0..<input.columnCount {
            if existing == index {
                for i in 0..<outputNames.count {
                    columns.append(ExecutionColumn(
                        name: outputNames[i],
                        type: .string,
                        values: newValues[i]
                    ))
                }
            } else {
                columns.append(input.columns[existing])
            }
        }
        let output = ExecutionTable(columns: columns, rowCount: input.rowCount)

        var diagnostics: [ExecutionDiagnostic] = []
        if extraSegments > 0 {
            diagnostics.append(diagnostic(
                nodeID: nodeID,
                severity: .warning,
                code: "splitColumn.extraSegments",
                message: "\(extraSegments) extra segment(s) beyond \(outputNames.count) output column(s) were dropped.",
                column: column
            ))
        }

        return OperationRunOutput(
            table: output,
            summary: OperationSummary(
                inputRows: [input.rowCount],
                inputColumns: [input.columnCount],
                outputRows: output.rowCount,
                outputColumns: output.columnCount
            ),
            diagnostics: diagnostics,
            joinDiagnostics: nil
        )
    }

    // MARK: Join

    private static func join(
        kind: JoinKind,
        keys: [JoinKeyPair],
        left: ExecutionTable,
        right: ExecutionTable,
        nodeID: NodeID
    ) throws -> OperationRunOutput {
        guard !keys.isEmpty else {
            throw ExecutionError.invalidConfiguration("join requires at least one key pair.")
        }

        var leftKeyIndices: [Int] = []
        var rightKeyIndices: [Int] = []
        var leftNames: [String] = []
        for pair in keys {
            guard let leftIndex = left.columnIndex(named: pair.leftColumn) else {
                throw ExecutionError.columnNotFound(pair.leftColumn)
            }
            guard let rightIndex = right.columnIndex(named: pair.rightColumn) else {
                throw ExecutionError.columnNotFound(pair.rightColumn)
            }
            let leftType = left.columns[leftIndex].spec.type
            let rightType = right.columns[rightIndex].spec.type
            guard leftType == rightType else {
                throw ExecutionError.incompatibleJoinKey(
                    left: pair.leftColumn,
                    right: pair.rightColumn
                )
            }
            leftKeyIndices.append(leftIndex)
            rightKeyIndices.append(rightIndex)
            leftNames.append(left.columns[leftIndex].name)
        }

        func key(forRow row: Int, table: ExecutionTable, indices: [Int]) -> [TypedValue]? {
            var parts: [TypedValue] = []
            parts.reserveCapacity(indices.count)
            for index in indices {
                guard let value = table.columns[index].values[row] else { return nil }
                parts.append(value)
            }
            return parts
        }

        // Right index preserves right row order per key.
        var rightIndex: [[TypedValue]: [Int]] = [:]
        for row in 0..<right.rowCount {
            guard let key = key(forRow: row, table: right, indices: rightKeyIndices) else { continue }
            rightIndex[key, default: []].append(row)
        }

        // Duplicate key groups: matchable (non-NULL) only.
        var leftGroups: [[TypedValue]: Int] = [:]
        for row in 0..<left.rowCount {
            guard let key = key(forRow: row, table: left, indices: leftKeyIndices) else { continue }
            leftGroups[key, default: 0] += 1
        }

        let duplicateLeftKeys = leftGroups.values.filter { $0 > 1 }.count
        let duplicateRightKeys = rightIndex.values.filter { $0.count > 1 }.count
        let isManyToMany = leftGroups.contains { key, count in
            count > 1 && (rightIndex[key]?.count ?? 0) > 1
        }

        // Q-C5: deterministic order for every kind — matched pairs follow left
        // row order (with matching right rows in right order), then right-only
        // rows follow right row order. `full` also keeps unmatched left rows in
        // left order before the right-only tail.
        var pairs: [(left: Int?, right: Int?)] = []
        var matchedRight = Array(repeating: false, count: right.rowCount)
        var matchedLeftRows = 0

        for row in 0..<left.rowCount {
            let matches = key(forRow: row, table: left, indices: leftKeyIndices)
                .flatMap { rightIndex[$0] } ?? []
            if matches.isEmpty {
                if kind == .left || kind == .full {
                    pairs.append((left: row, right: nil))
                }
                continue
            }
            matchedLeftRows += 1
            for rightRow in matches {
                matchedRight[rightRow] = true
                pairs.append((left: row, right: rightRow))
            }
        }

        if kind == .right || kind == .full {
            for row in 0..<right.rowCount where !matchedRight[row] {
                pairs.append((left: nil, right: row))
            }
        }

        let unmatchedLeftRows = left.rowCount - matchedLeftRows
        let matchedRightRows = matchedRight.filter { $0 }.count
        let unmatchedRightRows = right.rowCount - matchedRightRows

        // Output schema: left schema, then right columns that are not dropped.
        var outputColumns: [ExecutionColumn] = []
        var usedNames: [String] = []
        for column in left.columns {
            usedNames.append(column.name)
            outputColumns.append(ExecutionColumn(
                spec: ColumnSpec(
                    name: column.name,
                    type: column.spec.type,
                    originalName: column.spec.originalName,
                    nullable: true
                ),
                values: pairs.map { pair in
                    guard let leftRow = pair.left else { return nil }
                    return column.values[leftRow]
                }
            ))
        }

        let leftNamesSet = Set(left.columns.map(\.name))
        for rightColumnIndex in 0..<right.columnCount {
            let rightColumn = right.columns[rightColumnIndex]
            let isRightJoinKey = rightKeyIndices.contains(rightColumnIndex)
            if isRightJoinKey && leftNamesSet.contains(rightColumn.name) {
                continue // omitted because a left column with the same name exists
            }

            var outputName = rightColumn.name
            while usedNames.contains(outputName) {
                outputName += ExecutionConstants.rightColumnSuffix
            }
            usedNames.append(outputName)

            let values: [TypedValue?] = pairs.map { pair in
                guard let rightRow = pair.right else { return nil }
                return rightColumn.values[rightRow]
            }
            outputColumns.append(ExecutionColumn(
                spec: ColumnSpec(
                    name: outputName,
                    type: rightColumn.spec.type,
                    originalName: rightColumn.spec.originalName,
                    nullable: true
                ),
                values: values
            ))
        }

        let output = ExecutionTable(columns: outputColumns, rowCount: pairs.count)

        var diagnostics: [ExecutionDiagnostic] = []
        if isManyToMany {
            diagnostics.append(diagnostic(
                nodeID: nodeID,
                severity: .warning,
                code: "join.manyToMany",
                message: "At least one key matches multiple rows on both sides; join output can expand beyond both inputs.",
                column: nil
            ))
        }

        let joinDiagnostics = JoinDiagnostics(
            leftRows: left.rowCount,
            rightRows: right.rowCount,
            matchedLeftRows: matchedLeftRows,
            unmatchedLeftRows: unmatchedLeftRows,
            unmatchedRightRows: unmatchedRightRows,
            duplicateLeftKeys: duplicateLeftKeys,
            duplicateRightKeys: duplicateRightKeys,
            outputRows: output.rowCount,
            isManyToMany: isManyToMany
        )

        let rowsRemoved = kind == .inner ? unmatchedLeftRows : 0
        let baseRows = kind == .right ? right.rowCount : left.rowCount - rowsRemoved
        let rowsAdded = output.rowCount - baseRows

        return OperationRunOutput(
            table: output,
            summary: OperationSummary(
                inputRows: [left.rowCount, right.rowCount],
                inputColumns: [left.columnCount, right.columnCount],
                outputRows: output.rowCount,
                outputColumns: output.columnCount,
                rowsRemoved: rowsRemoved,
                rowsAdded: rowsAdded,
                valuesChanged: nil,
                conversionFailures: 0,
                duplicateRowsRemoved: nil
            ),
            diagnostics: diagnostics,
            joinDiagnostics: joinDiagnostics
        )
    }

    // MARK: Union

    private static func union(
        _ inputs: [ExecutionTable],
        matchByNameExact: Bool,
        nodeID: NodeID
    ) throws -> OperationRunOutput {
        guard matchByNameExact else {
            throw ExecutionError.invalidConfiguration("union currently supports exact name matching only.")
        }
        guard let first = inputs.first else {
            throw ExecutionError.invalidConfiguration("union requires at least two inputs.")
        }

        // Output order: first input order, then first-seen extras.
        var names: [String] = []
        for input in inputs {
            for column in input.columns where !names.contains(column.name) {
                names.append(column.name)
            }
        }

        var specs: [ColumnSpec] = []
        for name in names {
            var chosen: ColumnSpec?
            for input in inputs {
                guard let index = input.columnIndex(named: name) else { continue }
                let spec = input.columns[index].spec
                if let chosen, chosen.type != spec.type {
                    throw ExecutionError.incompatibleUnionType(column: name)
                }
                if chosen == nil { chosen = spec }
            }
            guard let chosen else {
                throw ExecutionError.invalidConfiguration("union cannot resolve column '\(name)'.")
            }
            specs.append(ColumnSpec(
                name: chosen.name,
                type: chosen.type,
                originalName: chosen.originalName,
                nullable: true
            ))
        }

        // Unique provenance column name.
        var provenanceName = ExecutionConstants.provenanceBaseName
        var suffixIndex = 2
        while names.contains(provenanceName) {
            provenanceName = "\(ExecutionConstants.provenanceBaseName)_\(suffixIndex)"
            suffixIndex += 1
        }

        var outputColumns: [ExecutionColumn] = []
        for (nameIndex, name) in names.enumerated() {
            var values: [TypedValue?] = []
            let totalRows = inputs.reduce(0) { $0 + $1.rowCount }
            values.reserveCapacity(totalRows)
            for input in inputs {
                if let index = input.columnIndex(named: name) {
                    values.append(contentsOf: input.columns[index].values)
                } else {
                    values.append(contentsOf: Array(repeating: nil, count: input.rowCount))
                }
            }
            outputColumns.append(ExecutionColumn(spec: specs[nameIndex], values: values))
        }

        var provenanceValues: [TypedValue?] = []
        provenanceValues.reserveCapacity(inputs.reduce(0) { $0 + $1.rowCount })
        for (inputIndex, input) in inputs.enumerated() {
            let label = TypedValue.string("\(ExecutionConstants.provenanceValuePrefix)\(inputIndex + 1)")
            provenanceValues.append(contentsOf: Array(repeating: label, count: input.rowCount))
        }
        outputColumns.append(ExecutionColumn(
            spec: ColumnSpec(
                name: provenanceName,
                type: .string,
                originalName: provenanceName,
                nullable: false
            ),
            values: provenanceValues
        ))

        let output = ExecutionTable(columns: outputColumns, rowCount: provenanceValues.count)
        let warning = diagnostic(
            nodeID: nodeID,
            severity: .warning,
            code: "union.sourceColumn",
            message: "Added provenance column '\(provenanceName)' with input_1, input_2, … values.",
            column: provenanceName
        )

        return OperationRunOutput(
            table: output,
            summary: OperationSummary(
                inputRows: inputs.map(\.rowCount),
                inputColumns: inputs.map(\.columnCount),
                outputRows: output.rowCount,
                outputColumns: output.columnCount,
                rowsAdded: output.rowCount - first.rowCount
            ),
            diagnostics: [warning],
            joinDiagnostics: nil
        )
    }

    // MARK: Helpers

    private static func unary(_ inputs: [ExecutionTable], nodeID: NodeID) throws -> ExecutionTable {
        guard inputs.count == 1, let input = inputs.first else {
            throw ExecutionError.missingInput(node: nodeID, required: 1, found: inputs.count)
        }
        return input
    }

    private static func diagnostic(
        nodeID: NodeID,
        severity: ExecutionDiagnostic.Severity,
        code: String,
        message: String,
        column: String?
    ) -> ExecutionDiagnostic {
        let scoped = ExecutionDiagnostic.defaultIdentifier(code: code, column: column)
        return ExecutionDiagnostic(
            id: "\(nodeID.uuidString)/\(scoped)",
            severity: severity,
            code: code,
            message: message,
            column: column
        )
    }
}

// MARK: - Structural validation

/// Configuration validation shared by `ExecutionEngine.validate` and the
/// inspector. This is schema-independent; runtime column errors are surfaced
/// by the executor.
enum OperationValidation {
    static func kind(for operation: Domain.Operation) -> NodeKind {
        switch operation {
        case .filter: return .filter
        case .selectColumns: return .selectColumns
        case .stringCleanup: return .stringCleanup
        case .nullHandling: return .nullHandling
        case .dedupe: return .dedupe
        case .typeConversion: return .typeConversion
        case .splitColumn: return .splitColumn
        case .join: return .join
        case .union: return .union
        case .aggregate: return .aggregate
        case .unpivot: return .unpivot
        case .pivot: return .pivot
        case .calculatedField: return .calculatedField
        }
    }

    /// Returns a human-readable configuration problem, or nil when valid.
    static func configurationError(_ operation: Domain.Operation?) -> String? {
        guard let operation else {
            return "This step has no operation configured yet."
        }
        switch operation {
        case .filter(let column, _, _):
            if column.isEmpty { return "Choose a filter column." }
            return nil

        case .selectColumns(let columns):
            if columns.isEmpty { return "Select at least one column." }
            if columns.contains(where: { $0.isEmpty }) { return "Column names must not be empty." }
            if hasDuplicates(columns) { return "Column names must be unique." }
            return nil

        case .stringCleanup(let column, _):
            if column.isEmpty { return "Choose a cleanup column." }
            return nil

        case .nullHandling(let column, _):
            if column.isEmpty { return "Choose a column." }
            return nil

        case .dedupe(let keys, _):
            if keys.contains(where: { $0.isEmpty }) { return "Key column names must not be empty." }
            if hasDuplicates(keys) { return "Key columns must be unique." }
            return nil

        case .typeConversion(let column, _, _, _):
            if column.isEmpty { return "Choose a column to convert." }
            return nil

        case .splitColumn(let column, let delimiter, let outputNames):
            if column.isEmpty { return "Choose a column to split." }
            if delimiter.isEmpty { return "Enter a non-empty delimiter." }
            if outputNames.isEmpty { return "Provide at least one output name." }
            if outputNames.contains(where: { $0.isEmpty }) { return "Output names must not be empty." }
            if hasDuplicates(outputNames) { return "Output names must be unique." }
            return nil

        case .join(_, let keys):
            if keys.isEmpty { return "Add at least one key pair." }
            if keys.contains(where: { $0.leftColumn.isEmpty || $0.rightColumn.isEmpty }) {
                return "Join key column names must not be empty."
            }
            return nil

        case .union(let matchByNameExact):
            if !matchByNameExact {
                return "Union currently supports exact name matching only."
            }
            return nil

        case .aggregate(let groupBy, let measures):
            return AggregatePlan.structuralError(groupBy: groupBy, measures: measures)?.message

        case .unpivot(let columns, let nameColumn, let valueColumn):
            return UnpivotPlan.structuralError(
                columns: columns,
                nameColumn: nameColumn,
                valueColumn: valueColumn
            )?.message

        case .pivot(let keyColumns, let pivotColumn, let valueColumn, let measure):
            return PivotPlan.structuralError(
                keyColumns: keyColumns,
                pivotColumn: pivotColumn,
                valueColumn: valueColumn,
                measure: measure
            )?.message

        case .calculatedField(let name, let expression):
            // Syntax/name checks only: type and column resolution need the
            // input schema and happen when the node runs (or in the future
            // inspector against the real schema).
            return CalculatedFieldPlan.structuralError(
                name: name,
                expression: expression
            )?.message
        }
    }

    private static func hasDuplicates(_ values: [String]) -> Bool {
        var seen: [String] = []
        for value in values {
            if seen.contains(value) { return true }
            seen.append(value)
        }
        return false
    }
}
