// DataPrep Studio — Execution (P5): TASK-P5-001 aggregate executor.
// Spec references: DPS-SSD-001 §4.7 (Aggregate), §6.4 (type/null semantics),
// §5.5 (deterministic execution).
//
// Contract (also documented in Domain/AggregatePlan.swift and
// docs/phase-5/p5-001-aggregate.md):
//
//   GROUP ORDER  First-appearance order of the Group By key in input row order.
//                Deterministic and independent of hashing.
//   NULL KEYS    NULL values in a Group By column form one group and are
//                grouped together (SQL-like). Empty string is NOT NULL and is
//                its own value. A row with NULL in any Group By column belongs
//                to the NULL-key group for those columns.
//   ROWS         0 input rows → 0 group rows (valid empty result, reported as
//                an info diagnostic), never a synthetic global row.
//   count(*)     Counts every input row in the group, NULLs included.
//   count(c)     Counts rows whose c is non-NULL.
//   countDistinct(c)  Distinct non-NULL values of c (empty string counts as a
//                value; NULL is ignored). Uses exact typed equality.
//   sum(c)       Sum of non-NULL numeric values; integer input → integer
//                output with checked overflow (error, never wraparound);
//                decimal input → decimal. No non-NULL value → NULL (not 0).
//   average(c)   Sum / non-NULL count as decimal; no non-NULL value → NULL.
//   min(c)/max(c)  Extreme non-NULL value with the input type's ordering
//                (numbers, dates, strings). No value → NULL. Boolean input is
//                rejected by the planner (no invented ordering).
//   OUTPUT       Group columns in configured order, then measures in configured
//                order; names/types come from `AggregatePlan` (count,
//                sum_total, `_2` suffix on collision, ...).

import Foundation
import Domain

enum AggregateExecutor {

    /// One typed accumulator per (group, measure).
    /// Reused by PivotExecutor so cell aggregation has exactly one
    /// implementation (null rules, integer overflow, typing).
    enum MeasureAccumulator {
        case countStar(Int)
        case count(Int)
        case distinct(Set<TypedValue>)
        case integerSum(total: Int, count: Int)
        case decimalSum(total: Double, count: Int)
        case average(sum: Double, count: Int)
        case minimum(TypedValue?)
        case maximum(TypedValue?)

        init(function: AggregateFunction, type: ColumnType) {
            switch function {
            case .countStar:
                self = .countStar(0)
            case .count:
                self = .count(0)
            case .countDistinct:
                self = .distinct([])
            case .sum:
                self = type == .integer
                    ? .integerSum(total: 0, count: 0)
                    : .decimalSum(total: 0, count: 0)
            case .average:
                self = .average(sum: 0, count: 0)
            case .min:
                self = .minimum(nil)
            case .max:
                self = .maximum(nil)
            }
        }

        mutating func add(_ value: TypedValue?, column: String) throws {
            switch self {
            case .countStar(let count):
                self = .countStar(count + 1)

            case .count(let count):
                self = .count(count + (value == nil ? 0 : 1))

            case .distinct(var seen):
                if let value { seen.insert(value) }
                self = .distinct(seen)

            case .integerSum(let total, let count):
                guard let value else { return }
                guard case .integer(let number) = value else { return }
                let (sum, overflow) = total.addingReportingOverflow(number)
                guard !overflow else {
                    throw ExecutionError.aggregateOverflow(column: column)
                }
                self = .integerSum(total: sum, count: count + 1)

            case .decimalSum(let total, let count):
                guard let number = value?.numericValue else { return }
                self = .decimalSum(total: total + number, count: count + 1)

            case .average(let sum, let count):
                guard let number = value?.numericValue else { return }
                self = .average(sum: sum + number, count: count + 1)

            case .minimum(let current):
                guard let value else { return }
                if let current, !Self.isOrderedBefore(value, current) { return }
                self = .minimum(value)

            case .maximum(let current):
                guard let value else { return }
                if let current, !Self.isOrderedBefore(current, value) { return }
                self = .maximum(value)
            }
        }

        /// Final typed value, or nil when the aggregation has no value.
        func finalValue() -> TypedValue? {
            switch self {
            case .countStar(let count), .count(let count):
                return .integer(count)
            case .distinct(let seen):
                return .integer(seen.count)
            case .integerSum(let total, let count):
                return count == 0 ? nil : .integer(total)
            case .decimalSum(let total, let count):
                return count == 0 ? nil : .decimal(total)
            case .average(let sum, let count):
                return count == 0 ? nil : .decimal(sum / Double(count))
            case .minimum(let value):
                return value
            case .maximum(let value):
                return value
            }
        }

        private static func isOrderedBefore(_ lhs: TypedValue, _ rhs: TypedValue) -> Bool {
            switch (lhs, rhs) {
            case (.string(let left), .string(let right)): return left < right
            case (.integer(let left), .integer(let right)): return left < right
            case (.decimal(let left), .decimal(let right)): return left < right
            case (.date(let left), .date(let right)): return left < right
            default: return false
            }
        }
    }

    /// Group key part: NULL is a first-class key value, not a missing one.
    private enum GroupKeyPart: Hashable {
        case null
        case value(TypedValue)
    }

    // MARK: - Execution

    static func execute(
        groupBy: [String],
        measures: [AggregateMeasure],
        input: ExecutionTable,
        nodeID: NodeID
    ) throws -> OperationRunOutput {
        let plan: AggregatePlan
        do {
            plan = try AggregatePlan.make(
                groupBy: groupBy,
                measures: measures,
                inputSchema: input.schema
            )
        } catch let error as AggregatePlanError {
            switch error {
            case .columnNotFound(let column):
                throw ExecutionError.columnNotFound(column)
            default:
                throw ExecutionError.invalidConfiguration(error.message)
            }
        }

        let groupIndices = try plan.groupColumns.map { column -> Int in
            guard let index = input.columnIndex(named: column.name) else {
                throw ExecutionError.columnNotFound(column.name)
            }
            return index
        }

        let measureIndices = try plan.measureColumns.map { output -> Int? in
            guard let column = output.measure.column else { return nil }
            guard let index = input.columnIndex(named: column) else {
                throw ExecutionError.columnNotFound(column)
            }
            return index
        }

        var groupFirstRows: [Int] = []
        var groupIndexByKey: [[GroupKeyPart]: Int] = [:]
        var accumulators: [[MeasureAccumulator]] = []
        var nullKeyRows = 0

        for row in 0..<input.rowCount {
            var key: [GroupKeyPart] = []
            key.reserveCapacity(groupIndices.count)
            var hasNullKey = false
            for index in groupIndices {
                if let value = input.columns[index].values[row] {
                    key.append(.value(value))
                } else {
                    key.append(.null)
                    hasNullKey = true
                }
            }
            if hasNullKey { nullKeyRows += 1 }

            let target: Int
            if let existing = groupIndexByKey[key] {
                target = existing
            } else {
                target = accumulators.count
                groupIndexByKey[key] = target
                groupFirstRows.append(row)
                accumulators.append(plan.measureColumns.map {
                    MeasureAccumulator(function: $0.measure.function, type: $0.spec.type)
                })
            }

            for (measureOffset, sourceIndex) in measureIndices.enumerated() {
                let value = sourceIndex.map { input.columns[$0].values[row] } ?? nil
                try accumulators[target][measureOffset].add(
                    value,
                    column: plan.measureColumns[measureOffset].measure.column ?? ""
                )
            }
        }

        // Group columns first (values read from each group's first input row),
        // then measure columns in configured order.
        var outputColumns: [ExecutionColumn] = []
        outputColumns.reserveCapacity(plan.schema.count)
        for (position, spec) in plan.groupColumns.enumerated() {
            let sourceIndex = groupIndices[position]
            let values: [TypedValue?] = groupFirstRows.map { row in
                input.columns[sourceIndex].values[row]
            }
            outputColumns.append(ExecutionColumn(spec: spec, values: values))
        }
        for (measureOffset, output) in plan.measureColumns.enumerated() {
            let values: [TypedValue?] = accumulators.map { group in
                group[measureOffset].finalValue()
            }
            outputColumns.append(ExecutionColumn(spec: output.spec, values: values))
        }

        let output = ExecutionTable(columns: outputColumns, rowCount: accumulators.count)

        var diagnostics: [ExecutionDiagnostic] = []
        if input.rowCount == 0 {
            diagnostics.append(diagnostic(
                nodeID: nodeID,
                severity: .info,
                code: "aggregate.emptyInput",
                message: "Input has no rows; the aggregate produced no groups.",
                column: nil
            ))
        }
        if nullKeyRows > 0 {
            diagnostics.append(diagnostic(
                nodeID: nodeID,
                severity: .warning,
                code: "aggregate.nullGroupKeys",
                message: "\(nullKeyRows) row(s) have a NULL value in a Group By column; NULL keys are grouped together.",
                column: nil
            ))
        }
        if !accumulators.isEmpty {
            for (measureOffset, output) in plan.measureColumns.enumerated()
            where accumulators.allSatisfy({ $0[measureOffset].finalValue() == nil }) {
                diagnostics.append(diagnostic(
                    nodeID: nodeID,
                    id: "\(nodeID.uuidString)/aggregate.nullMeasure/\(output.spec.name)",
                    severity: .info,
                    code: "aggregate.nullMeasure",
                    message: "Measure '\(output.spec.name)' is NULL for every group because no non-NULL value was available.",
                    column: output.measure.column
                ))
            }
        }

        return OperationRunOutput(
            table: output,
            summary: OperationSummary(
                inputRows: [input.rowCount],
                inputColumns: [input.columnCount],
                outputRows: output.rowCount,
                outputColumns: output.columnCount,
                rowsRemoved: input.rowCount - output.rowCount,
                rowsAdded: nil,
                valuesChanged: nil,
                conversionFailures: 0,
                duplicateRowsRemoved: nil
            ),
            diagnostics: diagnostics,
            joinDiagnostics: nil
        )
    }

    // MARK: - Helpers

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
