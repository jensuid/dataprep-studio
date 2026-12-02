// DataPrep Studio — ExecutionTests (P3): TASK-P3-001.
// DAG contract tests: topological order, input bindings, signature cache,
// invalidation, disabled bypass, missing input, cycle, cancellation, progress,
// and source safety. No file I/O.

import Foundation
import XCTest
import Domain
import DataEngine
import Execution

final class ExecutionGraphTests: XCTestCase {

    // MARK: - Fixtures

    private func makeSource(_ engine: DataEngine) async -> (node: FlowNode, handle: ResultHandle) {
        let handle = await makeHandle(engine, [
            .integers("id", [1, 2, 3, 4]),
            .strings("name", ["Alice", "Bob", "Alice", "Carol"])
        ])
        return (makeNode(.input, title: "Source"), handle)
    }

    private func makeChain() -> (
        graph: FlowGraph,
        source: FlowNode,
        filter: FlowNode,
        select: FlowNode,
        output: FlowNode
    ) {
        let source = makeNode(.input, title: "Source")
        let filter = makeNode(
            .filter,
            title: "Filter",
            operation: .filter(column: "name", op: .equals, value: "Alice")
        )
        let select = makeNode(
            .selectColumns,
            title: "Select",
            operation: .selectColumns(columns: ["id", "name"])
        )
        let output = makeNode(.output, title: "Output")
        let graph = makeGraph(
            nodes: [source, filter, select, output],
            edges: [
                (source: source.id, target: filter.id),
                (source: filter.id, target: select.id),
                (source: select.id, target: output.id)
            ]
        )
        return (graph, source, filter, select, output)
    }

    // MARK: - Basic DAG

    func testThreeNodeChainExecutesInTopologicalOrder() async throws {
        let dataEngine = DataEngine()
        let source = await makeSource(dataEngine)
        let chain = makeChain()
        let execution = ExecutionEngine(dataEngine: dataEngine)

        let outcome = await execution.execute(
            graph: chain.graph,
            bindings: [chain.source.id: source.handle],
            targets: [chain.output.id]
        )

        XCTAssertFalse(outcome.cancelled)
        XCTAssertTrue(outcome.issues.isEmpty, "Unexpected issues: \(outcome.issues)")
        XCTAssertEqual(outcome.results.count, 4)
        XCTAssertEqual(outcome.statuses[chain.source.id], .succeeded)
        XCTAssertEqual(outcome.statuses[chain.filter.id], .succeeded)
        XCTAssertEqual(outcome.statuses[chain.select.id], .succeeded)
        XCTAssertEqual(outcome.statuses[chain.output.id], .succeeded)

        let filterResult = try XCTUnwrap(outcome.results[chain.filter.id])
        XCTAssertEqual(filterResult.rowCount, 2)
        let selectResult = try XCTUnwrap(outcome.results[chain.select.id])
        XCTAssertEqual(selectResult.columnOrder, ["id", "name"])
        let outputResult = try XCTUnwrap(outcome.results[chain.output.id])
        XCTAssertEqual(outputResult.handle, selectResult.handle)
        let outputRows = try await rowCount(dataEngine, outputResult.handle)
        XCTAssertEqual(outputRows, 2)
    }

    func testWholeGraphRunsWhenTargetsNil() async throws {
        let dataEngine = DataEngine()
        let source = await makeSource(dataEngine)
        let chain = makeChain()
        let execution = ExecutionEngine(dataEngine: dataEngine)

        let outcome = await execution.execute(
            graph: chain.graph,
            bindings: [chain.source.id: source.handle]
        )

        XCTAssertEqual(Set(outcome.statuses.keys), Set(chain.graph.nodes.keys))
        XCTAssertEqual(outcome.results.count, 4)
    }

    // MARK: - Cache

    func testSecondRunReusesCache() async throws {
        let dataEngine = DataEngine()
        let source = await makeSource(dataEngine)
        let chain = makeChain()
        let execution = ExecutionEngine(dataEngine: dataEngine)

        let first = await execution.execute(
            graph: chain.graph,
            bindings: [chain.source.id: source.handle],
            targets: [chain.output.id]
        )
        let second = await execution.execute(
            graph: chain.graph,
            bindings: [chain.source.id: source.handle],
            targets: [chain.output.id]
        )

        XCTAssertEqual(second.results.count, 4)
        for (id, result) in second.results {
            XCTAssertTrue(result.isCached, "Node \(id) should be cached")
            XCTAssertEqual(result.handle, first.results[id]?.handle)
        }
        XCTAssertGreaterThanOrEqual(second.durationMilliseconds, 0)
    }

    func testPositionChangeDoesNotInvalidateCache() async throws {
        let dataEngine = DataEngine()
        let source = await makeSource(dataEngine)
        var chain = makeChain()
        let execution = ExecutionEngine(dataEngine: dataEngine)

        _ = await execution.execute(
            graph: chain.graph,
            bindings: [chain.source.id: source.handle],
            targets: [chain.output.id]
        )

        var moved = chain.filter
        moved.position = PointCodable(x: 320, y: 180)
        chain.graph.updateNode(moved)

        let second = await execution.execute(
            graph: chain.graph,
            bindings: [chain.source.id: source.handle],
            targets: [chain.output.id]
        )
        for result in second.results.values {
            XCTAssertTrue(result.isCached)
        }
    }

    func testConfigurationChangeInvalidatesNodeAndDownstream() async throws {
        let dataEngine = DataEngine()
        let source = await makeSource(dataEngine)
        var chain = makeChain()
        let execution = ExecutionEngine(dataEngine: dataEngine)

        let first = await execution.execute(
            graph: chain.graph,
            bindings: [chain.source.id: source.handle],
            targets: [chain.output.id]
        )
        let oldFilterHandle = try XCTUnwrap(first.results[chain.filter.id]).handle
        let oldSelectHandle = try XCTUnwrap(first.results[chain.select.id]).handle

        var changed = chain.filter
        changed.operation = .filter(column: "name", op: .equals, value: "Bob")
        chain.graph.updateNode(changed)

        let second = await execution.execute(
            graph: chain.graph,
            bindings: [chain.source.id: source.handle],
            targets: [chain.output.id]
        )

        XCTAssertTrue(try XCTUnwrap(second.results[chain.source.id]).isCached)
        XCTAssertFalse(try XCTUnwrap(second.results[chain.filter.id]).isCached)
        XCTAssertFalse(try XCTUnwrap(second.results[chain.select.id]).isCached)
        XCTAssertFalse(try XCTUnwrap(second.results[chain.output.id]).isCached)
        XCTAssertEqual(try XCTUnwrap(second.results[chain.filter.id]).rowCount, 1)

        do {
            _ = try await dataEngine.dataset(handle: oldFilterHandle)
            XCTFail("Old filter handle should have been removed")
        } catch {}
        do {
            _ = try await dataEngine.dataset(handle: oldSelectHandle)
            XCTFail("Old select handle should have been removed")
        } catch {}
    }

    func testInvalidateDropsCachedResultsAndHandles() async throws {
        let dataEngine = DataEngine()
        let source = await makeSource(dataEngine)
        let chain = makeChain()
        let execution = ExecutionEngine(dataEngine: dataEngine)

        let first = await execution.execute(
            graph: chain.graph,
            bindings: [chain.source.id: source.handle],
            targets: [chain.output.id]
        )
        let oldHandle = try XCTUnwrap(first.results[chain.filter.id]).handle

        await execution.invalidate(nodes: [chain.filter.id, chain.select.id, chain.output.id])
        let cached = await execution.cachedResult(for: chain.filter.id)
        XCTAssertNil(cached)

        do {
            _ = try await dataEngine.dataset(handle: oldHandle)
            XCTFail("Invalidated handle should have been removed")
        } catch {}

        let second = await execution.execute(
            graph: chain.graph,
            bindings: [chain.source.id: source.handle],
            targets: [chain.output.id]
        )
        XCTAssertTrue(try XCTUnwrap(second.results[chain.source.id]).isCached)
        XCTAssertFalse(try XCTUnwrap(second.results[chain.filter.id]).isCached)
    }

    func testInvalidateAllKeepsBoundSourceAlive() async throws {
        let dataEngine = DataEngine()
        let source = await makeSource(dataEngine)
        let chain = makeChain()
        let execution = ExecutionEngine(dataEngine: dataEngine)

        _ = await execution.execute(
            graph: chain.graph,
            bindings: [chain.source.id: source.handle],
            targets: [chain.output.id]
        )

        await execution.invalidateAll()

        // Source safety: borrowed input bindings are never unpinned/removed.
        let (frame, _, _, _) = try await dataEngine.dataset(handle: source.handle)
        XCTAssertEqual(frame.rows.count, 4)
        let cached = await execution.cachedResult(for: chain.filter.id)
        XCTAssertNil(cached)
    }

    // MARK: - Validation / failures

    func testPartialRunIgnoresUnrelatedBranchIssues() async throws {
        let dataEngine = DataEngine()
        let source = await makeSource(dataEngine)
        let chain = makeChain()
        var graph = chain.graph
        let unrelated = makeNode(.input, title: "Unbound unrelated source")
        graph.addNode(unrelated)
        let execution = ExecutionEngine(dataEngine: dataEngine)

        let outcome = await execution.execute(
            graph: graph,
            bindings: [chain.source.id: source.handle],
            targets: [chain.output.id]
        )

        XCTAssertTrue(outcome.issues.isEmpty, "Unrelated branch leaked issues: \(outcome.issues)")
        XCTAssertEqual(outcome.results.count, 4)
        XCTAssertNil(outcome.statuses[unrelated.id])
    }

    func testCycleRejectedWithoutExecution() async throws {
        let a = makeNode(.filter, operation: .filter(column: "x", op: .equals, value: "1"))
        let b = makeNode(.selectColumns, operation: .selectColumns(columns: ["x"]))
        let graph = makeGraph(
            nodes: [a, b],
            edges: [
                (source: a.id, target: b.id),
                (source: b.id, target: a.id)
            ]
        )
        let execution = ExecutionEngine(dataEngine: DataEngine())

        let outcome = await execution.execute(graph: graph, bindings: [:])
        XCTAssertTrue(outcome.results.isEmpty)
        XCTAssertTrue(outcome.statuses.isEmpty)
        XCTAssertFalse(outcome.cancelled)
        XCTAssertTrue(outcome.issues.contains { $0.code == "graph.cycle" && $0.severity == .error })
    }

    func testMissingInputIsWarningAndIdle() async throws {
        let filter = makeNode(
            .filter,
            operation: .filter(column: "name", op: .equals, value: "Alice")
        )
        let graph = makeGraph(nodes: [filter])
        let execution = ExecutionEngine(dataEngine: DataEngine())

        let issues = await execution.validate(graph: graph, bindings: [:])
        XCTAssertTrue(issues.contains { $0.code == "inputs.missing" && $0.severity == .warning })
        XCTAssertFalse(issues.contains { $0.severity == .error })

        let outcome = await execution.execute(graph: graph, bindings: [:])
        XCTAssertEqual(outcome.statuses[filter.id], .idle)
        XCTAssertTrue(outcome.results.isEmpty)
        XCTAssertTrue(outcome.issues.contains { $0.code == "inputs.missing" })
    }

    func testOverCapacityIsError() async throws {
        let dataEngine = DataEngine()
        let first = await makeHandle(dataEngine, [.strings("name", ["Alice"])])
        let second = await makeHandle(dataEngine, [.strings("name", ["Bob"])])
        let a = makeNode(.input, title: "A")
        let b = makeNode(.input, title: "B")
        let filter = makeNode(
            .filter,
            operation: .filter(column: "name", op: .equals, value: "Alice")
        )
        let graph = makeGraph(
            nodes: [a, b, filter],
            edges: [
                (source: a.id, target: filter.id),
                (source: b.id, target: filter.id)
            ]
        )
        let execution = ExecutionEngine(dataEngine: dataEngine)

        let outcome = await execution.execute(
            graph: graph,
            bindings: [a.id: first, b.id: second],
            targets: [filter.id]
        )
        XCTAssertEqual(outcome.statuses[filter.id], .failed)
        XCTAssertTrue(outcome.issues.contains { $0.code == "inputs.excess" && $0.severity == .error })
    }

    func testUnboundInputFailsDownstreamAsStale() async throws {
        let execution = ExecutionEngine(dataEngine: DataEngine())
        let chain = makeChain()

        let outcome = await execution.execute(
            graph: chain.graph,
            bindings: [:],
            targets: [chain.output.id]
        )

        XCTAssertEqual(outcome.statuses[chain.source.id], .failed)
        XCTAssertEqual(outcome.statuses[chain.filter.id], .stale)
        XCTAssertEqual(outcome.statuses[chain.select.id], .stale)
        XCTAssertEqual(outcome.statuses[chain.output.id], .stale)
        XCTAssertTrue(outcome.results.isEmpty)
        XCTAssertTrue(outcome.issues.contains { $0.code == "input.unbound" })
        XCTAssertTrue(outcome.issues.contains { $0.code == "upstream.failed" })
        let lastError = await execution.lastError(for: chain.source.id)
        XCTAssertNotNil(lastError)
    }

    func testOperationFailureBlocksDownstream() async throws {
        let dataEngine = DataEngine()
        let source = await makeSource(dataEngine)
        let filter = makeNode(
            .filter,
            operation: .filter(column: "id", op: .greaterThan, value: "not-a-number")
        )
        let output = makeNode(.output, title: "Output")
        let graph = makeGraph(
            nodes: [source.node, filter, output],
            edges: [
                (source: source.node.id, target: filter.id),
                (source: filter.id, target: output.id)
            ]
        )
        let execution = ExecutionEngine(dataEngine: dataEngine)

        let outcome = await execution.execute(
            graph: graph,
            bindings: [source.node.id: source.handle],
            targets: [output.id]
        )

        XCTAssertEqual(outcome.statuses[source.node.id], .succeeded)
        XCTAssertEqual(outcome.statuses[filter.id], .failed)
        XCTAssertEqual(outcome.statuses[output.id], .stale)
        XCTAssertNil(outcome.results[filter.id])
        XCTAssertNil(outcome.results[output.id])
        XCTAssertTrue(outcome.issues.contains { $0.code == "filter.invalidComparison" })
        XCTAssertTrue(outcome.issues.contains { $0.code == "upstream.failed" })
        let lastError = await execution.lastError(for: filter.id)
        XCTAssertNotNil(lastError)
    }

    func testValidateConfigurationMismatch() async throws {
        let input = makeNode(.input, title: "Input")
        let filter = makeNode(.filter, operation: .selectColumns(columns: ["name"]))
        var graph = makeGraph(
            nodes: [input, filter],
            edges: [(source: input.id, target: filter.id)]
        )
        let execution = ExecutionEngine(dataEngine: DataEngine())

        let issues = await execution.validate(
            graph: graph,
            bindings: [input.id: ResultHandle()]
        )
        XCTAssertTrue(issues.contains { $0.code == "operation.kindMismatch" && $0.severity == .error })

        var invalidOperation = filter
        invalidOperation.operation = .filter(column: "", op: .equals, value: "x")
        graph.updateNode(invalidOperation)
        let configIssues = await execution.validate(
            graph: graph,
            bindings: [input.id: ResultHandle()]
        )
        XCTAssertTrue(configIssues.contains { $0.code == "operation.invalidConfiguration" })
    }

    // MARK: - Disabled / output

    func testDisabledNodeBypassesWithInfoDiagnostic() async throws {
        let dataEngine = DataEngine()
        let source = await makeSource(dataEngine)
        let filter = makeNode(
            .filter,
            title: "Disabled filter",
            operation: .filter(column: "name", op: .equals, value: "Alice"),
            enabled: false
        )
        let graph = makeGraph(
            nodes: [source.node, filter],
            edges: [(source: source.node.id, target: filter.id)]
        )
        let execution = ExecutionEngine(dataEngine: dataEngine)

        let outcome = await execution.execute(
            graph: graph,
            bindings: [source.node.id: source.handle],
            targets: [filter.id]
        )

        XCTAssertEqual(outcome.statuses[filter.id], .disabled)
        let result = try XCTUnwrap(outcome.results[filter.id])
        XCTAssertEqual(result.handle, source.handle)
        XCTAssertEqual(result.rowCount, 4)
        XCTAssertTrue(result.diagnostics.contains {
            $0.code == "disabled.bypass" && $0.severity == .info
        })

        let second = await execution.execute(
            graph: graph,
            bindings: [source.node.id: source.handle],
            targets: [filter.id]
        )
        XCTAssertEqual(second.statuses[filter.id], .disabled)
        XCTAssertTrue(try XCTUnwrap(second.results[filter.id]).isCached)
    }

    func testOutputNodePassesThrough() async throws {
        let dataEngine = DataEngine()
        let source = await makeSource(dataEngine)
        let select = makeNode(.selectColumns, operation: .selectColumns(columns: ["name"]))
        let output = makeNode(.output, title: "Output")
        let graph = makeGraph(
            nodes: [source.node, select, output],
            edges: [
                (source: source.node.id, target: select.id),
                (source: select.id, target: output.id)
            ]
        )
        let execution = ExecutionEngine(dataEngine: dataEngine)

        let outcome = await execution.execute(
            graph: graph,
            bindings: [source.node.id: source.handle],
            targets: [output.id]
        )
        let selectResult = try XCTUnwrap(outcome.results[select.id])
        let outputResult = try XCTUnwrap(outcome.results[output.id])
        XCTAssertEqual(outputResult.handle, selectResult.handle)
        XCTAssertEqual(outputResult.columnOrder, ["name"])
        XCTAssertEqual(outputResult.summary.outputRows, selectResult.rowCount)
    }

    // MARK: - Cancellation

    func testCancelBeforeRunIsDeterministic() async throws {
        let dataEngine = DataEngine()
        let source = await makeSource(dataEngine)
        let chain = makeChain()
        let execution = ExecutionEngine(dataEngine: dataEngine)
        await execution.cancel()

        let outcome = await execution.execute(
            graph: chain.graph,
            bindings: [chain.source.id: source.handle],
            targets: [chain.output.id]
        )

        XCTAssertTrue(outcome.cancelled)
        XCTAssertTrue(outcome.results.isEmpty)
        XCTAssertEqual(outcome.statuses.count, 4)
        XCTAssertTrue(outcome.statuses.values.allSatisfy { $0 == .cancelled })
    }

    func testCancelDuringRunKeepsCompletedResults() async throws {
        let dataEngine = DataEngine()
        let source = await makeSource(dataEngine)
        let execution = ExecutionEngine(dataEngine: dataEngine)

        // A long chain maximizes the chance the cooperative cancel lands
        // between nodes. The test accepts a cancelled run or a partial run;
        // the pre-cancel test above is the deterministic contract.
        var nodes: [FlowNode] = [source.node]
        var edges: [(source: NodeID, target: NodeID)] = []
        var previous = source.node
        for index in 0..<40 {
            let step = makeNode(
                .filter,
                title: "Step \(index)",
                operation: .filter(column: "id", op: .greaterThan, value: "0")
            )
            nodes.append(step)
            edges.append((source: previous.id, target: step.id))
            previous = step
        }
        let graph = makeGraph(nodes: nodes, edges: edges)
        let lastNodeID = previous.id

        let task = Task {
            await execution.execute(
                graph: graph,
                bindings: [source.node.id: source.handle],
                targets: [lastNodeID]
            )
        }
        await Task.yield()
        await execution.cancel()
        let outcome = await task.value

        XCTAssertTrue(
            outcome.cancelled || outcome.results.count < nodes.count || outcome.statuses.values.contains(.cancelled),
            "Expected cancellation or a partial run, got \(outcome.results.count)/\(nodes.count) results"
        )
        if outcome.cancelled {
            XCTAssertLessThanOrEqual(outcome.results.count, nodes.count)
        }
    }

    // MARK: - Progress

    private final class ProgressRecorder: @unchecked Sendable {
        private let lock = NSLock()
        private var events: [(NodeID, NodeExecutionStatus)] = []

        func record(_ nodeID: NodeID, _ status: NodeExecutionStatus) {
            lock.lock()
            events.append((nodeID, status))
            lock.unlock()
        }

        func snapshot() -> [(NodeID, NodeExecutionStatus)] {
            lock.lock()
            defer { lock.unlock() }
            return events
        }
    }

    func testProgressReportsQueuedAndRunningPerNode() async throws {
        let dataEngine = DataEngine()
        let source = await makeSource(dataEngine)
        let chain = makeChain()
        let execution = ExecutionEngine(dataEngine: dataEngine)
        let recorder = ProgressRecorder()

        let outcome = await execution.execute(
            graph: chain.graph,
            bindings: [chain.source.id: source.handle],
            targets: [chain.output.id],
            progress: { nodeID, status in
                recorder.record(nodeID, status)
            }
        )

        XCTAssertEqual(outcome.results.count, 4)
        let events = recorder.snapshot()
        let queued = events.filter { $0.1 == .queued }.map(\.0)
        let running = events.filter { $0.1 == .running }.map(\.0)
        XCTAssertEqual(Set(queued), Set(chain.graph.nodes.keys))
        XCTAssertEqual(Set(running), Set(chain.graph.nodes.keys))
        if let firstRunning = events.firstIndex(where: { $0.1 == .running }) {
            let queuedAfterRunning = events.dropFirst(firstRunning).filter { $0.1 == .queued }
            XCTAssertTrue(queuedAfterRunning.isEmpty)
        }
    }

    // MARK: - Execute-operation array overload

    func testExecuteOperationArrayOverloadSupportsJoin() async throws {
        let dataEngine = DataEngine()
        let left = await makeHandle(dataEngine, [
            .integers("id", [1, 2]),
            .strings("name", ["L1", "L2"])
        ])
        let right = await makeHandle(dataEngine, [
            .integers("id", [2]),
            .strings("label", ["R2"])
        ])
        let execution = ExecutionEngine(dataEngine: dataEngine)

        let result = try await execution.executeOperation(
            .join(kind: .inner, keys: [JoinKeyPair(leftColumn: "id", rightColumn: "id")]),
            on: [left, right],
            nodeID: UUID()
        )

        XCTAssertEqual(result.rowCount, 1)
        try await assertColumnValues(Int.self, engine: dataEngine, handle: result.handle,
                                     column: "id", equals: [2])
        try await assertColumnValues(String.self, engine: dataEngine, handle: result.handle,
                                     column: "label", equals: ["R2"])
        XCTAssertNotNil(result.joinDiagnostics)
    }
}
