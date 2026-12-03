// DataPrep Studio — DomainTests (P5): TASK-P5-002 unpivot plan contract.
// Spec references: DPS-SSD-001 §4.7 (Pivot/Unpivot), §6.4 (type/null semantics).
//
// These tests pin the deterministic output order, naming/collision rules, type
// fallback and the persisted v4 vocabulary (schema bump lives in
// PersistenceTests/SchemaV4Tests and the v3 regression in SchemaV3Tests).

import Foundation
import XCTest
@testable import Domain

final class UnpivotPlanTests: XCTestCase {

    private let schema: [ColumnSpec] = [
        ColumnSpec(name: "id", type: .string),
        ColumnSpec(name: "region", type: .string),
        ColumnSpec(name: "jan", type: .integer),
        ColumnSpec(name: "feb", type: .integer),
        ColumnSpec(name: "note", type: .string)
    ]

    func testPlanKeepsIdentifierOrderThenNameAndValue() throws {
        let plan = try UnpivotPlan.make(
            columns: ["feb", "jan"],
            nameColumn: "month",
            valueColumn: "amount",
            inputSchema: schema
        )

        // Unselected columns keep their input order even though `feb`/`jan`
        // are configured out of order; selected order only drives row order.
        XCTAssertEqual(plan.identifierColumns.map(\.name), ["id", "region", "note"])
        XCTAssertEqual(plan.selectedColumnNames, ["feb", "jan"])
        XCTAssertEqual(plan.outputNames, ["id", "region", "note", "month", "amount"])
        XCTAssertEqual(plan.schema.map(\.type),
                       [.string, .string, .string, .string, .integer])
        XCTAssertEqual(plan.valueColumn.type, .integer)
        XCTAssertFalse(plan.usesStringFallback)
        XCTAssertFalse(plan.nameColumn.nullable)
        XCTAssertTrue(plan.valueColumn.nullable)
    }

    func testSelectingEveryColumnLeavesNoIdentifiers() throws {
        let plan = try UnpivotPlan.make(
            columns: ["id", "region", "jan", "feb", "note"],
            nameColumn: "field",
            valueColumn: "value",
            inputSchema: schema
        )

        XCTAssertTrue(plan.identifierColumns.isEmpty)
        XCTAssertEqual(plan.outputNames, ["field", "value"])
        XCTAssertEqual(plan.valueColumn.type, .string, "mixed selected types fall back to string")
    }

    func testMixedTypesFallBackToString() throws {
        let plan = try UnpivotPlan.make(
            columns: ["jan", "note"],
            nameColumn: "field",
            valueColumn: "value",
            inputSchema: schema
        )

        XCTAssertTrue(plan.usesStringFallback)
        XCTAssertEqual(plan.valueColumn.type, .string)
    }

    func testNameAndValueCollisionsGetDeterministicSuffixes() throws {
        let collisionSchema: [ColumnSpec] = [
            ColumnSpec(name: "name", type: .string),
            ColumnSpec(name: "name_2", type: .string),
            ColumnSpec(name: "name_3", type: .string),
            ColumnSpec(name: "value", type: .string),
            ColumnSpec(name: "jan", type: .integer),
            ColumnSpec(name: "feb", type: .integer)
        ]

        let plan = try UnpivotPlan.make(
            columns: ["jan", "feb"],
            nameColumn: "name",
            valueColumn: "value",
            inputSchema: collisionSchema
        )

        // Name allocation order is name then value, against every input name
        // (selected columns count as occupied too).
        XCTAssertEqual(plan.outputNames,
                       ["name", "name_2", "name_3", "value", "name_4", "value_2"])
        XCTAssertEqual(Set(plan.outputNames).count, plan.outputNames.count)
    }

    func testNameFallsBackToSuffixButValueDoesNotWhenFree() throws {
        let collisionSchema: [ColumnSpec] = [
            ColumnSpec(name: "name", type: .string),
            ColumnSpec(name: "jan", type: .integer),
            ColumnSpec(name: "feb", type: .integer)
        ]

        let plan = try UnpivotPlan.make(
            columns: ["jan", "feb"],
            nameColumn: "name",
            valueColumn: "value",
            inputSchema: collisionSchema
        )

        XCTAssertEqual(plan.outputNames, ["name", "name_2", "value"])
    }

    func testStructuralErrorsAreExplicit() {
        XCTAssertEqual(
            UnpivotPlan.structuralError(columns: [], nameColumn: "name", valueColumn: "value"),
            .noColumns
        )
        XCTAssertEqual(
            UnpivotPlan.structuralError(columns: [""], nameColumn: "name", valueColumn: "value"),
            .emptyColumnName
        )
        XCTAssertEqual(
            UnpivotPlan.structuralError(columns: ["a", "a"], nameColumn: "name", valueColumn: "value"),
            .duplicateColumn("a")
        )
        XCTAssertEqual(
            UnpivotPlan.structuralError(columns: ["a"], nameColumn: "", valueColumn: "value"),
            .emptyNameColumn
        )
        XCTAssertEqual(
            UnpivotPlan.structuralError(columns: ["a"], nameColumn: "name", valueColumn: ""),
            .emptyValueColumn
        )
        XCTAssertEqual(
            UnpivotPlan.structuralError(columns: ["a"], nameColumn: "same", valueColumn: "same"),
            .nameAndValueConflict
        )
        XCTAssertNil(
            UnpivotPlan.structuralError(columns: ["a"], nameColumn: "name", valueColumn: "value")
        )
    }

    func testPlanReportsMissingColumn() {
        XCTAssertThrowsError(try UnpivotPlan.make(
            columns: ["ghost"],
            nameColumn: "name",
            valueColumn: "value",
            inputSchema: schema
        )) { error in
            XCTAssertEqual(error as? UnpivotPlanError, .columnNotFound("ghost"))
        }
    }

    // MARK: - Persisted v4 vocabulary

    func testUnpivotOperationCodableRoundTrip() throws {
        let operation = Domain.Operation.unpivot(
            columns: ["jan", "feb"],
            nameColumn: "month",
            valueColumn: "amount"
        )

        let data = try JSONEncoder().encode(operation)
        let decoded = try JSONDecoder().decode(Domain.Operation.self, from: data)
        XCTAssertEqual(decoded, operation)
    }

    /// Pins the exact on-disk v4 shape so a v4 project written by this build
    /// stays readable.
    func testUnpivotOperationDecodesFromPersistedJSONShape() throws {
        let json = #"{"unpivot":{"columns":["jan","feb"],"nameColumn":"month","valueColumn":"amount"}}"#
        let decoded = try JSONDecoder().decode(
            Domain.Operation.self,
            from: Data(json.utf8)
        )
        XCTAssertEqual(decoded, .unpivot(
            columns: ["jan", "feb"],
            nameColumn: "month",
            valueColumn: "amount"
        ))
    }
}
