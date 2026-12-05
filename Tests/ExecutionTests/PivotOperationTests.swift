// DataPrep Studio — ExecutionTests (P6): TASK-P6-002 pivot contract.
// Spec references: DPS-SSD-001 §4.7 (Pivot), §6.4 (type/null semantics).
// Oracles are hand-computed from each fixture and follow the ratified contract
// in Sources/Domain/PivotPlan.swift (DEC-BRIEF-28).

import Foundation
import XCTest
import Domain
import DataEngine
import Execution

final class PivotOperationTests: XCTestCase {

    private func pivot(
        keys: [String],
        _ pivotColumn: String,
        value: String?,
        measure: AggregateMeasure
    ) -> DataOperation {
        .pivot(
            keyColumns: keys,
            pivotColumn: pivotColumn,
            valueColumn: value,
            measure: measure
        )
    }

    // MARK: - Shape, order, cells, summary

    func testBasicPivotShapeOrderCellsAndSummary() async throws {
        let engine = DataEngine()
        // r1 East jan 10 · r2 West jan 20 · r3 East feb 30 · r4 West mar 40
        let input = await makeHandle(engine, [
            .strings("region", ["East", "West", "East", "West"]),
            .strings("month", ["jan", "jan", "feb", "mar"]),
            .integers("amount", [10, 20, 30, 40])
        ])

        let result = try await runOperation(
            pivot(keys: ["region"], "month", value: "amount",
                  measure: AggregateMeasure(function: .sum, column: "amount")),
            on: input,
            engine: engine
        )

        // String values sort lexicographically (documented): feb < jan < mar.
        XCTAssertEqual(result.columnOrder, ["region", "feb", "jan", "mar"])
        XCTAssertEqual(result.schema.map(\.type), [.string, .integer, .integer, .integer])
        XCTAssertEqual(result.rowCount, 2)

        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "region", equals: ["East", "West"])
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "jan", equals: [10, 20])
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "feb", equals: [30, nil])
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "mar", equals: [nil, 40])

        XCTAssertEqual(result.summary.inputRows, [4])
        XCTAssertEqual(result.summary.inputColumns, [3])
        XCTAssertEqual(result.summary.outputRows, 2)
        XCTAssertEqual(result.summary.outputColumns, 4)
        XCTAssertEqual(result.summary.rowsRemoved, 2)
        XCTAssertTrue(result.diagnostics.isEmpty)
    }

    func testColumnsAreSortedByValueNotByFirstAppearance() async throws {
        let engine = DataEngine()
        // Deliberately out of order and numeric: 10, 2, 1 → 1, 2, 10 (not "1","10","2").
        let input = await makeHandle(engine, [
            .strings("key", ["a", "a", "a"]),
            .integers("bucket", [10, 2, 1]),
            .integers("value", [100, 200, 300])
        ])

        let result = try await runOperation(
            pivot(keys: ["key"], "bucket", value: "value",
                  measure: AggregateMeasure(function: .sum, column: "value")),
            on: input,
            engine: engine
        )
        XCTAssertEqual(result.columnOrder, ["key", "1", "2", "10"])
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "1", equals: [300])
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "10", equals: [100])
    }

    func testRowsFollowFirstAppearanceOfTheKey() async throws {
        let engine = DataEngine()
        // Keys appear as B, A, B → rows B then A (no alphabetization).
        let input = await makeHandle(engine, [
            .strings("key", ["B", "A", "B"]),
            .strings("bucket", ["x", "x", "y"]),
            .integers("value", [1, 2, 3])
        ])
        let result = try await runOperation(
            pivot(keys: ["key"], "bucket", value: "value",
                  measure: AggregateMeasure(function: .sum, column: "value")),
            on: input,
            engine: engine
        )
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "key", equals: ["B", "A"])
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "x", equals: [1, 2])
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "y", equals: [3, nil])
    }

    // MARK: - NULL rules

    func testNullPivotValuesAreExcludedAndReported() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("region", ["East", "East", "West"]),
            .strings("month", ["jan", nil, "jan"]),
            .integers("amount", [10, 99, 20])
        ])
        let result = try await runOperation(
            pivot(keys: ["region"], "month", value: "amount",
                  measure: AggregateMeasure(function: .sum, column: "amount")),
            on: input,
            engine: engine
        )
        XCTAssertEqual(result.columnOrder, ["region", "jan"])
        XCTAssertEqual(result.rowCount, 2)
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "jan", equals: [10, 20])

        let warning = result.diagnostics.first { $0.code == "pivot.nullPivotValues" }
        XCTAssertNotNil(warning)
        XCTAssertEqual(warning?.severity, .warning)
        XCTAssertEqual(warning?.column, "month")
        XCTAssertTrue(warning?.message.contains("1 row(s)") == true)
    }

    func testKeyWithOnlyNullPivotRowsDoesNotCreateARow() async throws {
        let engine = DataEngine()
        // "OnlyNull" has a single row whose pivot value is NULL: the row is
        // excluded, so the key must not appear as an all-NULL row.
        let input = await makeHandle(engine, [
            .strings("region", ["Keep", "OnlyNull"]),
            .strings("month", ["jan", nil]),
            .integers("amount", [10, 99])
        ])
        let result = try await runOperation(
            pivot(keys: ["region"], "month", value: "amount",
                  measure: AggregateMeasure(function: .sum, column: "amount")),
            on: input,
            engine: engine
        )
        XCTAssertEqual(result.columnOrder, ["region", "jan"])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "region", equals: ["Keep"])
    }

    func testNullKeysFormTheirOwnRowAndAreReported() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("region", ["East", nil, "East"]),
            .strings("month", ["jan", "jan", "feb"]),
            .integers("amount", [10, 20, 30])
        ])
        let result = try await runOperation(
            pivot(keys: ["region"], "month", value: "amount",
                  measure: AggregateMeasure(function: .sum, column: "amount")),
            on: input,
            engine: engine
        )
        // Lexicographic string order: feb < jan.
        XCTAssertEqual(result.columnOrder, ["region", "feb", "jan"])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "region", equals: ["East", nil])
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "jan", equals: [10, 20])

        let warning = result.diagnostics.first { $0.code == "pivot.nullKeys" }
        XCTAssertEqual(warning?.severity, .warning)
        XCTAssertTrue(warning?.message.contains("1 row(s)") == true)
    }

    func testAllNullPivotValuesIsAnError() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("region", ["East", "West"]),
            .strings("month", [nil, nil]),
            .integers("amount", [1, 2])
        ])
        do {
            _ = try await runOperation(
                pivot(keys: ["region"], "month", value: "amount",
                      measure: AggregateMeasure(function: .sum, column: "amount")),
                on: input,
                engine: engine
            )
            XCTFail("Expected pivot.noPivotValues")
        } catch let error as ExecutionError {
            XCTAssertTrue(error.localizedDescription.contains("there is nothing to pivot"))
        }
    }

    func testEmptyInputProducesEmptyKeyOnlyResult() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("region", []),
            .strings("month", []),
            .integers("amount", [])
        ])
        let result = try await runOperation(
            pivot(keys: ["region"], "month", value: "amount",
                  measure: AggregateMeasure(function: .sum, column: "amount")),
            on: input,
            engine: engine
        )
        XCTAssertEqual(result.rowCount, 0)
        XCTAssertEqual(result.columnOrder, ["region"])
        XCTAssertEqual(result.diagnostics.map(\.code), ["pivot.emptyInput"])
        XCTAssertEqual(result.diagnostics.first?.severity, .info)
    }

    // MARK: - Aggregation

    func testDuplicateCellsAreAggregatedPerMeasure() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("region", ["East", "East", "East"]),
            .strings("month", ["jan", "jan", "feb"]),
            .integers("amount", [10, 15, 7])
        ])

        let sum = try await runOperation(
            pivot(keys: ["region"], "month", value: "amount",
                  measure: AggregateMeasure(function: .sum, column: "amount")),
            on: input,
            engine: engine
        )
        try await assertColumnValues(Int.self, engine: engine, handle: sum.handle,
                                     column: "jan", equals: [25])

        let countStar = try await runOperation(
            pivot(keys: ["region"], "month", value: nil,
                  measure: AggregateMeasure(function: .countStar)),
            on: input,
            engine: engine
        )
        try await assertColumnValues(Int.self, engine: engine, handle: countStar.handle,
                                     column: "jan", equals: [2])
        XCTAssertEqual(countStar.columnOrder, ["region", "feb", "jan"])
    }

    func testMissingCombinationIsNullEvenForCountStar() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("region", ["East", "West", "West"]),
            .strings("month", ["jan", "jan", "feb"]),
            .integers("amount", [1, 2, 3])
        ])
        let result = try await runOperation(
            pivot(keys: ["region"], "month", value: nil,
                  measure: AggregateMeasure(function: .countStar)),
            on: input,
            engine: engine
        )
        // Sorted: feb < jan.
        XCTAssertEqual(result.columnOrder, ["region", "feb", "jan"])
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "feb", equals: [nil, 1])
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "jan", equals: [1, 1])
    }

    // MARK: - Names and types

    func testEmptyStringPivotBecomesEmptyLabelColumn() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("region", ["East", "East"]),
            .strings("month", ["", "jan"]),
            .integers("amount", [5, 10])
        ])
        let result = try await runOperation(
            pivot(keys: ["region"], "month", value: "amount",
                  measure: AggregateMeasure(function: .sum, column: "amount")),
            on: input,
            engine: engine
        )
        XCTAssertEqual(result.columnOrder, ["region", "(empty)", "jan"])
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "(empty)", equals: [5])
    }

    func testColumnNameCollisionWithKeyGetsSuffixAndWarning() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("jan", ["A"]),
            .strings("month", ["jan"]),
            .integers("amount", [10])
        ])
        let result = try await runOperation(
            pivot(keys: ["jan"], "month", value: "amount",
                  measure: AggregateMeasure(function: .sum, column: "amount")),
            on: input,
            engine: engine
        )
        XCTAssertEqual(result.columnOrder, ["jan", "jan_2"])
        XCTAssertEqual(result.diagnostics.map(\.code), ["pivot.renamedColumns"])
        XCTAssertEqual(result.diagnostics.first?.severity, .warning)
    }

    func testDerivedColumnsUseMeasureType() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("region", ["East", "East"]),
            .strings("month", ["jan", "jan"]),
            .decimals("amount", [1.5, 2.5])
        ])
        let average = try await runOperation(
            pivot(keys: ["region"], "month", value: "amount",
                  measure: AggregateMeasure(function: .average, column: "amount")),
            on: input,
            engine: engine
        )
        XCTAssertEqual(average.schema.map(\.type), [.string, .decimal])
        try await assertColumnValues(Double.self, engine: engine, handle: average.handle,
                                     column: "jan", equals: [2.0])
    }

    // MARK: - Limits and caching

    func testWideOutputWarnsButSucceeds() async throws {
        let engine = DataEngine()
        let values = (0..<51).map { "v\($0)" }
        let input = await makeHandle(engine, [
            .strings("key", Array(repeating: "a", count: 51)),
            .strings("bucket", values),
            .integers("value", Array(repeating: 1, count: 51))
        ])
        let result = try await runOperation(
            pivot(keys: ["key"], "bucket", value: "value",
                  measure: AggregateMeasure(function: .sum, column: "value")),
            on: input,
            engine: engine
        )
        XCTAssertEqual(result.columnCount, 52) // key + 51
        XCTAssertEqual(result.diagnostics.map(\.code), ["pivot.wideOutput"])
    }

    func testTooManyColumnsIsAnError() async throws {
        let engine = DataEngine()
        let values = (0..<1_001).map { "v\($0)" }
        let input = await makeHandle(engine, [
            .strings("key", Array(repeating: "a", count: 1_001)),
            .strings("bucket", values),
            .integers("value", Array(repeating: 1, count: 1_001))
        ])
        do {
            _ = try await runOperation(
                pivot(keys: ["key"], "bucket", value: "value",
                      measure: AggregateMeasure(function: .sum, column: "value")),
                on: input,
                engine: engine
            )
            XCTFail("Expected pivot.tooManyColumns")
        } catch let error as ExecutionError {
            XCTAssertTrue(error.localizedDescription.contains("at most 1000"))
        }
    }

    func testGraphRunCachesAndConfigurationChangeInvalidates() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("region", ["East", "West"]),
            .strings("month", ["jan", "feb"]),
            .integers("amount", [1, 2])
        ])
        let source = makeNode(.input, title: "sales")
        var pivotNode = makeNode(
            .pivot,
            operation: .pivot(
                keyColumns: ["region"],
                pivotColumn: "month",
                valueColumn: "amount",
                measure: AggregateMeasure(function: .sum, column: "amount")
            )
        )
        let output = makeNode(.output)
        var graph = makeGraph(
            nodes: [source, pivotNode, output],
            edges: [
                (source: source.id, target: pivotNode.id),
                (source: pivotNode.id, target: output.id)
            ]
        )
        let execution = ExecutionEngine(dataEngine: engine)

        let first = await execution.execute(
            graph: graph, bindings: [source.id: input], targets: [output.id]
        )
        let firstPivot = try XCTUnwrap(first.results[pivotNode.id])
        XCTAssertFalse(firstPivot.isCached)
        XCTAssertEqual(firstPivot.columnOrder, ["region", "feb", "jan"])

        let second = await execution.execute(
            graph: graph, bindings: [source.id: input], targets: [output.id]
        )
        XCTAssertTrue(try XCTUnwrap(second.results[pivotNode.id]).isCached)

        // Changing only the pivot configuration invalidates the step and its
        // downstream; the source stays cached (same Operation-hash contract as
        // every other operation).
        pivotNode.operation = .pivot(
            keyColumns: ["region"],
            pivotColumn: "month",
            valueColumn: nil,
            measure: AggregateMeasure(function: .countStar)
        )
        graph.updateNode(pivotNode)

        let third = await execution.execute(
            graph: graph, bindings: [source.id: input], targets: [output.id]
        )
        XCTAssertTrue(try XCTUnwrap(third.results[source.id]).isCached)
        let changed = try XCTUnwrap(third.results[pivotNode.id])
        XCTAssertFalse(changed.isCached)
        XCTAssertEqual(changed.columnOrder, ["region", "feb", "jan"])
        XCTAssertFalse(try XCTUnwrap(third.results[output.id]).isCached)
    }

    func testRepeatedRunsAreDeterministic() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("region", ["East", "West", "East"]),
            .strings("month", ["mar", "jan", "feb"]),
            .integers("amount", [1, 2, 3])
        ])
        let operation = pivot(keys: ["region"], "month", value: "amount",
                              measure: AggregateMeasure(function: .sum, column: "amount"))

        let first = try await runOperation(operation, on: input, engine: engine)
        let second = try await runOperation(operation, on: input, engine: engine)

        XCTAssertEqual(second.columnOrder, first.columnOrder)
        XCTAssertEqual(second.rowCount, first.rowCount)
        try await assertColumnValues(Int.self, engine: engine, handle: second.handle,
                                     column: "jan", equals: [nil, 2])
    }
}
