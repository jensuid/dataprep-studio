// DataPrep Studio — P5 [UI] learning panel slice (TASK-P5-004).
//
// Regression net for FROZEN §P5 P5-D4/P5-D6: Learner Mode default OFF, Learn as
// a mode-independent reopen path, session-only dismiss/reopen for the concept
// card and the quality hint, per-kind content (Aggregate/Unpivot/generic), and
// a hint mapped from the REAL Execution engine (code/severity/message/basis).
// Every learning action is asserted to be inert with respect to the operation,
// the graph JSON and undo/redo history.

import XCTest
import AppKit
import Domain
import DataEngine
import Execution
import Persistence
import ExploreUI
import Learning
@testable import WorkspaceUI

@MainActor
final class LearningSliceTests: XCTestCase {

    // MARK: - Fixtures

    private func makeCSV(_ body: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("learning-\(UUID().uuidString).csv")
        try body.write(to: url, atomically: true, encoding: .utf8)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    private func defaultCSV() -> String {
        """
        id,name,status,total,discount
        1,Alice,paid,10.50,0.10
        2,Bob,paid,20.00,
        3,Cara,pending,30.00,NA
        4,Dan,refunded,40.00,0.15
        """
    }

    private func makeModel(csv: String? = nil) async throws -> (WorkspaceModel, NodeID) {
        let engine = DataEngine(memoryBudgetBytes: 64 * 1024 * 1024, maxPreviewRows: 100)
        let model = WorkspaceModel(dataEngine: engine)
        let url = try makeCSV(csv ?? defaultCSV())
        let imported = try await engine.importCSV(url: url, config: CSVImportConfig())
        let added = await model.addInput(result: imported.result, name: "orders.csv", url: url)
        return (model, try XCTUnwrap(added))
    }

    /// Aggregate by `discount` (two NULL keys in the fixture) and run it, which
    /// produces the real `aggregate.nullGroupKeys` warning.
    private func makeWarningAggregate() async throws -> (WorkspaceModel, NodeID, NodeID) {
        let (model, input) = try await makeModel()
        model.selectNode(input)
        let aggregate = try XCTUnwrap(model.addStep(kind: .aggregate))
        model.updateDraft { draft in
            draft.groupBy = ["discount"]
            draft.measures = [AggregateMeasure(function: .countStar)]
        }
        model.applyDraft()
        model.run()
        await waitForRun(model)
        model.selectNode(aggregate)
        return (model, input, aggregate)
    }

    private func makeMixedTypeUnpivot() async throws -> (WorkspaceModel, NodeID) {
        let (model, input) = try await makeModel(csv: """
        id,count,total
        1,2,10.50
        2,3,20.25
        3,4,30.00
        """)
        model.selectNode(input)
        let unpivot = try XCTUnwrap(model.addStep(kind: .unpivot))
        model.updateDraft { draft in
            draft.selectedColumns = ["count", "total"]
            draft.unpivotColumnOrder = ["count", "total"]
            draft.nameColumn = "metric"
            draft.valueColumn = "value"
        }
        model.applyDraft()
        model.run()
        await waitForRun(model)
        model.selectNode(unpivot)
        return (model, unpivot)
    }

    private func waitUntil(timeout: TimeInterval = 10,
                           _ condition: @escaping () -> Bool) async {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return }
            try? await Task.sleep(nanoseconds: 40_000_000)
        }
    }

    private func waitForRun(_ model: WorkspaceModel) async {
        await waitUntil { model.runPhase != .running }
    }

    /// The persisted workflow portion of the project (not the manifest's
    /// `lastModified` timestamp, which changes on every save by design).
    private func workflowJSON(_ model: WorkspaceModel) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(WorkflowDocument(graph: model.graph))
    }

    // MARK: - Defaults / toggle

    func testLearnerModeDefaultsOffAndHasNoCardWithoutSelection() async throws {
        let (model, input) = try await makeModel()
        model.selectNode(nil)
        XCTAssertFalse(model.learning.isLearnerModeEnabled,
                       "Q6: Learner Mode defaults OFF")
        XCTAssertEqual(model.learnerModeAccessibilityValue, "off")
        XCTAssertNil(model.selectedConceptCard)
        XCTAssertFalse(model.isLearningCardVisible)
        XCTAssertNil(model.selectedQualityHint)

        model.selectNode(input)
        XCTAssertNotNil(model.selectedConceptCard)
        XCTAssertFalse(model.isLearningCardVisible,
                       "Learner Mode OFF still hides the auto-presented card")
    }

    func testToggleLearnerModeChangesOnlyLearningState() async throws {
        let (model, _) = try await makeModel()
        let canUndoBefore = model.canUndo
        let canRedoBefore = model.canRedo
        model.toggleLearnerMode()
        XCTAssertTrue(model.learning.isLearnerModeEnabled)
        XCTAssertEqual(model.learnerModeAccessibilityValue, "on")
        model.toggleLearnerMode()
        XCTAssertFalse(model.learning.isLearnerModeEnabled)
        // No graph/history side effects.
        XCTAssertEqual(model.canUndo, canUndoBefore)
        XCTAssertEqual(model.canRedo, canRedoBefore)
    }

    // MARK: - Concept cards

    func testConceptCardFollowsSelectedKindAndGenericFallback() async throws {
        let (model, input) = try await makeModel()
        model.setLearnerModeEnabled(true)
        model.selectNode(input)
        guard let filter = model.addStep(kind: .filter) else { return XCTFail("no filter") }
        guard let aggregate = model.addStep(kind: .aggregate) else { return XCTFail("no aggregate") }
        guard let unpivot = model.addStep(kind: .unpivot) else { return XCTFail("no unpivot") }

        model.selectNode(aggregate)
        let aggregateCard = try XCTUnwrap(model.selectedConceptCard)
        XCTAssertEqual(aggregateCard.id, ConceptCardCatalog.aggregate.id)
        XCTAssertEqual(aggregateCard.kind, .aggregate)
        XCTAssertFalse(aggregateCard.isGenericFallback)

        model.selectNode(unpivot)
        let unpivotCard = try XCTUnwrap(model.selectedConceptCard)
        XCTAssertEqual(unpivotCard.id, ConceptCardCatalog.unpivot.id)
        XCTAssertEqual(unpivotCard.kind, .unpivot)
        XCTAssertFalse(unpivotCard.isGenericFallback)

        model.selectNode(filter)
        let genericCard = try XCTUnwrap(model.selectedConceptCard)
        XCTAssertEqual(genericCard.kind, .filter)
        XCTAssertTrue(genericCard.isGenericFallback)
        XCTAssertEqual(genericCard.id, "concept.generic.filter")
        XCTAssertFalse(genericCard.what.isEmpty)
        XCTAssertFalse(genericCard.caution.isEmpty)

        model.selectNode(nil)
        XCTAssertNil(model.selectedConceptCard, "no node → no card")
    }

    func testLearnOpensCardWithoutChangingLearnerMode() async throws {
        let (model, _) = try await makeModel()
        model.setLearnerModeEnabled(true)
        guard let aggregate = model.addStep(kind: .aggregate) else {
            return XCTFail("no aggregate")
        }
        model.setLearnerModeEnabled(false)
        model.selectNode(aggregate)
        model.inspectorTab = .diagnostics
        XCTAssertFalse(model.isLearningCardVisible)

        model.learnAboutSelectedNode()
        XCTAssertEqual(model.inspectorTab, .config,
                       "Learn must reveal the in-flow card, not leave the user on another tab")
        XCTAssertFalse(model.learning.isLearnerModeEnabled,
                       "Learn is a one-shot bypass and never flips the mode")
        XCTAssertTrue(model.isLearningCardVisible)
        XCTAssertTrue(model.isLearningCardExpanded)
        XCTAssertEqual(model.learningCardAccessibilityValue, "expanded")
    }

    func testDismissAndReopenCardIsSessionScoped() async throws {
        let (model, _) = try await makeModel()
        model.setLearnerModeEnabled(true)
        guard let aggregate = model.addStep(kind: .aggregate) else {
            return XCTFail("no aggregate")
        }
        model.selectNode(aggregate)
        let card = try XCTUnwrap(model.selectedConceptCard)
        XCTAssertTrue(model.isLearningCardVisible)

        model.dismissLearningCard()
        XCTAssertFalse(model.isLearningCardVisible)
        XCTAssertTrue(model.learning.isConceptCardDismissed(id: card.id))

        // Learn remains the permanent reopen path; it clears the session only.
        model.learnAboutSelectedNode()
        XCTAssertTrue(model.isLearningCardVisible)
        XCTAssertFalse(model.learning.isConceptCardDismissed(id: card.id))

        // Selecting another node and coming back preserves the dismissal.
        model.dismissLearningCard()
        model.selectNode(nil)
        model.selectNode(aggregate)
        XCTAssertFalse(model.isLearningCardVisible)
    }

    func testLearnerModeOffHidesCardAndHintButKeepsLearn() async throws {
        let (model, _, aggregate) = try await makeWarningAggregate()
        model.setLearnerModeEnabled(true)
        model.selectNode(aggregate)
        XCTAssertTrue(model.isLearningCardVisible)
        XCTAssertTrue(model.isQualityHintVisible)

        model.setLearnerModeEnabled(false)
        XCTAssertFalse(model.isLearningCardVisible)
        XCTAssertFalse(model.isQualityHintVisible)
        XCTAssertFalse(model.showsHintsChip)
        XCTAssertNotNil(model.selectedConceptCard,
                        "the header Learn path stays available when the layer is hidden")
    }

    func testLearnMoreStateUsesConceptCardContent() async throws {
        let (model, _) = try await makeModel()
        model.setLearnerModeEnabled(true)
        guard let aggregate = model.addStep(kind: .aggregate) else {
            return XCTFail("no aggregate")
        }
        model.selectNode(aggregate)
        let card = try XCTUnwrap(model.selectedConceptCard)

        model.openLearnMore()
        XCTAssertEqual(model.learnMoreCard, card)
        XCTAssertFalse(card.learnMore.title.isEmpty)
        XCTAssertFalse(card.learnMore.reference.isEmpty)
        XCTAssertFalse(card.learnMore.body.isEmpty)

        model.closeLearnMore()
        XCTAssertNil(model.learnMoreCard)
    }

    // MARK: - Quality hints (real engine)

    func testQualityHintMapsRealAggregateWarningWithExactBasis() async throws {
        let (model, _, aggregate) = try await makeWarningAggregate()
        model.setLearnerModeEnabled(true)
        model.selectNode(aggregate)

        let diagnostic = try XCTUnwrap(model.results[aggregate]?.diagnostics
            .first { $0.code == "aggregate.nullGroupKeys" })
        let hint = try XCTUnwrap(model.selectedQualityHint)
        XCTAssertEqual(hint.code, "aggregate.nullGroupKeys")
        XCTAssertEqual(hint.severity, .warning)
        XCTAssertEqual(hint.basis, .exact)
        XCTAssertEqual(hint.basisLabel, "Basis: exact scan")
        XCTAssertEqual(hint.message, diagnostic.message,
                       "the engine message is shown verbatim")
        XCTAssertFalse(hint.title.isEmpty)
        XCTAssertFalse(hint.explanation.isEmpty)
        XCTAssertFalse(hint.isFallback)
        XCTAssertTrue(model.isQualityHintVisible)
        XCTAssertFalse(model.showsHintsChip, "no chip until the hint is dismissed")
        XCTAssertEqual(model.runPhase, .idle, "rendering a hint never starts a run")
    }

    func testQualityHintMapsRealUnpivotMixedTypesWarning() async throws {
        let (model, unpivot) = try await makeMixedTypeUnpivot()
        model.setLearnerModeEnabled(true)
        model.selectNode(unpivot)

        let diagnostic = try XCTUnwrap(model.results[unpivot]?.diagnostics
            .first { $0.code == "unpivot.mixedTypes" })
        let hint = try XCTUnwrap(model.selectedQualityHint)
        XCTAssertEqual(hint.code, "unpivot.mixedTypes")
        XCTAssertEqual(hint.severity, .warning)
        XCTAssertEqual(hint.basis, .exact)
        XCTAssertEqual(hint.message, diagnostic.message)
        XCTAssertTrue(hint.title.contains("Mixed"))
    }

    func testDismissAndReopenHintIsSessionOnlyAndDoesNotEnableLearnerMode() async throws {
        let (model, _, aggregate) = try await makeWarningAggregate()
        model.setLearnerModeEnabled(true)
        model.selectNode(aggregate)
        let hint = try XCTUnwrap(model.selectedQualityHint)
        let rowsBefore = model.results[aggregate]?.rowCount
        let operationsBefore = model.graph.nodes.values.map(\.operation)

        model.dismissQualityHint()
        XCTAssertFalse(model.isQualityHintVisible)
        XCTAssertTrue(model.hasDismissedQualityHintForSelectedNode)
        XCTAssertTrue(model.showsHintsChip)
        XCTAssertTrue(model.learning.isHintDismissed(id: hint.id))
        XCTAssertEqual(model.results[aggregate]?.rowCount, rowsBefore,
                       "dismissing a hint never re-runs the engine")
        XCTAssertEqual(model.graph.nodes.values.map(\.operation), operationsBefore)

        model.reopenQualityHint()
        XCTAssertTrue(model.isQualityHintVisible)
        XCTAssertFalse(model.showsHintsChip)
        XCTAssertTrue(model.learning.isLearnerModeEnabled,
                      "reopening the hint does not toggle the mode")
        XCTAssertEqual(model.learning.isHintDismissed(id: hint.id), false)
    }

    func testShowHintDetailsMovesToDiagnosticsWithoutChangingWorkflow() async throws {
        let (model, _, aggregate) = try await makeWarningAggregate()
        model.setLearnerModeEnabled(true)
        model.selectNode(aggregate)
        model.inspectorTab = .config
        let jsonBefore = try workflowJSON(model)

        model.showQualityHintDetails()
        XCTAssertEqual(model.inspectorTab, .diagnostics)
        XCTAssertEqual(try workflowJSON(model), jsonBefore)
        XCTAssertEqual(model.runPhase, .idle)
    }

    // MARK: - Inert with respect to graph / history

    func testLearningActionsLeaveOperationAndWorkflowJSONIdentical() async throws {
        let (model, input, aggregate) = try await makeWarningAggregate()
        model.setLearnerModeEnabled(true)
        model.selectNode(aggregate)
        let jsonBefore = try workflowJSON(model)
        let operationsBefore = model.graph.nodes.values
            .sorted { $0.id.uuidString < $1.id.uuidString }
            .map(\.operation)
        let resultBefore = try XCTUnwrap(model.results[aggregate])

        // Exercise every learning action, including show details and Learn.
        model.toggleLearningCardExpansion()
        model.dismissLearningCard()
        model.learnAboutSelectedNode()
        model.toggleLearningCardExpansion()
        model.openLearnMore()
        model.closeLearnMore()
        model.dismissQualityHint()
        model.reopenQualityHint()
        model.showQualityHintDetails()
        model.setLearnerModeEnabled(false)
        model.setLearnerModeEnabled(true)

        XCTAssertEqual(try workflowJSON(model), jsonBefore,
                       "learning actions never enter the project/workflow JSON")
        XCTAssertEqual(model.graph.nodes.values
            .sorted { $0.id.uuidString < $1.id.uuidString }
            .map(\.operation), operationsBefore)
        let resultAfter = try XCTUnwrap(model.results[aggregate])
        XCTAssertEqual(resultAfter.rowCount, resultBefore.rowCount)
        XCTAssertEqual(resultAfter.columnCount, resultBefore.columnCount)
        XCTAssertEqual(resultAfter.diagnostics, resultBefore.diagnostics)
        XCTAssertEqual(model.runPhase, .idle)
        model.selectNode(input)
        _ = aggregate
    }

    func testUndoRedoUnaffectedByLearningActions() async throws {
        let (model, input) = try await makeModel()
        model.selectNode(input)
        guard let filter = model.addStep(kind: .filter) else {
            return XCTFail("no filter")
        }
        let defaultOperation = try XCTUnwrap(model.graph.node(filter)?.operation)
        model.updateDraft { draft in
            draft.column = "status"
            draft.filterOperator = .equals
            draft.value = "paid"
        }
        model.applyDraft()
        let appliedOperation = try XCTUnwrap(model.graph.node(filter)?.operation)
        XCTAssertNotEqual(appliedOperation, defaultOperation)
        XCTAssertTrue(model.canUndo)

        model.setLearnerModeEnabled(true)
        model.dismissLearningCard()
        model.dismissQualityHint()
        let learningSnapshot = model.learning

        XCTAssertTrue(model.canUndo, "learning actions add no history step")
        XCTAssertFalse(model.canRedo)

        model.undo()
        XCTAssertEqual(model.graph.node(filter)?.operation, defaultOperation)
        XCTAssertEqual(model.learning, learningSnapshot,
                       "undo does not clear session learning state")
        XCTAssertTrue(model.canRedo)

        model.redo()
        XCTAssertEqual(model.graph.node(filter)?.operation, appliedOperation)
        XCTAssertEqual(model.learning, learningSnapshot)
    }

    func testLearningStateIsSessionOnlyAndSchemaFollowingCurrent() async throws {
        let (model, _, aggregate) = try await makeWarningAggregate()
        model.setLearnerModeEnabled(true)
        model.selectNode(aggregate)
        model.dismissLearningCard()
        model.dismissQualityHint()
        model.openLearnMore()

        XCTAssertEqual(ProjectStore.schemaVersion, 8,
                       "the learning layer does not own a schema bump (engine cards do)")
        let built = WorkspaceProjectIO.makeSnapshot(
            projectID: model.projectID,
            name: model.projectName,
            createdAt: model.projectCreatedAt,
            graph: model.graph,
            sources: model.sources,
            references: model.sourceReferences
        )
        XCTAssertEqual(built.snapshot.manifest.schemaVersion, 8)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let json = try XCTUnwrap(String(data: encoder.encode(built.snapshot), encoding: .utf8))
        for key in ["isLearnerModeEnabled", "dismissedConceptCardIDs",
                    "dismissedHintIDs", "expandedLearningCardIDs",
                    "learnMoreCard", "learning"] {
            XCTAssertFalse(json.contains("\"\(key)\""), "\(key) must not be persisted")
        }
    }

    // MARK: - Accessibility identifiers

    func testLearningAccessibilityIdentifiersExistAndAreUnique() {
        XCTAssertEqual(WX.learnerMode, "ws.learning.toggle")
        XCTAssertEqual(WX.learn, "ws.learning.learn")
        XCTAssertEqual(WX.learningCard, "ws.learning.card")
        XCTAssertEqual(WX.learningCardToggle, "ws.learning.card.toggle")
        XCTAssertEqual(WX.learningCardDismiss, "ws.learning.card.dismiss")
        XCTAssertEqual(WX.learningLearnMore, "ws.learning.learnMore")
        XCTAssertEqual(WX.learnMoreSheet, "ws.learning.sheet")
        XCTAssertEqual(WX.learnMoreClose, "ws.learning.sheet.close")
        XCTAssertEqual(WX.qualityHint, "ws.learning.hint")
        XCTAssertEqual(WX.qualityHintDetails, "ws.learning.hint.details")
        XCTAssertEqual(WX.qualityHintDismiss, "ws.learning.hint.dismiss")
        XCTAssertEqual(WX.hintsChip, "ws.learning.hintsChip")

        let identifiers = [
            WX.learnerMode, WX.learn, WX.learningCard, WX.learningCardToggle,
            WX.learningCardDismiss, WX.learningLearnMore, WX.learnMoreSheet,
            WX.learnMoreClose, WX.qualityHint, WX.qualityHintDetails,
            WX.qualityHintDismiss, WX.hintsChip
        ]
        XCTAssertEqual(Set(identifiers).count, identifiers.count,
                       "learning identifiers must be unique")
        for identifier in identifiers {
            XCTAssertTrue(identifier.hasPrefix("ws.learning."))
        }

        for symbol in ["graduationcap", "graduationcap.fill", "book", "info.circle",
                       "exclamationmark.triangle.fill", "xmark.octagon.fill",
                       "chevron.up", "chevron.down"] {
            XCTAssertNotNil(NSImage(systemSymbolName: symbol, accessibilityDescription: nil),
                            "Missing SF Symbol \(symbol) used by the learning layer")
        }
    }
}
