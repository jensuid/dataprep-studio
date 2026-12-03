// DataPrep Studio — Execution (P5): TASK-P5-002 unpivot executor.
// Spec references: DPS-SSD-001 §4.7 (Pivot/Unpivot), §6.4 (type/null
// semantics), §5.5 (deterministic execution).
//
// Contract (also documented in Domain/UnpivotPlan.swift and
// docs/phase-5/p5-002-unpivot.md):
//
//   ROWS         One output row per (input row, selected column). Output order
//                is input row order, then configured column order.
//   COLUMNS      Unselected input columns (identifiers) in their original order,
//                then the name column, then the value column. `nameColumn`
//                holds the source column name; no extra `_source` column is
//                added (provenance is not duplicated).
//   NULL / EMPTY NULL stays NULL. The empty string stays "". They are never
//                conflated.
//   VALUE TYPE   All selected columns share one type → values keep that exact
//                typed value. Mixed types → value column is string and every
//                non-NULL value is rendered by `ExecutionValueCodec.render`
//                (dates ISO 8601 UTC, booleans true/false, locale-independent
//                decimals). A warning `unpivot.mixedTypes` is emitted; this is
//                an explicit fallback, not a silent lossy conversion.
//   EMPTY INPUT  0 input rows → 0 output rows with the full output schema.
//                Reported as an info diagnostic `unpivot.emptyInput`.
//   ERRORS       Missing selected column → `ExecutionError.columnNotFound`;
//                empty selection, duplicate/empty names, empty output names or
//                identical name/value names → `ExecutionError.invalidConfiguration`.

import Foundation
import Domain

enum UnpivotExecutor {

    // MARK: - Execution

    static func execute(
        columns: [String],
        nameColumn: String,
        valueColumn: String,
        input: ExecutionTable,
        nodeID: NodeID
    ) throws -> OperationRunOutput {
        let plan: UnpivotPlan
        do {
            plan = try UnpivotPlan.make(
                columns: columns,
                nameColumn: nameColumn,
                valueColumn: valueColumn,
                inputSchema: input.schema
            )
        } catch let error as UnpivotPlanError {
            switch error {
            case .columnNotFound(let column):
                throw ExecutionError.columnNotFound(column)
            default:
                throw ExecutionError.invalidConfiguration(error.message)
            }
        }

        let identifierIndices = try plan.identifierColumns.map { column -> Int in
            guard let index = input.columnIndex(named: column.name) else {
                throw ExecutionError.columnNotFound(column.name)
            }
            return index
        }
        let selectedIndices = try plan.selectedColumns.map { column -> Int in
            guard let index = input.columnIndex(named: column.name) else {
                throw ExecutionError.columnNotFound(column.name)
            }
            return index
        }

        let outputRowCount = input.rowCount * selectedIndices.count
        var identifierValues = Array(
            repeating: [TypedValue?](),
            count: identifierIndices.count
        )
        for index in identifierValues.indices {
            identifierValues[index].reserveCapacity(outputRowCount)
        }
        var nameValues: [TypedValue?] = []
        var valueValues: [TypedValue?] = []
        nameValues.reserveCapacity(outputRowCount)
        valueValues.reserveCapacity(outputRowCount)

        for row in 0..<input.rowCount {
            for (selectedOffset, sourceIndex) in selectedIndices.enumerated() {
                for (identifierOffset, identifierIndex) in identifierIndices.enumerated() {
                    identifierValues[identifierOffset].append(
                        input.columns[identifierIndex].values[row]
                    )
                }
                nameValues.append(.string(plan.selectedColumns[selectedOffset].name))
                if let value = input.columns[sourceIndex].values[row] {
                    valueValues.append(
                        plan.usesStringFallback
                            ? .string(ExecutionValueCodec.render(value))
                            : value
                    )
                } else {
                    valueValues.append(nil)
                }
            }
        }

        var outputColumns: [ExecutionColumn] = []
        outputColumns.reserveCapacity(plan.schema.count)
        for (offset, spec) in plan.identifierColumns.enumerated() {
            outputColumns.append(ExecutionColumn(spec: spec, values: identifierValues[offset]))
        }
        outputColumns.append(ExecutionColumn(spec: plan.nameColumn, values: nameValues))
        outputColumns.append(ExecutionColumn(spec: plan.valueColumn, values: valueValues))

        let output = ExecutionTable(columns: outputColumns, rowCount: outputRowCount)

        var diagnostics: [ExecutionDiagnostic] = []
        if plan.usesStringFallback {
            diagnostics.append(diagnostic(
                nodeID: nodeID,
                severity: .warning,
                code: "unpivot.mixedTypes",
                message: "Selected columns have mixed types (\(typeList(plan))); values are rendered as text. NULL stays NULL and empty text stays empty.",
                column: plan.valueColumn.name
            ))
        }
        if input.rowCount == 0 {
            diagnostics.append(diagnostic(
                nodeID: nodeID,
                severity: .info,
                code: "unpivot.emptyInput",
                message: "Input has no rows; the unpivot produced no rows.",
                column: nil
            ))
        }

        return OperationRunOutput(
            table: output,
            summary: OperationSummary(
                inputRows: [input.rowCount],
                inputColumns: [input.columnCount],
                outputRows: output.rowCount,
                outputColumns: output.columnCount,
                rowsRemoved: nil,
                rowsAdded: output.rowCount - input.rowCount,
                valuesChanged: nil,
                conversionFailures: 0,
                duplicateRowsRemoved: nil
            ),
            diagnostics: diagnostics,
            joinDiagnostics: nil
        )
    }

    // MARK: - Helpers

    /// Distinct selected types in configured first-appearance order, for the
    /// warning message (deterministic; never a Set iteration order).
    private static func typeList(_ plan: UnpivotPlan) -> String {
        var types: [ColumnType] = []
        for column in plan.selectedColumns where !types.contains(column.type) {
            types.append(column.type)
        }
        return types.map(\.rawValue).joined(separator: ", ")
    }

    private static func diagnostic(
        nodeID: NodeID,
        severity: ExecutionDiagnostic.Severity,
        code: String,
        message: String,
        column: String?
    ) -> ExecutionDiagnostic {
        ExecutionDiagnostic(
            id: "\(nodeID.uuidString)/\(ExecutionDiagnostic.defaultIdentifier(code: code, column: column))",
            severity: severity,
            code: code,
            message: message,
            column: column
        )
    }
}
