// DataPrep Studio — Workspace (P5): TASK-P5-006 guided challenge session.
//
// Session-only state (never persisted): panel visibility, active challenge,
// progressive hints, the last check report and the result epoch that was
// checked. The model owns the async loading/checking; this type is the value
// the views render.

import Foundation
import Domain
import Challenges

public enum ChallengeLoadState: Equatable, Sendable {
    case idle
    case loading
    case ready
    case failed(String)
}

public enum ChallengeCheckState: Equatable, Sendable {
    case notChecked
    case checking
    case passed
    case notYet
    case cancelled
    case resultChanged
}

public struct ChallengeSession: Equatable, Sendable {
    public var isOpen = false
    public var isCollapsed = false
    public var activeChallengeID: String?
    public var loadState: ChallengeLoadState = .idle
    public var hintsShown = 0
    public var checkState: ChallengeCheckState = .notChecked
    public var report: ChallengeValidationReport?
    public var previousReport: ChallengeValidationReport?
    /// Result epoch captured when the current/last check started.
    public var checkedEpoch: Int = -1
    /// Node whose output the last check evaluated.
    public var checkedNodeID: NodeID?
    public var targetNodeID: NodeID?
    public var targetDescription: String?
    public var lastError: String?

    public init() {}

    public var isChecking: Bool { checkState == .checking }

    public var activeChallenge: GuidedChallenge? {
        guard let activeChallengeID else { return nil }
        return ChallengeCatalog.challenge(id: activeChallengeID)
    }

    public var hasActiveChallenge: Bool { activeChallenge != nil }
}

/// Resolved validator target (selected step or the single terminal step).
public struct ChallengeTargetInfo: Equatable, Sendable {
    public let nodeID: NodeID
    public let title: String
    public let rowCount: Int
    public let columnCount: Int
    public let canCheck: Bool
    /// Exact helper copy when `canCheck` is false.
    public let reason: String?

    public init(nodeID: NodeID, title: String, rowCount: Int, columnCount: Int,
                canCheck: Bool, reason: String? = nil) {
        self.nodeID = nodeID
        self.title = title
        self.rowCount = rowCount
        self.columnCount = columnCount
        self.canCheck = canCheck
        self.reason = reason
    }
}
