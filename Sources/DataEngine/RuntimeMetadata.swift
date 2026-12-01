// DataPrep Studio — Data Engine (P2): runtime metadata (spec §5.3).
//
// Runtime state is deliberately separate from persistent graph configuration.
// These value types never contain a DataFrame, are not Codable (so they cannot
// leak into project files), and are safe to hand to the UI / Equatable state.

import Foundation
import Domain

/// Severity for a runtime diagnostic.
public enum DiagnosticSeverity: String, Sendable {
    case info
    case warning
    case error
}

/// A runtime diagnostic produced by import or a data operation.
public struct RuntimeDiagnostic: Equatable, Sendable {
    public let severity: DiagnosticSeverity
    /// Stable machine-readable code (e.g. an ImportIssue.Kind raw value).
    public let code: String
    public let message: String
    public let column: String?

    public init(severity: DiagnosticSeverity, code: String, message: String, column: String? = nil) {
        self.severity = severity
        self.code = code
        self.message = message
        self.column = column
    }
}

/// Lightweight result metadata; never the data itself.
public struct ResultMetadata: Equatable, Sendable {
    public let rowCount: Int
    public let columnCount: Int
    public let generation: Int
    public let createdAt: Date

    public init(rowCount: Int, columnCount: Int, generation: Int, createdAt: Date) {
        self.rowCount = rowCount
        self.columnCount = columnCount
        self.generation = generation
        self.createdAt = createdAt
    }
}

/// Which profile results are currently cached for a dataset.
public struct CacheMetadata: Equatable, Sendable {
    public let cachedProfileModes: [ProfileMode]
    public let cachedProfileGeneration: Int?
    public let cachedDatasetCount: Int

    public init(
        cachedProfileModes: [ProfileMode],
        cachedProfileGeneration: Int?,
        cachedDatasetCount: Int
    ) {
        self.cachedProfileModes = cachedProfileModes
        self.cachedProfileGeneration = cachedProfileGeneration
        self.cachedDatasetCount = cachedDatasetCount
    }
}

/// UI-facing runtime snapshot for one dataset. Contains metadata only.
public struct DatasetRuntimeMetadata: Equatable, Sendable {
    public let handle: ResultHandle
    public let status: NodeExecutionStatus
    public let result: ResultMetadata
    public let diagnostics: [RuntimeDiagnostic]
    public let cache: CacheMetadata
    /// False after the resident frame was evicted; metadata stays available.
    public let isResident: Bool
    public let isPinned: Bool
    /// Estimated resident footprint (typed frame + preserved source frame).
    public let estimatedFootprintBytes: Int
    /// Display-only source name; nil for pipeline-created datasets.
    public let sourceDisplayName: String?

    public init(
        handle: ResultHandle,
        status: NodeExecutionStatus,
        result: ResultMetadata,
        diagnostics: [RuntimeDiagnostic],
        cache: CacheMetadata,
        isResident: Bool,
        isPinned: Bool,
        estimatedFootprintBytes: Int,
        sourceDisplayName: String?
    ) {
        self.handle = handle
        self.status = status
        self.result = result
        self.diagnostics = diagnostics
        self.cache = cache
        self.isResident = isResident
        self.isPinned = isPinned
        self.estimatedFootprintBytes = estimatedFootprintBytes
        self.sourceDisplayName = sourceDisplayName
    }
}
