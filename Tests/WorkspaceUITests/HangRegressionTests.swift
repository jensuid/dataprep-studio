// DataPrep Studio — WorkspaceUITests (HANG-1 regression).
//
// The real-app beachball was a NodeCardView render loop: a Command-click was
// recognised as a drag, tiny deltas mutated the graph, and zero-delta moves
// re-invalidated the canvas. These model-level regressions pin the safe
// behaviour: a zero-delta move is a no-op, and one drag is one undo step.

import XCTest
import AppKit
import Domain
import DataEngine
import Persistence
@testable import WorkspaceUI

@MainActor
final class HangRegressionTests: XCTestCase {

    private var workdir: URL!

    override func setUpWithError() throws {
        workdir = FileManager.default.temporaryDirectory
            .appendingPathComponent("dps-hang-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workdir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workdir)
    }

    private func makeModelWithInput() async throws -> (WorkspaceModel, NodeID) {
        let csv = workdir.appendingPathComponent("input.csv")
        try "id,name\n1,A\n2,B\n".write(to: csv, atomically: true, encoding: .utf8)
        let engine = DataEngine(memoryBudgetBytes: 32 * 1024 * 1024, maxPreviewRows: 100)
        let recovery = RecoveryStore(directory: workdir.appendingPathComponent("Recovery"))
        let model = WorkspaceModel(dataEngine: engine, recoveryStore: recovery)
        let imported = try await engine.importCSV(url: csv, config: CSVImportConfig())
        let node = await model.addInput(result: imported.result, name: "input.csv", url: csv)
        return (model, try XCTUnwrap(node))
    }

    func testZeroDeltaMoveDoesNotDirtyOrCreateHistory() async throws {
        let (model, input) = try await makeModelWithInput()
        let position = try XCTUnwrap(model.graph.node(input)?.position)
        let undoBefore = model.canUndo
        let dirtyBefore = model.isDirty

        model.moveNode(input, to: position)

        XCTAssertEqual(model.canUndo, undoBefore)
        XCTAssertEqual(model.isDirty, dirtyBefore)
        XCTAssertEqual(model.graph.node(input)?.position, position)
    }

    func testOneDragIsOneUndoStep() async throws {
        let (model, input) = try await makeModelWithInput()
        let original = try XCTUnwrap(model.graph.node(input)?.position)

        model.moveNode(input, to: PointCodable(x: original.x + 40, y: original.y))
        model.moveNode(input, to: PointCodable(x: original.x + 80, y: original.y))
        model.moveNode(input, to: PointCodable(x: original.x + 120, y: original.y))
        model.endNodeDrag()

        let moved = try XCTUnwrap(model.graph.node(input)?.position)
        XCTAssertEqual(moved.x, original.x + 120)

        model.undo()
        XCTAssertEqual(model.graph.node(input)?.position, original,
                       "one drag must be one undo step")
    }
}
