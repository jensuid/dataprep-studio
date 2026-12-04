// DataPrep Studio — ExecutionTests (P5): TASK-P5-007 right/full outer join.
//
// Semantics under test:
// - right keeps every right row; unmatched right rows get NULL left columns.
// - full keeps every left row (matched pairs + unmatched left) followed by
//   right-only rows in right row order (Q-C5 deterministic order).
// - NULL keys never match on either side; duplicate keys still expand pairs.
// - Collision rules are unchanged: a right join key is dropped when the left
//   has the same name, other collisions get `_right`.
// - The C2 challenge fixture (400 orders / 180 customers) yields the numbers
//   the FROZEN addendum publishes: 180 (all right), 427 (both sides), 153
//   matched, 247/27 unmatched.

import Foundation
import XCTest
import Domain
import DataEngine
import Execution

final class JoinRightFullTests: XCTestCase {

    private func joinColumns() -> ([TestColumn], [TestColumn]) {
        let left: [TestColumn] = [
            .integers("id", [1, 2, 3, nil]),
            .strings("name", ["L1", "L2", "L3", "LN"])
        ]
        let right: [TestColumn] = [
            .integers("id", [1, 1, 4, nil]),
            .strings("label", ["R1a", "R1b", "R4", "RN"])
        ]
        return (left, right)
    }

    // MARK: - Right

    func testRightKeepsEveryRightRowInRightOrder() async throws {
        let engine = DataEngine()
        let (leftColumns, rightColumns) = joinColumns()
        let left = await makeHandle(engine, leftColumns)
        let right = await makeHandle(engine, rightColumns)

        let result = try await runOperation(
            .join(kind: .right, keys: [JoinKeyPair(leftColumn: "id", rightColumn: "id")]),
            on: [left, right],
            engine: engine
        )

        // Matched pairs (L1 × R1a,R1b) then right-only rows (R4, RN).
        XCTAssertEqual(result.columnOrder, ["id", "name", "label"])
        XCTAssertEqual(result.rowCount, 4)
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "id", equals: [1, 1, nil, nil])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "name", equals: ["L1", "L1", nil, nil])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "label", equals: ["R1a", "R1b", "R4", "RN"])

        let diagnostics = try XCTUnwrap(result.joinDiagnostics)
        XCTAssertEqual(diagnostics.leftRows, 4)
        XCTAssertEqual(diagnostics.rightRows, 4)
        XCTAssertEqual(diagnostics.matchedLeftRows, 1)
        XCTAssertEqual(diagnostics.unmatchedLeftRows, 3)
        XCTAssertEqual(diagnostics.unmatchedRightRows, 2)
        XCTAssertEqual(diagnostics.outputRows, 4)
        XCTAssertEqual(diagnostics.duplicateRightKeys, 1)
        XCTAssertEqual(result.summary.rowsAdded, 0)
        XCTAssertEqual(result.summary.rowsRemoved, 0)
    }

    func testRightEmptyLeftKeepsAllRightRows() async throws {
        let engine = DataEngine()
        let left = await makeHandle(engine, [
            .integers("id", [Int?]()),
            .strings("name", [String?]())
        ])
        let right = await makeHandle(engine, [
            .integers("rid", [7, 8]),
            .strings("label", ["R7", "R8"])
        ])

        let result = try await runOperation(
            .join(kind: .right, keys: [JoinKeyPair(leftColumn: "id", rightColumn: "rid")]),
            on: [left, right],
            engine: engine
        )

        XCTAssertEqual(result.rowCount, 2)
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "name", equals: [nil, nil])
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "rid", equals: [7, 8])
        let diagnostics = try XCTUnwrap(result.joinDiagnostics)
        XCTAssertEqual(diagnostics.matchedLeftRows, 0)
        XCTAssertEqual(diagnostics.unmatchedLeftRows, 0)
        XCTAssertEqual(diagnostics.unmatchedRightRows, 2)
    }

    func testRightAllKeysNull() async throws {
        let engine = DataEngine()
        let left = await makeHandle(engine, [.integers("id", [nil, nil])])
        let right = await makeHandle(engine, [.integers("id", [nil])])

        let result = try await runOperation(
            .join(kind: .right, keys: [JoinKeyPair(leftColumn: "id", rightColumn: "id")]),
            on: [left, right],
            engine: engine
        )

        XCTAssertEqual(result.rowCount, 1)
        let diagnostics = try XCTUnwrap(result.joinDiagnostics)
        XCTAssertEqual(diagnostics.matchedLeftRows, 0)
        XCTAssertEqual(diagnostics.unmatchedLeftRows, 2)
        XCTAssertEqual(diagnostics.unmatchedRightRows, 1)
        XCTAssertEqual(result.columnCount, 1) // right key dropped (same name)
    }

    // MARK: - Full

    func testFullKeepsBothSidesLeftDrivenThenRightOnly() async throws {
        let engine = DataEngine()
        let (leftColumns, rightColumns) = joinColumns()
        let left = await makeHandle(engine, leftColumns)
        let right = await makeHandle(engine, rightColumns)

        let result = try await runOperation(
            .join(kind: .full, keys: [JoinKeyPair(leftColumn: "id", rightColumn: "id")]),
            on: [left, right],
            engine: engine
        )

        XCTAssertEqual(result.rowCount, 7)
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "id", equals: [1, 1, 2, 3, nil, nil, nil])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "name", equals: ["L1", "L1", "L2", "L3", "LN", nil, nil])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "label", equals: ["R1a", "R1b", nil, nil, nil, "R4", "RN"])

        let diagnostics = try XCTUnwrap(result.joinDiagnostics)
        XCTAssertEqual(diagnostics.matchedLeftRows, 1)
        XCTAssertEqual(diagnostics.unmatchedLeftRows, 3)
        XCTAssertEqual(diagnostics.unmatchedRightRows, 2)
        XCTAssertEqual(diagnostics.outputRows, 7)
        XCTAssertEqual(result.summary.rowsAdded, 3)
        XCTAssertEqual(result.summary.rowsRemoved, 0)
    }

    func testFullBothEmpty() async throws {
        let engine = DataEngine()
        let left = await makeHandle(engine, [.integers("id", [Int?]())])
        let right = await makeHandle(engine, [.integers("id", [Int?]())])

        let result = try await runOperation(
            .join(kind: .full, keys: [JoinKeyPair(leftColumn: "id", rightColumn: "id")]),
            on: [left, right],
            engine: engine
        )

        XCTAssertEqual(result.rowCount, 0)
        let diagnostics = try XCTUnwrap(result.joinDiagnostics)
        XCTAssertEqual(diagnostics.unmatchedLeftRows, 0)
        XCTAssertEqual(diagnostics.unmatchedRightRows, 0)
        XCTAssertEqual(diagnostics.outputRows, 0)
    }

    func testFullAllKeysNullKeepsEveryRow() async throws {
        let engine = DataEngine()
        let left = await makeHandle(engine, [
            .integers("id", [nil, nil]),
            .strings("name", ["a", "b"])
        ])
        let right = await makeHandle(engine, [
            .integers("id", [nil]),
            .strings("label", ["r"])
        ])

        let result = try await runOperation(
            .join(kind: .full, keys: [JoinKeyPair(leftColumn: "id", rightColumn: "id")]),
            on: [left, right],
            engine: engine
        )

        XCTAssertEqual(result.rowCount, 3)
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "name", equals: ["a", "b", nil])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "label", equals: [nil, nil, "r"])
    }

    // MARK: - Duplicates / collisions

    func testRightAndFullManyToManyWarning() async throws {
        let engine = DataEngine()
        let left = await makeHandle(engine, [
            .integers("id", [1, 1]),
            .strings("name", ["A", "B"])
        ])
        let right = await makeHandle(engine, [
            .integers("id", [1, 1]),
            .strings("label", ["x", "y"])
        ])

        for kind in [JoinKind.right, .full] {
            let result = try await runOperation(
                .join(kind: kind, keys: [JoinKeyPair(leftColumn: "id", rightColumn: "id")]),
                on: [left, right],
                engine: engine
            )
            XCTAssertEqual(result.rowCount, 4, "\(kind)")
            let diagnostics = try XCTUnwrap(result.joinDiagnostics)
            XCTAssertTrue(diagnostics.isManyToMany, "\(kind)")
            XCTAssertTrue(result.diagnostics.contains {
                $0.code == "join.manyToMany" && $0.severity == .warning
            }, "\(kind)")
        }
    }

    func testRightKeepsDifferentKeyNameAndCollisionSuffix() async throws {
        let engine = DataEngine()
        let left = await makeHandle(engine, [
            .integers("id", [1]),
            .strings("name", ["left-name"])
        ])
        let right = await makeHandle(engine, [
            .integers("user_id", [1]),
            .strings("name", ["right-name"])
        ])

        let result = try await runOperation(
            .join(kind: .right, keys: [JoinKeyPair(leftColumn: "id", rightColumn: "user_id")]),
            on: [left, right],
            engine: engine
        )

        XCTAssertEqual(result.columnOrder, ["id", "name", "user_id", "name_right"])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "name_right", equals: ["right-name"])
    }

    // MARK: - C2 fixture parity

    func testC2OrdersCustomersRightAndFull() async throws {
        let engine = DataEngine()

        let orderIDs = (1...400).map { 100_000 + $0 }
        let customerIDs = (1...400).map { 5_000 + ($0 * 13) % 480 }
        let left = await makeHandle(engine, [
            .integers("order_id", orderIDs),
            .integers("customer_id", customerIDs),
            .strings("status", (1...400).map { ["paid", "refunded", "pending"][$0 % 3] })
        ])

        let rightIDs = (1...180).map { 5_000 + $0 }
        let right = await makeHandle(engine, [
            .integers("customer_id", rightIDs),
            .strings("name", (1...180).map { "customer_\($0)" }),
            .strings("region", (1...180).map { "region_\($0 % 6)" })
        ])

        let rightJoin = try await runOperation(
            .join(kind: .right, keys: [JoinKeyPair(leftColumn: "customer_id", rightColumn: "customer_id")]),
            on: [left, right],
            engine: engine
        )
        XCTAssertEqual(rightJoin.rowCount, 180)
        XCTAssertEqual(rightJoin.columnCount, 5) // left 3 + right 3 - 1 dropped key
        let rightDiagnostics = try XCTUnwrap(rightJoin.joinDiagnostics)
        XCTAssertEqual(rightDiagnostics.matchedLeftRows, 153)
        XCTAssertEqual(rightDiagnostics.unmatchedLeftRows, 247)
        XCTAssertEqual(rightDiagnostics.unmatchedRightRows, 27)
        XCTAssertEqual(rightDiagnostics.outputRows, 180)

        let fullJoin = try await runOperation(
            .join(kind: .full, keys: [JoinKeyPair(leftColumn: "customer_id", rightColumn: "customer_id")]),
            on: [left, right],
            engine: engine
        )
        XCTAssertEqual(fullJoin.rowCount, 427)
        let fullDiagnostics = try XCTUnwrap(fullJoin.joinDiagnostics)
        XCTAssertEqual(fullDiagnostics.matchedLeftRows, 153)
        XCTAssertEqual(fullDiagnostics.unmatchedLeftRows, 247)
        XCTAssertEqual(fullDiagnostics.unmatchedRightRows, 27)
        XCTAssertEqual(fullDiagnostics.outputRows, 427)
        XCTAssertEqual(fullJoin.summary.rowsAdded, 27)

        // Left/inner parity is unchanged by the added kinds.
        let leftJoin = try await runOperation(
            .join(kind: .left, keys: [JoinKeyPair(leftColumn: "customer_id", rightColumn: "customer_id")]),
            on: [left, right],
            engine: engine
        )
        XCTAssertEqual(leftJoin.rowCount, 400)
        let innerJoin = try await runOperation(
            .join(kind: .inner, keys: [JoinKeyPair(leftColumn: "customer_id", rightColumn: "customer_id")]),
            on: [left, right],
            engine: engine
        )
        XCTAssertEqual(innerJoin.rowCount, 153)
    }
}
