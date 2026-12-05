// DataPrep Studio — Domain: expression type checker (P6, TASK-P6-011).
// DEC-BRIEF-26 (RATIFIED 2026-12-06), D5/D6:
//
//   - Types are inferred statically from the input schema and the literals.
//   - There are no implicit string↔number conversions and no date arithmetic.
//   - `/` always yields decimal; integer `/` is not a separate mode.
//   - `+ - *` stay integer when both operands are integers (runtime overflow is
//     a per-row failure, not a type error); a decimal operand widens the result.
//   - Comparisons need the same type, except integer/decimal may mix.
//   - `AND/OR/NOT` need booleans. NULL propagates statically: an untyped NULL
//     literal is accepted wherever a value is expected, but the final
//     expression must resolve to a concrete type.
//
// The checker never evaluates anything and never touches a DataFrame.

import Foundation

public enum ExpressionTypeChecker {

    /// Concrete output type of `expression` against `inputSchema`.
    /// Throws when a column is missing or the types do not line up, and also
    /// when the expression is NULL-only (no value type can be persisted).
    public static func type(
        of expression: Expression,
        inputSchema: [ColumnSpec]
    ) throws -> ColumnType {
        let columns = columnMap(inputSchema)
        guard let type = try checkedType(expression, columns: columns) else {
            throw ExpressionTypeError.invalid(
                "This expression has no value type because every value is NULL; "
                    + "add a typed value or COALESCE with a fallback."
            )
        }
        return type
    }

    /// Same as `type(of:inputSchema:)` but returns nil for a NULL-only
    /// expression (used by tests and by nested unifications).
    public static func checkedType(
        of expression: Expression,
        inputSchema: [ColumnSpec]
    ) throws -> ColumnType? {
        try checkedType(expression, columns: columnMap(inputSchema))
    }

    /// Static type of every typed subexpression, keyed by the structural AST.
    ///
    /// The executor uses this to normalise numeric branches: a decimal-typed
    /// `IF`/`COALESCE` may select an integer literal at runtime, and the value
    /// must be stored as a decimal (otherwise the column would silently become
    /// NULL). Untyped NULL literals are absent from the map.
    public static func annotatedTypes(
        of expression: Expression,
        inputSchema: [ColumnSpec]
    ) throws -> [Expression: ColumnType] {
        var result: [Expression: ColumnType] = [:]
        try collectTypes(expression, columns: columnMap(inputSchema), into: &result)
        return result
    }

    // MARK: - Core

    private static func collectTypes(
        _ expression: Expression,
        columns: [String: ColumnSpec],
        into result: inout [Expression: ColumnType]
    ) throws {
        if let type = try checkedType(expression, columns: columns) {
            result[expression] = type
        }
        switch expression {
        case .literal, .column:
            break
        case .unary(_, let operand):
            try collectTypes(operand, columns: columns, into: &result)
        case .binary(_, let left, let right):
            try collectTypes(left, columns: columns, into: &result)
            try collectTypes(right, columns: columns, into: &result)
        case .isNull(let operand, _):
            try collectTypes(operand, columns: columns, into: &result)
        case .function(_, let arguments):
            for argument in arguments {
                try collectTypes(argument, columns: columns, into: &result)
            }
        }
    }

    private static func checkedType(
        _ expression: Expression,
        columns: [String: ColumnSpec]
    ) throws -> ColumnType? {
        switch expression {
        case .literal(let literal):
            switch literal {
            case .integer: return .integer
            case .decimal: return .decimal
            case .string: return .string
            case .boolean: return .boolean
            case .null: return nil
            }

        case .column(let name):
            guard let spec = columns[name] else {
                throw ExpressionTypeError.columnNotFound(name)
            }
            return spec.type

        case .unary(let op, let operand):
            let operandType = try checkedType(operand, columns: columns)
            switch op {
            case .minus:
                guard let operandType else { return nil }
                guard isNumeric(operandType) else {
                    throw ExpressionTypeError.invalid(
                        "'-' needs a number; the operand is \(operandType.rawValue)."
                    )
                }
                return operandType
            case .not:
                guard let operandType else { return nil }
                guard operandType == .boolean else {
                    throw ExpressionTypeError.invalid(
                        "NOT needs a true/false value; the operand is \(operandType.rawValue)."
                    )
                }
                return .boolean
            }

        case .binary(let op, let left, let right):
            let leftType = try checkedType(left, columns: columns)
            let rightType = try checkedType(right, columns: columns)

            switch op {
            case .add, .subtract, .multiply:
                return try numericResult(leftType, rightType, operator: op)
            case .divide:
                let numeric = try numericResult(leftType, rightType, operator: op)
                return numeric == nil ? nil : .decimal
            case .concat:
                return try textResult(leftType, rightType, operator: op)
            case .equal, .notEqual, .less, .lessEqual, .greater, .greaterEqual:
                return try comparisonResult(leftType, rightType, operator: op)
            case .and, .or:
                return try booleanResult(leftType, rightType, operator: op)
            }

        case .isNull(let operand, _):
            // The only operator that observes NULL; every type is allowed.
            _ = try checkedType(operand, columns: columns)
            return .boolean

        case .function(let function, let arguments):
            return try functionResult(function, arguments: arguments, columns: columns)
        }
    }

    // MARK: - Operator rules

    private static func numericResult(
        _ left: ColumnType?,
        _ right: ColumnType?,
        operator op: ExpressionBinaryOperator
    ) throws -> ColumnType? {
        let operands = [left, right].compactMap { $0 }
        if let invalid = operands.first(where: { !isNumeric($0) }) {
            throw ExpressionTypeError.invalid(
                "'\(op.displayName)' needs number operands; "
                    + "\(invalid.rawValue) is not a number."
            )
        }
        guard !operands.isEmpty else { return nil }
        if operands.contains(.decimal) { return .decimal }
        return .integer
    }

    private static func textResult(
        _ left: ColumnType?,
        _ right: ColumnType?,
        operator op: ExpressionBinaryOperator
    ) throws -> ColumnType? {
        let operands = [left, right].compactMap { $0 }
        if let invalid = operands.first(where: { $0 != .string }) {
            throw ExpressionTypeError.invalid(
                "'\(op.displayName)' needs text on both sides; "
                    + "\(invalid.rawValue) is not text. Convert the column first."
            )
        }
        return operands.isEmpty ? nil : .string
    }

    private static func booleanResult(
        _ left: ColumnType?,
        _ right: ColumnType?,
        operator op: ExpressionBinaryOperator
    ) throws -> ColumnType? {
        for operand in [left, right].compactMap({ $0 }) where operand != .boolean {
            throw ExpressionTypeError.invalid(
                "\(op.displayName) needs true/false values; "
                    + "\(operand.rawValue) is not a boolean."
            )
        }
        return .boolean
    }

    private static func comparisonResult(
        _ left: ColumnType?,
        _ right: ColumnType?,
        operator op: ExpressionBinaryOperator
    ) throws -> ColumnType? {
        guard let left, let right else {
            throw ExpressionTypeError.invalid(
                "Use IS NULL or IS NOT NULL to test for NULL; "
                    + "\(op.displayName) NULL is not supported."
            )
        }
        if left == right { return .boolean }
        if isNumeric(left), isNumeric(right) { return .boolean }
        throw ExpressionTypeError.invalid(
            "Cannot compare \(left.rawValue) with \(right.rawValue). "
                + "Convert one side first."
        )
    }

    // MARK: - Functions

    private static func functionResult(
        _ function: ExpressionFunction,
        arguments: [Expression],
        columns: [String: ColumnSpec]
    ) throws -> ColumnType? {
        switch function {
        case .if:
            try requireArgumentCount(function, arguments: arguments, expected: 3)
            let conditionType = try checkedType(arguments[0], columns: columns)
            if let conditionType, conditionType != .boolean {
                throw ExpressionTypeError.invalid(
                    "IF needs a true/false condition; it is \(conditionType.rawValue)."
                )
            }
            let thenType = try checkedType(arguments[1], columns: columns)
            let elseType = try checkedType(arguments[2], columns: columns)
            return try unify(thenType, elseType, context: "IF branches")

        case .coalesce:
            guard !arguments.isEmpty else {
                throw ExpressionTypeError.invalid(
                    "COALESCE expects at least 1 argument; found 0."
                )
            }
            var result: ColumnType?
            for argument in arguments {
                let type = try checkedType(argument, columns: columns)
                guard let type else { continue }
                result = try unify(result, type, context: "COALESCE arguments")
            }
            return result

        case .round:
            try requireArgumentCount(function, arguments: arguments, expected: 2)
            let numberType = try checkedType(arguments[0], columns: columns)
            if let numberType, !isNumeric(numberType) {
                throw ExpressionTypeError.invalid(
                    "ROUND needs a number as its first argument; it is \(numberType.rawValue)."
                )
            }
            let digitsType = try checkedType(arguments[1], columns: columns)
            if let digitsType, digitsType != .integer {
                throw ExpressionTypeError.invalid(
                    "ROUND needs an integer digit count; it is \(digitsType.rawValue)."
                )
            }
            guard numberType != nil || digitsType != nil else { return nil }
            return .decimal

        case .abs:
            try requireArgumentCount(function, arguments: arguments, expected: 1)
            let type = try checkedType(arguments[0], columns: columns)
            if let type, !isNumeric(type) {
                throw ExpressionTypeError.invalid(
                    "ABS needs a number; it is \(type.rawValue)."
                )
            }
            return type

        case .lower, .upper, .trim:
            try requireArgumentCount(function, arguments: arguments, expected: 1)
            let type = try checkedType(arguments[0], columns: columns)
            if let type, type != .string {
                throw ExpressionTypeError.invalid(
                    "\(function.displayName) needs text; it is \(type.rawValue)."
                )
            }
            return type == nil ? nil : .string

        case .length:
            try requireArgumentCount(function, arguments: arguments, expected: 1)
            let type = try checkedType(arguments[0], columns: columns)
            if let type, type != .string {
                throw ExpressionTypeError.invalid(
                    "LENGTH needs text; it is \(type.rawValue)."
                )
            }
            return type == nil ? nil : .integer
        }
    }

    private static func requireArgumentCount(
        _ function: ExpressionFunction,
        arguments: [Expression],
        expected: Int
    ) throws {
        guard arguments.count != expected else { return }
        throw ExpressionTypeError.invalid(
            "\(function.displayName) expects \(function.expectedArgumentDescription); "
                + "found \(arguments.count)."
        )
    }

    // MARK: - Unification

    /// Joins two branch/argument types. Integer and decimal may mix (decimal
    /// wins); every other pair must match exactly (D5). `nil` is an untyped NULL
    /// and defers to the other side.
    private static func unify(
        _ left: ColumnType?,
        _ right: ColumnType?,
        context: String
    ) throws -> ColumnType? {
        guard let left else { return right }
        guard let right else { return left }
        if left == right { return left }
        if isNumeric(left), isNumeric(right) { return .decimal }
        throw ExpressionTypeError.invalid(
            "\(context) must have the same type; "
                + "\(left.rawValue) and \(right.rawValue) cannot be mixed."
        )
    }

    // MARK: - Helpers

    private static func isNumeric(_ type: ColumnType) -> Bool {
        type == .integer || type == .decimal
    }

    private static func columnMap(_ schema: [ColumnSpec]) -> [String: ColumnSpec] {
        var map: [String: ColumnSpec] = [:]
        for spec in schema where map[spec.name] == nil {
            map[spec.name] = spec
        }
        return map
    }
}
