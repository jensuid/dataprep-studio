// DataPrep Studio — Preview changes ABA regression (TASK-P4-008).
// A slow preview from a previous selection/draft generation must never be
// committed after the user selects away and back (P3 gate G3C-07).

import XCTest
import Foundation
import Domain
import DataEngine
import Persistence
import Execution
@testable import WorkspaceUI

@MainActor
final class PreviewAbaTests: XCTestCase {
    private func makeModel() -> WorkspaceModel {
        WorkspaceModel(dataEngine: DataEngine(),
                       recoveryStore: RecoveryStore(
                        directory: FileManager.default.temporaryDirectory
                            .appendingPathComponent("aba-\(UUID().uuidString)")))
    }

    func testStalePreviewOutcomeIsRejected() {
        let model = makeModel()
        let first = NodeID()
        let second = NodeID()
        model.replaceGraphForSnapshot(graph: {
            var graph = FlowGraph()
            graph.addNode(FlowNode(id: first, title: "A", kind: .filter))
            graph.addNode(FlowNode(id: second, title: "B", kind: .filter))
            return graph
        }())
        model.selectNode(first)
        let staleEpoch = model.previewEpoch
        model.selectNode(second)
        model.selectNode(first) // select-away-select-back
        let outcome = makeOutcome(node: first)
        XCTAssertFalse(model.commitPreviewOutcome(outcome, nodeID: first, epoch: staleEpoch))
        XCTAssertNil(model.previewOutcome)

        XCTAssertTrue(model.commitPreviewOutcome(outcome,
                                                 nodeID: first,
                                                 epoch: model.previewEpoch))
        XCTAssertEqual(model.previewOutcome?.nodeID, first)
    }

    func testEditingDraftWhilePreviewRunsInvalidatesIt() {
        let model = makeModel()
        let node = NodeID()
        model.replaceGraphForSnapshot(graph: {
            var graph = FlowGraph()
            graph.addNode(FlowNode(id: node, title: "Filter", kind: .filter))
            return graph
        }())
        model.setSelectionForSnapshot(node)
        model.setDraftForSnapshot(OperationDraft(kind: .filter))
        let epoch = model.previewEpoch
        model.updateDraft { $0.value = "changed" }
        XCTAssertFalse(model.commitPreviewOutcome(makeOutcome(node: node),
                                                  nodeID: node,
                                                  epoch: epoch))
    }

    private func makeOutcome(node: NodeID) -> PreviewOutcome {
        let result = NodeExecutionResult(
            nodeID: node,
            handle: ResultHandle(),
            schema: [],
            columnOrder: [],
            rowCount: 0,
            columnCount: 0,
            diagnostics: [],
            summary: OperationSummary(inputRows: [], inputColumns: [],
                                      outputRows: 0, outputColumns: 0),
            joinDiagnostics: nil,
            durationMilliseconds: 0,
            isCached: false
        )
        return PreviewOutcome(nodeID: node, result: result, page: nil, isDraft: true)
    }
}
