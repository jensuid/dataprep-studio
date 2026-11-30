// DataPrep Studio — TASK-P1-REM-1: tests for gate round-1 findings
// (M-1 port IDs, m-11 weak assertions). Existing tests are untouched (A4).
//
// Spec references: Spek §5.3 (persistent models with port IDs),
// §3.3 (graph rules), DEC-BRIEF-5 (port ID, schema stays v1).

import XCTest
@testable import Domain

final class GateRemediationDomainTests: XCTestCase {

    // MARK: M-1 — port IDs on FlowEdge (Spek §5.3)

    func testConnectAssignsSequentialTargetPortsOnJoin() {
        var g = FlowGraph()
        let a = FlowNode(title: "in-1", kind: .input); g.addNode(a)
        let b = FlowNode(title: "in-2", kind: .input); g.addNode(b)
        let join = FlowNode(title: "join", kind: .join); g.addNode(join)
        guard case .success = g.connect(source: a.id, target: join.id),
              case .success = g.connect(source: b.id, target: join.id)
        else { return XCTFail("connects must succeed") }

        let ports = g.edges.map(\.targetPortID).sorted()
        XCTAssertEqual(ports, ["in-0", "in-1"], "join left/right inputs must be distinguishable")
        XCTAssertEqual(g.edges.map(\.sourcePortID), ["out", "out"])
    }

    func testFlowEdgeCodableFallsBackToDefaultPortsForOldFiles() throws {
        // Old v1 edge JSON without port IDs (pre DEC-BRIEF-5) must still decode.
        let json = #"{"source":"\#(UUID().uuidString.lowercased())","target":"\#(UUID().uuidString.lowercased())"}"#
        let edge = try JSONDecoder().decode(FlowEdge.self, from: Data(json.utf8))
        XCTAssertEqual(edge.sourcePortID, FlowEdge.defaultSourcePort)
        XCTAssertEqual(edge.targetPortID, FlowEdge.defaultTargetPort)
    }

    func testFlowEdgePortRoundTrip() throws {
        let edge = FlowEdge(source: UUID(), sourcePortID: "out",
                            target: UUID(), targetPortID: "in-1")
        let decoded = try JSONDecoder().decode(FlowEdge.self,
                                               from: JSONEncoder().encode(edge))
        XCTAssertEqual(decoded, edge)
    }

    // MARK: duplicate target port (validator, blocking)

    func testValidatorFlagsTwoEdgesIntoSameTargetPort() {
        var g = FlowGraph()
        let a = FlowNode(title: "in-a", kind: .input); g.addNode(a)
        let b = FlowNode(title: "in-b", kind: .input); g.addNode(b)
        let join = FlowNode(title: "join", kind: .join); g.addNode(join)
        g.addEdgeUnsafe(FlowEdge(source: a.id, sourcePortID: "out",
                                 target: join.id, targetPortID: "in-0"))
        g.addEdgeUnsafe(FlowEdge(source: b.id, sourcePortID: "out",
                                 target: join.id, targetPortID: "in-0")) // same port
        let errors = GraphValidator.validate(graph: g)
        XCTAssertTrue(errors.contains(.duplicateTargetPort(node: join.id, portID: "in-0")))
        XCTAssertTrue(errors.allSatisfy(\.isBlocking))
    }

    // MARK: m-11 — source-ghost coverage

    func testValidatorDetectsEdgeFromMissingSourceNode() {
        var g = FlowGraph()
        let b = FlowNode(title: "filter", kind: .filter); g.addNode(b)
        let ghost = UUID()
        g.addEdgeUnsafe(source: ghost, target: b.id)
        XCTAssertTrue(GraphValidator.validate(graph: g).contains(.missingNode(ghost)))
    }

    // MARK: m-11 — edgeChanged dirtySet documented behavior

    func testDirtySetEdgeChangedIsConservativeAllNodes() {
        var g = FlowGraph()
        let a = FlowNode(title: "in", kind: .input); g.addNode(a)
        let b = FlowNode(title: "filter", kind: .filter); g.addNode(b)
        guard case .success = g.connect(source: a.id, target: b.id)
        else { return XCTFail("connect must succeed") }
        // Documented conservative behavior: any edge change can affect any path.
        XCTAssertEqual(g.dirtySet(for: .edgeChanged), Set([a.id, b.id]))
    }

    // MARK: severity split (DEC-BRIEF-4)

    func testIncompleteInputCountIsWarningNotBlocking() {
        let warning = GraphValidationError.incompatibleInputCount(
            node: UUID(), kind: .join, required: 2, found: 1)
        XCTAssertFalse(warning.isBlocking)
        XCTAssertTrue(GraphValidationError.cycleDetected.isBlocking)
        XCTAssertTrue(GraphValidationError.missingNode(UUID()).isBlocking)
    }
}

// MARK: - Gate round 2 remediation (N-2..N-4)

extension GateRemediationDomainTests {

    // N-4: reconnect after disconnect must reuse the freed port, not collide.
    func testConnectAfterDisconnectReusesFreedPort() {
        var g = FlowGraph()
        let a = FlowNode(title: "in-a", kind: .input); g.addNode(a)
        let b = FlowNode(title: "in-b", kind: .input); g.addNode(b)
        let c = FlowNode(title: "in-c", kind: .input); g.addNode(c)
        let join = FlowNode(title: "join", kind: .join); g.addNode(join)
        guard case .success = g.connect(source: a.id, target: join.id),
              case .success = g.connect(source: b.id, target: join.id)
        else { return XCTFail("initial connects must succeed") }

        g.disconnect(source: a.id, target: join.id) // frees in-0
        guard case .success = g.connect(source: c.id, target: join.id)
        else { return XCTFail("reconnect must succeed") }

        let ports = g.edges.map(\.targetPortID).sorted()
        XCTAssertEqual(ports, ["in-0", "in-1"], "freed port must be reused — no duplicates")
        XCTAssertTrue(GraphValidator.validate(graph: g).isEmpty)
    }

    // N-2: over-capacity is blocking, under-capacity is warning.
    func testOverCapacityIsBlockingUnderCapacityIsWarning() {
        XCTAssertTrue(GraphValidationError.incompatibleInputCount(
            node: UUID(), kind: .join, required: 2, found: 3).isBlocking)
        XCTAssertFalse(GraphValidationError.incompatibleInputCount(
            node: UUID(), kind: .join, required: 2, found: 1).isBlocking)
        XCTAssertFalse(GraphValidationError.incompatibleInputCount(
            node: UUID(), kind: .filter, required: 1, found: 0).isBlocking)
        XCTAssertFalse(GraphValidationError.incompatibleInputCount(
            node: UUID(), kind: .union, required: 2, found: 0).isBlocking)
    }

    // N-3: port compatibility is validated.
    func testValidatorRejectsIncompatiblePortIDs() {
        var g = FlowGraph()
        let input = FlowNode(title: "in", kind: .input); g.addNode(input)
        let filter = FlowNode(title: "filter", kind: .filter); g.addNode(filter)
        let out = FlowNode(title: "out", kind: .filter); g.addNode(out)
        g.addEdgeUnsafe(FlowEdge(source: input.id, sourcePortID: "bogus-source-port",
                                 target: filter.id, targetPortID: "in-0"))
        g.addEdgeUnsafe(FlowEdge(source: filter.id, sourcePortID: "out",
                                 target: out.id, targetPortID: "in-7"))

        let errors = GraphValidator.validate(graph: g)
        XCTAssertTrue(errors.contains(.incompatiblePort(node: input.id, portID: "bogus-source-port")))
        XCTAssertTrue(errors.contains(.incompatiblePort(node: out.id, portID: "in-7")))
        XCTAssertTrue(errors.filter { !$0.isBlocking }.isEmpty)
    }

    // N-3 (positif): union menerima port N berapa pun; join dibatasi in-0/in-1.
    func testValidatorAcceptsUnionAnyIndexAndRejectsJoinIndexOutOfRange() {
        var g = FlowGraph()
        let inputs = (0..<3).map { i -> FlowNode in
            let n = FlowNode(title: "in \(i)", kind: .input); g.addNode(n); return n
        }
        let union = FlowNode(title: "union", kind: .union); g.addNode(union)
        for (i, n) in inputs.enumerated() {
            g.addEdgeUnsafe(FlowEdge(source: n.id, sourcePortID: "out",
                                     target: union.id, targetPortID: "in-\(i)"))
        }
        XCTAssertTrue(GraphValidator.validate(graph: g).isEmpty,
                      "union accepts any in-N index")

        let join = FlowNode(title: "join", kind: .join); g.addNode(join)
        g.addEdgeUnsafe(FlowEdge(source: inputs[0].id, sourcePortID: "out",
                                 target: join.id, targetPortID: "in-2"))
        XCTAssertTrue(GraphValidator.validate(graph: g)
            .contains(.incompatiblePort(node: join.id, portID: "in-2")))
    }
}

// MARK: - Gate round 3 remediation (N-17: canonical port grammar)

extension GateRemediationDomainTests {

    // N-17: non-canonical IDs must be rejected, not accepted as aliases of the
    // logical port they mimic (`in-00` → 0 let two edges share join's port 0
    // with zero violations).
    func testValidatorRejectsLeadingZeroPortAsLogicalDuplicate() {
        var g = FlowGraph()
        let a = FlowNode(title: "in-a", kind: .input); g.addNode(a)
        let b = FlowNode(title: "in-b", kind: .input); g.addNode(b)
        let join = FlowNode(title: "join", kind: .join); g.addNode(join)
        g.addEdgeUnsafe(FlowEdge(source: a.id, sourcePortID: "out",
                                 target: join.id, targetPortID: "in-0"))
        g.addEdgeUnsafe(FlowEdge(source: b.id, sourcePortID: "out",
                                 target: join.id, targetPortID: "in-00")) // alias of in-0
        let errors = GraphValidator.validate(graph: g)
        XCTAssertFalse(errors.isEmpty, "in-0 + in-00 must not pass as distinct ports")
        XCTAssertTrue(errors.contains(.incompatiblePort(node: join.id, portID: "in-00")))
        XCTAssertTrue(errors.allSatisfy(\.isBlocking))
    }

    func testValidatorRejectsSignedAndPaddedPortIDs() {
        var g = FlowGraph()
        let a = FlowNode(title: "in-a", kind: .input); g.addNode(a)
        let b = FlowNode(title: "in-b", kind: .input); g.addNode(b)
        let filter = FlowNode(title: "filter", kind: .filter); g.addNode(filter)
        g.addEdgeUnsafe(FlowEdge(source: a.id, sourcePortID: "out",
                                 target: filter.id, targetPortID: "in-+1"))
        g.addEdgeUnsafe(FlowEdge(source: b.id, sourcePortID: "out",
                                 target: filter.id, targetPortID: "in-01"))
        let errors = GraphValidator.validate(graph: g)
        XCTAssertTrue(errors.contains(.incompatiblePort(node: filter.id, portID: "in-+1")))
        XCTAssertTrue(errors.contains(.incompatiblePort(node: filter.id, portID: "in-01")))
    }

    // The canonical grammar, pinned directly: one parser shared by the
    // validator and connect()'s port allocation.
    func testCanonicalPortIndexParserGrammar() {
        XCTAssertEqual(GraphValidator.parseInputPortIndex("in-0"), 0)
        XCTAssertEqual(GraphValidator.parseInputPortIndex("in-12"), 12)
        XCTAssertNil(GraphValidator.parseInputPortIndex("in-00"))
        XCTAssertNil(GraphValidator.parseInputPortIndex("in-01"))
        XCTAssertNil(GraphValidator.parseInputPortIndex("in-+1"))
        XCTAssertNil(GraphValidator.parseInputPortIndex("in--1"))
        XCTAssertNil(GraphValidator.parseInputPortIndex("in-"))
        XCTAssertNil(GraphValidator.parseInputPortIndex("in- 1"))
        XCTAssertNil(GraphValidator.parseInputPortIndex("out"))
        XCTAssertNil(GraphValidator.parseInputPortIndex(""))
    }

    // connect() allocates from the CANONICAL free set: a non-canonical
    // persisted ID (`in-00`) must not be read as port 0, so the next connect
    // still takes `in-0`. The graph remains invalid until the bad edge is
    // fixed — GraphValidator (save/open) keeps flagging it as blocking.
    func testConnectDoesNotReservePortForNonCanonicalEdge() {
        var g = FlowGraph()
        let a = FlowNode(title: "in-a", kind: .input); g.addNode(a)
        let b = FlowNode(title: "in-b", kind: .input); g.addNode(b)
        let join = FlowNode(title: "join", kind: .join); g.addNode(join)
        g.addEdgeUnsafe(FlowEdge(source: a.id, sourcePortID: "out",
                                 target: join.id, targetPortID: "in-00"))
        guard case .success = g.connect(source: b.id, target: join.id)
        else { return XCTFail("connect must succeed (capacity-only check)") }

        XCTAssertEqual(g.edges.first { $0.source == b.id }?.targetPortID, "in-0",
                       "in-00 must not reserve canonical index 0")
        let errors = GraphValidator.validate(graph: g)
        XCTAssertTrue(errors.contains(.incompatiblePort(node: join.id, portID: "in-00")))
        XCTAssertTrue(errors.allSatisfy(\.isBlocking))
    }
}
