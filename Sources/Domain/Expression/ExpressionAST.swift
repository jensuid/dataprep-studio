// DataPrep Studio — Domain: expression AST (P6, TASK-P6-011).
// Spec references: DPS-SSD-001 §4.4 (deterministic operations), §6.4 (types /
// NULL), Release 1.x "deliberately small, documented expression language".
//
// Contract source of truth: DEC-BRIEF-26 (RATIFIED owner 2026-12-06).
// Pure value types only — no DataFrame, no execution, no file I/O. The parser
// (ExpressionParser) and type checker (ExpressionTypeChecker) live in this
// directory so the language is testable without the execution engine.

import Foundation

// MARK: - Policy limits (DEC-BRIEF-26 D10)

/// Hard limits of the expression language. Constants, not user settings.
public enum ExpressionLimits {
    /// Maximum characters in one expression (D10).
    public static let maximumLength = 4_096
    /// Maximum syntactic nesting depth (parentheses, function calls, unary
    /// operators). Prevents stack exhaustion on hostile input (D10).
    public static let maximumDepth = 64
    /// One new column per calculated-field node (D1/D10).
    public static let columnsPerNode = 1
}

// MARK: - Literals

/// Value literal as written in the expression (D4).
///
/// `null` is a distinct, untyped literal: it propagates through every operator
/// (strict NULL propagation, D6) and only `IS NULL`/`COALESCE`/`IF` inspect it.
/// Integer literals that do not fit `Int` and decimals that are not finite are
/// rejected by the parser (hard error, never a silent wrap).
public enum ExpressionLiteral: Hashable, Sendable {
    case integer(Int)
    case decimal(Double)
    case string(String)
    case boolean(Bool)
    case null
}

// MARK: - Operators

public enum ExpressionUnaryOperator: Hashable, Sendable {
    case minus
    case not

    public var displayName: String {
        switch self {
        case .minus: return "-"
        case .not: return "NOT"
        }
    }
}

public enum ExpressionBinaryOperator: Hashable, Sendable {
    case add, subtract, multiply, divide, concat
    case equal, notEqual, less, lessEqual, greater, greaterEqual
    case and, or

    /// `true` for `= <> < <= > >=` (used by the parser to reject chaining).
    public var isComparison: Bool {
        switch self {
        case .equal, .notEqual, .less, .lessEqual, .greater, .greaterEqual:
            return true
        case .add, .subtract, .multiply, .divide, .concat, .and, .or:
            return false
        }
    }

    public var displayName: String {
        switch self {
        case .add: return "+"
        case .subtract: return "-"
        case .multiply: return "*"
        case .divide: return "/"
        case .concat: return "&"
        case .equal: return "="
        case .notEqual: return "<>"
        case .less: return "<"
        case .lessEqual: return "<="
        case .greater: return ">"
        case .greaterEqual: return ">="
        case .and: return "AND"
        case .or: return "OR"
        }
    }

    static func comparison(_ token: ExpressionTokenKind) -> ExpressionBinaryOperator? {
        switch token {
        case .equal: return .equal
        case .notEqual: return .notEqual
        case .less: return .less
        case .lessEqual: return .lessEqual
        case .greater: return .greater
        case .greaterEqual: return .greaterEqual
        default: return nil
        }
    }
}

// MARK: - Functions (the complete v1 set, D2)

/// The eight supported functions. There is deliberately no extension point:
/// adding a function is a language change, not a plugin.
public enum ExpressionFunction: String, CaseIterable, Hashable, Sendable {
    case `if` = "IF"
    case coalesce = "COALESCE"
    case round = "ROUND"
    case abs = "ABS"
    case lower = "LOWER"
    case upper = "UPPER"
    case trim = "TRIM"
    case length = "LENGTH"

    /// Case-insensitive lookup used by the parser.
    public init?(name: String) {
        guard let match = Self.allCases.first(where: {
            $0.rawValue.caseInsensitiveCompare(name) == .orderedSame
        }) else { return nil }
        self = match
    }

    public var displayName: String { rawValue }

    /// Short signature used in error messages.
    public var signature: String {
        switch self {
        case .if: return "IF(condition, then, else)"
        case .coalesce: return "COALESCE(value, fallback, …)"
        case .round: return "ROUND(number, digits)"
        case .abs: return "ABS(number)"
        case .lower: return "LOWER(text)"
        case .upper: return "UPPER(text)"
        case .trim: return "TRIM(text)"
        case .length: return "LENGTH(text)"
        }
    }

    public var expectedArgumentDescription: String {
        switch self {
        case .coalesce: return "at least 1 argument"
        case .if: return "3 arguments"
        case .round: return "2 arguments"
        default: return "1 argument"
        }
    }

    public static let supportedList = Self.allCases.map(\.rawValue).joined(separator: ", ")
}

// MARK: - Expression tree

/// Immutable expression tree. `delimited` is the only container; evaluation is
/// row-wise and deterministic (DEC-BRIEF-26 D10).
public indirect enum Expression: Hashable, Sendable {
    case literal(ExpressionLiteral)
    case column(String)
    case unary(ExpressionUnaryOperator, Expression)
    case binary(ExpressionBinaryOperator, Expression, Expression)
    /// `operand IS [NOT] NULL`. Kept as its own node because it is the only
    /// operator that observes NULL instead of propagating it (D6).
    case isNull(Expression, negated: Bool)
    case function(ExpressionFunction, [Expression])
}

// MARK: - Syntax error

/// Parse/tokenize failure with a 0-based character offset (D7: hard error with
/// the position so the UI can point at the offending character).
public struct ExpressionSyntaxError: Error, Equatable, Sendable {
    public let message: String
    public let position: Int

    public init(_ message: String, position: Int) {
        self.message = message
        self.position = position
    }

    /// User-facing one-liner with the position.
    public var description: String {
        "\(message) at character \(position)"
    }
}

// MARK: - Type error

/// Static type/column failure. Column-not-found is separate so the execution
/// engine can keep its own `columnNotFound` shape.
public enum ExpressionTypeError: Error, Equatable, Sendable {
    case columnNotFound(String)
    case invalid(String)

    public var message: String {
        switch self {
        case .columnNotFound(let column):
            return "Column not found: \(column)"
        case .invalid(let message):
            return message
        }
    }
}
