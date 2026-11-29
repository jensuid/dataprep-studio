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
