// DataPrep Studio — Execution (P6): TASK-P6-011 calculated-field executor.
// Spec references: DPS-SSD-001 Release 1.x (calculated fields), §6.4 (types /
// NULL), §4.4 (deterministic operations).
//
// Contract (ratified as DEC-BRIEF-26, 2026-12-06; the long form lives in
// Domain/CalculatedField.swift + Domain/Expression):
//
//   SHAPE     Append exactly one column; row count and other columns unchanged.
//   NULLS     Strict propagation: any NULL operand makes the result NULL.
//             `IS [NOT] NULL` and `COALESCE` are the only observers. AND/OR do
//             not follow SQL three-valued logic: NULL on either side → NULL.
//   ERRORS    Parse/type/column/name failures are thrown before any row is
//             evaluated (ExecutionError.invalidConfiguration / columnNotFound).
//             Per-row failures (division by zero, integer overflow, non-finite
//             decimal) make that row NULL and produce ONE warning
//             `calculatedField.evaluationFailures` with the count + example.
//   PURITY    No NOW/RAND, no I/O, no cross-row state; same input → same output.
//
// A failure is terminal for the row: it is never converted into NULL and then
// inspected by IS NULL/COALESCE, otherwise a row with a valid COALESCE handle
// would also be counted as a failure.

import Foundation
import Domain

enum CalculatedFieldExecutor {

    /// Why one row could not produce a value. Every case maps to a NULL row.
    fileprivate enum EvaluationFailure: Equatable {
        case divisionByZero
        case integerOverflow
        case nonFiniteResult
        case typeMismatch
        case unavailableColumn(String)

        var reason: String {
            switch self {
            case .divisionByZero: return "division by zero"
            case .integerOverflow: return "integer overflow"
            case .nonFiniteResult: return "a decimal result is not finite"
            case .typeMismatch: return "a value did not match the expression type"
            case .unavailableColumn(let column): return "column '\(column)' is not available"
            }
        }
    }

    fileprivate enum Evaluation {
        case value(TypedValue)
        case null
        case failure(EvaluationFailure)
    }

    // MARK: - Execution

    static func execute(
        name: String,
        expression: String,
        input: ExecutionTable,
        nodeID: NodeID
    ) throws -> OperationRunOutput {
        let plan: CalculatedFieldPlan
        do {
            plan = try CalculatedFieldPlan.make(
                name: name,
                expression: expression,
                inputSchema: input.schema
            )
        } catch let error as CalculatedFieldError {
            if case .type(.columnNotFound(let column)) = error {
                throw ExecutionError.columnNotFound(column)
            }
            throw ExecutionError.invalidConfiguration(error.message)
        } catch {
            throw ExecutionError.invalidConfiguration("\(error)")
        }

        var indices: [String: Int] = [:]
        indices.reserveCapacity(input.columnCount)
        for (index, column) in input.columns.enumerated() {
            if indices[column.name] == nil { indices[column.name] = index }
        }

        var values: [TypedValue?] = []
        values.reserveCapacity(input.rowCount)
        var failureCount = 0
        var firstFailure: (row: Int, reason: String)?

        for row in 0..<input.rowCount {
            let evaluator = RowEvaluator(
                columns: input.columns,
                indices: indices,
                types: plan.types,
                row: row
            )
            switch evaluator.evaluate(plan.root) {
            case .value(let value):
                values.append(value)
            case .null:
                values.append(nil)
            case .failure(let failure):
                failureCount += 1
                if firstFailure == nil {
                    firstFailure = (row: row, reason: failure.reason)
                }
                values.append(nil)
            }
        }

        let spec = ColumnSpec(
            name: plan.name,
            type: plan.outputType,
            originalName: plan.name,
            nullable: true
        )
        let output = ExecutionTable(
            columns: input.columns + [ExecutionColumn(spec: spec, values: values)],
            rowCount: input.rowCount
        )

        var diagnostics: [ExecutionDiagnostic] = []
        if failureCount > 0 {
            var message = "\(failureCount) row(s) could not be evaluated and were set to NULL"
            if let firstFailure {
                message += " (first: \(firstFailure.reason) at row \(firstFailure.row + 1))"
            }
            message += "."
            diagnostics.append(ExecutionDiagnostic(
                id: "\(nodeID.uuidString)/"
                    + ExecutionDiagnostic.defaultIdentifier(
                        code: "calculatedField.evaluationFailures",
                        column: plan.name
                    ),
                severity: .warning,
                code: "calculatedField.evaluationFailures",
                message: message,
                column: plan.name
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
                rowsAdded: nil,
                valuesChanged: nil,
                conversionFailures: 0,
                duplicateRowsRemoved: nil
            ),
            diagnostics: diagnostics,
            joinDiagnostics: nil
        )
    }
}

// MARK: - Row evaluator

/// Evaluates one immutable row. No state is carried between rows (D10).
private struct RowEvaluator {
    let columns: [ExecutionColumn]
    let indices: [String: Int]
    let types: [Expression: ColumnType]
    let row: Int

    // MARK: Tree

    /// Evaluates a node and normalises its storage type to the static type.
    /// A decimal-typed branch (`IF`/`COALESCE`) may yield an integer literal at
    /// runtime; storing the integer in a decimal column would silently drop it.
    func evaluate(_ expression: Expression) -> CalculatedFieldExecutor.Evaluation {
        let evaluation = rawEvaluate(expression)
        if case .value(.integer(let number)) = evaluation,
           types[expression] == .decimal {
            return .value(.decimal(Double(number)))
        }
        return evaluation
    }

    private func rawEvaluate(_ expression: Expression) -> CalculatedFieldExecutor.Evaluation {
        switch expression {
        case .literal(let literal):
            switch literal {
            case .integer(let value): return .value(.integer(value))
            case .decimal(let value): return .value(.decimal(value))
            case .string(let value): return .value(.string(value))
            case .boolean(let value): return .value(.boolean(value))
            case .null: return .null
            }

        case .column(let name):
            guard let index = indices[name], columns.indices.contains(index) else {
                return .failure(.unavailableColumn(name))
            }
            guard let value = columns[index].values[row] else { return .null }
            return .value(value)

        case .unary(let op, let operand):
            let value = evaluate(operand)
            switch value {
            case .failure, .null: return value
            case .value(let typed): return applyUnary(op, to: typed)
            }

        case .binary(let op, let left, let right):
            let leftValue = evaluate(left)
            if case .failure = leftValue { return leftValue }
            if case .null = leftValue { return .null }
            let rightValue = evaluate(right)
            if case .failure = rightValue { return rightValue }
            if case .null = rightValue { return .null }
            guard case .value(let lhs) = leftValue, case .value(let rhs) = rightValue else {
                return .null
            }
            return applyBinary(op, lhs, rhs)

        case .isNull(let operand, let negated):
            let value = evaluate(operand)
            switch value {
            case .failure: return value
            case .null: return .value(.boolean(!negated))
            case .value: return .value(.boolean(negated))
            }

        case .function(let function, let arguments):
            return applyFunction(function, arguments: arguments)
        }
    }

    // MARK: Unary

    private func applyUnary(
        _ op: ExpressionUnaryOperator,
        to value: TypedValue
    ) -> CalculatedFieldExecutor.Evaluation {
        switch op {
        case .minus:
            switch value {
            case .integer(let number):
                let result = 0.subtractingReportingOverflow(number)
                return result.overflow
                    ? .failure(.integerOverflow)
                    : .value(.integer(result.partialValue))
            case .decimal(let number):
                let result = -number
                return result.isFinite ? .value(.decimal(result)) : .failure(.nonFiniteResult)
            default:
                return .failure(.typeMismatch)
            }
        case .not:
            guard case .boolean(let flag) = value else { return .failure(.typeMismatch) }
            return .value(.boolean(!flag))
        }
    }

    // MARK: Binary

    private func applyBinary(
        _ op: ExpressionBinaryOperator,
        _ lhs: TypedValue,
        _ rhs: TypedValue
    ) -> CalculatedFieldExecutor.Evaluation {
        switch op {
        case .add, .subtract, .multiply:
            return arithmetic(op, lhs, rhs)
        case .divide:
            return division(lhs, rhs)
        case .concat:
            guard case .string(let left) = lhs, case .string(let right) = rhs else {
                return .failure(.typeMismatch)
            }
            return .value(.string(left + right))
        case .equal, .notEqual, .less, .lessEqual, .greater, .greaterEqual:
            return comparison(op, lhs, rhs)
        case .and, .or:
            guard case .boolean(let left) = lhs, case .boolean(let right) = rhs else {
                return .failure(.typeMismatch)
            }
            switch op {
            case .and: return .value(.boolean(left && right))
            default: return .value(.boolean(left || right))
            }
        }
    }

    private func arithmetic(
        _ op: ExpressionBinaryOperator,
        _ lhs: TypedValue,
        _ rhs: TypedValue
    ) -> CalculatedFieldExecutor.Evaluation {
        if case .integer(let left) = lhs, case .integer(let right) = rhs {
            // Integer stays integer; overflow is a hard per-row failure (D5/D7),
            // never a wraparound.
            let result: (partialValue: Int, overflow: Bool)
            switch op {
            case .add: result = left.addingReportingOverflow(right)
            case .subtract: result = left.subtractingReportingOverflow(right)
            default: result = left.multipliedReportingOverflow(by: right)
            }
            return result.overflow
                ? .failure(.integerOverflow)
                : .value(.integer(result.partialValue))
        }

        guard let left = decimalValue(lhs), let right = decimalValue(rhs) else {
            return .failure(.typeMismatch)
        }
        let result: Double
        switch op {
        case .add: result = left + right
        case .subtract: result = left - right
        default: result = left * right
        }
        return result.isFinite ? .value(.decimal(result)) : .failure(.nonFiniteResult)
    }

    private func division(
        _ lhs: TypedValue,
        _ rhs: TypedValue
    ) -> CalculatedFieldExecutor.Evaluation {
        guard let left = decimalValue(lhs), let right = decimalValue(rhs) else {
            return .failure(.typeMismatch)
        }
        guard right != 0 else { return .failure(.divisionByZero) }
        let result = left / right
        return result.isFinite ? .value(.decimal(result)) : .failure(.nonFiniteResult)
    }

    private func comparison(
        _ op: ExpressionBinaryOperator,
        _ lhs: TypedValue,
        _ rhs: TypedValue
    ) -> CalculatedFieldExecutor.Evaluation {
        if op == .equal || op == .notEqual {
            let equal = areEqual(lhs, rhs)
            return .value(.boolean(op == .equal ? equal : !equal))
        }
        guard let ordering = ordering(lhs, rhs) else { return .failure(.typeMismatch) }
        switch op {
        case .less: return .value(.boolean(ordering < 0))
        case .lessEqual: return .value(.boolean(ordering <= 0))
        case .greater: return .value(.boolean(ordering > 0))
        default: return .value(.boolean(ordering >= 0))
        }
    }

    private func areEqual(_ lhs: TypedValue, _ rhs: TypedValue) -> Bool {
        ordering(lhs, rhs) == 0
    }

    /// -1 / 0 / 1 for comparable values, nil for mismatched storage.
    private func ordering(_ lhs: TypedValue, _ rhs: TypedValue) -> Int? {
        switch (lhs, rhs) {
        case (.integer(let left), .integer(let right)):
            return left == right ? 0 : (left < right ? -1 : 1)
        case (.decimal(let left), .decimal(let right)):
            return left == right ? 0 : (left < right ? -1 : 1)
        case (.integer(let left), .decimal(let right)):
            let converted = Double(left)
            return converted == right ? 0 : (converted < right ? -1 : 1)
        case (.decimal(let left), .integer(let right)):
            let converted = Double(right)
            return left == converted ? 0 : (left < converted ? -1 : 1)
        case (.string(let left), .string(let right)):
            return left == right ? 0 : (left < right ? -1 : 1)
        case (.boolean(let left), .boolean(let right)):
            return left == right ? 0 : (left ? 1 : -1)
        case (.date(let left), .date(let right)):
            return left == right ? 0 : (left < right ? -1 : 1)
        default:
            return nil
        }
    }

    // MARK: Functions

    private func applyFunction(
        _ function: ExpressionFunction,
        arguments: [Expression]
    ) -> CalculatedFieldExecutor.Evaluation {
        switch function {
        case .if:
            guard arguments.count == 3 else { return .failure(.typeMismatch) }
            let condition = evaluate(arguments[0])
            switch condition {
            case .failure: return condition
            case .null: return .null
            case .value(let value):
                guard case .boolean(let flag) = value else { return .failure(.typeMismatch) }
                return evaluate(flag ? arguments[1] : arguments[2])
            }

        case .coalesce:
            for argument in arguments {
                let value = evaluate(argument)
                switch value {
                case .failure: return value
                case .null: continue
                case .value: return value
                }
            }
            return .null

        case .round:
            guard arguments.count == 2 else { return .failure(.typeMismatch) }
            let numberValue = evaluate(arguments[0])
            if case .failure = numberValue { return numberValue }
            let digitsValue = evaluate(arguments[1])
            if case .failure = digitsValue { return digitsValue }
            if case .null = numberValue { return .null }
            if case .null = digitsValue { return .null }
            guard case .value(let number) = numberValue,
                  case .value(.integer(let digits)) = digitsValue,
                  let numeric = decimalValue(number)
            else { return .failure(.typeMismatch) }

            let factor = pow(10.0, Double(digits))
            guard factor.isFinite, factor != 0 else { return .failure(.nonFiniteResult) }
            let scaled = numeric * factor
            guard scaled.isFinite else { return .failure(.nonFiniteResult) }
            let result = scaled.rounded() / factor
            return result.isFinite ? .value(.decimal(result)) : .failure(.nonFiniteResult)

        case .abs:
            guard arguments.count == 1 else { return .failure(.typeMismatch) }
            let value = evaluate(arguments[0])
            switch value {
            case .failure, .null: return value
            case .value(.integer(let number)):
                guard number != Int.min else { return .failure(.integerOverflow) }
                return .value(.integer(number < 0 ? -number : number))
            case .value(.decimal(let number)):
                return .value(.decimal(abs(number)))
            case .value: return .failure(.typeMismatch)
            }

        case .lower, .upper, .trim:
            guard arguments.count == 1 else { return .failure(.typeMismatch) }
            let value = evaluate(arguments[0])
            switch value {
            case .failure, .null: return value
            case .value(.string(let text)):
                switch function {
                case .lower: return .value(.string(text.lowercased()))
                case .upper: return .value(.string(text.uppercased()))
                default: return .value(.string(text.trimmingCharacters(in: .whitespacesAndNewlines)))
                }
            case .value: return .failure(.typeMismatch)
            }

        case .length:
            guard arguments.count == 1 else { return .failure(.typeMismatch) }
            let value = evaluate(arguments[0])
            switch value {
            case .failure, .null: return value
            case .value(.string(let text)): return .value(.integer(text.count))
            case .value: return .failure(.typeMismatch)
            }
        }
    }

    // MARK: Helpers

    private func decimalValue(_ value: TypedValue) -> Double? {
        switch value {
        case .integer(let number): return Double(number)
        case .decimal(let number): return number
        default: return nil
        }
    }
}
