// DataPrep Studio — TASK-P1-004: completion of the P1 test matrix (plan §4).
// Numbered test names map 1:1 to the matrix items that DomainTests.swift (from
// TASK-P1-002) did not yet cover. Existing tests are untouched (protocol A4).
//
// Spec references: DPS-SSD-001 §3.3 (graph rules), §4.4–4.6 (operations),
// §5.5 (dirty propagation), §12.1.

import XCTest
@testable import Domain

final class TestMatrixP1Tests: XCTestCase {

    /// Disambiguates from Foundation.Operation (NSObject).
    private typealias Op = Domain.Operation

    // MARK: Helpers

    private func node(_ kind: NodeKind) -> FlowNode {
        FlowNode(title: String(describing: kind), kind: kind)
    }

    private func chained(_ kinds: [NodeKind]) -> (FlowGraph, [NodeID]) {
        var g = FlowGraph()
        let ids = kinds.map { k -> NodeID in
            let n = node(k) ; g.addNode(n) ; return n.id
        }
        for i in 0..<(ids.count - 1) {
            guard case .success = g.connect(source: ids[i], target: ids[i + 1]) else {
                XCTFail("connect \(i)→\(i + 1) must succeed for fixture")
                break
            }
        }
        return (g, ids)
    }

    /// All `Operation` cases with deterministic configurations (plan §4 item 12).
    private var allOperations: [Op] {
        [
            .filter(column: "total", op: .greaterThan, value: "0"),
            .selectColumns(columns: ["id", "total"]),
            .stringCleanup(column: "name", modes: [.trim, .collapseWhitespace, .lowercase]),
            .nullHandling(column: "total", policy: .replace(value: "0")),
            .dedupe(keyColumns: [], keep: .first),
            .typeConversion(column: "date", targetType: .date,
                            invalidPolicy: .convertToNull, dateFormat: "yyyy-MM-dd"),
            .splitColumn(column: "full", delimiter: "-", outputNames: ["a", "b"]),
            .join(kind: .left, keys: [JoinKeyPair(leftColumn: "id", rightColumn: "order_id")]),
            .union(matchByNameExact: true),
            .calculatedField(name: "total", expression: "[price] * [qty]"),
        ]
    }

    // MARK: 1–2. Validation of clean graphs

    func testMatrix1EmptyGraphValidatesClean() {
        XCTAssertTrue(GraphValidator.validate(graph: FlowGraph()).isEmpty)
    }

    func testMatrix2LinearDAGValidatesClean() {
        let (g, _) = chained([.input, .filter, .output])
        XCTAssertTrue(GraphValidator.validate(graph: g).isEmpty)
    }

    // MARK: 4–5. Direction constraints at full validation (edges placed unsafely)

    func testMatrix4ValidatorRejectsOutputNodeAsSource() {
        var g = FlowGraph()
        let out = node(.output) ; g.addNode(out)
        let filter = node(.filter) ; g.addNode(filter)
        g.addEdgeUnsafe(source: out.id, target: filter.id)
        XCTAssertTrue(GraphValidator.validate(graph: g).contains(.outputNodeCannotBeSource(out.id)))
    }

    func testMatrix5ValidatorRejectsInputNodeAsTarget() {
        var g = FlowGraph()
        let input = node(.input) ; g.addNode(input)
        let filter = node(.filter) ; g.addNode(filter)
        g.addEdgeUnsafe(source: filter.id, target: input.id)
        XCTAssertTrue(GraphValidator.validate(graph: g).contains(.inputNodeCannotBeTarget(input.id)))
    }

    // MARK: 7. Union input rules (spec §4.6: union accepts ≥2)

    func testMatrix7UnionWithSingleInputFailsFullValidation() {
        var g = FlowGraph()
        let input = node(.input) ; g.addNode(input)
        let union = node(.union) ; g.addNode(union)
        guard case .success = g.connect(source: input.id, target: union.id) else {
            return XCTFail("connect must succeed (union built incrementally)")
        }
        XCTAssertTrue(GraphValidator.validate(graph: g).contains(
            .incompatibleInputCount(node: union.id, kind: .union, required: 2, found: 1)))
    }

    func testMatrix7UnionAcceptsMoreThanTwoInputsAndValidatesClean() {
        var g = FlowGraph()
        let inputA = node(.input) ; g.addNode(inputA)
        let inputB = node(.input) ; g.addNode(inputB)
        let inputC = node(.input) ; g.addNode(inputC)
        let union = node(.union) ; g.addNode(union)
        let output = node(.output) ; g.addNode(output)
        guard case .success = g.connect(source: inputA.id, target: union.id),
              case .success = g.connect(source: inputB.id, target: union.id),
              case .success = g.connect(source: inputC.id, target: union.id),
              case .success = g.connect(source: union.id, target: output.id)
        else { return XCTFail("connects must succeed") }
        XCTAssertTrue(GraphValidator.validate(graph: g).isEmpty)
    }

    // MARK: 8–9. Edge integrity at full validation

    func testMatrix8ValidatorDetectsDuplicateEdge() {
        var g = FlowGraph()
        let a = node(.input) ; g.addNode(a)
        let b = node(.filter) ; g.addNode(b)
        g.addEdgeUnsafe(source: a.id, target: b.id)
        g.addEdgeUnsafe(source: a.id, target: b.id) // duplicate placed directly
        XCTAssertTrue(GraphValidator.validate(graph: g).contains(
            .duplicateEdge(source: a.id, target: b.id)))
    }

    func testMatrix9ValidatorDetectsEdgeToMissingNode() {
        var g = FlowGraph()
        let a = node(.input) ; g.addNode(a)
        let ghost = UUID()
        g.addEdgeUnsafe(source: a.id, target: ghost)
        XCTAssertTrue(GraphValidator.validate(graph: g).contains(.missingNode(ghost)))
    }

    // MARK: 10. Topological order of a diamond DAG

    func testMatrix10DiamondTopologicalOrderAncestorsBeforeTarget() {
        var g = FlowGraph()
        let input = node(.input) ; g.addNode(input)
        let fa = node(.filter) ; g.addNode(fa)
        let fb = node(.filter) ; g.addNode(fb)
        // Diamond sink must be a node with 2 input ports (join/union) — `output`
        // accepts exactly 1 input (spec §3.3), so the classic diamond ends here.
        let join = node(.join) ; g.addNode(join)
        guard case .success = g.connect(source: input.id, target: fa.id),
              case .success = g.connect(source: input.id, target: fb.id),
              case .success = g.connect(source: fa.id, target: join.id),
              case .success = g.connect(source: fb.id, target: join.id)
        else { return XCTFail("diamond connects must succeed") }

        XCTAssertEqual(g.topologicalOrder(target: join.id),
                       [input.id, fa.id, fb.id, join.id])
    }

    // MARK: 11. Dirty propagation — fingerprint change (spec §5.5)

    func testMatrix11DirtySetFingerprintChangeCoversSourceAndDownstream() {
        let (g, ids) = chained([.input, .filter, .output])
        XCTAssertEqual(g.dirtySet(for: .sourceFingerprintChanged(ids[0])),
                       Set([ids[0], ids[1], ids[2]]))
    }

    // MARK: 12. Operation Codable round-trip for every case (spec §4.4/§5.3)

    func testMatrix12OperationRoundTripForEveryCase() throws {
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        for op in allOperations {
            let data = try encoder.encode(op)
            let decoded = try decoder.decode(Op.self, from: data)
            XCTAssertEqual(decoded, op, "round-trip failed for \(op)")
        }
    }

    func testMatrix12NestedOperationVocabularyRoundTrips() throws {
        // Every raw-representable vocabulary used inside Operation configurations
        // must round-trip through its Codable representation.
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()

        for raw in FilterOperator.allCases {
            XCTAssertEqual(try decoder.decode(FilterOperator.self,
                                              from: encoder.encode(raw)), raw)
        }
        for raw in ColumnType.allCases {
            XCTAssertEqual(try decoder.decode(ColumnType.self, from: encoder.encode(raw)), raw)
        }
        for raw in KeepStrategy.allCases {
            XCTAssertEqual(try decoder.decode(KeepStrategy.self, from: encoder.encode(raw)), raw)
        }
        for raw in CleanupMode.allCases {
            XCTAssertEqual(try decoder.decode(CleanupMode.self, from: encoder.encode(raw)), raw)
        }
        for raw in InvalidValuePolicy.allCases {
            XCTAssertEqual(try decoder.decode(InvalidValuePolicy.self, from: encoder.encode(raw)), raw)
        }
        for raw in JoinKind.allCases {
            XCTAssertEqual(try decoder.decode(JoinKind.self, from: encoder.encode(raw)), raw)
        }
        // NullPolicy is an enum with an associated value — one variant per case.
        let nullPolicies: [NullPolicy] = [.keep, .replace(value: "N/A"), .removeRows]
        for policy in nullPolicies {
            XCTAssertEqual(try decoder.decode(NullPolicy.self, from: encoder.encode(policy)), policy)
        }
    }
}
