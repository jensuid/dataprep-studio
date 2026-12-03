// DataPrep Studio — ExecutionTests (P5): TASK-P5-002 unpivot contract.
// Spec references: DPS-SSD-001 §4.7 (Pivot/Unpivot), §6.4 (type/null semantics).
//
// Oracles are hand-computed from the fixtures below (deterministic, no
// intuition): every expected value follows from the documented contract in
// Domain/UnpivotPlan.swift and docs/phase-5/p5-002-unpivot.md.

import Foundation
import XCTest
import Domain
import DataEngine
import Execution

final class UnpivotOperationTests: XCTestCase {

    // MARK: - Fixtures

    /// Three input rows; two selected columns with complementary NULLs.
    ///   r1 East jan 10, feb NULL
    ///   r2 West jan NULL, feb 20
    ///   r3 East jan 30, feb 40
    private func makeSalesFixture(_ engine: DataEngine) async -> ResultHandle {
        await makeHandle(engine, [
            .strings("id", ["r1", "r2", "r3"]),
            .strings("region", ["East", "West", "East"]),
            .integers("jan", [10, nil, 30]),
            .integers("feb", [nil, 20, 40])
        ])
    }

    // MARK: - Row/column order + summary

    func testOutputOrderAndSummary() async throws {
        let engine = DataEngine()
        let input = await makeSalesFixture(engine)

        let result = try await runOperation(
            .unpivot(columns: ["jan", "feb"], nameColumn: "month", valueColumn: "amount"),
            on: input,
            engine: engine
        )

        // Unselected identifiers keep input order, then name, then value.
        XCTAssertEqual(result.columnOrder, ["id", "region", "month", "amount"])
        XCTAssertEqual(result.schema.map(\.type), [.string, .string, .string, .integer])
        XCTAssertEqual(result.rowCount, 6)

        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "id", equals: ["r1", "r1", "r2", "r2", "r3", "r3"])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "region",
                                     equals: ["East", "East", "West", "West", "East", "East"])
        // Input row order, then configured column order within each row.
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "month", equals: ["jan", "feb", "jan", "feb", "jan", "feb"])
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "amount", equals: [10, nil, nil, 20, 30, 40])

        XCTAssertEqual(result.summary.inputRows, [3])
        XCTAssertEqual(result.summary.inputColumns, [4])
        XCTAssertEqual(result.summary.outputRows, 6)
        XCTAssertEqual(result.summary.outputColumns, 4)
        XCTAssertEqual(result.summary.rowsAdded, 3)
        XCTAssertNil(result.summary.rowsRemoved)
        XCTAssertEqual(result.summary.conversionFailures, 0)
        XCTAssertTrue(result.diagnostics.isEmpty)
    }

    func testConfiguredColumnOrderDrivesRowOrderWithinEachInputRow() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("id", ["r1", "r2"]),
            .integers("jan", [10, nil]),
            .integers("feb", [nil, 20])
        ])

        let result = try await runOperation(
            .unpivot(columns: ["feb", "jan"], nameColumn: "month", valueColumn: "amount"),
            on: input,
            engine: engine
        )

        // r1: feb (NULL) then jan (10); r2: feb (20) then jan (NULL).
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "month", equals: ["feb", "jan", "feb", "jan"])
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "amount", equals: [nil, 10, 20, nil])
    }

    // MARK: - NULL vs empty

    func testNullAndEmptyStringStayDistinctForSameTypeColumns() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("key", ["k1", "k2"]),
            .strings("a", [nil, ""]),
            .strings("b", ["", "x"])
        ])

        let result = try await runOperation(
            .unpivot(columns: ["a", "b"], nameColumn: "field", valueColumn: "text"),
            on: input,
            engine: engine
        )

        XCTAssertEqual(result.schema.first { $0.name == "text" }?.type, .string)
        XCTAssertFalse(result.diagnostics.contains { $0.code == "unpivot.mixedTypes" })
        // k1/a NULL, k1/b "", k2/a "", k2/b "x".
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "text", equals: [nil, "", "", "x"])
    }

    // MARK: - Mixed types → string fallback + warning

    func testMixedTypesRenderDeterministicallyAndWarn() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("id", ["r1"]),
            .integers("i", [7]),
            .decimals("d", [1.5]),
            .booleans("b", [true]),
            .dates("dt", [utcDate(2026, 3, 1)]),
            .strings("s", ["hi"]),
            .strings("e", [""])
        ])

        let result = try await runOperation(
            .unpivot(columns: ["i", "d", "b", "dt", "s", "e"],
                     nameColumn: "field", valueColumn: "value"),
            on: input,
            engine: engine
        )

        XCTAssertEqual(result.schema.first { $0.name == "value" }?.type, .string)
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "field", equals: ["i", "d", "b", "dt", "s", "e"])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "value",
                                     equals: ["7", "1.5", "true", "2026-03-01T00:00:00Z", "hi", ""])

        let warning = try XCTUnwrap(result.diagnostics.first { $0.code == "unpivot.mixedTypes" })
        XCTAssertEqual(warning.severity, .warning)
        XCTAssertEqual(warning.column, "value")
        XCTAssertTrue(warning.message.contains("integer, decimal, boolean, date, string"))
    }

    // MARK: - Name collisions

    func testNameAndValueCollisionWithInputGetsSuffix() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("id", ["r1"]),
            .strings("name", ["n1"]),
            .integers("jan", [1]),
            .integers("feb", [2])
        ])

        let result = try await runOperation(
            .unpivot(columns: ["jan", "feb"], nameColumn: "name", valueColumn: "value"),
            on: input,
            engine: engine
        )

        XCTAssertEqual(result.columnOrder, ["id", "name", "name_2", "value"])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "name", equals: ["n1", "n1"])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "name_2", equals: ["jan", "feb"])
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "value", equals: [1, 2])
    }

    // MARK: - Empty input / determinism

    func testEmptyInputProducesSchemaWithZeroRowsAndDiagnostic() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("id", []),
            .integers("jan", []),
            .integers("feb", [])
        ])

        let result = try await runOperation(
            .unpivot(columns: ["jan", "feb"], nameColumn: "month", valueColumn: "amount"),
            on: input,
            engine: engine
        )

        XCTAssertEqual(result.rowCount, 0)
        XCTAssertEqual(result.columnOrder, ["id", "month", "amount"])
        XCTAssertEqual(result.summary.outputRows, 0)
        XCTAssertEqual(result.summary.rowsAdded, 0)
        XCTAssertTrue(result.diagnostics.contains {
            $0.code == "unpivot.emptyInput" && $0.severity == .info
        })
    }

    func testSameConfigurationProducesIdenticalOutput() async throws {
        let engine = DataEngine()
        let input = await makeSalesFixture(engine)
        let operation = DataOperation.unpivot(
            columns: ["jan", "feb"],
            nameColumn: "month",
            valueColumn: "amount"
        )

        let first = try await runOperation(operation, on: input, engine: engine)
        let second = try await runOperation(operation, on: input, engine: engine)

        XCTAssertEqual(first.columnOrder, second.columnOrder)
        XCTAssertEqual(first.schema, second.schema)
        let firstMonths = try await columnValues(String.self, engine: engine, handle: first.handle, column: "month")
        let secondMonths = try await columnValues(String.self, engine: engine, handle: second.handle, column: "month")
        XCTAssertEqual(firstMonths, secondMonths)
        let firstAmounts = try await columnValues(Int.self, engine: engine, handle: first.handle, column: "amount")
        let secondAmounts = try await columnValues(Int.self, engine: engine, handle: second.handle, column: "amount")
        XCTAssertEqual(firstAmounts, secondAmounts)
    }

    // MARK: - Errors / validation

    func testMissingSelectedColumnThrowsColumnNotFound() async {
        let engine = DataEngine()
        let input = await makeSalesFixture(engine)

        await assertThrowsExecutionError({ error in
            if case .columnNotFound(let column) = error { return column == "ghost" }
            return false
        }) {
            try await runOperation(
                .unpivot(columns: ["jan", "ghost"], nameColumn: "month", valueColumn: "amount"),
                on: input,
                engine: engine
            )
        }
    }

    func testStructuralConfigurationErrors() async {
        let engine = DataEngine()
        let input = await makeSalesFixture(engine)

        let invalid: [(Domain.Operation, String)] = [
            (.unpivot(columns: [], nameColumn: "month", valueColumn: "amount"),
             "Choose at least one column to unpivot."),
            (.unpivot(columns: [""], nameColumn: "month", valueColumn: "amount"),
             "Column names must not be empty."),
            (.unpivot(columns: ["jan", "jan"], nameColumn: "month", valueColumn: "amount"),
             "Column 'jan' is listed more than once."),
            (.unpivot(columns: ["jan"], nameColumn: "", valueColumn: "amount"),
             "The name column needs a non-empty name."),
            (.unpivot(columns: ["jan"], nameColumn: "month", valueColumn: ""),
             "The value column needs a non-empty name."),
            (.unpivot(columns: ["jan"], nameColumn: "same", valueColumn: "same"),
             "The name and value columns need different names.")
        ]

        for (operation, expected) in invalid {
            await assertThrowsExecutionError({ error in
                if case .invalidConfiguration(let message) = error {
                    return message.contains(expected)
                }
                return false
            }) {
                try await runOperation(operation, on: input, engine: engine)
            }
        }
    }

    // MARK: - Graph wiring / cache signature

    func testUnpivotGraphRunAndConfigurationInvalidatesCache() async throws {
        let engine = DataEngine()
        let input = await makeSalesFixture(engine)
        let source = makeNode(.input, title: "sales")
        var unpivot = makeNode(.unpivot, operation: .unpivot(
            columns: ["jan"],
            nameColumn: "month",
            valueColumn: "amount"
        ))
        let output = makeNode(.output)
        var graph = makeGraph(
            nodes: [source, unpivot, output],
            edges: [
                (source: source.id, target: unpivot.id),
                (source: unpivot.id, target: output.id)
            ]
        )
        let execution = ExecutionEngine(dataEngine: engine)

        let first = await execution.execute(
            graph: graph,
            bindings: [source.id: input],
            targets: [output.id]
        )
        XCTAssertEqual(first.statuses[unpivot.id], .succeeded)
        let unpivotResult = try XCTUnwrap(first.results[unpivot.id])
        XCTAssertEqual(unpivotResult.rowCount, 3)
        // `feb` is not selected in this configuration, so it stays an
        // identifier in input order (id, region, feb), then name, then value.
        XCTAssertEqual(unpivotResult.columnOrder, ["id", "region", "feb", "month", "amount"])
        XCTAssertFalse(unpivotResult.isCached)

        let second = await execution.execute(
            graph: graph,
            bindings: [source.id: input],
            targets: [output.id]
        )
        XCTAssertTrue(try XCTUnwrap(second.results[unpivot.id]).isCached)
        XCTAssertTrue(try XCTUnwrap(second.results[output.id]).isCached)

        // Changing only the unpivot configuration must invalidate the step and
        // its downstream, while the input stays cached.
        unpivot.operation = .unpivot(
            columns: ["jan", "feb"],
            nameColumn: "month",
            valueColumn: "amount"
        )
        graph.updateNode(unpivot)

        let third = await execution.execute(
            graph: graph,
            bindings: [source.id: input],
            targets: [output.id]
        )
        XCTAssertTrue(try XCTUnwrap(third.results[source.id]).isCached)
        let changed = try XCTUnwrap(third.results[unpivot.id])
        XCTAssertFalse(changed.isCached)
        XCTAssertEqual(changed.rowCount, 6)
        XCTAssertFalse(try XCTUnwrap(third.results[output.id]).isCached)
    }

    func testValidateRejectsUnpivotKindMismatchAndBadConfiguration() async {
        let engine = DataEngine()
        let execution = ExecutionEngine(dataEngine: engine)

        let mismatch = makeNode(.unpivot, operation: .filter(column: "x", op: .equals, value: "1"))
        let mismatchGraph = makeGraph(nodes: [mismatch])
        let mismatchIssues = await execution.validate(graph: mismatchGraph, bindings: [:])
        XCTAssertTrue(mismatchIssues.contains {
            $0.code == "operation.kindMismatch" && $0.nodeID == mismatch.id
        })

        let invalid = makeNode(.unpivot, operation: .unpivot(
            columns: [],
            nameColumn: "month",
            valueColumn: "amount"
        ))
        let invalidGraph = makeGraph(nodes: [invalid])
        let invalidIssues = await execution.validate(graph: invalidGraph, bindings: [:])
        XCTAssertTrue(invalidIssues.contains {
            $0.code == "operation.invalidConfiguration" && $0.nodeID == invalid.id
        })
        XCTAssertFalse(invalidIssues.contains { $0.code == "operation.kindMismatch" })
    }
}
