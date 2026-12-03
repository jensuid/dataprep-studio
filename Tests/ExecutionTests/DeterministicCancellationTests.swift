// DataPrep Studio — deterministic mid-run cancellation (TASK-P4-008).
// @testable so the test can install the before-node hook (production leaves it
// nil). Asserts the contract the P3 gate could only test with timing luck:
// the node in flight finishes, no partial result for cancelled nodes, and the
// outcome is `cancelled` — deterministically.

import XCTest
import Domain
import DataEngine
@testable import Execution

final class DeterministicCancellationTests: XCTestCase {
    func testCancelAtSecondNodeKeepsCompletedAndCancelsRest() async throws {
        let engine = DataEngine(memoryBudgetBytes: 64 * 1024 * 1024, maxPreviewRows: 50)
        let handle = await makeHandle(engine, [
            .integers("id", [1, 2, 3, 4]),
            .strings("status", ["paid", "pending", "paid", "paid"]),
        ])
        let input = makeNode(.input, title: "input")
        let first = makeNode(.filter, title: "first",
                             operation: .filter(column: "status", op: .equals, value: "paid"))
        let second = makeNode(.filter, title: "second",
                              operation: .filter(column: "status", op: .equals, value: "paid"))
        let third = makeNode(.filter, title: "third",
                             operation: .filter(column: "status", op: .equals, value: "paid"))
        let graph = makeGraph(nodes: [input, first, second, third], edges: [
            (input.id, first.id), (first.id, second.id), (second.id, third.id),
        ])
        let execution = ExecutionEngine(dataEngine: engine)
        await execution.setBeforeNodeHookForTesting { nodeID in
            nodeID == second.id
        }

        let outcome = await execution.execute(graph: graph,
                                              bindings: [input.id: handle],
                                              targets: [third.id])
        XCTAssertTrue(outcome.cancelled)
        XCTAssertEqual(outcome.statuses[first.id], .succeeded)
        XCTAssertEqual(outcome.statuses[second.id], .succeeded,
                       "the in-flight node finishes; cancellation is between nodes")
        XCTAssertEqual(outcome.statuses[third.id], .cancelled)
        XCTAssertNil(outcome.results[third.id], "no partial result is published")
        XCTAssertNotNil(outcome.results[first.id])
        XCTAssertNotNil(outcome.results[second.id])
    }

    func testHookOnlyTriggersOnceAndRunCanContinueAfterReset() async throws {
        let engine = DataEngine()
        let handle = await makeHandle(engine, [.integers("id", [1, 2])])
        let input = makeNode(.input)
        let filter = makeNode(.filter,
                              operation: .filter(column: "id", op: .greaterThan, value: "0"))
        let graph = makeGraph(nodes: [input, filter], edges: [(input.id, filter.id)])
        let execution = ExecutionEngine(dataEngine: engine)
        await execution.setBeforeNodeHookForTesting { _ in true }
        let outcome = await execution.execute(graph: graph,
                                              bindings: [input.id: handle],
                                              targets: [filter.id])
        XCTAssertTrue(outcome.cancelled)
        XCTAssertEqual(outcome.statuses[filter.id], .cancelled)
        await execution.setBeforeNodeHookForTesting(nil)
        let again = await execution.execute(graph: graph,
                                            bindings: [input.id: handle],
                                            targets: [filter.id])
        XCTAssertFalse(again.cancelled)
        XCTAssertEqual(again.statuses[filter.id], .succeeded)
    }
}
