// DataPrep Studio — LearningTests (P5): TASK-P5-003 session learning state.
// Q7 is session-only persistence; Q6 is Learner Mode default OFF; dismiss and
// reopen are idempotent and deterministic.

import Foundation
import XCTest
import Domain
import Learning

final class LearningStateTests: XCTestCase {

    private let aggregateCard = ConceptCardCatalog.aggregate
    private let unpivotCard = ConceptCardCatalog.unpivot

    private func sampleHint(code: String = "aggregate.nullGroupKeys") -> QualityHint {
        QualityHintMapper.hint(for: QualityDiagnostic(
            diagnosticID: "node-a/\(code)",
            code: code,
            severity: .warning,
            message: "engine message",
            nodeID: UUID()
        ))
    }

    // MARK: - Defaults / gating

    func testLearnerModeDefaultsOffAndGatesCardsAndHints() {
        var state = LearningState()
        XCTAssertFalse(state.isLearnerModeEnabled)
        XCTAssertTrue(state.dismissedConceptCardIDs.isEmpty)
        XCTAssertTrue(state.dismissedHintIDs.isEmpty)
        XCTAssertFalse(state.isConceptCardVisible(aggregateCard))
        XCTAssertFalse(state.isConceptCardVisible(unpivotCard))
        XCTAssertFalse(state.isHintVisible(sampleHint()))

        XCTAssertTrue(state.setLearnerModeEnabled(true))
        XCTAssertTrue(state.isConceptCardVisible(aggregateCard))
        XCTAssertTrue(state.isConceptCardVisible(unpivotCard))
        XCTAssertTrue(state.isHintVisible(sampleHint()))

        // Off hides everything without clearing dismissal history.
        XCTAssertTrue(state.setLearnerModeEnabled(false))
        XCTAssertFalse(state.isConceptCardVisible(aggregateCard))
        XCTAssertFalse(state.isHintVisible(sampleHint()))
    }

    // MARK: - Concept card lifecycle

    func testDismissReopenConceptCardIsIdempotent() {
        var state = LearningState(isLearnerModeEnabled: true)

        XCTAssertFalse(state.isConceptCardDismissed(id: aggregateCard.id))
        XCTAssertTrue(state.dismissConceptCard(id: aggregateCard.id))
        XCTAssertTrue(state.isConceptCardDismissed(id: aggregateCard.id))
        XCTAssertFalse(state.isConceptCardVisible(aggregateCard))
        XCTAssertTrue(state.isConceptCardVisible(unpivotCard),
                      "Dismissing one card must not hide another kind's card")

        // Idempotent: the second dismissal changes nothing.
        let afterFirstDismiss = state
        XCTAssertFalse(state.dismissConceptCard(id: aggregateCard.id))
        XCTAssertEqual(state, afterFirstDismiss)
        XCTAssertEqual(state.dismissedConceptCardIDs, [aggregateCard.id])

        XCTAssertTrue(state.reopenConceptCard(id: aggregateCard.id))
        XCTAssertTrue(state.isConceptCardVisible(aggregateCard))
        XCTAssertFalse(state.isConceptCardDismissed(id: aggregateCard.id))

        let afterFirstReopen = state
        XCTAssertFalse(state.reopenConceptCard(id: aggregateCard.id))
        XCTAssertEqual(state, afterFirstReopen)

        // Unknown / empty ids are safe no-ops.
        XCTAssertFalse(state.dismissConceptCard(id: ""))
        XCTAssertFalse(state.reopenConceptCard(id: "never-dismissed"))
        XCTAssertEqual(state, afterFirstReopen)
    }

    func testDismissedCardStaysHiddenUntilReopenedEvenAcrossModeToggle() {
        var state = LearningState(isLearnerModeEnabled: true)
        XCTAssertTrue(state.dismissConceptCard(id: aggregateCard.id))
        state.setLearnerModeEnabled(false)
        XCTAssertFalse(state.isConceptCardVisible(aggregateCard))
        state.setLearnerModeEnabled(true)
        XCTAssertFalse(state.isConceptCardVisible(aggregateCard),
                       "Re-enabling Learner Mode must not resurrect a dismissed card")
        XCTAssertTrue(state.reopenConceptCard(id: aggregateCard.id))
        XCTAssertTrue(state.isConceptCardVisible(aggregateCard))
    }

    // MARK: - Hint lifecycle

    func testDismissReopenHintIsIdempotent() {
        var state = LearningState(isLearnerModeEnabled: true)
        let hint = sampleHint()

        XCTAssertTrue(state.dismissHint(id: hint.id))
        XCTAssertTrue(state.isHintDismissed(id: hint.id))
        XCTAssertFalse(state.isHintVisible(hint))
        XCTAssertTrue(state.isConceptCardVisible(aggregateCard),
                      "Hint dismissal must not affect concept cards")

        let afterFirstDismiss = state
        XCTAssertFalse(state.dismissHint(id: hint.id))
        XCTAssertEqual(state, afterFirstDismiss)

        // Mode toggle does not resurrect a dismissed hint.
        state.setLearnerModeEnabled(false)
        state.setLearnerModeEnabled(true)
        XCTAssertFalse(state.isHintVisible(hint))

        XCTAssertTrue(state.reopenHint(id: hint.id))
        XCTAssertTrue(state.isHintVisible(hint))
        XCTAssertFalse(state.isHintDismissed(id: hint.id))

        let afterFirstReopen = state
        XCTAssertFalse(state.reopenHint(id: hint.id))
        XCTAssertFalse(state.dismissHint(id: ""))
        XCTAssertFalse(state.reopenHint(id: "never-dismissed"))
        XCTAssertEqual(state, afterFirstReopen)
    }

    func testIndependentHintDismissalsAndDeterministicEquality() {
        let first = sampleHint(code: "aggregate.nullGroupKeys")
        let second = sampleHint(code: "unpivot.mixedTypes")

        var a = LearningState(isLearnerModeEnabled: true)
        a.dismissHint(id: first.id)
        a.dismissHint(id: second.id)
        a.dismissHint(id: first.id)

        var b = LearningState(isLearnerModeEnabled: true)
        b.dismissHint(id: second.id)
        b.dismissHint(id: first.id)

        XCTAssertEqual(a, b)
        XCTAssertEqual(a.dismissedHintIDs, [first.id, second.id])
        XCTAssertEqual(a.dismissedHintIDs.count, 2)
        XCTAssertFalse(a.isHintVisible(first))
        XCTAssertFalse(a.isHintVisible(second))
        XCTAssertTrue(a.isConceptCardVisible(aggregateCard))
    }

    func testInitializerNormalizesEmptyIDs() {
        let state = LearningState(
            isLearnerModeEnabled: true,
            dismissedConceptCardIDs: ["", "concept.aggregate"],
            dismissedHintIDs: ["", "hint/x"]
        )
        XCTAssertEqual(state.dismissedConceptCardIDs, ["concept.aggregate"])
        XCTAssertEqual(state.dismissedHintIDs, ["hint/x"])
    }
}
