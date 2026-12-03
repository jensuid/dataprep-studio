// DataPrep Studio — LearningTests (P5): TASK-P5-003 quality-hint contract.
// The six known codes are the FINAL P5-001/P5-002 engine codes. Unknown codes
// must surface a fallback (never swallowed) and hints must stay read-only.

import Foundation
import XCTest
import Domain
import Persistence
import Learning

final class QualityHintTests: XCTestCase {

    // MARK: - Known code table

    func testKnownCodeMappingIsCompleteAndSpecific() {
        XCTAssertEqual(Set(QualityHintMapper.knownCodes), Set([
            "aggregate.emptyInput",
            "aggregate.nullGroupKeys",
            "aggregate.nullMeasure",
            "aggregate.overflow",
            "unpivot.mixedTypes",
            "unpivot.emptyInput"
        ]))

        let expectedTitles: [String: String] = [
            "aggregate.emptyInput": "Empty input",
            "aggregate.nullGroupKeys": "NULL group keys",
            "aggregate.nullMeasure": "A measure is NULL for every group",
            "aggregate.overflow": "Integer sum overflow",
            "unpivot.mixedTypes": "Mixed types stored as string",
            "unpivot.emptyInput": "Empty input"
        ]

        for code in QualityHintMapper.knownCodes {
            XCTAssertTrue(QualityHintMapper.isKnown(code: code))
            let hint = QualityHintMapper.hint(for: QualityDiagnostic(
                code: code,
                severity: .warning,
                message: "engine message for \(code)",
                column: "total",
                nodeID: UUID()
            ))
            XCTAssertFalse(hint.isFallback, "\(code) must use dedicated copy")
            XCTAssertEqual(hint.code, code)
            XCTAssertEqual(hint.title, expectedTitles[code])
            XCTAssertEqual(hint.severity, .warning)
            XCTAssertEqual(hint.message, "engine message for \(code)")
            XCTAssertEqual(hint.column, "total")
            XCTAssertEqual(hint.basis, .exact)
            XCTAssertEqual(hint.basisLabel, "Basis: exact scan")
            XCTAssertFalse(hint.explanation.isEmpty)
            XCTAssertNotNil(hint.suggestedAction)
            XCTAssertFalse(hint.explanation.contains("No dedicated learning explanation"))
        }

        // The two "empty input" codes share a title but not copy.
        let aggregateEmpty = QualityHintMapper.hint(for: QualityDiagnostic(
            code: "aggregate.emptyInput", severity: .info, message: "a"))
        let unpivotEmpty = QualityHintMapper.hint(for: QualityDiagnostic(
            code: "unpivot.emptyInput", severity: .info, message: "b"))
        XCTAssertNotEqual(aggregateEmpty.explanation, unpivotEmpty.explanation)
        XCTAssertTrue(aggregateEmpty.explanation.contains("global row"))
        XCTAssertTrue(unpivotEmpty.explanation.contains("synthetic"))
    }

    func testUnknownCodeFallsBackWithoutSwallowingTheIssue() {
        let node = UUID()
        let input = QualityDiagnostic(
            diagnosticID: "node/diagnostic/42",
            code: "filter.nullKeys",
            severity: .warning,
            message: "12 values are NULL in column 'region'.",
            column: "region",
            nodeID: node,
            basis: .sampled,
            basisDetail: "2,000 rows"
        )
        let hint = QualityHintMapper.hint(for: input)

        XCTAssertTrue(hint.isFallback)
        XCTAssertFalse(QualityHintMapper.isKnown(code: input.code))
        XCTAssertEqual(hint.code, "filter.nullKeys")
        XCTAssertEqual(hint.severity, .warning)
        XCTAssertEqual(hint.message, input.message)
        XCTAssertEqual(hint.column, "region")
        XCTAssertEqual(hint.basis, .sampled)
        XCTAssertEqual(hint.basisLabel, "Basis: sampled (2,000 rows)")
        XCTAssertEqual(hint.title, "Issue in this step")
        XCTAssertTrue(hint.explanation.contains("filter.nullKeys"))
        XCTAssertFalse(hint.explanation.isEmpty)
        XCTAssertNotNil(hint.suggestedAction)

        // Empty code is also preserved (not silently replaced by a known code).
        let empty = QualityHintMapper.hint(for: QualityDiagnostic(
            code: "", severity: .error, message: "boom", nodeID: node))
        XCTAssertTrue(empty.isFallback)
        XCTAssertEqual(empty.code, "")
        XCTAssertEqual(empty.message, "boom")
        XCTAssertEqual(empty.severity, .error)
    }

    // MARK: - Basis labels

    func testBasisLabelsAreAlwaysExplicitText() {
        func hint(_ basis: QualityHint.Basis, detail: String? = nil) -> QualityHint {
            QualityHintMapper.hint(for: QualityDiagnostic(
                code: "aggregate.nullGroupKeys",
                severity: .warning,
                message: "m",
                basis: basis,
                basisDetail: detail
            ))
        }

        XCTAssertEqual(hint(.exact).basisLabel, "Basis: exact scan")
        XCTAssertEqual(hint(.sampled).basisLabel, "Basis: sampled scan")
        XCTAssertEqual(hint(.sampled, detail: "2,000 rows").basisLabel,
                       "Basis: sampled (2,000 rows)")
        XCTAssertEqual(hint(.heuristic).basisLabel, "Basis: heuristic")
        XCTAssertEqual(Set(QualityHint.Basis.allCases), Set([.exact, .sampled, .heuristic]))
    }

    // MARK: - Identity / order

    func testHintIdentityIsStableAndNodeScoped() {
        let nodeA = UUID()
        let nodeB = UUID()
        func input(node: UUID, diagnosticID: String? = nil,
                   code: String = "aggregate.nullGroupKeys") -> QualityDiagnostic {
            QualityDiagnostic(
                diagnosticID: diagnosticID,
                code: code,
                severity: .warning,
                message: "m",
                column: "region",
                nodeID: node
            )
        }

        let first = QualityHintMapper.hint(for: input(node: nodeA))
        let again = QualityHintMapper.hint(for: input(node: nodeA))
        XCTAssertEqual(first.id, again.id)
        XCTAssertEqual(first, again)

        let otherNode = QualityHintMapper.hint(for: input(node: nodeB))
        XCTAssertNotEqual(first.id, otherNode.id)

        // Same code+column at one node but distinct engine diagnostics (two
        // measures) stay distinct because the source id is preserved.
        let sum = QualityHintMapper.hint(for: input(
            node: nodeA,
            diagnosticID: "\(nodeA.uuidString)/aggregate.nullMeasure/sum_total"))
        let avg = QualityHintMapper.hint(for: input(
            node: nodeA,
            diagnosticID: "\(nodeA.uuidString)/aggregate.nullMeasure/avg_total"))
        XCTAssertNotEqual(sum.id, avg.id)
    }

    func testHintOrderIsPreserved() {
        let diagnostics = [
            QualityDiagnostic(code: "aggregate.emptyInput", severity: .info, message: "a"),
            QualityDiagnostic(code: "aggregate.nullGroupKeys", severity: .warning, message: "b"),
            QualityDiagnostic(code: "unpivot.mixedTypes", severity: .warning, message: "c"),
            QualityDiagnostic(code: "unknown.code", severity: .error, message: "d")
        ]
        let hints = QualityHintMapper.hints(for: diagnostics)
        XCTAssertEqual(hints.map(\.code), [
            "aggregate.emptyInput", "aggregate.nullGroupKeys",
            "unpivot.mixedTypes", "unknown.code"
        ])
        XCTAssertEqual(hints.map(\.severity), [.info, .warning, .warning, .error])
        XCTAssertEqual(hints.map(\.isFallback), [false, false, false, true])
    }

    // MARK: - Read-only guarantee

    func testHintMappingAndDismissalNeverChangeOperationOrWorkflow() throws {
        let operation = Domain.Operation.aggregate(
            groupBy: ["region"],
            measures: [
                AggregateMeasure(function: .countStar),
                AggregateMeasure(function: .sum, column: "total")
            ]
        )
        let operationBefore = operation
        let operationJSONBefore = try encodedJSON(operation)

        let node = FlowNode(
            title: "Aggregate",
            kind: .aggregate,
            operation: operation
        )
        let document = WorkflowDocument(nodes: [node], edges: [])
        let documentBefore = document
        let documentJSONBefore = try encodedJSON(document)

        let hint = QualityHintMapper.hint(for: QualityDiagnostic(
            diagnosticID: "\(node.id.uuidString)/aggregate.nullGroupKeys",
            code: "aggregate.nullGroupKeys",
            severity: .warning,
            message: "1 row has a NULL Group By value.",
            column: nil,
            nodeID: node.id
        ))

        var state = LearningState()
        state.setLearnerModeEnabled(true)
        state.dismissConceptCard(id: ConceptCardCatalog.conceptCard(for: operation).id)
        state.dismissHint(id: hint.id)

        // Value types are immutable; nothing in Learning can apply a change.
        XCTAssertEqual(operation, operationBefore)
        XCTAssertEqual(try encodedJSON(operation), operationJSONBefore)
        XCTAssertEqual(document, documentBefore)
        XCTAssertEqual(try encodedJSON(document), documentJSONBefore)
        XCTAssertEqual(node.operation, operationBefore)
    }
}
