// DataPrep Studio — DomainTests (P6): TASK-P6-011 expression type checker.
// Spec references: DPS-SSD-001 Release 1.x; contract DEC-BRIEF-26 D5/D6
// (static inference, no implicit coercion, strict NULL, no date arithmetic).

import XCTest
@testable import Domain

final class ExpressionTypeCheckerTests: XCTestCase {

    private let schema = [
        ColumnSpec(name: "status", type: .string),
        ColumnSpec(name: "name", type: .string),
        ColumnSpec(name: "amount", type: .decimal),
        ColumnSpec(name: "qty", type: .integer),
        ColumnSpec(name: "flag", type: .boolean),
        ColumnSpec(name: "created", type: .date),
        ColumnSpec(name: "updated", type: .datetime)
    ]

    private func type(_ text: String) throws -> ColumnType {
        try ExpressionTypeChecker.type(
            of: try ExpressionParser.parse(text),
            inputSchema: schema
        )
    }

    private func checkedType(_ text: String) throws -> ColumnType? {
        try ExpressionTypeChecker.checkedType(
            of: try ExpressionParser.parse(text),
            inputSchema: schema
        )
    }

    private func invalidMessage(
        _ text: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> String? {
        do {
            _ = try type(text)
            XCTFail("Expected a type error for \(text)", file: file, line: line)
            return nil
        } catch let error as ExpressionTypeError {
            if case .invalid(let message) = error { return message }
            XCTFail("Expected .invalid, got \(error)", file: file, line: line)
            return nil
        } catch {
            XCTFail("Unexpected error: \(error)", file: file, line: line)
            return nil
        }
    }

    // MARK: - Columns and literals

    func testColumnTypesComeFromTheSchema() throws {
        XCTAssertEqual(try type("[qty]"), .integer)
        XCTAssertEqual(try type("[amount]"), .decimal)
        XCTAssertEqual(try type("[name]"), .string)
        XCTAssertEqual(try type("[flag]"), .boolean)
        XCTAssertEqual(try type("[created]"), .date)
        XCTAssertEqual(try type("[updated]"), .datetime)
    }

    func testLiteralTypes() throws {
        XCTAssertEqual(try type("1"), .integer)
        XCTAssertEqual(try type("1.5"), .decimal)
        XCTAssertEqual(try type("'text'"), .string)
        XCTAssertEqual(try type("TRUE"), .boolean)
    }

    func testUnknownColumnIsReportedSeparately() {
        do {
            _ = try type("[missing] + 1")
            XCTFail("Expected columnNotFound")
        } catch let error as ExpressionTypeError {
            XCTAssertEqual(error, .columnNotFound("missing"))
            XCTAssertEqual(error.message, "Column not found: missing")
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    // MARK: - Arithmetic

    func testArithmeticNumericRules() throws {
        XCTAssertEqual(try type("[qty] + [qty]"), .integer)
        XCTAssertEqual(try type("[qty] * [amount]"), .decimal)
        XCTAssertEqual(try type("[qty] - 1"), .integer)
        XCTAssertEqual(try type("- [amount]"), .decimal)
        // Division is always decimal (D5), even between two integers.
        XCTAssertEqual(try type("[qty] / 2"), .decimal)
        XCTAssertEqual(try type("[qty] / [qty]"), .decimal)
    }

    func testArithmeticRejectsText() {
        XCTAssertEqual(invalidMessage("[name] + 1"),
                       "'+' needs number operands; string is not a number.")
        XCTAssertEqual(invalidMessage("-'text'"),
                       "'-' needs a number; the operand is string.")
    }

    func testIntegerOverflowIsNotATypeError() throws {
        // Overflow is a per-row runtime failure (D7), not a static one.
        XCTAssertEqual(try type("[qty] * [qty]"), .integer)
    }

    func testConcatRequiresText() throws {
        XCTAssertEqual(try type("[name] & ' <' & [name]"), .string)
        XCTAssertEqual(invalidMessage("[qty] & 'x'"),
                       "'&' needs text on both sides; integer is not text. Convert the column first.")
    }

    // MARK: - Comparisons

    func testComparisonsAllowSameTypeAndNumericMix() throws {
        XCTAssertEqual(try type("[qty] > 2"), .boolean)
        XCTAssertEqual(try type("[qty] > [amount]"), .boolean)
        XCTAssertEqual(try type("[name] = 'x'"), .boolean)
        XCTAssertEqual(try type("[created] = [created]"), .boolean)
        XCTAssertEqual(try type("[flag] <> TRUE"), .boolean)
    }

    func testComparisonRejectsMixedNonNumericTypes() {
        XCTAssertEqual(invalidMessage("[name] = [qty]"),
                       "Cannot compare string with integer. Convert one side first.")
        XCTAssertEqual(invalidMessage("[created] = [updated]"),
                       "Cannot compare date with datetime. Convert one side first.")
    }

    func testComparisonToNullIsRejected() {
        XCTAssertEqual(invalidMessage("[name] = NULL"),
                       "Use IS NULL or IS NOT NULL to test for NULL; = NULL is not supported.")
    }

    // MARK: - Logic

    func testLogicalOperatorsRequireBoolean() throws {
        XCTAssertEqual(try type("[flag] AND [qty] > 0"), .boolean)
        XCTAssertEqual(try type("NOT [flag] OR [flag]"), .boolean)
        XCTAssertEqual(invalidMessage("[qty] AND [flag]"),
                       "AND needs true/false values; integer is not a boolean.")
        XCTAssertEqual(invalidMessage("NOT [qty]"),
                       "NOT needs a true/false value; the operand is integer.")
    }

    // MARK: - Functions

    func testIfBranchUnification() throws {
        XCTAssertEqual(try type("IF([flag], 1, 2)"), .integer)
        XCTAssertEqual(try type("IF([flag], 1, 2.5)"), .decimal)
        XCTAssertEqual(
            invalidMessage("IF([flag], 'a', 1)"),
            "IF branches must have the same type; string and integer cannot be mixed."
        )
        XCTAssertEqual(invalidMessage("IF([qty], 1, 2)"),
                       "IF needs a true/false condition; it is integer.")
    }

    func testCoalesceUnification() throws {
        XCTAssertEqual(try type("COALESCE([amount], 0)"), .decimal)
        XCTAssertEqual(try type("COALESCE(NULL, NULL, 1)"), .integer)
        XCTAssertEqual(
            invalidMessage("COALESCE([name], [amount])"),
            "COALESCE arguments must have the same type; string and decimal cannot be mixed."
        )
    }

    func testRoundAndAbs() throws {
        XCTAssertEqual(try type("ROUND([amount], 2)"), .decimal)
        XCTAssertEqual(try type("ROUND([qty], 0)"), .decimal)
        XCTAssertEqual(invalidMessage("ROUND([name], 2)"),
                       "ROUND needs a number as its first argument; it is string.")
        XCTAssertEqual(invalidMessage("ROUND([qty], 2.5)"),
                       "ROUND needs an integer digit count; it is decimal.")
        XCTAssertEqual(try type("ABS([qty])"), .integer)
        XCTAssertEqual(try type("ABS([amount])"), .decimal)
        XCTAssertEqual(invalidMessage("ABS([name])"), "ABS needs a number; it is string.")
    }

    func testStringFunctions() throws {
        XCTAssertEqual(try type("LOWER([name])"), .string)
        XCTAssertEqual(try type("UPPER([name])"), .string)
        XCTAssertEqual(try type("TRIM([name])"), .string)
        XCTAssertEqual(try type("LENGTH([name])"), .integer)
        XCTAssertEqual(invalidMessage("LOWER([qty])"), "LOWER needs text; it is integer.")
        XCTAssertEqual(invalidMessage("LENGTH([qty])"), "LENGTH needs text; it is integer.")
    }

    func testIsNullAcceptsEveryType() throws {
        XCTAssertEqual(try type("[created] IS NULL"), .boolean)
        XCTAssertEqual(try type("[amount] IS NOT NULL"), .boolean)
        XCTAssertEqual(try type("[flag] IS NULL"), .boolean)
    }

    func testNullOnlyExpressionHasNoValueType() {
        XCTAssertEqual(
            invalidMessage("NULL"),
            "This expression has no value type because every value is NULL; "
                + "add a typed value or COALESCE with a fallback."
        )
        XCTAssertEqual(
            invalidMessage("COALESCE(NULL, NULL)"),
            "This expression has no value type because every value is NULL; "
                + "add a typed value or COALESCE with a fallback."
        )
        XCTAssertNil(try? checkedType("NULL"))
        XCTAssertEqual(try? checkedType("NULL + 1"), .integer)
    }

    func testFunctionArityErrors() {
        XCTAssertEqual(invalidMessage("IF([flag], 1)"),
                       "IF expects 3 arguments; found 2.")
        XCTAssertEqual(invalidMessage("ABS(1, 2)"),
                       "ABS expects 1 argument; found 2.")
        XCTAssertEqual(invalidMessage("COALESCE()"),
                       "COALESCE expects at least 1 argument; found 0.")
    }
}
