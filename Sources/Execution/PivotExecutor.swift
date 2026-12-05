// DataPrep Studio — Execution (P6): TASK-P6-002 pivot executor.
// Spec references: DPS-SSD-001 §4.7 (Pivot), §6.4 (type/null semantics),
// §4.4 / §5.5 (deterministic execution).
//
// Contract (ratified as DEC-BRIEF-28, 2026-12-05; the long form lives in
// Domain/PivotPlan.swift):
//
//   ROWS      One per distinct key-column combination, first-appearance order.
//   COLUMNS   One per distinct non-NULL pivot value, ascending by the pivot
//             column's type (integer/decimal numeric, date chronological,
//             boolean false→true, string lexicographic).
//   CELLS     The single measure over the matching rows; no rows → NULL.
//   NULLS     Key NULL → own row + `pivot.nullKeys`; pivot NULL → excluded +
//             `pivot.nullPivotValues`; value NULL → measure rules (Aggregate).
//   NAMES     Value display text, "" → "(empty)", `_2` suffix on collision
//             (reported once as `pivot.renamedColumns`).
//   LIMITS    > 50 columns / 10M cells → `pivot.wideOutput` warning;
//             > 1,000 columns / 100M cells → hard error.
//   EMPTY     0 input rows → 0 rows, key-only schema, `pivot.emptyInput` info.
//             Rows but no usable pivot value → error `pivot.noPivotValues`.

import Foundation
import Domain

enum PivotExecutor {

    /// NULL is a first-class key part, not a missing one.
    private enum KeyPart: Hashable {
        case null
        case value(TypedValue)
    }

    // MARK: - Execution

    static func execute(
        keyColumns: [String],
        pivotColumn: String,
        valueColumn: String?,
        measure: AggregateMeasure,
        input: ExecutionTable,
        nodeID: NodeID
    ) throws -> OperationRunOutput {
        let plan: PivotPlan
        do {
            plan = try PivotPlan.make(
                keyColumns: keyColumns,
                pivotColumn: pivotColumn,
                valueColumn: valueColumn,
                measure: measure,
                inputSchema: input.schema
            )
        } catch let error as PivotPlanError {
            switch error {
            case .columnNotFound(let column):
                throw ExecutionError.columnNotFound(column)
            default:
                throw ExecutionError.invalidConfiguration(error.message)
            }
        }

        guard let pivotIndex = input.columnIndex(named: plan.pivotColumn.name) else {
            throw ExecutionError.columnNotFound(plan.pivotColumn.name)
        }
        let keyIndices = try plan.keyColumns.map { column -> Int in
            guard let index = input.columnIndex(named: column.name) else {
                throw ExecutionError.columnNotFound(column.name)
            }
            return index
        }
        let valueIndex: Int?
        if let valueColumn = plan.valueColumn {
            guard let index = input.columnIndex(named: valueColumn.name) else {
                throw ExecutionError.columnNotFound(valueColumn.name)
            }
            valueIndex = index
        } else {
            valueIndex = nil
        }

        // --- empty input: valid empty result with a key-only schema (D9).
        if input.rowCount == 0 {
            let columns = plan.keyColumns.map { spec in
                ExecutionColumn(spec: spec, values: [])
            }
            let output = ExecutionTable(columns: columns, rowCount: 0)
            return OperationRunOutput(
                table: output,
                summary: summary(input: input, output: output),
                diagnostics: [diagnostic(
                    nodeID: nodeID,
                    severity: .info,
                    code: "pivot.emptyInput",
                    message: "Input has no rows; the pivot produced no rows.",
                    column: nil
                )],
                joinDiagnostics: nil
            )
        }

        // --- distinct non-NULL pivot values, then deterministic order (D2/D3).
        var distinctValues: [TypedValue] = []
        var seenValues: Set<TypedValue> = []
        var nullPivotRows = 0
        for row in 0..<input.rowCount {
            if let value = input.columns[pivotIndex].values[row] {
                if seenValues.insert(value).inserted {
                    distinctValues.append(value)
                }
            } else {
                nullPivotRows += 1
            }
        }
        if distinctValues.isEmpty {
            throw ExecutionError.invalidConfiguration(
                PivotPlanError.noPivotValues(
                    column: plan.pivotColumn.name,
                    rows: input.rowCount
                ).message
            )
        }
        if let limit = PivotPlan.limitError(
            rowCount: 0,
            derivedColumnCount: distinctValues.count,
            keyColumnCount: plan.keyColumns.count
        ) {
            throw ExecutionError.invalidConfiguration(limit.message)
        }
        distinctValues.sort { isOrderedBefore($0, $1) }
        var pivotOffsetByValue: [TypedValue: Int] = [:]
        pivotOffsetByValue.reserveCapacity(distinctValues.count)
        for (offset, value) in distinctValues.enumerated() {
            pivotOffsetByValue[value] = offset
        }

        // --- group rows by key; one accumulator per (key row, pivot value).
        var keyFirstRows: [Int] = []
        var keyIndexByKey: [[KeyPart]: Int] = [:]
        var accumulators: [[AggregateExecutor.MeasureAccumulator?]] = []
        var nullKeyRows = 0

        for row in 0..<input.rowCount {
            // Rows without a pivot value are excluded from the matrix, so they
            // do not create key rows either (D3; already counted in the scan
            // above, not again here).
            guard let pivotValue = input.columns[pivotIndex].values[row],
                  let offset = pivotOffsetByValue[pivotValue]
            else {
                continue
            }

            var key: [KeyPart] = []
            key.reserveCapacity(keyIndices.count)
            var hasNullKey = false
            for index in keyIndices {
                if let value = input.columns[index].values[row] {
                    key.append(.value(value))
                } else {
                    key.append(.null)
                    hasNullKey = true
                }
            }
            if hasNullKey { nullKeyRows += 1 }

            let target: Int
            if let existing = keyIndexByKey[key] {
                target = existing
            } else {
                target = accumulators.count
                keyIndexByKey[key] = target
                keyFirstRows.append(row)
                accumulators.append(
                    Array(repeating: nil, count: distinctValues.count)
                )
            }

            var cell = accumulators[target][offset]
                ?? AggregateExecutor.MeasureAccumulator(
                    function: plan.measure.function,
                    type: plan.measureType
                )
            let value = valueIndex.flatMap { input.columns[$0].values[row] }
            try cell.add(value, column: plan.valueColumn?.name ?? plan.measure.column ?? "")
            accumulators[target][offset] = cell
        }

        // --- output size limits (rows × columns) after grouping.
        if let limit = PivotPlan.limitError(
            rowCount: keyFirstRows.count,
            derivedColumnCount: distinctValues.count,
            keyColumnCount: plan.keyColumns.count
        ) {
            throw ExecutionError.invalidConfiguration(limit.message)
        }

        // --- derived names: display text, "(empty)", suffix on collision (D7).
        var usedNames = Set(plan.keyColumns.map(\.name))
        var derivedNames: [String] = []
        derivedNames.reserveCapacity(distinctValues.count)
        var renamedColumns = 0
        for value in distinctValues {
            let base = PivotPlan.columnBaseName(
                forDisplayText: ExecutionValueCodec.render(value)
            )
            let name = PivotPlan.uniqueName(base, used: &usedNames)
            if name != base { renamedColumns += 1 }
            derivedNames.append(name)
        }

        // --- columns.
        var outputColumns: [ExecutionColumn] = []
        outputColumns.reserveCapacity(plan.keyColumns.count + distinctValues.count)
        for (position, spec) in plan.keyColumns.enumerated() {
            let sourceIndex = keyIndices[position]
            let values = keyFirstRows.map { row in input.columns[sourceIndex].values[row] }
            outputColumns.append(ExecutionColumn(spec: spec, values: values))
        }
        for (offset, name) in derivedNames.enumerated() {
            let spec = ColumnSpec(
                name: name,
                type: plan.measureType,
                originalName: name,
                nullable: true
            )
            let values: [TypedValue?] = accumulators.map { row in
                row[offset]?.finalValue()
            }
            outputColumns.append(ExecutionColumn(spec: spec, values: values))
        }

        let output = ExecutionTable(columns: outputColumns, rowCount: keyFirstRows.count)

        // --- diagnostics.
        var diagnostics: [ExecutionDiagnostic] = []
        if nullPivotRows > 0 {
            diagnostics.append(diagnostic(
                nodeID: nodeID,
                severity: .warning,
                code: "pivot.nullPivotValues",
                message: "\(nullPivotRows) row(s) have a NULL value in the pivot column; "
                    + "those rows are not included in the matrix.",
                column: plan.pivotColumn.name
            ))
        }
        if nullKeyRows > 0 {
            diagnostics.append(diagnostic(
                nodeID: nodeID,
                severity: .warning,
                code: "pivot.nullKeys",
                message: "\(nullKeyRows) row(s) have a NULL key; NULL keys form their own row.",
                column: nil
            ))
        }
        if renamedColumns > 0 {
            diagnostics.append(diagnostic(
                nodeID: nodeID,
                severity: .warning,
                code: "pivot.renamedColumns",
                message: "\(renamedColumns) pivot value(s) produced a column name that was "
                    + "already taken; a numeric suffix was added.",
                column: nil
            ))
        }
        if PivotPlan.isWideOutput(
            rowCount: output.rowCount,
            derivedColumnCount: distinctValues.count,
            keyColumnCount: plan.keyColumns.count
        ) {
            diagnostics.append(diagnostic(
                nodeID: nodeID,
                severity: .warning,
                code: "pivot.wideOutput",
                message: "The pivot produces \(output.rowCount) row(s) × "
                    + "\(output.columnCount) column(s). Preview before applying.",
                column: plan.pivotColumn.name
            ))
        }

        return OperationRunOutput(
            table: output,
            summary: summary(input: input, output: output),
            diagnostics: diagnostics,
            joinDiagnostics: nil
        )
    }

    // MARK: - Helpers

    private static func summary(input: ExecutionTable, output: ExecutionTable) -> OperationSummary {
        OperationSummary(
            inputRows: [input.rowCount],
            inputColumns: [input.columnCount],
            outputRows: output.rowCount,
            outputColumns: output.columnCount,
            rowsRemoved: input.rowCount - output.rowCount,
            rowsAdded: nil,
            valuesChanged: nil,
            conversionFailures: 0,
            duplicateRowsRemoved: nil
        )
    }

    /// Total order inside one pivot column type. Values are unique, so a partial
    /// order would be enough; returning false for mixed types is unreachable
    /// because a column has exactly one inferred type.
    private static func isOrderedBefore(_ lhs: TypedValue, _ rhs: TypedValue) -> Bool {
        switch (lhs, rhs) {
        case let (.string(left), .string(right)): return left < right
        case let (.integer(left), .integer(right)): return left < right
        case let (.decimal(left), .decimal(right)): return left < right
        case let (.date(left), .date(right)): return left < right
        case let (.boolean(left), .boolean(right)): return !left && right
        default: return false
        }
    }

    private static func diagnostic(
        nodeID: NodeID,
        id: String? = nil,
        severity: ExecutionDiagnostic.Severity,
        code: String,
        message: String,
        column: String?
    ) -> ExecutionDiagnostic {
        let scoped = id ?? "\(nodeID.uuidString)/\(ExecutionDiagnostic.defaultIdentifier(code: code, column: column))"
        return ExecutionDiagnostic(
            id: scoped,
            severity: severity,
            code: code,
            message: message,
            column: column
        )
    }
}
