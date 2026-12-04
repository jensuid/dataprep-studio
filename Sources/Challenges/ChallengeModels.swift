// DataPrep Studio — Challenges (P5): TASK-P5-006 guided challenge contract.
//
// Model only: no SwiftUI, no file I/O in the definitions. A challenge is a
// declarative list of output checks (row/column counts, types, NULLs, sums,
// key sets, per-group aggregates) evaluated against an `Execution.ResultSnapshot`.
// It never reads the graph, node order, node names or click history.

import Foundation
import Domain
import DataEngine

/// One declarative assertion inside a challenge check.
///
/// A UI check may bundle several assertions (e.g. "Amounts" = type + NULL count
/// + sum) so the card shows one expected/actual row per user-visible check.
public enum ChallengeAssertion: Sendable, Equatable {
    case rowCount(Int)
    case columnCount(Int)
    case columnNameCount(name: String, expected: Int)
    case columnNames([String])
    case columnType(column: String, type: ColumnType)
    case unique(column: String, expectedDistinct: Int)
    case distinctCount(column: String, expected: Int)
    case nonNullCount(column: String, expected: Int)
    case nullCount(column: String, expected: Int)
    case allNullCounts(columns: [String], expected: Int)
    /// Rows where **every** listed column is NULL (co-occurrence, not just
    /// per-column counts).
    case rowsAllNull(columns: [String], expected: Int)
    case valueCounts(column: String, expected: [String: Int])
    case orderedValues(column: String, expected: [String])
    case decimalSum(column: String, expectedCents: Int)
    case keySet(column: String, expected: Set<String>)
    case groupCounts(groupBy: String, countColumn: String, expectedPerGroup: Int)
    case groupSums(groupBy: String, valueColumn: String, expectedCents: [String: Int])
    case groupOrder(column: String, expected: [String])
}

public struct ChallengeCheck: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    /// Static expected copy shown for pass and fail (`decimal · 1,938 NULL ·
    /// sum 849,040.38`). Never derived from the actual result.
    public let expected: String
    public let assertions: [ChallengeAssertion]

    public init(id: String, title: String, expected: String,
                assertions: [ChallengeAssertion]) {
        self.id = id
        self.title = title
        self.expected = expected
        self.assertions = assertions
    }
}

public struct ChallengeCheckResult: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let expected: String
    public let actual: String
    public let passed: Bool

    public init(id: String, title: String, expected: String,
                actual: String, passed: Bool) {
        self.id = id
        self.title = title
        self.expected = expected
        self.actual = actual
        self.passed = passed
    }
}

public struct ChallengeValidationReport: Sendable, Equatable {
    public let challengeID: String
    public let checks: [ChallengeCheckResult]
    public let evaluatedRows: Int
    public let evaluatedColumns: Int

    public init(challengeID: String, checks: [ChallengeCheckResult],
                evaluatedRows: Int, evaluatedColumns: Int) {
        self.challengeID = challengeID
        self.checks = checks
        self.evaluatedRows = evaluatedRows
        self.evaluatedColumns = evaluatedColumns
    }

    public var passedCount: Int { checks.filter(\.passed).count }
    public var totalCount: Int { checks.count }
    public var allPassed: Bool { !checks.isEmpty && passedCount == totalCount }
}

/// One starting dataset of a challenge. `config` is the replayable import
/// config used when the challenge flow is created.
public struct ChallengeDataset: Sendable, Equatable {
    public let fileName: String
    public let displayName: String
    public let nodeTitle: String
    public let config: CSVImportConfig

    public init(fileName: String, displayName: String, nodeTitle: String,
                config: CSVImportConfig) {
        self.fileName = fileName
        self.displayName = displayName
        self.nodeTitle = nodeTitle
        self.config = config
    }
}

public struct GuidedChallenge: Identifiable, Sendable, Equatable {
    public let id: String
    public let number: Int
    public let title: String
    /// Mono dataset line in the picker (`dirty.csv · 20,000 × 5`).
    public let datasetSummary: String
    public let objective: String
    public let expectedSummary: String
    public let hints: [String]
    public let checks: [ChallengeCheck]
    public let datasets: [ChallengeDataset]

    public init(id: String, number: Int, title: String, datasetSummary: String,
                objective: String, expectedSummary: String, hints: [String],
                checks: [ChallengeCheck], datasets: [ChallengeDataset]) {
        self.id = id
        self.number = number
        self.title = title
        self.datasetSummary = datasetSummary
        self.objective = objective
        self.expectedSummary = expectedSummary
        self.hints = hints
        self.checks = checks
        self.datasets = datasets
    }

    public var hintCount: Int { hints.count }
}
