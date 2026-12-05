// DataPrep Studio — DomainTests (P6): TASK-P6-002 pivot plan contract.
// Spec references: DPS-SSD-001 §4.7 (Pivot), §6.4 (type/null semantics).
// Contract source of truth: Sources/Domain/PivotPlan.swift (DEC-BRIEF-28).

import XCTest
import Domain

final class PivotPlanTests: XCTestCase {

    private let schema = [
        ColumnSpec(name: "region", type: .string),
        ColumnSpec(name: "month", type: .string),
        ColumnSpec(name: "amount", type: .decimal),
        ColumnSpec(name: "flag", type: .boolean),
        ColumnSpec(name: "jan", type: .integer)
    ]

    // MARK: - Structural validation

    func testStructuralValidation() {
        let measure = AggregateMeasure(function: .sum, column: "amount")

        XCTAssertEqual(
            PivotPlan.structuralError(keyColumns: [], pivotColumn: "month",
                                      valueColumn: "amount", measure: measure),
            .noKeyColumns
        )
        XCTAssertEqual(
            PivotPlan.structuralError(keyColumns: ["region", ""], pivotColumn: "month",
                                      valueColumn: "amount", measure: measure),
            .emptyColumnName
        )
        XCTAssertEqual(
            PivotPlan.structuralError(keyColumns: ["region", "region"], pivotColumn: "month",
                                      valueColumn: "amount", measure: measure),
            .duplicateKeyColumn("region")
        )
        XCTAssertEqual(
            PivotPlan.structuralError(keyColumns: ["region"], pivotColumn: "",
                                      valueColumn: "amount", measure: measure),
            .emptyPivotColumn
        )
        XCTAssertEqual(
            PivotPlan.structuralError(keyColumns: ["region"], pivotColumn: "month",
                                      valueColumn: "amount",
                                      measure: AggregateMeasure(function: .countStar)),
            .invalidValueColumn(.countStar)
        )
        XCTAssertEqual(
            PivotPlan.structuralError(keyColumns: ["region"], pivotColumn: "month",
                                      valueColumn: nil,
                                      measure: AggregateMeasure(function: .sum, column: nil)),
            .invalidValueColumn(.sum)
        )
        XCTAssertNil(
            PivotPlan.structuralError(keyColumns: ["region"], pivotColumn: "month",
                                      valueColumn: "amount", measure: measure)
        )
    }

    // MARK: - Resolution and output types

    func testMeasureOutputTypeFollowsAggregateContract() throws {
        let sum = try PivotPlan.make(
            keyColumns: ["region"], pivotColumn: "month", valueColumn: "amount",
            measure: AggregateMeasure(function: .sum, column: "amount"),
            inputSchema: schema
        )
        XCTAssertEqual(sum.measureType, .decimal)
        XCTAssertEqual(sum.keyColumns.map(\.name), ["region"])
        XCTAssertEqual(sum.pivotColumn.name, "month")
        XCTAssertEqual(sum.valueColumn?.name, "amount")

        let countStar = try PivotPlan.make(
            keyColumns: ["region"], pivotColumn: "month", valueColumn: nil,
            measure: AggregateMeasure(function: .countStar),
            inputSchema: schema
        )
        XCTAssertEqual(countStar.measureType, .integer)
        XCTAssertNil(countStar.valueColumn)

        let distinct = try PivotPlan.make(
            keyColumns: ["region"], pivotColumn: "month", valueColumn: "month",
            measure: AggregateMeasure(function: .countDistinct, column: "month"),
            inputSchema: schema
        )
        XCTAssertEqual(distinct.measureType, .integer)

        let minimum = try PivotPlan.make(
            keyColumns: ["region"], pivotColumn: "month", valueColumn: "jan",
            measure: AggregateMeasure(function: .min, column: "jan"),
            inputSchema: schema
        )
        XCTAssertEqual(minimum.measureType, .integer)
    }

    func testUnsupportedTypesAndMissingColumnsAreRejected() {
        XCTAssertThrowsError(try PivotPlan.make(
            keyColumns: ["region"], pivotColumn: "month", valueColumn: "region",
            measure: AggregateMeasure(function: .sum, column: "region"),
            inputSchema: schema
        )) { error in
            XCTAssertEqual(
                error as? PivotPlanError,
                .unsupportedType(function: .sum, column: "region", type: .string)
            )
        }

        XCTAssertThrowsError(try PivotPlan.make(
            keyColumns: ["region"], pivotColumn: "month", valueColumn: "flag",
            measure: AggregateMeasure(function: .max, column: "flag"),
            inputSchema: schema
        )) { error in
            XCTAssertEqual(
                error as? PivotPlanError,
                .unsupportedType(function: .max, column: "flag", type: .boolean)
            )
        }

        XCTAssertThrowsError(try PivotPlan.make(
            keyColumns: ["nope"], pivotColumn: "month", valueColumn: "amount",
            measure: AggregateMeasure(function: .sum, column: "amount"),
            inputSchema: schema
        )) { error in
            XCTAssertEqual(error as? PivotPlanError, .columnNotFound("nope"))
        }
    }

    // MARK: - Naming

    func testEmptyValueBecomesEmptyLabelAndSuffixesStayUnique() {
        XCTAssertEqual(PivotPlan.columnBaseName(forDisplayText: ""), "(empty)")
        XCTAssertEqual(PivotPlan.columnBaseName(forDisplayText: "jan"), "jan")

        var used: Set<String> = ["region"]
        XCTAssertEqual(PivotPlan.uniqueName("jan", used: &used), "jan")
        XCTAssertEqual(PivotPlan.uniqueName("jan", used: &used), "jan_2")
        XCTAssertEqual(PivotPlan.uniqueName("jan", used: &used), "jan_3")
        XCTAssertEqual(PivotPlan.uniqueName("region", used: &used), "region_2")
    }

    func testSchemaPutsKeysFirstAndDerivedColumnsNullable() throws {
        let plan = try PivotPlan.make(
            keyColumns: ["region"], pivotColumn: "month", valueColumn: "amount",
            measure: AggregateMeasure(function: .average, column: "amount"),
            inputSchema: schema
        )
        let output = plan.schema(derivedNames: ["jan", "feb"])
        XCTAssertEqual(output.map(\.name), ["region", "jan", "feb"])
        XCTAssertEqual(output.map(\.type), [.string, .decimal, .decimal])
        XCTAssertTrue(output[1].nullable)
        XCTAssertTrue(output[2].nullable)
    }

    // MARK: - Limits (DEC-BRIEF-28 D8)

    func testHardLimits() {
        XCTAssertEqual(
            PivotPlan.limitError(rowCount: 10, derivedColumnCount: 1_001, keyColumnCount: 1),
            .tooManyColumns(1_001)
        )
        // 200,000 rows × (1 key + 500 derived) = 100.2M cells > 100M.
        XCTAssertEqual(
            PivotPlan.limitError(rowCount: 200_000, derivedColumnCount: 500, keyColumnCount: 1),
            .tooManyCells(rows: 200_000, columns: 501)
        )
        XCTAssertNil(
            PivotPlan.limitError(rowCount: 1_000_000, derivedColumnCount: 12, keyColumnCount: 1)
        )
    }

    func testWideOutputWarningThresholds() {
        XCTAssertFalse(
            PivotPlan.isWideOutput(rowCount: 10, derivedColumnCount: 50, keyColumnCount: 1)
        )
        XCTAssertTrue(
            PivotPlan.isWideOutput(rowCount: 10, derivedColumnCount: 51, keyColumnCount: 1)
        )
        // Cell warning boundary with 50 derived + 1 key = 51 columns:
        // 190,000 × 51 = 9,690,000 (not > 10M) vs 200,000 × 51 = 10,200,000 (>).
        XCTAssertFalse(
            PivotPlan.isWideOutput(rowCount: 190_000, derivedColumnCount: 50, keyColumnCount: 1)
        )
        XCTAssertTrue(
            PivotPlan.isWideOutput(rowCount: 200_000, derivedColumnCount: 50, keyColumnCount: 1)
        )
    }
}
