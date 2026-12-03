// DataPrep Studio — ExecutionTests (P5): TASK-P5-001 aggregate contract.
// Spec references: DPS-SSD-001 §4.7 (Aggregate), §6.4 (type/null semantics).
//
// Oracles are hand-computed from the fixture below (deterministic, no
// intuition): every expected number in this file follows from the documented
// contract in Domain/AggregatePlan.swift and docs/phase-5/p5-001-aggregate.md.

import Foundation
import XCTest
import Domain
import DataEngine
import Execution

final class AggregateOperationTests: XCTestCase {

    // MARK: - Fixtures

    /// Five rows, three groups in first-appearance order: East, West, NULL.
    ///   East:   paid 10.5 qty 2 / refunded 5.5 qty 1
    ///   West:   paid 20.0 qty 3 / NULL   4.0  qty NULL
    ///   NULL:   paid NULL   qty 5
    private func makeSalesFixture(_ engine: DataEngine) async -> ResultHandle {
        await makeHandle(engine, [
            .strings("region", ["East", "West", "East", nil, "West"]),
            .strings("status", ["paid", "paid", "refunded", "paid", nil]),
            .decimals("total", [10.5, 20.0, 5.5, nil, 4.0]),
            .integers("qty", [2, 3, 1, 5, nil])
        ])
    }

    // MARK: - count / count distinct / null semantics

    func testCountStarVersusCountColumnVersusCountDistinct() async throws {
        let engine = DataEngine()
        let input = await makeSalesFixture(engine)

        let result = try await runOperation(
            .aggregate(groupBy: ["region"], measures: [
                AggregateMeasure(function: .countStar),
                AggregateMeasure(function: .count, column: "total"),
                AggregateMeasure(function: .countDistinct, column: "status")
            ]),
            on: input,
            engine: engine
        )

        XCTAssertEqual(result.columnOrder, ["region", "count", "count_total", "count_distinct_status"])
        XCTAssertEqual(result.rowCount, 3)
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "region", equals: ["East", "West", nil])
        // count(*) counts every row, including rows whose measured column is NULL.
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "count", equals: [2, 2, 1])
        // count(column) ignores NULL (NULL region's total is NULL → 0).
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "count_total", equals: [2, 2, 0])
        // count distinct ignores NULL; East has paid+refunded (2), West has paid (1).
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "count_distinct_status", equals: [2, 1, 1])
        XCTAssertTrue(result.diagnostics.contains {
            $0.code == "aggregate.nullGroupKeys" && $0.severity == .warning
        })
        XCTAssertEqual(result.summary.inputRows, [5])
        XCTAssertEqual(result.summary.outputRows, 3)
        XCTAssertEqual(result.summary.rowsRemoved, 2)
    }

    func testEmptyStringIsAValueDistinctFromNull() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("category", ["a", "a", nil, nil]),
            .strings("text", ["", nil, "", "x"])
        ])

        let result = try await runOperation(
            .aggregate(groupBy: ["category"], measures: [
                AggregateMeasure(function: .countStar),
                AggregateMeasure(function: .count, column: "text"),
                AggregateMeasure(function: .countDistinct, column: "text")
            ]),
            on: input,
            engine: engine
        )

        // Group "a": row1 text "" (non-NULL), row2 NULL.
        // NULL group: row3 "" and row4 "x" (two distinct non-NULL values).
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "category", equals: ["a", nil])
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "count", equals: [2, 2])
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "count_text", equals: [1, 2])
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "count_distinct_text", equals: [1, 2])
    }

    // MARK: - sum / average / min / max

    func testSumAverageMinMaxNullsPerGroup() async throws {
        let engine = DataEngine()
        let input = await makeSalesFixture(engine)

        let result = try await runOperation(
            .aggregate(groupBy: ["region"], measures: [
                AggregateMeasure(function: .sum, column: "total"),
                AggregateMeasure(function: .average, column: "total"),
                AggregateMeasure(function: .min, column: "total"),
                AggregateMeasure(function: .max, column: "total")
            ]),
            on: input,
            engine: engine
        )

        XCTAssertEqual(result.columnOrder,
                       ["region", "sum_total", "avg_total", "min_total", "max_total"])
        // East: 10.5 + 5.5 = 16.0, avg 8.0, min 5.5, max 10.5.
        // West: 20.0 + 4.0 = 24.0, avg 12.0, min 4.0, max 20.0.
        // NULL group: the only total is NULL → every measure is NULL, never 0.
        try await assertColumnValues(Double.self, engine: engine, handle: result.handle,
                                     column: "sum_total", equals: [16.0, 24.0, nil])
        try await assertColumnValues(Double.self, engine: engine, handle: result.handle,
                                     column: "avg_total", equals: [8.0, 12.0, nil])
        try await assertColumnValues(Double.self, engine: engine, handle: result.handle,
                                     column: "min_total", equals: [5.5, 4.0, nil])
        try await assertColumnValues(Double.self, engine: engine, handle: result.handle,
                                     column: "max_total", equals: [10.5, 20.0, nil])
    }

    func testMeasureWithNoValuesAnywhereIsNullAndReported() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("region", ["East", "West"]),
            .decimals("total", [nil, nil])
        ])

        let result = try await runOperation(
            .aggregate(groupBy: ["region"], measures: [
                AggregateMeasure(function: .sum, column: "total")
            ]),
            on: input,
            engine: engine
        )

        try await assertColumnValues(Double.self, engine: engine, handle: result.handle,
                                     column: "sum_total", equals: [nil, nil])
        let diagnostic = try XCTUnwrap(result.diagnostics.first { $0.code == "aggregate.nullMeasure" })
        XCTAssertEqual(diagnostic.severity, .info)
        XCTAssertTrue(diagnostic.message.contains("sum_total"))
    }

    func testIntegerSumKeepsIntegerTypeAndAvgIsDecimal() async throws {
        let engine = DataEngine()
        let input = await makeSalesFixture(engine)

        let result = try await runOperation(
            .aggregate(groupBy: ["region"], measures: [
                AggregateMeasure(function: .sum, column: "qty"),
                AggregateMeasure(function: .average, column: "qty")
            ]),
            on: input,
            engine: engine
        )

        XCTAssertEqual(result.schema.map(\.name), ["region", "sum_qty", "avg_qty"])
        XCTAssertEqual(result.schema.map(\.type), [.string, .integer, .decimal])
        // East: 2+1=3; West: 3 (NULL ignored); NULL group: 5.
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "sum_qty", equals: [3, 3, 5])
        try await assertColumnValues(Double.self, engine: engine, handle: result.handle,
                                     column: "avg_qty", equals: [1.5, 3.0, 5.0])
    }

    func testMinMaxStringAndDateOrdering() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("group", ["a", "a", "b"]),
            .strings("label", ["zeta", "alpha", nil]),
            .dates("when", [utcDate(2026, 3, 1), utcDate(2026, 1, 15), utcDate(2024, 12, 31)])
        ])

        let result = try await runOperation(
            .aggregate(groupBy: ["group"], measures: [
                AggregateMeasure(function: .min, column: "label"),
                AggregateMeasure(function: .max, column: "label"),
                AggregateMeasure(function: .min, column: "when"),
                AggregateMeasure(function: .max, column: "when")
            ]),
            on: input,
            engine: engine
        )

        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "min_label", equals: ["alpha", nil])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "max_label", equals: ["zeta", nil])
        try await assertColumnValues(Date.self, engine: engine, handle: result.handle,
                                     column: "min_when",
                                     equals: [utcDate(2026, 1, 15), utcDate(2024, 12, 31)])
        try await assertColumnValues(Date.self, engine: engine, handle: result.handle,
                                     column: "max_when",
                                     equals: [utcDate(2026, 3, 1), utcDate(2024, 12, 31)])
        XCTAssertEqual(result.schema.first { $0.name == "min_when" }?.type, .date)
    }

    func testIntegerSumOverflowIsAnErrorNotWraparound() async {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("group", ["a", "a"]),
            .integers("qty", [Int.max, 1])
        ])

        await assertThrowsExecutionError({ error in
            if case .aggregateOverflow(let column) = error { return column == "qty" }
            return false
        }) {
            try await runOperation(
                .aggregate(groupBy: ["group"], measures: [
                    AggregateMeasure(function: .sum, column: "qty")
                ]),
                on: input,
                engine: engine
            )
        }
    }

    // MARK: - Grouping determinism / keys

    func testGroupOrderFollowsFirstAppearanceAndMultiColumnKeys() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("region", ["East", "West", "East", "East"]),
            .strings("status", ["paid", "paid", "refunded", "paid"]),
            .integers("qty", [1, 2, 3, 4])
        ])

        let result = try await runOperation(
            .aggregate(groupBy: ["region", "status"], measures: [
                AggregateMeasure(function: .countStar),
                AggregateMeasure(function: .sum, column: "qty")
            ]),
            on: input,
            engine: engine
        )

        XCTAssertEqual(result.rowCount, 3)
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "region", equals: ["East", "West", "East"])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "status", equals: ["paid", "paid", "refunded"])
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "count", equals: [2, 1, 1])
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "sum_qty", equals: [5, 2, 3])
    }

    func testNullKeyPartsAreDistinctPerGroupColumn() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("region", ["East", nil, "East"]),
            .strings("status", [nil, "paid", "paid"]),
            .integers("qty", [1, 2, 3])
        ])

        let result = try await runOperation(
            .aggregate(groupBy: ["region", "status"], measures: [
                AggregateMeasure(function: .countStar)
            ]),
            on: input,
            engine: engine
        )

        // NULL is a key value per column: (East,NULL), (NULL,paid) and
        // (East,paid) are three distinct groups, in first-appearance order.
        XCTAssertEqual(result.rowCount, 3)
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "region", equals: ["East", nil, "East"])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "status", equals: [nil, "paid", "paid"])
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "count", equals: [1, 1, 1])
    }

    func testEmptyInputProducesEmptyGroupsAndDiagnostic() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("region", []),
            .decimals("total", [])
        ])

        let result = try await runOperation(
            .aggregate(groupBy: ["region"], measures: [
                AggregateMeasure(function: .countStar),
                AggregateMeasure(function: .sum, column: "total")
            ]),
            on: input,
            engine: engine
        )

        XCTAssertEqual(result.rowCount, 0)
        XCTAssertEqual(result.columnOrder, ["region", "count", "sum_total"])
        XCTAssertEqual(result.columnCount, 3)
        XCTAssertTrue(result.diagnostics.contains {
            $0.code == "aggregate.emptyInput" && $0.severity == .info
        })
        XCTAssertEqual(result.summary.outputRows, 0)
    }

    func testOutputNameCollisionWithGroupColumnGetsSuffix() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("sum_total", ["East", "West"]),
            .decimals("total", [1.5, 2.5])
        ])

        let result = try await runOperation(
            .aggregate(groupBy: ["sum_total"], measures: [
                AggregateMeasure(function: .sum, column: "total")
            ]),
            on: input,
            engine: engine
        )

        XCTAssertEqual(result.columnOrder, ["sum_total", "sum_total_2"])
        try await assertColumnValues(Double.self, engine: engine, handle: result.handle,
                                     column: "sum_total_2", equals: [1.5, 2.5])
    }

    // MARK: - Determinism

    func testSameConfigurationProducesIdenticalOutput() async throws {
        let engine = DataEngine()
        let input = await makeSalesFixture(engine)
        let operation = DataOperation.aggregate(groupBy: ["region"], measures: [
            AggregateMeasure(function: .countStar),
            AggregateMeasure(function: .countDistinct, column: "status"),
            AggregateMeasure(function: .sum, column: "total"),
            AggregateMeasure(function: .min, column: "qty")
        ])

        let first = try await runOperation(operation, on: input, engine: engine)
        let second = try await runOperation(operation, on: input, engine: engine)

        XCTAssertEqual(first.columnOrder, second.columnOrder)
        XCTAssertEqual(first.schema, second.schema)
        for column in first.columnOrder {
            switch first.schema.first(where: { $0.name == column })?.type {
            case .string:
                try await assertColumnValues(String.self, engine: engine, handle: first.handle,
                                             column: column,
                                             equals: try await columnValues(String.self, engine: engine,
                                                                            handle: second.handle,
                                                                            column: column))
            case .integer:
                try await assertColumnValues(Int.self, engine: engine, handle: first.handle,
                                             column: column,
                                             equals: try await columnValues(Int.self, engine: engine,
                                                                            handle: second.handle,
                                                                            column: column))
            case .decimal:
                try await assertColumnValues(Double.self, engine: engine, handle: first.handle,
                                             column: column,
                                             equals: try await columnValues(Double.self, engine: engine,
                                                                            handle: second.handle,
                                                                            column: column))
            default:
                XCTFail("Unexpected aggregate output type for \(column)")
            }
        }
    }

    // MARK: - Errors / validation

    func testMissingGroupAndMeasureColumnsThrowColumnNotFound() async {
        let engine = DataEngine()
        let input = await makeSalesFixture(engine)

        await assertThrowsExecutionError({ error in
            if case .columnNotFound(let column) = error { return column == "ghost" }
            return false
        }) {
            try await runOperation(
                .aggregate(groupBy: ["ghost"], measures: [
                    AggregateMeasure(function: .countStar)
                ]),
                on: input,
                engine: engine
            )
        }

        await assertThrowsExecutionError({ error in
            if case .columnNotFound(let column) = error { return column == "missing" }
            return false
        }) {
            try await runOperation(
                .aggregate(groupBy: ["region"], measures: [
                    AggregateMeasure(function: .sum, column: "missing")
                ]),
                on: input,
                engine: engine
            )
        }
    }

    func testUnsupportedAggregationsAreRejected() async {
        let engine = DataEngine()
        let input = await makeSalesFixture(engine)

        // sum of text
        await assertThrowsExecutionError({ error in
            if case .invalidConfiguration(let message) = error {
                return message.contains("Sum needs a number column")
            }
            return false
        }) {
            try await runOperation(
                .aggregate(groupBy: ["region"], measures: [
                    AggregateMeasure(function: .sum, column: "status")
                ]),
                on: input,
                engine: engine
            )
        }

        // min/max of boolean (no invented ordering)
        let flags = await makeHandle(engine, [
            .strings("group", ["a"]),
            .booleans("flag", [true])
        ])
        await assertThrowsExecutionError({ error in
            if case .invalidConfiguration(let message) = error {
                return message.contains("Min cannot aggregate column 'flag'")
            }
            return false
        }) {
            try await runOperation(
                .aggregate(groupBy: ["group"], measures: [
                    AggregateMeasure(function: .min, column: "flag")
                ]),
                on: flags,
                engine: engine
            )
        }
    }

    func testStructuralConfigurationErrors() async {
        let engine = DataEngine()
        let input = await makeSalesFixture(engine)

        let invalid: [(Domain.Operation, String)] = [
            (.aggregate(groupBy: [], measures: [AggregateMeasure(function: .countStar)]),
             "Choose at least one Group By column."),
            (.aggregate(groupBy: ["region"], measures: []),
             "Add at least one aggregation."),
            (.aggregate(groupBy: ["region"], measures: [
                AggregateMeasure(function: .countStar, column: "total")
             ]), "count(*) does not take a column"),
            (.aggregate(groupBy: ["region"], measures: [
                AggregateMeasure(function: .sum)
             ]), "Choose a column for sum."),
            (.aggregate(groupBy: ["region"], measures: [
                AggregateMeasure(function: .sum, column: "total"),
                AggregateMeasure(function: .sum, column: "total")
             ]), "is listed more than once"),
            (.aggregate(groupBy: ["region", "region"], measures: [
                AggregateMeasure(function: .countStar)
             ]), "Group By column 'region' is listed more than once.")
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

    func testAggregateGraphRunAndConfigurationInvalidatesCache() async throws {
        let engine = DataEngine()
        let input = await makeSalesFixture(engine)
        let source = makeNode(.input, title: "sales")
        var aggregate = makeNode(.aggregate, operation: .aggregate(groupBy: ["region"], measures: [
            AggregateMeasure(function: .countStar)
        ]))
        let output = makeNode(.output)
        var graph = makeGraph(
            nodes: [source, aggregate, output],
            edges: [
                (source: source.id, target: aggregate.id),
                (source: aggregate.id, target: output.id)
            ]
        )
        let execution = ExecutionEngine(dataEngine: engine)

        let first = await execution.execute(
            graph: graph,
            bindings: [source.id: input],
            targets: [output.id]
        )
        XCTAssertEqual(first.statuses[aggregate.id], .succeededWithWarnings)
        let aggregateResult = try XCTUnwrap(first.results[aggregate.id])
        XCTAssertEqual(aggregateResult.rowCount, 3)
        XCTAssertEqual(aggregateResult.columnOrder, ["region", "count"])
        XCTAssertFalse(aggregateResult.isCached)

        let second = await execution.execute(
            graph: graph,
            bindings: [source.id: input],
            targets: [output.id]
        )
        XCTAssertTrue(try XCTUnwrap(second.results[aggregate.id]).isCached)
        XCTAssertTrue(try XCTUnwrap(second.results[output.id]).isCached)

        // Changing only the aggregate configuration must invalidate the step and
        // its downstream, while the input stays cached.
        aggregate.operation = .aggregate(groupBy: ["region"], measures: [
            AggregateMeasure(function: .sum, column: "total")
        ])
        graph.updateNode(aggregate)

        let third = await execution.execute(
            graph: graph,
            bindings: [source.id: input],
            targets: [output.id]
        )
        XCTAssertTrue(try XCTUnwrap(third.results[source.id]).isCached)
        let changed = try XCTUnwrap(third.results[aggregate.id])
        XCTAssertFalse(changed.isCached)
        XCTAssertEqual(changed.columnOrder, ["region", "sum_total"])
        XCTAssertFalse(try XCTUnwrap(third.results[output.id]).isCached)
    }

    func testValidateRejectsAggregateKindMismatchAndBadConfiguration() async {
        let engine = DataEngine()
        let execution = ExecutionEngine(dataEngine: engine)

        let mismatch = makeNode(.aggregate, operation: .filter(column: "x", op: .equals, value: "1"))
        let mismatchGraph = makeGraph(nodes: [mismatch])
        let mismatchIssues = await execution.validate(graph: mismatchGraph, bindings: [:])
        XCTAssertTrue(mismatchIssues.contains {
            $0.code == "operation.kindMismatch" && $0.nodeID == mismatch.id
        })

        let invalid = makeNode(.aggregate, operation: .aggregate(groupBy: [], measures: []))
        let invalidGraph = makeGraph(nodes: [invalid])
        let invalidIssues = await execution.validate(graph: invalidGraph, bindings: [:])
        XCTAssertTrue(invalidIssues.contains {
            $0.code == "operation.invalidConfiguration" && $0.nodeID == invalid.id
        })
        XCTAssertFalse(invalidIssues.contains { $0.code == "operation.kindMismatch" })
    }
}
