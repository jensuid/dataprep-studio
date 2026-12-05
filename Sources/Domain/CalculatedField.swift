// DataPrep Studio — Domain: calculated field plan (P6, TASK-P6-011).
// Spec references: DPS-SSD-001 Release 1.x ("Calculated fields with a
// deliberately small, documented expression language"), §4.4 (deterministic
// operations), §6.4 (type/NULL semantics), §8.1 (schema + backup).
//
// Contract source of truth: DEC-BRIEF-26 (RATIFIED owner 2026-12-06).
//   D1  one new column per node; the input table is otherwise unchanged.
//   D8  the result name is required and must be unique (case-sensitive).
//   D9  the expression is persisted as the original text (not an AST).
//   D10 4,096 characters, depth 64, one column per node.
//
// Static failures are hard errors before any row is touched: parse/type/column
// errors and an empty or colliding name. Per-row failures (division by zero,
// integer overflow, non-finite decimal) are handled by the executor as NULL +
// `calculatedField.evaluationFailures` (D7).

import Foundation

// MARK: - Errors

public enum CalculatedFieldError: Error, Equatable, Sendable {
    case emptyName
    case nameCollision(String)
    case emptyExpression
    case expressionTooLong(count: Int, maximum: Int)
    case syntax(ExpressionSyntaxError)
    case type(ExpressionTypeError)

    /// Short, user-facing sentence. The UI can show it verbatim.
    public var message: String {
        switch self {
        case .emptyName:
            return "Enter a name for the new column."
        case .nameCollision(let name):
            return "A column named '\(name)' already exists; choose another name."
        case .emptyExpression:
            return "Enter an expression."
        case .expressionTooLong(let count, let maximum):
            return "The expression is \(count) characters long; the maximum is \(maximum)."
        case .syntax(let error):
            return error.description
        case .type(let error):
            return error.message
        }
    }
}

// MARK: - Plan

/// Fully validated calculated-field configuration against a concrete schema.
///
/// The plan owns the parsed AST, the inferred output type and the output
/// column spec. `expression` is the original text that gets persisted.
public struct CalculatedFieldPlan: Hashable, Sendable {
    /// Trimmed output column name (D8).
    public let name: String
    /// Original expression text as authored (D9).
    public let expression: String
    public let root: Expression
    public let outputType: ColumnType
    /// Static type of every typed subexpression (numeric branch normalisation).
    public let types: [Expression: ColumnType]

    // MARK: Limits (D10)

    public static var maximumExpressionLength: Int { ExpressionLimits.maximumLength }
    public static var maximumDepth: Int { ExpressionLimits.maximumDepth }

    public init(
        name: String,
        expression: String,
        root: Expression,
        outputType: ColumnType,
        types: [Expression: ColumnType]
    ) {
        self.name = name
        self.expression = expression
        self.root = root
        self.outputType = outputType
        self.types = types
    }

    // MARK: - Construction

    /// Schema-independent validation shared by the execution engine's
    /// `configurationError` and the future inspector. Checks the name, the
    /// length limit and the syntax; type/column checks need a schema.
    public static func structuralError(name: String, expression: String) -> CalculatedFieldError? {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedName.isEmpty { return .emptyName }

        if expression.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .emptyExpression
        }
        if expression.count > maximumExpressionLength {
            return .expressionTooLong(count: expression.count, maximum: maximumExpressionLength)
        }
        do {
            _ = try ExpressionParser.parse(expression)
        } catch let error as ExpressionSyntaxError {
            return .syntax(error)
        } catch {
            return .syntax(ExpressionSyntaxError("\(error)", position: 0))
        }
        return nil
    }

    /// Validates name + expression against `inputSchema` and infers the
    /// output type. Every failure is a hard error (never a silent fallback).
    public static func make(
        name: String,
        expression: String,
        inputSchema: [ColumnSpec]
    ) throws -> CalculatedFieldPlan {
        if let error = structuralError(name: name, expression: expression) {
            throw error
        }

        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if inputSchema.contains(where: { $0.name == trimmedName }) {
            throw CalculatedFieldError.nameCollision(trimmedName)
        }

        let root: Expression
        do {
            root = try ExpressionParser.parse(expression)
        } catch let error as ExpressionSyntaxError {
            throw CalculatedFieldError.syntax(error)
        } catch {
            throw CalculatedFieldError.syntax(ExpressionSyntaxError("\(error)", position: 0))
        }

        let outputType: ColumnType
        let types: [Expression: ColumnType]
        do {
            outputType = try ExpressionTypeChecker.type(of: root, inputSchema: inputSchema)
            types = try ExpressionTypeChecker.annotatedTypes(of: root, inputSchema: inputSchema)
        } catch let error as ExpressionTypeError {
            throw CalculatedFieldError.type(error)
        } catch {
            throw CalculatedFieldError.type(.invalid("\(error)"))
        }

        return CalculatedFieldPlan(
            name: trimmedName,
            expression: expression,
            root: root,
            outputType: outputType,
            types: types
        )
    }

    // MARK: - Output

    /// The input schema plus the one derived column (appended, nullable).
    public func schema(inputSchema: [ColumnSpec]) -> [ColumnSpec] {
        inputSchema + [
            ColumnSpec(name: name, type: outputType, originalName: name, nullable: true)
        ]
    }
}
