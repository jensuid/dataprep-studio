// DataPrep Studio — Data Engine (P2): shared models.
// No SwiftUI dependency. No file I/O. Pure computation types for engine adapter.

import Foundation
import Domain

/// Configuration for CSV/TSV import.
public struct CSVImportConfig: Sendable {
    public var delimiter: String
    public var hasHeader: Bool
    public var encoding: String.Encoding
    public var missingValueTokens: [String]

    public init(
        delimiter: String = ",",
        hasHeader: Bool = true,
        encoding: String.Encoding = .utf8,
        missingValueTokens: [String] = ["", "NA", "N/A", "null", "NULL", "nil", "NaN"]
    ) {
        self.delimiter = delimiter
        self.hasHeader = hasHeader
        self.encoding = encoding
        self.missingValueTokens = missingValueTokens
    }
}

/// Settings for CSV export.
public struct CSVExportSettings: Sendable {
    public var delimiter: String
    public var includeHeader: Bool

    public init(delimiter: String = ",", includeHeader: Bool = true) {
        self.delimiter = delimiter
        self.includeHeader = includeHeader
    }
}

/// Opaque handle to a stored DataFrame result in the engine.
/// UI holds handles, never DataFrames (spec §5.3).
public struct ResultHandle: Sendable, Hashable, Codable {
    public let id: UUID

    public init(id: UUID = UUID()) {
        self.id = id
    }
}

/// Labels whether a statistic was computed on the full dataset or a sample.
/// Spec §4.3: "Labels statistics as exact vs sampled (visible in UI)."
public enum ProfileStatistic: Sendable, Hashable {
    case exact(Int)
    case sampled(sample: Int, total: Int)
    case notApplicable

    public var isExact: Bool {
        if case .exact = self { return true }
        return false
    }

    public var isSampled: Bool {
        if case .sampled = self { return true }
        return false
    }
}

/// Per-column profile for the Explore view.
public struct ColumnProfile: Sendable, Hashable {
    public let columnName: String
    public let columnType: ColumnType
    public let missingCount: Int
    public let missingPercent: Double
    public let distinctCount: Int
    public let topDistribution: [String: Int]?
    public let min: ProfileStatistic
    public let max: ProfileStatistic
    public let statLabel: ProfileStatistic

    public init(
        columnName: String,
        columnType: ColumnType,
        missingCount: Int,
        missingPercent: Double,
        distinctCount: Int,
        topDistribution: [String: Int]?,
        min: ProfileStatistic,
        max: ProfileStatistic,
        statLabel: ProfileStatistic
    ) {
        self.columnName = columnName
        self.columnType = columnType
        self.missingCount = missingCount
        self.missingPercent = missingPercent
        self.distinctCount = distinctCount
        self.topDistribution = topDistribution
        self.min = min
        self.max = max
        self.statLabel = statLabel
    }
}

/// A bounded page of preview rows for the Explore view.
/// Rows are string-formatted for display; never full dataset.
public struct PreviewPage: Sendable {
    public let offset: Int
    public let limit: Int
    public let rows: [[String]]

    public init(offset: Int, limit: Int, rows: [[String]]) {
        self.offset = offset
        self.limit = limit
        self.rows = rows
    }
}

/// Result of a CSV import: handle + initial metadata for UI.
public struct ImportResult: Sendable {
    public let handle: ResultHandle
    public let rowCount: Int
    public let columnCount: Int
    public let schema: [ColumnSpec]
    public let columnProfiles: [ColumnProfile]
    public let previewPages: [PreviewPage]
    public let generation: Int

    public init(
        handle: ResultHandle,
        rowCount: Int,
        columnCount: Int,
        schema: [ColumnSpec],
        columnProfiles: [ColumnProfile],
        previewPages: [PreviewPage],
        generation: Int
    ) {
        self.handle = handle
        self.rowCount = rowCount
        self.columnCount = columnCount
        self.schema = schema
        self.columnProfiles = columnProfiles
        self.previewPages = previewPages
        self.generation = generation
    }
}
