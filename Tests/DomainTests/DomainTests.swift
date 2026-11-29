// DataPrep Studio — Domain unit tests (spec §12.1; TASK-P1-002).
// Coverage here: graph cycle detection, port compatibility (direction + input
// counts), topological ordering, dirty propagation (§5.5), connect rules.
// Operation semantics (filter, join, dedupe, …) are engine-level and covered
// from TASK-P1-004 per the P1 test matrix.

import XCTest
@testable import Domain

final class DomainTests: XCTestCase {
    // MARK: Helpers

    private func node(_ kind: NodeKind, _ title: String = "") -> FlowNode {
        FlowNode(title: title.isEmpty ? String(describing: kind) : title, kind: kind)
    }

    private func graph(_ kinds: NodeKind...) -> (FlowGraph, [NodeID]) {
        var g = FlowGraph()
        let ids = kinds.map { k in let n = node(k) ; g.addNode(n) ; return n.id }
        return (g, ids)
    }

    /// `Result<Void, _>` is not Equatable (Void has no conformance) — use these.
    private func assertSuccess(_ r: Result<Void, GraphValidationError>,
                               file: StaticString = #filePath, line: UInt = #line) {
        guard case .success = r else {
            return XCTFail("expected success, got \(r)", file: file, line: line)
        }
    }

    private func failure(of r: Result<Void, GraphValidationError>) -> GraphValidationError? {
        if case .failure(let e) = r { return e }
        return nil
    }

    // MARK: Port compatibility — direction (spec §3.3)

    func testConnectRejectsOutputNodeAsSource() {
        var (g, ids) = graph(.input, .output)
        XCTAssertEqual(failure(of: g.connect(source: ids[1], target: ids[0])), .outputNodeCannotBeSource(ids[1]))
    }

    func testConnectRejectsInputNodeAsTarget() {
        var (g, ids) = graph(.input, .filter)
        XCTAssertEqual(failure(of: g.connect(source: ids[1], target: ids[0])), .inputNodeCannotBeTarget(ids[0]))
    }

    func testConnectAcceptsValidChain() {
        var (g, ids) = graph(.input, .filter, .output)
        assertSuccess(g.connect(source: ids[0], target: ids[1]))
        assertSuccess(g.connect(source: ids[1], target: ids[2]))
        XCTAssertEqual(g.inputs(of: ids[2]), [ids[1]])
    }

    // MARK: Port compatibility — input counts (spec §3.3, §4.6)

    func testConnectAllowsJoinBuiltIncrementally() {
        // Review finding 1: join with one input is under construction, not invalid.
        var (g, ids) = graph(.input, .input, .join)
        assertSuccess(g.connect(source: ids[0], target: ids[2]))
        assertSuccess(g.connect(source: ids[1], target: ids[2]))
        XCTAssertEqual(g.inputs(of: ids[2]).count, 2)
    }

    func testConnectRejectsThirdInputToJoin() {
        var (g, ids) = graph(.input, .input, .input, .join)
        assertSuccess(g.connect(source: ids[0], target: ids[3]))
        assertSuccess(g.connect(source: ids[1], target: ids[3]))
        XCTAssertEqual(failure(of: g.connect(source: ids[2], target: ids[3])),
                       .incompatibleInputCount(node: ids[3], kind: .join, required: 2, found: 3))
        XCTAssertEqual(g.inputs(of: ids[3]).count, 2, "rejected edge must not be stored")
    }

    func testConnectRejectsSecondInputToSingleInputNode() {
        var (g, ids) = graph(.input, .input, .filter)
        assertSuccess(g.connect(source: ids[0], target: ids[2]))
        XCTAssertEqual(failure(of: g.connect(source: ids[1], target: ids[2])),
                       .incompatibleInputCount(node: ids[2], kind: .filter, required: 1, found: 2))
    }

    func testValidatorFlagsIncompleteJoin() {
        // Full-graph validation still reports a join with fewer than 2 inputs.
        var (g, ids) = graph(.input, .join)
        assertSuccess(g.connect(source: ids[0], target: ids[1]))
        XCTAssertFalse(g.edges.isEmpty)
        XCTAssertTrue(GraphValidator.validate(graph: g).contains(.incompatibleInputCount(node: ids[1], kind: .join, required: 2, found: 1)))
    }

    func testValidatorAcceptsTwoInputJoin() {
        var (g, ids) = graph(.input, .input, .join)
        assertSuccess(g.connect(source: ids[0], target: ids[2]))
        assertSuccess(g.connect(source: ids[1], target: ids[2]))
        XCTAssertTrue(GraphValidator.validate(graph: g).isEmpty)
    }

    // MARK: Duplicate edges / missing nodes

    func testConnectRejectsDuplicateEdge() {
        var (g, ids) = graph(.input, .filter)
        assertSuccess(g.connect(source: ids[0], target: ids[1]))
        XCTAssertEqual(failure(of: g.connect(source: ids[0], target: ids[1])),
                       .duplicateEdge(source: ids[0], target: ids[1]))
        XCTAssertEqual(g.edges.count, 1)
    }

    func testConnectRejectsUnknownNode() {
        var (g, ids) = graph(.input, .filter)
        let unknown1 = UUID(), unknown2 = UUID()
        XCTAssertEqual(failure(of: g.connect(source: unknown1, target: ids[1])), .nodeNotFound(unknown1))
        XCTAssertEqual(failure(of: g.connect(source: ids[0], target: unknown2)), .nodeNotFound(unknown2))
    }

    // MARK: Cycle detection (spec §12.1)

    func testConnectRejectsDirectCycle() {
        var (g, ids) = graph(.filter, .filter)
        assertSuccess(g.connect(source: ids[0], target: ids[1]))
        XCTAssertEqual(failure(of: g.connect(source: ids[1], target: ids[0])), .cycleDetected)
        XCTAssertEqual(g.edges.count, 1)
    }

    func testConnectRejectsTransitiveCycle() {
        var (g, ids) = graph(.filter, .filter, .filter)
        assertSuccess(g.connect(source: ids[0], target: ids[1]))
        assertSuccess(g.connect(source: ids[1], target: ids[2]))
        XCTAssertEqual(failure(of: g.connect(source: ids[2], target: ids[0])), .cycleDetected)
    }

    func testValidatorDetectsCycleConstructedDirectly() {
        // validate() must catch cycles even if edges were placed without connect().
        var g = FlowGraph()
        let a = node(.filter) ; g.addNode(a) ; let aID = a.id
        let b = node(.filter) ; g.addNode(b) ; let bID = b.id
        g.addEdgeUnsafe(source: aID, target: bID)
        g.addEdgeUnsafe(source: bID, target: aID)
        XCTAssertTrue(GraphValidator.validate(graph: g).contains(.cycleDetected))
        XCTAssertTrue(GraphValidator.hasCycle(graph: g))
    }

    func testValidatorCleanOnDiamondGraph() {
        // input → filter(a) → union ; input → filter(b) → union ; union → output
        var (g, ids) = graph(.input, .filter, .filter, .union, .output)
        assertSuccess(g.connect(source: ids[0], target: ids[1]))
        assertSuccess(g.connect(source: ids[0], target: ids[2]))
        assertSuccess(g.connect(source: ids[1], target: ids[3]))
        assertSuccess(g.connect(source: ids[2], target: ids[3]))
        assertSuccess(g.connect(source: ids[3], target: ids[4]))
        XCTAssertTrue(GraphValidator.validate(graph: g).isEmpty)
    }

    // MARK: Topological ordering (spec §12.1)

    func testTopologicalOrderAncestorsFirst() {
        var (g, ids) = graph(.input, .filter, .output)
        assertSuccess(g.connect(source: ids[0], target: ids[1]))
        assertSuccess(g.connect(source: ids[1], target: ids[2]))
        XCTAssertEqual(g.topologicalOrder(target: ids[2]), [ids[0], ids[1], ids[2]])
    }

    func testTopologicalOrderReturnsNilOnCycle() {
        var g = FlowGraph()
        let a = node(.filter) ; g.addNode(a) ; let aID = a.id
        let b = node(.filter) ; g.addNode(b) ; let bID = b.id
        g.addEdgeUnsafe(source: aID, target: bID)
        g.addEdgeUnsafe(source: bID, target: aID)
        XCTAssertNil(g.topologicalOrder(target: aID))
    }

    // MARK: Dirty propagation (spec §5.5)

    func testDirtySetConfigurationChangedIncludesNodeAndDownstream() {
        var (g, ids) = graph(.input, .filter, .output)
        assertSuccess(g.connect(source: ids[0], target: ids[1]))
        assertSuccess(g.connect(source: ids[1], target: ids[2]))
        let dirty = g.dirtySet(for: .configurationChanged(ids[1]))
        XCTAssertEqual(dirty, [ids[1], ids[2]])
    }

    func testDirtySetPositionChangedIsEmpty() {
        // Display-only change MUST NOT invalidate data results (spec §5.5).
        var (g, ids) = graph(.input, .filter)
        assertSuccess(g.connect(source: ids[0], target: ids[1]))
        XCTAssertTrue(g.dirtySet(for: .positionChanged(ids[0])).isEmpty)
    }

    func testDirtySetNodeRemovedExcludesRemovedNode() {
        var (g, ids) = graph(.input, .filter, .output)
        assertSuccess(g.connect(source: ids[0], target: ids[1]))
        assertSuccess(g.connect(source: ids[1], target: ids[2]))
        XCTAssertEqual(g.dirtySet(for: .nodeRemoved(ids[1])), [ids[2]])
    }

    func testValidatorReportsSingleInputFilterAsIncomplete() {
        // Freshly added filter without edges: full-graph validation reports it;
        // connect() itself allows building the graph incrementally.
        var (g, ids) = graph(.filter)
        XCTAssertTrue(GraphValidator.validate(graph: g).contains(.incompatibleInputCount(node: ids[0], kind: .filter, required: 1, found: 0)))
    }

    func testRemoveNodeDropsAttachedEdges() {
        var (g, ids) = graph(.input, .filter, .output)
        assertSuccess(g.connect(source: ids[0], target: ids[1]))
        assertSuccess(g.connect(source: ids[1], target: ids[2]))
        var mutable = g
        mutable.removeNode(ids[1])
        XCTAssertTrue(mutable.edges.isEmpty)
        XCTAssertNil(mutable.node(ids[1]))
    }

    // MARK: Runtime status is never part of project config (spec §5.3)

    func testOperationCodableRoundTrip() throws {
        // Operation is part of the persistent project config → must be Codable (spec §4.4/§5.3).
        let op = Operation.join(kind: .left, keys: [JoinKeyPair(leftColumn: "a", rightColumn: "b")])
        let data = try JSONEncoder().encode(op)
        XCTAssertEqual(try JSONDecoder().decode(Operation.self, from: data), op)

        // NodeExecutionStatus is runtime-only vocabulary, deliberately NOT Codable (spec §5.3).
        XCTAssertFalse(NodeExecutionStatus.self is Codable.Type,
                       "runtime status must not be serialized into project config")
    }

    func testPointCodableRoundTrip() throws {
        let p = PointCodable(x: 12.5, y: -3)
        XCTAssertEqual(try JSONDecoder().decode(PointCodable.self, from: JSONEncoder().encode(p)), p)
    }
}
