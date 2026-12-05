// DataPrep Studio — DomainTests (P6): TASK-P6-011 expression parser.
// Spec references: DPS-SSD-001 Release 1.x (calculated fields); contract:
// docs/phase-6/dec-brief-26-expression-language.md §2 grammar + D4/D7/D10.
//
// Oracles are hand-written ASTs, not parser output. Error tests assert both the
// message and the 0-based character position (D7).

import XCTest
@testable import Domain

final class ExpressionParserTests: XCTestCase {

    private func parse(_ text: String) throws -> Expression {
        try ExpressionParser.parse(text)
    }

    private func syntaxError(
        _ text: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> ExpressionSyntaxError? {
        do {
            _ = try parse(text)
            XCTFail("Expected a syntax error for \(text)", file: file, line: line)
            return nil
        } catch let error as ExpressionSyntaxError {
            return error
        } catch {
            XCTFail("Unexpected error type: \(error)", file: file, line: line)
            return nil
        }
    }

    // MARK: - Precedence / associativity

    func testArithmeticPrecedence() throws {
        XCTAssertEqual(
            try parse("1 + 2 * 3"),
            .binary(.add,
                    .literal(.integer(1)),
                    .binary(.multiply, .literal(.integer(2)), .literal(.integer(3))))
        )
    }

    func testParenthesesOverridePrecedence() throws {
        XCTAssertEqual(
            try parse("(1 + 2) * 3"),
            .binary(.multiply,
                    .binary(.add, .literal(.integer(1)), .literal(.integer(2))),
                    .literal(.integer(3)))
        )
    }

    func testSubtractionIsLeftAssociative() throws {
        XCTAssertEqual(
            try parse("8 - 3 - 2"),
            .binary(.subtract,
                    .binary(.subtract, .literal(.integer(8)), .literal(.integer(3))),
                    .literal(.integer(2)))
        )
    }

    func testConcatSharesAdditivePrecedenceAndIsLeftAssociative() throws {
        XCTAssertEqual(
            try parse("'a' & 'b' + 'c'"),
            .binary(.add,
                    .binary(.concat,
                            .literal(.string("a")),
                            .literal(.string("b"))),
                    .literal(.string("c")))
        )
    }

    func testUnaryMinusAndDoubleNegation() throws {
        XCTAssertEqual(
            try parse("-5 + 2"),
            .binary(.add,
                    .unary(.minus, .literal(.integer(5))),
                    .literal(.integer(2)))
        )
        XCTAssertEqual(
            try parse("--5"),
            .unary(.minus, .unary(.minus, .literal(.integer(5))))
        )
    }

    func testNotBindsTighterThanAnd() throws {
        XCTAssertEqual(
            try parse("NOT [a] AND [b]"),
            .binary(.and,
                    .unary(.not, .column("a")),
                    .column("b"))
        )
    }

    // MARK: - Comparisons / IS NULL

    func testSingleComparison() throws {
        XCTAssertEqual(
            try parse("[qty] >= 2"),
            .binary(.greaterEqual, .column("qty"), .literal(.integer(2)))
        )
    }

    func testIsNullAndIsNotNull() throws {
        XCTAssertEqual(try parse("[deleted_at] IS NULL"),
                       .isNull(.column("deleted_at"), negated: false))
        XCTAssertEqual(try parse("[deleted_at] IS NOT NULL"),
                       .isNull(.column("deleted_at"), negated: true))
    }

    func testComparisonCannotBeChained() {
        let error = syntaxError("[a] = [b] = [c]")
        XCTAssertEqual(error?.position, 10)
        XCTAssertEqual(error?.message, "Comparisons cannot be chained; combine them with AND")
    }

    func testComparisonToNullParsesForTheTypeChecker() throws {
        // Syntax is valid; the type checker rejects `= NULL` with a clear hint.
        XCTAssertEqual(try parse("[a] = NULL"),
                       .binary(.equal, .column("a"), .literal(.null)))
    }

    // MARK: - Literals / columns

    func testColumnReferenceKeepsArbitraryName() throws {
        XCTAssertEqual(try parse("[Total + 1]"), .column("Total + 1"))
        XCTAssertEqual(try parse("[Mixed Case.Name]"), .column("Mixed Case.Name"))
    }

    func testStringLiteralEscapesSingleQuote() throws {
        XCTAssertEqual(try parse("'it''s'"), .literal(.string("it's")))
        XCTAssertEqual(try parse("''''"), .literal(.string("'")))
    }

    func testNumericLiterals() throws {
        XCTAssertEqual(try parse("123"), .literal(.integer(123)))
        XCTAssertEqual(try parse("1.25"), .literal(.decimal(1.25)))
    }

    func testKeywordsAreCaseInsensitive() throws {
        XCTAssertEqual(
            try parse("not [a] and [b] or [c]"),
            .binary(.or,
                    .binary(.and,
                            .unary(.not, .column("a")),
                            .column("b")),
                    .column("c"))
        )
        XCTAssertEqual(try parse("true"), .literal(.boolean(true)))
        XCTAssertEqual(try parse("False"), .literal(.boolean(false)))
        XCTAssertEqual(try parse("null"), .literal(.null))
    }

    // MARK: - Functions

    func testNestedFunctionCalls() throws {
        XCTAssertEqual(
            try parse("IF([a] > 0, ROUND([b] / 2, 1), COALESCE([b], 0))"),
            .function(.if, [
                .binary(.greater, .column("a"), .literal(.integer(0))),
                .function(.round, [
                    .binary(.divide, .column("b"), .literal(.integer(2))),
                    .literal(.integer(1))
                ]),
                .function(.coalesce, [
                    .column("b"),
                    .literal(.integer(0))
                ])
            ])
        )
    }

    func testFunctionNamesAreCaseInsensitive() throws {
        XCTAssertEqual(try parse("lower([name])"),
                       .function(.lower, [.column("name")]))
    }

    func testAllEightFunctionsParse() throws {
        let calls = [
            "IF(1 = 1, 1, 0)",
            "COALESCE(NULL, 1)",
            "ROUND(1.5, 0)",
            "ABS(-1)",
            "LOWER('a')",
            "UPPER('a')",
            "TRIM('a')",
            "LENGTH('a')"
        ]
        for call in calls {
            XCTAssertNoThrow(try parse(call), call)
        }
    }

    // MARK: - Syntax errors with positions

    func testMissingClosingParenthesisReportsEndPosition() {
        let error = syntaxError("([a] + 1")
        XCTAssertEqual(error?.position, 8)
        XCTAssertEqual(error?.message, "Expected ')', found end of expression")
    }

    func testTrailingTokenIsRejected() {
        let error = syntaxError("1 2")
        XCTAssertEqual(error?.position, 2)
        XCTAssertEqual(error?.message, "Unexpected 2 after the expression")
    }

    func testUnterminatedStringReportsStart() {
        let error = syntaxError("'abc")
        XCTAssertEqual(error?.position, 0)
        XCTAssertEqual(error?.message, "Unterminated text literal (missing closing quote)")
    }

    func testUnknownFunctionIsRejectedWithList() {
        let error = syntaxError("SUM([a])")
        XCTAssertEqual(error?.position, 0)
        XCTAssertTrue(error?.message.contains("Unknown name 'SUM'") == true)
        XCTAssertTrue(error?.message.contains("IF, COALESCE, ROUND") == true)
    }

    func testBareIdentifierNeedsBrackets() {
        let error = syntaxError("amount + 1")
        XCTAssertEqual(error?.position, 0)
        XCTAssertTrue(error?.message.contains("Write a column as [Column]") == true)
    }

    func testKnownFunctionWithoutParenthesesIsRejected() {
        let error = syntaxError("LOWER")
        XCTAssertEqual(error?.position, 5)
        XCTAssertEqual(error?.message, "LOWER needs parentheses, for example LOWER(text)")
    }

    func testEmptyExpressionIsRejected() {
        let error = syntaxError("   ")
        XCTAssertEqual(error?.position, 3)
        XCTAssertEqual(error?.message, "Expected a value, found end of expression")
    }

    func testEmptyColumnReferenceIsRejected() {
        let error = syntaxError("[] + 1")
        XCTAssertEqual(error?.position, 0)
        XCTAssertTrue(error?.message.contains("Column reference is empty") == true)
    }

    func testUnterminatedColumnReferenceIsRejected() {
        let error = syntaxError("[a + 1")
        XCTAssertEqual(error?.position, 0)
        XCTAssertTrue(error?.message.contains("Unterminated column reference") == true)
    }

    func testIncompleteBinaryExpression() {
        let error = syntaxError("1 +")
        XCTAssertEqual(error?.position, 3)
        XCTAssertEqual(error?.message, "Expected a value, found end of expression")
    }

    func testUnexpectedCharacter() {
        let error = syntaxError("1 % 2")
        XCTAssertEqual(error?.position, 2)
        XCTAssertEqual(error?.message, "Unexpected character '%'")
    }

    func testIntegerLiteralOutOfRangeIsRejected() {
        let error = syntaxError("99999999999999999999")
        XCTAssertEqual(error?.position, 0)
        XCTAssertEqual(error?.message, "Integer literal is out of range")
    }

    // MARK: - Depth limit (D10)

    func testExpressionAtDepthLimitParses() throws {
        let text = String(repeating: "(", count: 64) + "1" + String(repeating: ")", count: 64)
        XCTAssertEqual(try parse(text), .literal(.integer(1)))
    }

    func testExpressionBeyondDepthLimitIsRejected() {
        let text = String(repeating: "(", count: 65) + "1" + String(repeating: ")", count: 65)
        let error = syntaxError(text)
        XCTAssertEqual(error?.position, 64)
        XCTAssertEqual(error?.message, "Expression is nested deeper than 64 levels")
    }
}
