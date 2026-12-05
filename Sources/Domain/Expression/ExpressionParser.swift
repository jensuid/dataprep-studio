// DataPrep Studio — Domain: expression parser (P6, TASK-P6-011).
// DEC-BRIEF-26 (RATIFIED 2026-12-06), grammar §2:
//
//   expression     := orExpr
//   orExpr         := andExpr (OR andExpr)*
//   andExpr        := notExpr (AND notExpr)*
//   notExpr        := NOT notExpr | comparison
//   comparison     := additive (( '=' | '<>' | '<' | '<=' | '>' | '>=' ) additive)?
//                   | additive IS [NOT] NULL
//   additive       := multiplicative (( '+' | '-' | '&' ) multiplicative)*
//   multiplicative := unary (( '*' | '/' ) unary)*
//   unary          := '-' unary | primary
//   primary        := INTEGER | DECIMAL | STRING | TRUE | FALSE | NULL
//                   | '[' columnName ']' | function '(' [expression (',' expression)*] ')'
//                   | '(' expression ')'
//
// Comparisons cannot be chained (`a = b = c` is a hard error): the grammar
// allows at most one comparison, and two predicates must be combined with AND.
// Depth is bounded by ExpressionLimits.maximumDepth (D10). Errors carry the
// 0-based character offset of the offending token (D7).

import Foundation

enum ExpressionParser {

    static func parse(
        _ source: String,
        maximumDepth: Int = ExpressionLimits.maximumDepth
    ) throws -> Expression {
        let tokens = try ExpressionTokenizer.tokenize(source)
        var parser = Parser(tokens: tokens, maximumDepth: maximumDepth)
        return try parser.parse()
    }
}

// MARK: - Parser

private struct Parser {
    let tokens: [ExpressionToken]
    let maximumDepth: Int

    private var index = 0
    private var depth = 0

    init(tokens: [ExpressionToken], maximumDepth: Int) {
        self.tokens = tokens
        self.maximumDepth = maximumDepth
    }

    // MARK: Entry

    mutating func parse() throws -> Expression {
        let expression = try parseOr()
        guard case .end = current.kind else {
            throw ExpressionSyntaxError(
                "Unexpected \(current.description) after the expression",
                position: current.position
            )
        }
        return expression
    }

    // MARK: Grammar levels

    private mutating func parseOr() throws -> Expression {
        var expression = try parseAnd()
        while case .keyword(.or) = current.kind {
            _ = advance()
            let right = try parseAnd()
            expression = .binary(.or, expression, right)
        }
        return expression
    }

    private mutating func parseAnd() throws -> Expression {
        var expression = try parseNot()
        while case .keyword(.and) = current.kind {
            _ = advance()
            let right = try parseNot()
            expression = .binary(.and, expression, right)
        }
        return expression
    }

    private mutating func parseNot() throws -> Expression {
        if case .keyword(.not) = current.kind {
            let token = advance()
            try enter(token.position)
            defer { leave() }
            return .unary(.not, try parseNot())
        }
        return try parseComparison()
    }

    private mutating func parseComparison() throws -> Expression {
        let left = try parseAdditive()

        if case .keyword(.isKeyword) = current.kind {
            _ = advance()
            var negated = false
            if case .keyword(.not) = current.kind {
                negated = true
                _ = advance()
            }
            guard case .keyword(.null) = current.kind else {
                throw ExpressionSyntaxError(
                    "Expected NULL after IS, found \(current.description)",
                    position: current.position
                )
            }
            _ = advance()
            if let _ = ExpressionBinaryOperator.comparison(current.kind) {
                throw ExpressionSyntaxError(
                    "Comparisons cannot be chained; combine them with AND",
                    position: current.position
                )
            }
            return .isNull(left, negated: negated)
        }

        if let op = ExpressionBinaryOperator.comparison(current.kind) {
            _ = advance()
            let right = try parseAdditive()
            if let _ = ExpressionBinaryOperator.comparison(current.kind) {
                throw ExpressionSyntaxError(
                    "Comparisons cannot be chained; combine them with AND",
                    position: current.position
                )
            }
            return .binary(op, left, right)
        }

        return left
    }

    private mutating func parseAdditive() throws -> Expression {
        var expression = try parseMultiplicative()
        while true {
            let op: ExpressionBinaryOperator
            switch current.kind {
            case .plus: op = .add
            case .minus: op = .subtract
            case .ampersand: op = .concat
            default: return expression
            }
            _ = advance()
            let right = try parseMultiplicative()
            expression = .binary(op, expression, right)
        }
    }

    private mutating func parseMultiplicative() throws -> Expression {
        var expression = try parseUnary()
        while true {
            let op: ExpressionBinaryOperator
            switch current.kind {
            case .star: op = .multiply
            case .slash: op = .divide
            default: return expression
            }
            _ = advance()
            let right = try parseUnary()
            expression = .binary(op, expression, right)
        }
    }

    private mutating func parseUnary() throws -> Expression {
        if case .minus = current.kind {
            let token = advance()
            try enter(token.position)
            defer { leave() }
            return .unary(.minus, try parseUnary())
        }
        return try parsePrimary()
    }

    private mutating func parsePrimary() throws -> Expression {
        let token = current

        switch token.kind {
        case .integer(let value):
            _ = advance()
            return .literal(.integer(value))

        case .decimal(let value):
            _ = advance()
            return .literal(.decimal(value))

        case .string(let value):
            _ = advance()
            return .literal(.string(value))

        case .keyword(.true):
            _ = advance()
            return .literal(.boolean(true))

        case .keyword(.false):
            _ = advance()
            return .literal(.boolean(false))

        case .keyword(.null):
            _ = advance()
            return .literal(.null)

        case .column(let name):
            _ = advance()
            return .column(name)

        case .identifier(let name):
            _ = advance()
            guard let function = ExpressionFunction(name: name) else {
                throw ExpressionSyntaxError(
                    "Unknown name '\(name)'. Write a column as [Column] and use a "
                        + "supported function: \(ExpressionFunction.supportedList)",
                    position: token.position
                )
            }
            guard case .leftParen = current.kind else {
                throw ExpressionSyntaxError(
                    "\(function.displayName) needs parentheses, for example "
                        + "\(function.signature)",
                    position: current.position
                )
            }
            _ = advance()
            try enter(token.position)
            defer { leave() }
            var arguments: [Expression] = []
            if case .rightParen = current.kind {
                _ = advance()
                return .function(function, arguments)
            }
            while true {
                arguments.append(try parseOr())
                if case .comma = current.kind {
                    _ = advance()
                    continue
                }
                break
            }
            guard case .rightParen = current.kind else {
                throw ExpressionSyntaxError(
                    "Expected ')' after \(function.displayName) arguments, "
                        + "found \(current.description)",
                    position: current.position
                )
            }
            _ = advance()
            return .function(function, arguments)

        case .leftParen:
            _ = advance()
            try enter(token.position)
            defer { leave() }
            let expression = try parseOr()
            guard case .rightParen = current.kind else {
                throw ExpressionSyntaxError(
                    "Expected ')', found \(current.description)",
                    position: current.position
                )
            }
            _ = advance()
            return expression

        default:
            throw ExpressionSyntaxError(
                "Expected a value, found \(token.description)",
                position: token.position
            )
        }
    }

    // MARK: Helpers

    private var current: ExpressionToken {
        tokens[min(index, tokens.count - 1)]
    }

    @discardableResult
    private mutating func advance() -> ExpressionToken {
        let token = current
        if case .end = token.kind {
            return token
        }
        index += 1
        return token
    }

    /// Counts syntactic nesting (parentheses, function calls, unary operators).
    private mutating func enter(_ position: Int) throws {
        depth += 1
        guard depth <= maximumDepth else {
            throw ExpressionSyntaxError(
                "Expression is nested deeper than \(maximumDepth) levels",
                position: position
            )
        }
    }

    private mutating func leave() {
        depth = max(0, depth - 1)
    }
}
