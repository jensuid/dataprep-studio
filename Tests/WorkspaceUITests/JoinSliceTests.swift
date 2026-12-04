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
        // Cache hit must preserve the join kind and its 8-row diagnostics.
        model.selectNode(join)
        model.run()
        await waitForRun(model)
        let cachedRight = try XCTUnwrap(model.results[join])
        XCTAssertTrue(cachedRight.isCached)
        XCTAssertEqual(cachedRight.joinKind, .right)
        XCTAssertEqual(cachedRight.rowCount, 180)
        XCTAssertEqual(cachedRight.joinDiagnostics?.unmatchedRightRows, 27)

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

    func testJoinCopyDoesNotInventFullEquationOnManyToManyOrAllNull() {
        func diagnostics(left: Int, right: Int, matchedLeft: Int,
                         unmatchedLeft: Int, unmatchedRight: Int,
                         duplicateLeft: Int, duplicateRight: Int,
                         output: Int) -> JoinDiagnostics {
            JoinDiagnostics(leftRows: left, rightRows: right,
                            matchedLeftRows: matchedLeft,
                            unmatchedLeftRows: unmatchedLeft,
                            unmatchedRightRows: unmatchedRight,
                            duplicateLeftKeys: duplicateLeft,
                            duplicateRightKeys: duplicateRight,
                            outputRows: output,
                            isManyToMany: duplicateLeft > 0 && duplicateRight > 0)
        }

        // C2 normal full outer: exact equation.
        let c2 = diagnostics(left: 400, right: 180, matchedLeft: 153,
                             unmatchedLeft: 247, unmatchedRight: 27,
                             duplicateLeft: 0, duplicateRight: 0, output: 427)
        let full = JoinKindCopy.make(kind: .full, diagnostics: c2)
        XCTAssertEqual(full?.semantics,
                       "Full outer join keeps every row from both inputs. 153 matched + 247 left-only + 27 right-only = 427 rows.")
        XCTAssertEqual(full?.nullability, "Every output column becomes nullable.")

        // 2×2 duplicate keys: matched pairs = 4, not matched left rows = 2.
        let many = diagnostics(left: 2, right: 2, matchedLeft: 2,
                               unmatchedLeft: 0, unmatchedRight: 0,
                               duplicateLeft: 1, duplicateRight: 1, output: 4)
        let manyCopy = JoinKindCopy.make(kind: .full, diagnostics: many)
        XCTAssertFalse(manyCopy?.semantics.contains("= 4 rows") ?? true)
        XCTAssertTrue(manyCopy?.semantics.contains("Duplicate keys can expand") ?? false)

        // All keys NULL: every row unmatched on its side.
        let nulls = diagnostics(left: 2, right: 3, matchedLeft: 0,
                                unmatchedLeft: 2, unmatchedRight: 3,
                                duplicateLeft: 0, duplicateRight: 0, output: 5)
        let nullCopy = JoinKindCopy.make(kind: .full, diagnostics: nulls)
        XCTAssertTrue(nullCopy?.semantics.contains("All keys are NULL") ?? false)

        // Right join keeps the side-specific NULL sentence.
        let right = JoinKindCopy.make(kind: .right, diagnostics: c2)
        XCTAssertEqual(right?.semantics,
                       "Right join keeps every row from the right input. 27 right-only rows get NULL left columns.")
        XCTAssertNil(JoinKindCopy.make(kind: .inner, diagnostics: c2))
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
