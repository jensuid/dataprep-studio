// DataPrep Studio — WorkspaceUITests (P5): TASK-P5-006 guided challenges.
//
// These tests drive the real model, DataEngine imports, Execution engine and
// validator: start loads the real fixtures and replaces the flow as ONE undo
// step, Check evaluates the output table (never clicks), hints are progressive,
// reset restores the starting graph, and a flow change makes the last check
// stale (`Check again`).

import XCTest
import AppKit
import Domain
import DataEngine
import Execution
import Persistence
import ExploreUI
import Challenges
@testable import WorkspaceUI

@MainActor
final class ChallengeSliceTests: XCTestCase {

    private var workdir: URL!

    override func setUpWithError() throws {
        workdir = FileManager.default.temporaryDirectory
            .appendingPathComponent("dps-challenge-ui-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workdir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workdir)
    }

    private func makeModel() -> WorkspaceModel {
        let engine = DataEngine(memoryBudgetBytes: 64 * 1024 * 1024, maxPreviewRows: 200)
        let recovery = RecoveryStore(directory: workdir.appendingPathComponent("Recovery"))
        return WorkspaceModel(dataEngine: engine, recoveryStore: recovery)
    }

    private func waitUntil(timeout: TimeInterval = 60,
                           _ condition: @escaping @MainActor () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        return false
    }

    private func waitForRun(_ model: WorkspaceModel) async {
        _ = await waitUntil { model.runPhase != .running }
    }

    private func waitForCheck(_ model: WorkspaceModel) async {
        _ = await waitUntil { model.challenge.checkState != .checking }
    }

    // MARK: - Start / undo / hints

    func testStartC2LoadsTwoInputsAndIsOneUndoStep() async {
        let model = makeModel()
        // Previous flow content: one input + one step.
        let csv = workdir.appendingPathComponent("previous.csv")
        try? "id,name\n1,A\n2,B\n".write(to: csv, atomically: true, encoding: .utf8)
        let imported = try! await model.dataEngine.importCSV(url: csv, config: CSVImportConfig())
        _ = await model.addInput(result: imported.result, name: "previous.csv", url: csv)
        let filter = model.addStep(kind: .filter)
        XCTAssertNotNil(filter)
        let nodesBefore = model.graph.nodes.count

        await model.startChallenge("orders-customers")

        XCTAssertTrue(model.challenge.isOpen)
        XCTAssertEqual(model.challenge.activeChallengeID, "orders-customers")
        XCTAssertEqual(model.challenge.loadState, .ready)
        XCTAssertEqual(model.challenge.checkState, .notChecked)
        XCTAssertEqual(model.sources.count, 2)
        XCTAssertEqual(model.graph.nodes.count, 2, "starting graph is inputs only")
        XCTAssertTrue(model.graph.nodes.values.allSatisfy { $0.kind == .input })
        XCTAssertTrue(model.challenge.hasActiveChallenge)
        XCTAssertTrue(model.canUndo)

        model.undo()
        XCTAssertEqual(model.graph.nodes.count, nodesBefore,
                       "Start replaces the flow as one undo step")
    }

    func testHintsAreProgressiveAndCapAtThree() async {
        let model = makeModel()
        await model.startChallenge("orders-customers")
        XCTAssertEqual(model.challenge.hintsShown, 0)

        model.showNextChallengeHint()
        XCTAssertEqual(model.challenge.hintsShown, 1)
        model.showNextChallengeHint()
        model.showNextChallengeHint()
        XCTAssertEqual(model.challenge.hintsShown, 3)
        model.showNextChallengeHint()
        XCTAssertEqual(model.challenge.hintsShown, 3, "no fourth hint")

        // Panel/close survives hints; Change clears them but not the flow.
        let focusToken = model.challengeFocusRequest
        model.closeChallengePanel()
        XCTAssertFalse(model.challenge.isOpen)
        XCTAssertEqual(model.challengeFocusRequest, focusToken + 1,
                       "closing requests focus back on the outline flag")
        XCTAssertEqual(model.challenge.hintsShown, 3)
        let openToken = model.challengeOpenFocusRequest
        model.openChallengePanel()
        XCTAssertEqual(model.challengeOpenFocusRequest, openToken + 1,
                       "opening requests focus inside the tray")
        XCTAssertEqual(model.challenge.hintsShown, 3)
        model.showChallengePicker()
        XCTAssertNil(model.challenge.activeChallengeID)
        XCTAssertEqual(model.challenge.hintsShown, 0)
        XCTAssertEqual(model.sources.count, 2, "Change never touches the flow")
    }

    // MARK: - Check pass/fail

    func testCheckPassesWithLeftJoinAndFailsWithRightJoin() async {
        let model = makeModel()
        await model.startChallenge("orders-customers")
        let orders = model.sources.first { $0.name == "orders_400.csv" }!.nodeID
        let customers = model.sources.first { $0.name == "customers.csv" }!.nodeID

        model.selectNode(orders)
        let join = model.addStep(kind: .join)
        XCTAssertNotNil(join)
        XCTAssertTrue(model.connect(source: customers, target: join!))
        model.updateDraft { draft in
            draft.joinKind = .left
            draft.joinKeys = [JoinKeyPair(leftColumn: "customer_id",
                                          rightColumn: "customer_id")]
        }
        model.applyDraft()
        model.selectNode(join)
        model.run()
        await waitForRun(model)
        XCTAssertEqual(model.results[join!]?.rowCount, 400)

        model.checkChallengeResult()
        await waitForCheck(model)
        XCTAssertEqual(model.challenge.checkState, .passed)
        XCTAssertEqual(model.challenge.report?.passedCount, 6)
        XCTAssertEqual(model.challenge.checkedNodeID, join)
        XCTAssertFalse(model.challengeNeedsRecheck)

        // Change the applied kind to Right: draft + apply makes the previous
        // pass stale before any new check.
        model.updateDraft { draft in draft.joinKind = .right }
        model.applyDraft()
        XCTAssertTrue(model.challengeNeedsRecheck,
                      "a flow change must surface Check again, not keep Passed")

        model.selectNode(join)
        model.run()
        await waitForRun(model)
        XCTAssertEqual(model.results[join!]?.rowCount, 180)
        model.checkChallengeResult()
        await waitForCheck(model)
        XCTAssertEqual(model.challenge.checkState, .notYet)
        let failed = model.challenge.report?.checks.filter { !$0.passed }.map(\.id) ?? []
        XCTAssertTrue(failed.contains("row-count"), "failed: \(failed)")
    }

    func testCheckDisabledWithoutResultAndForInputSelection() async {
        let model = makeModel()
        await model.startChallenge("orders-customers")
        // Start selects the first input, so the input reason is shown first.
        XCTAssertEqual(model.challengeTarget?.reason,
                       "Select a step after the input. Inputs are not checked.")

        model.selectNode(nil)
        XCTAssertFalse(model.challengeTarget?.canCheck ?? true)
        XCTAssertEqual(model.challengeTarget?.reason,
                       "Run the step first, then check its result.")
    }

    // MARK: - Cancel / reset

    func testCancelCheckKeepsFlowUnchanged() async {
        let model = makeModel()
        await model.startChallenge("orders-customers")
        let orders = model.sources.first { $0.name == "orders_400.csv" }!.nodeID
        let customers = model.sources.first { $0.name == "customers.csv" }!.nodeID
        model.selectNode(orders)
        let join = model.addStep(kind: .join)!
        _ = model.connect(source: customers, target: join)
        model.updateDraft { draft in
            draft.joinKind = .left
            draft.joinKeys = [JoinKeyPair(leftColumn: "customer_id",
                                          rightColumn: "customer_id")]
        }
        model.applyDraft()
        model.run()
        await waitForRun(model)

        model.selectNode(join)
        model.checkChallengeResult()
        model.cancelChallengeCheck()
        XCTAssertEqual(model.challenge.checkState, .cancelled)
        XCTAssertNil(model.challenge.report)
        XCTAssertEqual(model.results[join]?.rowCount, 400, "check never mutates the flow")
        XCTAssertEqual(model.graph.nodes.count, 3)

        // Re-check still works after cancel.
        model.checkChallengeResult()
        await waitForCheck(model)
        XCTAssertEqual(model.challenge.checkState, .passed)
    }

    func testResetRestoresStartingGraphAndClearsResult() async {
        let model = makeModel()
        await model.startChallenge("orders-customers")
        let orders = model.sources.first { $0.name == "orders_400.csv" }!.nodeID
        let customers = model.sources.first { $0.name == "customers.csv" }!.nodeID
        model.selectNode(orders)
        let join = model.addStep(kind: .join)!
        _ = model.connect(source: customers, target: join)
        model.updateDraft { draft in
            draft.joinKind = .left
            draft.joinKeys = [JoinKeyPair(leftColumn: "customer_id",
                                          rightColumn: "customer_id")]
        }
        model.applyDraft()
        model.showNextChallengeHint()

        await model.resetActiveChallenge()

        XCTAssertEqual(model.challenge.loadState, .ready)
        XCTAssertEqual(model.challenge.hintsShown, 0)
        XCTAssertEqual(model.challenge.checkState, .notChecked)
        XCTAssertNil(model.challenge.report)
        XCTAssertEqual(model.sources.count, 2)
        XCTAssertEqual(model.graph.nodes.count, 2)
        XCTAssertTrue(model.graph.nodes.values.allSatisfy { $0.kind == .input })

        model.undo()
        XCTAssertEqual(model.graph.nodes.count, 3,
                       "reset is one undo step back to the user's flow")
    }

    // MARK: - No auto-run

    func testStartNeverRunsOrAppliesAnything() async {
        let model = makeModel()
        await model.startChallenge("orders-customers")
        XCTAssertEqual(model.runPhase, .idle)
        XCTAssertTrue(model.results.isEmpty)
        XCTAssertTrue(model.stale.isEmpty)
        XCTAssertEqual(model.challenge.checkState, .notChecked)
    }

    // MARK: - C3 (fixture present)

    func testC3StartsWithMonthlyFixtureAndIsNotPending() async {
        let model = makeModel()
        await model.startChallenge("monthly-expenses")
        XCTAssertEqual(model.challenge.loadState, .ready)
        XCTAssertEqual(model.sources.count, 1)
        XCTAssertEqual(model.sources[0].name, "monthly_expenses.csv")
        XCTAssertEqual(model.sources[0].rowCount, 12)
        XCTAssertEqual(model.sources[0].columnCount, 14)
        XCTAssertEqual(ChallengeCatalog.all.first { $0.id == "monthly-expenses" }?.datasets.count, 1)
    }
}
