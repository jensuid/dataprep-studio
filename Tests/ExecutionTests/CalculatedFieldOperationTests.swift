// DataPrep Studio — ExecutionTests (P6): TASK-P6-011 calculated fields.
// Spec references: DPS-SSD-001 Release 1.x (calculated fields), §6.4 (types /
// NULL); contract DEC-BRIEF-26 (D5–D7, D10).
//
// Oracles are hand-computed from each fixture. A runtime failure makes exactly
// one row NULL and increments the single `calculatedField.evaluationFailures`
// warning; static errors are thrown before the run and never touch rows.

import Foundation
import XCTest
import Domain
import DataEngine
import Execution

final class CalculatedFieldOperationTests: XCTestCase {

    private func calculated(_ name: String, _ expression: String) -> DataOperation {
        .calculatedField(name: name, expression: expression)
    }

    // MARK: - Shape / schema / NULL propagation

    func testIntegerMultiplicationAppendsColumnAndPropagatesNull() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .integers("price", [2, 3, nil]),
            .integers("qty", [4, 5, 6])
        ])

        let result = try await runOperation(
            calculated("total", "[price] * [qty]"),
            on: input,
            engine: engine
        )

        XCTAssertEqual(result.columnOrder, ["price", "qty", "total"])
        XCTAssertEqual(result.schema.map(\.type), [.integer, .integer, .integer])
        XCTAssertEqual(result.schema.last?.nullable, true)
        XCTAssertEqual(result.schema.last?.originalName, "total")
        XCTAssertEqual(result.rowCount, 3)
        XCTAssertEqual(result.summary.inputRows, [3])
        XCTAssertEqual(result.summary.inputColumns, [2])
        XCTAssertEqual(result.summary.outputRows, 3)
        XCTAssertEqual(result.summary.outputColumns, 3)
        XCTAssertTrue(result.diagnostics.isEmpty)

        try await assertColumnValues(
            Int.self,
            engine: engine,
            handle: result.handle,
            column: "total",
            equals: [8, 15, nil]
        )
    }

    func testDivisionIsDecimalAndZeroBecomesNullWithOneCountedWarning() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .decimals("amount", [10, 5, 7]),
            .integers("divisor", [2, 0, 2])
        ])

        let result = try await runOperation(
            calculated("ratio", "[amount] / [divisor]"),
            on: input,
            engine: engine
        )

        XCTAssertEqual(result.schema.last?.type, .decimal)
        try await assertColumnValues(
            Double.self,
            engine: engine,
            handle: result.handle,
            column: "ratio",
            equals: [5.0, nil, 3.5]
        )

        XCTAssertEqual(result.diagnostics.count, 1)
        let diagnostic = try XCTUnwrap(result.diagnostics.first)
        XCTAssertEqual(diagnostic.code, "calculatedField.evaluationFailures")
        XCTAssertEqual(diagnostic.severity, .warning)
        XCTAssertEqual(diagnostic.column, "ratio")
        XCTAssertTrue(diagnostic.message.contains("1 row(s)"), diagnostic.message)
        XCTAssertTrue(diagnostic.message.contains("division by zero"), diagnostic.message)
        XCTAssertTrue(diagnostic.message.contains("row 2"), diagnostic.message)
    }

    func testEmptyInputKeepsZeroRowsAndAddsTheColumn() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [.integers("a", [])])

        let result = try await runOperation(
            calculated("calc", "[a] + 1"),
            on: input,
            engine: engine
        )

        XCTAssertEqual(result.rowCount, 0)
        XCTAssertEqual(result.columnOrder, ["a", "calc"])
        XCTAssertEqual(result.summary.outputColumns, 2)
        XCTAssertTrue(result.diagnostics.isEmpty)
    }

    // MARK: - IF / COALESCE / functions

    func testIfPicksBranchesAndKeepsType() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("status", ["paid", "open"]),
            .decimals("amount", [10, 20])
        ])

        let result = try await runOperation(
            calculated("paid_amount", "IF([status] = 'paid', [amount], 0)"),
            on: input,
            engine: engine
        )

        XCTAssertEqual(result.schema.last?.type, .decimal)
        try await assertColumnValues(
            Double.self,
            engine: engine,
            handle: result.handle,
            column: "paid_amount",
            equals: [10.0, 0.0]
        )
    }

    func testCoalesceReplacesNull() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .decimals("discount", [nil, 2.5])
        ])

        let result = try await runOperation(
            calculated("discount_or_zero", "COALESCE([discount], 0)"),
            on: input,
            engine: engine
        )

        XCTAssertEqual(result.schema.last?.type, .decimal)
        try await assertColumnValues(
            Double.self,
            engine: engine,
            handle: result.handle,
            column: "discount_or_zero",
            equals: [0.0, 2.5]
        )
    }

    func testRoundUsesIntegerDigitsAndAwayFromZero() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .decimals("amount", [10, 2.345])
        ])

        let result = try await runOperation(
            calculated("third", "ROUND([amount] / 3, 2)"),
            on: input,
            engine: engine
        )

        try await assertColumnValues(
            Double.self,
            engine: engine,
            handle: result.handle,
            column: "third",
            equals: [3.33, 0.78]
        )
    }

    func testConcatLowerTrimAndNullPropagation() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("name", [" Ada ", nil]),
            .strings("email", ["a@x", "b@x"])
        ])

        let result = try await runOperation(
            calculated("label", "LOWER(TRIM([name])) & ' <' & [email] & '>'"),
            on: input,
            engine: engine
        )

        try await assertColumnValues(
            String.self,
            engine: engine,
            handle: result.handle,
            column: "label",
            equals: ["ada <a@x>", nil]
        )
    }

    func testLengthCountsCharacters() async throws {
        let engine = DataEngine()
        // "héllo" is five grapheme clusters, not six bytes.
        let input = await makeHandle(engine, [.strings("name", ["héllo"])])

        let result = try await runOperation(
            calculated("len", "LENGTH([name])"),
            on: input,
            engine: engine
        )

        try await assertColumnValues(
            Int.self,
            engine: engine,
            handle: result.handle,
            column: "len",
            equals: [5]
        )
    }

    // MARK: - NULL / logic / comparison semantics

    func testIsNullAndIsNotNullObserveNull() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .dates("deleted_at", [nil, utcDate(2026, 1, 1)])
        ])

        let isNull = try await runOperation(
            calculated("missing", "[deleted_at] IS NULL"),
            on: input,
            engine: engine
        )
        try await assertColumnValues(
            Bool.self,
            engine: engine,
            handle: isNull.handle,
            column: "missing",
            equals: [true, false]
        )

        let isNotNull = try await runOperation(
            calculated("present", "[deleted_at] IS NOT NULL"),
            on: input,
            engine: engine
        )
        try await assertColumnValues(
            Bool.self,
            engine: engine,
            handle: isNotNull.handle,
            column: "present",
            equals: [false, true]
        )
    }

    func testStrictNullLogicDoesNotUseSQLThreeValuedLogic() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .booleans("flag", [true, false, nil]),
            .booleans("on", [nil, true, false])
        ])

        let result = try await runOperation(
            calculated("both", "[flag] AND [on]"),
            on: input,
            engine: engine
        )

        // true AND NULL → NULL, false AND true → false, NULL AND false → NULL
        try await assertColumnValues(
            Bool.self,
            engine: engine,
            handle: result.handle,
            column: "both",
            equals: [nil, false, nil]
        )
    }

    func testComparisonPropagatesNull() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [.integers("a", [1, nil])])

        let result = try await runOperation(
            calculated("is_one", "[a] = 1"),
            on: input,
            engine: engine
        )

        try await assertColumnValues(
            Bool.self,
            engine: engine,
            handle: result.handle,
            column: "is_one",
            equals: [true, nil]
        )
    }

    func testDateComparison() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .dates("created", [utcDate(2026, 1, 2), utcDate(2025, 12, 31)]),
            .dates("cutoff", [utcDate(2026, 1, 1), utcDate(2026, 1, 1)])
        ])

        let result = try await runOperation(
            calculated("after_cutoff", "[created] > [cutoff]"),
            on: input,
            engine: engine
        )

        try await assertColumnValues(
            Bool.self,
            engine: engine,
            handle: result.handle,
            column: "after_cutoff",
            equals: [true, false]
        )
    }

    // MARK: - Per-row failures (NULL + counted warning)

    func testIntegerOverflowBecomesNullAndWarns() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .integers("a", [Int.max]),
            .integers("b", [1])
        ])

        let result = try await runOperation(
            calculated("sum", "[a] + [b]"),
            on: input,
            engine: engine
        )

        try await assertColumnValues(
            Int.self,
            engine: engine,
            handle: result.handle,
            column: "sum",
            equals: [nil]
        )
        let diagnostic = try XCTUnwrap(result.diagnostics.first)
        XCTAssertEqual(diagnostic.code, "calculatedField.evaluationFailures")
        XCTAssertTrue(diagnostic.message.contains("1 row(s)"), diagnostic.message)
        XCTAssertTrue(diagnostic.message.contains("integer overflow"), diagnostic.message)
        XCTAssertTrue(diagnostic.message.contains("row 1"), diagnostic.message)
    }

    func testAbsOfIntMinBecomesNull() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [.integers("a", [Int.min])])

        let result = try await runOperation(
            calculated("abs_a", "ABS([a])"),
            on: input,
            engine: engine
        )

        try await assertColumnValues(
            Int.self,
            engine: engine,
            handle: result.handle,
            column: "abs_a",
            equals: [nil]
        )
        XCTAssertEqual(result.diagnostics.first?.code, "calculatedField.evaluationFailures")
    }

    func testWarningCountsEveryFailedRowWithOneExample() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .integers("amount", [1, 2]),
            .integers("divisor", [0, 0])
        ])

        let result = try await runOperation(
            calculated("ratio", "[amount] / [divisor]"),
            on: input,
            engine: engine
        )

        try await assertColumnValues(
            Double.self,
            engine: engine,
            handle: result.handle,
            column: "ratio",
            equals: [nil, nil]
        )
        XCTAssertEqual(result.diagnostics.count, 1,
                       "one aggregated warning, not one per row")
        let message = try XCTUnwrap(result.diagnostics.first?.message)
        XCTAssertTrue(message.contains("2 row(s)"), message)
        XCTAssertTrue(message.contains("row 1"), message)
    }

    // MARK: - Static errors are thrown before the run

    func testUnknownColumnThrowsColumnNotFound() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [.integers("a", [1])])

        await assertThrowsExecutionError({ error in
            if case .columnNotFound(let column) = error { return column == "missing" }
            return false
        }) {
            try await runOperation(
                calculated("calc", "[missing] + 1"),
                on: input,
                engine: engine
            )
        }
    }

    func testStaticTypeErrorThrowsBeforeEvaluatingRows() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [.strings("name", ["a"])])

        await assertThrowsExecutionError({ error in
            if case .invalidConfiguration(let message) = error {
                return message.contains("needs number operands")
            }
            return false
        }) {
            try await runOperation(
                calculated("calc", "[name] + 1"),
                on: input,
                engine: engine
            )
        }
    }

    func testNameCollisionThrowsBeforeEvaluatingRows() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [.integers("a", [1])])

        await assertThrowsExecutionError({ error in
            if case .invalidConfiguration(let message) = error {
                return message.contains("already exists")
            }
            return false
        }) {
            try await runOperation(
                calculated("a", "[a] + 1"),
                on: input,
                engine: engine
            )
        }
    }
}
