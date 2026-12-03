// DataPrep Studio — DomainTests (P5): TASK-P5-001 aggregate plan contract.
// Spec references: DPS-SSD-001 §4.7 (aggregate naming/type), §6.4 (semantics).
//
// These tests pin the deterministic naming/type rules and the persisted v3
// vocabulary (schema version bump lives in PersistenceTests/SchemaV3Tests).

import Foundation
import XCTest
@testable import Domain

final class AggregatePlanTests: XCTestCase {

    private let schema: [ColumnSpec] = [
        ColumnSpec(name: "region", type: .string),
        ColumnSpec(name: "status", type: .string),
        ColumnSpec(name: "total", type: .decimal),
        ColumnSpec(name: "qty", type: .integer),
        ColumnSpec(name: "when", type: .date)
    ]

    func testPlanKeepsConfiguredOrderAndDerivesNamesAndTypes() throws {
        let plan = try AggregatePlan.make(
            groupBy: ["region", "status"],
            measures: [
                AggregateMeasure(function: .countStar),
                AggregateMeasure(function: .count, column: "total"),
                AggregateMeasure(function: .countDistinct, column: "status"),
                AggregateMeasure(function: .sum, column: "total"),
                AggregateMeasure(function: .average, column: "total"),
                AggregateMeasure(function: .min, column: "when"),
                AggregateMeasure(function: .max, column: "qty")
            ],
            inputSchema: schema
        )

        XCTAssertEqual(plan.outputNames, [
            "region", "status", "count", "count_total", "count_distinct_status",
            "sum_total", "avg_total", "min_when", "max_qty"
        ])
        XCTAssertEqual(plan.schema.map(\.type), [
            .string, .string, .integer, .integer, .integer,
            .decimal, .decimal, .date, .integer
        ])
        XCTAssertEqual(plan.groupColumns.map(\.name), ["region", "status"])
        // Group columns keep the input spec (type/name); measures are nullable
        // only for sum/average/min/max.
        XCTAssertFalse(plan.schema[2].nullable) // count(*)
        XCTAssertFalse(plan.schema[3].nullable) // count(column)
        XCTAssertTrue(plan.schema[5].nullable)  // sum
    }

    func testCollidingNamesGetDeterministicNumericSuffixes() throws {
        let collisionSchema: [ColumnSpec] = [
            ColumnSpec(name: "count", type: .string),
            ColumnSpec(name: "count_2", type: .string),
            ColumnSpec(name: "sum_total", type: .string),
            ColumnSpec(name: "total", type: .decimal)
        ]

        let plan = try AggregatePlan.make(
            groupBy: ["count", "count_2", "sum_total"],
            measures: [
                AggregateMeasure(function: .countStar),
                AggregateMeasure(function: .sum, column: "total"),
                AggregateMeasure(function: .count, column: "total")
            ],
            inputSchema: collisionSchema
        )

        XCTAssertEqual(plan.outputNames, [
            "count", "count_2", "sum_total", "count_3", "sum_total_2", "count_total"
        ])
        XCTAssertEqual(Set(plan.outputNames).count, plan.outputNames.count)
    }

    func testIntegerSumStaysIntegerWhileAverageIsDecimal() {
        XCTAssertEqual(AggregatePlan.resultType(function: .sum, input: .integer), .integer)
        XCTAssertEqual(AggregatePlan.resultType(function: .sum, input: .decimal), .decimal)
        XCTAssertEqual(AggregatePlan.resultType(function: .average, input: .integer), .decimal)
        XCTAssertEqual(AggregatePlan.resultType(function: .average, input: .decimal), .decimal)
        XCTAssertEqual(AggregatePlan.resultType(function: .min, input: .date), .date)
        XCTAssertEqual(AggregatePlan.resultType(function: .max, input: .string), .string)
        XCTAssertEqual(AggregatePlan.resultType(function: .countDistinct, input: .boolean), .integer)
        XCTAssertNil(AggregatePlan.resultType(function: .sum, input: .string))
        XCTAssertNil(AggregatePlan.resultType(function: .average, input: .boolean))
        XCTAssertNil(AggregatePlan.resultType(function: .min, input: .boolean))
        XCTAssertNil(AggregatePlan.resultType(function: .max, input: .boolean))
    }

    func testStructuralErrorsAreExplicit() {
        XCTAssertEqual(
            AggregatePlan.structuralError(groupBy: [], measures: [AggregateMeasure(function: .countStar)]),
            .noGroupColumns
        )
        XCTAssertEqual(
            AggregatePlan.structuralError(groupBy: [""], measures: [AggregateMeasure(function: .countStar)]),
            .emptyGroupColumn
        )
        XCTAssertEqual(
            AggregatePlan.structuralError(groupBy: ["a", "a"], measures: [AggregateMeasure(function: .countStar)]),
            .duplicateGroupColumn("a")
        )
        XCTAssertEqual(
            AggregatePlan.structuralError(groupBy: ["a"], measures: []),
            .noMeasures
        )
        XCTAssertEqual(
            AggregatePlan.structuralError(
                groupBy: ["a"],
                measures: [AggregateMeasure(function: .countStar, column: "total")]
            ),
            .invalidMeasureColumn(.countStar)
        )
        XCTAssertEqual(
            AggregatePlan.structuralError(
                groupBy: ["a"],
                measures: [AggregateMeasure(function: .sum)]
            ),
            .invalidMeasureColumn(.sum)
        )
        XCTAssertEqual(
            AggregatePlan.structuralError(
                groupBy: ["a"],
                measures: [
                    AggregateMeasure(function: .sum, column: "total"),
                    AggregateMeasure(function: .sum, column: "total")
                ]
            ),
            .duplicateMeasure(.sum, "total")
        )
        XCTAssertNil(
            AggregatePlan.structuralError(
                groupBy: ["a"],
                measures: [AggregateMeasure(function: .countStar)]
            )
        )
    }

    func testPlanReportsMissingColumnAndUnsupportedType() {
        XCTAssertThrowsError(try AggregatePlan.make(
            groupBy: ["ghost"],
            measures: [AggregateMeasure(function: .countStar)],
            inputSchema: schema
        )) { error in
            XCTAssertEqual(error as? AggregatePlanError, .columnNotFound("ghost"))
        }

        XCTAssertThrowsError(try AggregatePlan.make(
            groupBy: ["region"],
            measures: [AggregateMeasure(function: .sum, column: "status")],
            inputSchema: schema
        )) { error in
            XCTAssertEqual(error as? AggregatePlanError,
                           .unsupportedType(function: .sum, column: "status", type: .string))
        }
    }

    // MARK: - Persisted v3 vocabulary

    func testAggregateOperationCodableRoundTrip() throws {
        let operation = Domain.Operation.aggregate(
            groupBy: ["region"],
            measures: [
                AggregateMeasure(function: .countStar),
                AggregateMeasure(function: .sum, column: "total"),
                AggregateMeasure(function: .average, column: "qty"),
                AggregateMeasure(function: .countDistinct, column: "status")
            ]
        )

        let data = try JSONEncoder().encode(operation)
        let decoded = try JSONDecoder().decode(Domain.Operation.self, from: data)
        XCTAssertEqual(decoded, operation)
    }

    /// Pins the exact on-disk v3 shape: a v3 project written by this build must
    /// stay readable, and `count(*)` must not gain a `column` key.
    func testAggregateOperationDecodesFromPersistedJSONShape() throws {
        let json = #"{"aggregate":{"groupBy":["region"],"measures":[{"function":"countStar"},{"function":"sum","column":"total"}]}}"#
        let decoded = try JSONDecoder().decode(
            Domain.Operation.self,
            from: Data(json.utf8)
        )
        XCTAssertEqual(decoded, .aggregate(
            groupBy: ["region"],
            measures: [
                AggregateMeasure(function: .countStar),
                AggregateMeasure(function: .sum, column: "total")
            ]
        ))
    }
}
