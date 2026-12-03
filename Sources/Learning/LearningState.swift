// DataPrep Studio — Learning (P5): TASK-P5-003 session learning state.
// Spec references: DPS-SSD-001 §7.3 (optional Learner Mode), §3.8 (reopenable
// diagnostics). Design reference: docs/design/p5/README.md Q6/Q7/Q8 and
// docs/design/p5/flow.md §4.1–§4.2.
//
// SESSION-ONLY (Q7). This value is intentionally NOT Codable and is never part
// of `ProjectSnapshot`, `ProjectManifest` or the project schema. Dismissing a
// card/hint is UI state for the current session, not project data.
//
// Determinism: IDs are strings, storage is a Set, and every mutation returns
// whether it changed anything. Dismiss/reopen are idempotent, so replaying the
// same action twice produces an identical value.
//
// No auto-apply: this type only hides/shows explanations. It never touches an
// Operation, a graph, a dataset or the engine.

import Foundation
import Domain

/// Session-only Learner Mode state.
public struct LearningState: Hashable, Sendable {

    /// Q6: Learner Mode defaults OFF for a new installation; expert users are
    /// not interrupted. The header "Learn" path remains available regardless.
    public private(set) var isLearnerModeEnabled: Bool
    /// Content-scoped concept card IDs dismissed in this session.
    public private(set) var dismissedConceptCardIDs: Set<String>
    /// Hint IDs dismissed in this session.
    public private(set) var dismissedHintIDs: Set<String>

    public init(
        isLearnerModeEnabled: Bool = false,
        dismissedConceptCardIDs: Set<String> = [],
        dismissedHintIDs: Set<String> = []
    ) {
        self.isLearnerModeEnabled = isLearnerModeEnabled
        // Invariant: empty IDs are never stored; they cannot identify anything.
        self.dismissedConceptCardIDs = Set(dismissedConceptCardIDs.filter { !$0.isEmpty })
        self.dismissedHintIDs = Set(dismissedHintIDs.filter { !$0.isEmpty })
    }

    // MARK: - Learner Mode

    /// Toggle/set Learner Mode. Returns true when the value changed.
    @discardableResult
    public mutating func setLearnerModeEnabled(_ enabled: Bool) -> Bool {
        guard isLearnerModeEnabled != enabled else { return false }
        isLearnerModeEnabled = enabled
        return true
    }

    // MARK: - Concept cards

    /// Dismiss a card for this session. Idempotent; returns true only when the
    /// dismissal was newly recorded.
    @discardableResult
    public mutating func dismissConceptCard(id: String) -> Bool {
        guard !id.isEmpty else { return false }
        return dismissedConceptCardIDs.insert(id).inserted
    }

    /// Reopen a previously dismissed card. Idempotent; returns true only when a
    /// dismissal was actually removed. Reopening does not change Learner Mode.
    @discardableResult
    public mutating func reopenConceptCard(id: String) -> Bool {
        guard !id.isEmpty else { return false }
        return dismissedConceptCardIDs.remove(id) != nil
    }

    public func isConceptCardDismissed(id: String) -> Bool {
        dismissedConceptCardIDs.contains(id)
    }

    /// Auto-presentation gate: Learner Mode must be ON and the card must not be
    /// dismissed. The explicit header "Learn" action is a view-level bypass
    /// (flow §4.1: it can open a card without changing the mode).
    public func isConceptCardVisible(_ card: ConceptCard) -> Bool {
        isLearnerModeEnabled && !dismissedConceptCardIDs.contains(card.id)
    }

    // MARK: - Quality hints

    /// Dismiss a hint for this session. Dismissal never removes the diagnostic
    /// from the node badge or the Diagnostics tab. Idempotent.
    @discardableResult
    public mutating func dismissHint(id: String) -> Bool {
        guard !id.isEmpty else { return false }
        return dismissedHintIDs.insert(id).inserted
    }

    /// Reopen a previously dismissed hint. Idempotent; does not change Learner
    /// Mode and does not re-run anything.
    @discardableResult
    public mutating func reopenHint(id: String) -> Bool {
        guard !id.isEmpty else { return false }
        return dismissedHintIDs.remove(id) != nil
    }

    public func isHintDismissed(id: String) -> Bool {
        dismissedHintIDs.contains(id)
    }

    /// Auto-presentation gate for a hint (Learner Mode ON and not dismissed).
    public func isHintVisible(_ hint: QualityHint) -> Bool {
        isLearnerModeEnabled && !dismissedHintIDs.contains(hint.id)
    }
}
