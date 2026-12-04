// DataPrep Studio — Execution (P3): TASK-P3-001.
// Spec references: DPS-SSD-001 §4.4 (clean operations), §4.5 (join),
// §4.6 (union), §5.5 (DAG execution + dirty propagation), §5.7 (cache keys).
//
// Public surface: Sendable value types only. DataFrame instances never cross
// this boundary; they stay inside the engine + DataEngine actors (spec §5.3).
//
// DEC-BRIEF contract documented here and in ExecutionEngine:
// a disabled node BYPASSES execution and returns its first input unchanged
// (plus an informational `disabled.bypass` diagnostic).

import Foundation
import Domain
import DataEngine

// MARK: - Before/after summary

/// Deterministic before/after counts for one executed node.
///
/// `inputRows`/`inputColumns` have one entry per input, in the same order the
/// executor consumed them (join: left then right; union: input order).
/// Optional counters are nil when they are not meaningful for the operation
/// (for example `duplicateRowsRemoved` outside `dedupe`).
public struct OperationSummary: Sendable, Equatable {
    public let inputRows: [Int]
    public let inputColumns: [Int]
    public let outputRows: Int
    public let outputColumns: Int
    public let rowsRemoved: Int?
    public let rowsAdded: Int?
    public let valuesChanged: Int?
    public let conversionFailures: Int
    public let duplicateRowsRemoved: Int?

    public init(
        inputRows: [Int] = [],
        inputColumns: [Int] = [],
        outputRows: Int,
        outputColumns: Int,
        rowsRemoved: Int? = nil,
        rowsAdded: Int? = nil,
        valuesChanged: Int? = nil,
        conversionFailures: Int = 0,
        duplicateRowsRemoved: Int? = nil
    ) {
        self.inputRows = inputRows
        self.inputColumns = inputColumns
        self.outputRows = outputRows
        self.outputColumns = outputColumns
        self.rowsRemoved = rowsRemoved
        self.rowsAdded = rowsAdded
        self.valuesChanged = valuesChanged
        self.conversionFailures = conversionFailures
        self.duplicateRowsRemoved = duplicateRowsRemoved
    }
}

// MARK: - Join diagnostics

/// Exact join counters for the inspector (spec §4.5).
///
/// "Keys" here means matchable (non-NULL) key groups. NULL keys never match
/// (see the executor), so they are deliberately not counted as duplicate key
/// groups: a duplicate NULL group can never multiply rows.
public struct JoinDiagnostics: Sendable, Equatable {
    public let leftRows: Int
    public let rightRows: Int
    public let matchedLeftRows: Int
    public let unmatchedLeftRows: Int
    public let unmatchedRightRows: Int
    public let duplicateLeftKeys: Int
    public let duplicateRightKeys: Int
    public let outputRows: Int
    public let isManyToMany: Bool

    public init(
        leftRows: Int,
        rightRows: Int,
        matchedLeftRows: Int,
        unmatchedLeftRows: Int,
        unmatchedRightRows: Int,
        duplicateLeftKeys: Int,
        duplicateRightKeys: Int,
        outputRows: Int,
        isManyToMany: Bool
    ) {
        self.leftRows = leftRows
        self.rightRows = rightRows
        self.matchedLeftRows = matchedLeftRows
        self.unmatchedLeftRows = unmatchedLeftRows
        self.unmatchedRightRows = unmatchedRightRows
        self.duplicateLeftKeys = duplicateLeftKeys
        self.duplicateRightKeys = duplicateRightKeys
        self.outputRows = outputRows
        self.isManyToMany = isManyToMany
    }
}

// MARK: - Per-node diagnostics

/// A node-scoped diagnostic produced while executing an operation.
///
/// `id` is stable for the same issue: by default it is the code plus the
/// column. The engine passes an explicit id that also contains the node UUID,
/// so two nodes reporting the same code never collide in a SwiftUI ForEach.
public struct ExecutionDiagnostic: Sendable, Equatable, Identifiable {
    public enum Severity: String, Sendable, Codable {
        case info
        case warning
        case error
    }

    public let id: String
    public let severity: Severity
    /// Machine-readable code, e.g. `filter.nullKeys`, `typeConversion.failures`,
    /// `join.manyToMany`, `union.sourceColumn`, `disabled.bypass`.
    public let code: String
    public let message: String
    public let column: String?

    public init(
        id: String? = nil,
        severity: Severity,
        code: String,
        message: String,
        column: String? = nil
    ) {
        self.id = id ?? Self.defaultIdentifier(code: code, column: column)
        self.severity = severity
        self.code = code
        self.message = message
        self.column = column
    }

    /// Stable default id: code plus optional column.
    public static func defaultIdentifier(code: String, column: String?) -> String {
        guard let column, !column.isEmpty else { return code }
        return "\(code)/\(column)"
    }
}

// MARK: - Graph issues

/// A graph/binding/configuration (or run-level) issue surfaced by `validate`
/// and by `execute`. Distinct from `ExecutionDiagnostic`, which is per-node
/// result metadata.
public struct GraphIssue: Sendable, Equatable, Identifiable {
    public enum Severity: String, Sendable, Codable {
        case warning
        case error
    }

    public let id: String
    public let nodeID: NodeID?
    public let severity: Severity
    public let code: String
    public let message: String

    public init(
        id: String? = nil,
        nodeID: NodeID?,
        severity: Severity,
        code: String,
        message: String
    ) {
        self.id = id ?? Self.defaultIdentifier(nodeID: nodeID, code: code, message: message)
        self.nodeID = nodeID
        self.severity = severity
        self.code = code
        self.message = message
    }

    /// Stable id for the same issue at the same node. The message participates
    /// so two distinct invalid-configuration messages on one node stay unique.
    public static func defaultIdentifier(nodeID: NodeID?, code: String, message: String) -> String {
        let node = nodeID?.uuidString ?? "graph"
        return "\(node)/\(code)/\(message)"
    }
}

// MARK: - Node result

/// Value-only result for one completed node. Contains a handle, never a frame.
public struct NodeExecutionResult: Sendable {
    public let nodeID: NodeID
    public let handle: ResultHandle
    public let schema: [ColumnSpec]
    public let columnOrder: [String]
    public let rowCount: Int
    public let columnCount: Int
    public let diagnostics: [ExecutionDiagnostic]
    public let summary: OperationSummary
    public let joinDiagnostics: JoinDiagnostics?
    /// The join kind that produced `joinDiagnostics` (nil for non-join steps).
    /// The inspector needs it to choose the right/label layout even when the
    /// user has staged a different kind in the draft (J-09 stale result).
    public let joinKind: JoinKind?
    public let durationMilliseconds: Int
    public let isCached: Bool

    public init(
        nodeID: NodeID,
        handle: ResultHandle,
        schema: [ColumnSpec],
        columnOrder: [String],
        rowCount: Int,
        columnCount: Int,
        diagnostics: [ExecutionDiagnostic],
        summary: OperationSummary,
        joinDiagnostics: JoinDiagnostics?,
        joinKind: JoinKind? = nil,
        durationMilliseconds: Int,
        isCached: Bool
    ) {
        self.nodeID = nodeID
        self.handle = handle
        self.schema = schema
        self.columnOrder = columnOrder
        self.rowCount = rowCount
        self.columnCount = columnCount
        self.diagnostics = diagnostics
        self.summary = summary
        self.joinDiagnostics = joinDiagnostics
        self.joinKind = joinKind
        self.durationMilliseconds = durationMilliseconds
        self.isCached = isCached
    }

    /// Cache provenance copy used when a run reuses a cached result.
    func withCacheMarker(isCached: Bool, durationMilliseconds: Int) -> NodeExecutionResult {
        NodeExecutionResult(
            nodeID: nodeID,
            handle: handle,
            schema: schema,
            columnOrder: columnOrder,
            rowCount: rowCount,
            columnCount: columnCount,
            diagnostics: diagnostics,
            summary: summary,
            joinDiagnostics: joinDiagnostics,
            joinKind: joinKind,
            durationMilliseconds: durationMilliseconds,
            isCached: isCached
        )
    }
}

// MARK: - Run outcome

/// Result of one `ExecutionEngine.execute` call.
///
/// `results` contains completed nodes only (succeeded, succeeded with
/// warnings, disabled bypass, and output pass-through). Skipped/failed/stale/
/// cancelled nodes have a status but no result.
public struct ExecutionOutcome: Sendable {
    public let results: [NodeID: NodeExecutionResult]
    public let issues: [GraphIssue]
    public let statuses: [NodeID: NodeExecutionStatus]
    public let cancelled: Bool
    public let durationMilliseconds: Int

    public init(
        results: [NodeID: NodeExecutionResult],
        issues: [GraphIssue],
        statuses: [NodeID: NodeExecutionStatus],
        cancelled: Bool,
        durationMilliseconds: Int
    ) {
        self.results = results
        self.issues = issues
        self.statuses = statuses
        self.cancelled = cancelled
        self.durationMilliseconds = durationMilliseconds
    }
}

// MARK: - Errors

/// Deterministic execution errors. Every case has a clear English message.
public enum ExecutionError: Error, LocalizedError, Sendable {
    case columnNotFound(String)
    case invalidConfiguration(String)
    case invalidComparison(column: String, value: String)
    case conversionRejected(column: String, failures: Int)
    case aggregateOverflow(column: String)
    case incompatibleJoinKey(left: String, right: String)
    case incompatibleUnionType(column: String)
    case missingInput(node: NodeID, required: Int, found: Int)
    case cycleDetected
    case upstreamFailed(NodeID)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .columnNotFound(let column):
            return "Column not found: \(column)"
        case .invalidConfiguration(let message):
            return "Invalid operation configuration: \(message)"
        case .invalidComparison(let column, let value):
            return "Value '\(value)' cannot be compared with column '\(column)' of that type."
        case .conversionRejected(let column, let failures):
            return "Type conversion rejected: \(failures) value(s) in column '\(column)' could not be converted."
        case .aggregateOverflow(let column):
            return "Integer sum overflowed while aggregating column '\(column)'. Convert the column to decimal first."
        case .incompatibleJoinKey(let left, let right):
            return "Join key columns '\(left)' and '\(right)' have incompatible types."
        case .incompatibleUnionType(let column):
            return "Column '\(column)' has conflicting types across union inputs."
        case .missingInput(let node, let required, let found):
            return "Node \(node.uuidString) requires \(required) input(s) but found \(found)."
        case .cycleDetected:
            return "The graph contains a cycle and cannot be executed."
        case .upstreamFailed(let node):
            return "Upstream node \(node.uuidString) failed; this node was not executed."
        case .cancelled:
            return "Execution cancelled."
        }
    }
}
