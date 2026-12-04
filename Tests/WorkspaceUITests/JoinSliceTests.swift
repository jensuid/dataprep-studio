// DataPrep Studio — WorkspaceUITests (P5): TASK-P5-007 join kinds.
//
// Real model + DataEngine + Execution: the C2 fixture must produce the
// FROZEN numbers (153 inner, 400 left, 180 right, 427 full), right/full
// results carry their kind for diagnostics, and changing the staged kind does
// not run anything until Apply/Run (FROZEN W2/P5-D5).

import XCTest
import AppKit
import Domain
import DataEngine
import Execution
import Persistence
import ExploreUI
@testable import WorkspaceUI

@MainActor
final class JoinSliceTests: XCTestCase {

    private var workdir: URL!

    override func setUpWithError() throws {
        workdir = FileManager.default.temporaryDirectory
            .appendingPathComponent("dps-join-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workdir, withIntermediateDirectories: true)
        _ = try SnapshotFixture.writeAll(to: workdir, orderRows: 400)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workdir)
    }

    private func makeModelWithJoin() async throws -> (WorkspaceModel, NodeID) {
        let engine = DataEngine(memoryBudgetBytes: 64 * 1024 * 1024, maxPreviewRows: 200)
        let recovery = RecoveryStore(directory: workdir.appendingPathComponent("Recovery"))
        let model = WorkspaceModel(dataEngine: engine, recoveryStore: recovery)
        let orders = try await engine.importCSV(
            url: workdir.appendingPathComponent("orders.csv"),
            config: SnapshotFixture.ordersConfig
        )
        let customers = try await engine.importCSV(
            url: workdir.appendingPathComponent("customers.csv"),
            config: SnapshotFixture.customersConfig
        )
        let ordersInput = await model.addInput(
            result: orders.result, name: "orders.csv",
            url: workdir.appendingPathComponent("orders.csv"))
        let ordersNode = try XCTUnwrap(ordersInput)
        let customersInput = await model.addInput(
            result: customers.result, name: "customers.csv",
            url: workdir.appendingPathComponent("customers.csv"))
        let customersNode = try XCTUnwrap(customersInput)
        model.selectNode(ordersNode)
        let join = try XCTUnwrap(model.addStep(kind: .join))
        XCTAssertTrue(model.connect(source: customersNode, target: join))
        model.updateDraft { draft in
            draft.joinKeys = [JoinKeyPair(leftColumn: "customer_id",
                                          rightColumn: "customer_id")]
        }
        return (model, join)
    }

    private func waitForRun(_ model: WorkspaceModel) async {
        let deadline = Date().addingTimeInterval(60)
        while Date() < deadline, model.runPhase == .running {
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
    }

    private func run(_ model: WorkspaceModel, join: NodeID,
                     kind: JoinKind) async throws -> NodeExecutionResult {
        model.selectNode(join)
        model.updateDraft { draft in
            draft.joinKind = kind
            draft.joinKeys = [JoinKeyPair(leftColumn: "customer_id",
                                          rightColumn: "customer_id")]
        }
        model.applyDraft()
        model.run()
        await waitForRun(model)
        return try XCTUnwrap(model.results[join])
    }

    func testFixtureJoinCountsForAllKinds() async throws {
        let (model, join) = try await makeModelWithJoin()
        let inner = try await run(model, join: join, kind: .inner)
        XCTAssertEqual(inner.rowCount, 153)
        let left = try await run(model, join: join, kind: .left)
        XCTAssertEqual(left.rowCount, 400)
        let right = try await run(model, join: join, kind: .right)
        XCTAssertEqual(right.rowCount, 180)
        XCTAssertEqual(right.joinKind, .right)
        XCTAssertEqual(right.columnCount, 19)
        XCTAssertEqual(right.joinDiagnostics?.unmatchedRightRows, 27)
        let full = try await run(model, join: join, kind: .full)
        XCTAssertEqual(full.rowCount, 427)
        XCTAssertEqual(full.joinKind, .full)
        XCTAssertEqual(full.joinDiagnostics?.unmatchedLeftRows, 247)
        XCTAssertEqual(full.joinDiagnostics?.unmatchedRightRows, 27)
    }

    func testChangingKindDoesNotAutoRunOrChangeNode() async throws {
        let (model, join) = try await makeModelWithJoin()
        _ = try await run(model, join: join, kind: .left)
        let epoch = model.resultEpoch
        model.updateDraft { $0.joinKind = .full }
        XCTAssertEqual(model.resultEpoch, epoch, "staged kind change is not a graph mutation")
        XCTAssertTrue(model.draftIsDirty)
        XCTAssertEqual(model.results[join]?.rowCount, 400,
                       "the applied result stays until Apply/Run")
        // Reverting the draft leaves the applied left join untouched.
        model.revertDraft()
        XCTAssertFalse(model.draftIsDirty)
        if case .join(let kind, _)? = model.graph.node(join)?.operation {
            XCTAssertEqual(kind, .left)
        } else {
            XCTFail("join operation missing")
        }
    }

    func testNodeSubtitleShowsAllFourKinds() {
        func summary(_ kind: JoinKind) -> String {
            let node = FlowNode(title: "Join", kind: .join,
                                operation: .join(kind: kind, keys: [
                                    JoinKeyPair(leftColumn: "customer_id",
                                                rightColumn: "customer_id")
                                ]))
            let draft = OperationDraft.make(for: node, schema: [])
            return draft.summary(schema: [])
        }
        XCTAssertEqual(summary(.inner), "Inner · customer_id")
        XCTAssertEqual(summary(.left), "Left · customer_id")
        XCTAssertEqual(summary(.right), "Right · customer_id")
        XCTAssertEqual(summary(.full), "Full · customer_id")
        XCTAssertEqual(JoinKind.allCases, [.inner, .left, .right, .full])
    }
}
