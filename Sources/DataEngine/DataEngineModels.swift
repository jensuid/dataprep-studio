// DataPrep Studio — Data Engine (P2): shared models.
// No SwiftUI dependency. No file I/O. Pure computation types for engine adapter.

import Foundation
import Domain

// MARK: - Import configuration

/// Policy for an empty CSV field (distinct from an explicit null token).
public enum EmptyStringPolicy: String, Codable, CaseIterable, Sendable {
    /// An empty **unquoted** field is a missing/null value.
    case missing
    /// An empty **unquoted** field is an empty string value.
    ///
    /// Quoted fields are always literal (owner DEC-BRIEF-13): `""` is an empty
    /// string and `"NA"` is the literal text NA, regardless of this policy.
    case emptyString
}

/// Policy for data rows that do not match the header shape (spec §4.2).
public enum MalformedRowPolicy: String, Codable, CaseIterable, Sendable {
    /// Abort the import at the first malformed row.
    case fail
    /// Drop the row but count it and report an issue.
    case skip
    /// Drop the row, count it, and keep its raw text for inspection.
    case quarantine
}

/// Import file format recorded with the dataset (spec §4.2; P5-008 JSON).
///
/// `csv`/`tsv` are the MVP formats; `json` adds the DEC-BRIEF-22 contract
/// (top-level array of objects). The enum is persisted through the project's
/// `SourceFormat` (schema v6), so a future case is a schema change.
public enum ImportFileFormat: String, Codable, CaseIterable, Sendable {
    case csv
    case tsv
    case json
}

/// Policy for JSON values that are objects or arrays (DEC-BRIEF-22).
///
/// `compactJSONString` is the owner-decided behaviour: a nested value is stored
/// as a compact JSON string in a string column and reported with the
/// `json.nestedValue` warning. Flattening and relational modeling are
/// explicitly out of scope. A single documented case keeps the persisted
/// vocabulary honest: importing unknown policies fails instead of guessing.
public enum NestedValuePolicy: String, Codable, CaseIterable, Sendable {
    case compactJSONString
}

/// Complete, replayable import configuration (spec §4.2).
///
/// Historically CSV/TSV-only; TASK-P5-008 extends the same replayable object to
/// JSON so reload, eviction replay and project persistence keep one contract.
/// CSV-specific fields (delimiter/quote/escape/header/empty-string policy) are
/// ignored for JSON; the shared fields (encoding, malformed policy, invalid
/// value policy, overrides, preview limit, date formats/locale) apply as
/// documented per format.
///
/// Recorded with the dataset so reopening or refreshing is reproducible.
/// `Codable` is implemented explicitly because `String.Encoding` and
/// `Character` do not conform to `Codable`.
public struct CSVImportConfig: Equatable, Sendable, Codable {
    /// File format of the source. Defaults to `.csv` so existing callers keep
    /// their behaviour; `DataEngine.importJSON` normalizes it to `.json`.
    public var format: ImportFileFormat
    /// Single-character field separator (`,` for CSV, `\t` for TSV).
    public var delimiter: String
    /// Whether the first record holds column names.
    public var hasHeader: Bool
    /// Text encoding used to decode the file.
    public var encoding: String.Encoding
    /// Character that starts/ends a quoted field.
    public var quoteCharacter: Character
    /// Character that escapes the next character inside a quoted field.
    /// `nil` means RFC 4180 doubled quotes (`""`) are the only escape.
    public var escapeCharacter: Character?
    /// Decimal separator used when parsing numeric values.
    public var decimalSeparator: Character
    /// Thousands/grouping separator used when parsing numeric values.
    public var thousandsSeparator: Character?
    /// Ordered date formats tried during inference/conversion (POSIX syntax).
    /// Empty means dates are not inferred (ambiguous formats are never guessed).
    public var dateFormats: [String]
    /// Locale identifier for date parsing; defaults to `en_US_POSIX`.
    public var localeIdentifier: String?
    /// Tokens that mean null for **unquoted** fields. Quoted fields are literal
    /// (owner DEC-BRIEF-13), so `"NA"` imports as the string NA, not null.
    public var missingValueTokens: [String]
    /// How empty fields are interpreted.
    public var emptyStringPolicy: EmptyStringPolicy
    /// What to do with malformed rows.
    public var malformedRowPolicy: MalformedRowPolicy
    /// What to do when an explicit type override cannot convert a value.
    public var invalidValuePolicy: InvalidValuePolicy
    /// Per-column explicit type choices; recorded so the import is replayable.
    public var columnTypeOverrides: [String: ColumnType]
    /// When non-nil, import only this many data rows (preview mode). The
    /// report marks the result `isPartial` and counts omitted rows.
    public var previewRowLimit: Int?
    /// Policy for nested JSON objects/arrays (DEC-BRIEF-22). Meaningful only
    /// for `.json`; persisted so a replay never silently changes the policy.
    public var nestedValuePolicy: NestedValuePolicy

    public init(
        format: ImportFileFormat = .csv,
        delimiter: String = ",",
        hasHeader: Bool = true,
        encoding: String.Encoding = .utf8,
        quoteCharacter: Character = "\"",
        escapeCharacter: Character? = nil,
        decimalSeparator: Character = ".",
        thousandsSeparator: Character? = nil,
        dateFormats: [String] = [],
        localeIdentifier: String? = nil,
        missingValueTokens: [String] = ["NA", "N/A", "null", "NULL", "nil", "NaN"],
        emptyStringPolicy: EmptyStringPolicy = .missing,
        malformedRowPolicy: MalformedRowPolicy = .fail,
        invalidValuePolicy: InvalidValuePolicy = .convertToNull,
        columnTypeOverrides: [String: ColumnType] = [:],
        previewRowLimit: Int? = nil,
        nestedValuePolicy: NestedValuePolicy = .compactJSONString
    ) {
        self.format = format
        self.delimiter = delimiter
        self.hasHeader = hasHeader
        self.encoding = encoding
        self.quoteCharacter = quoteCharacter
        self.escapeCharacter = escapeCharacter
        self.decimalSeparator = decimalSeparator
        self.thousandsSeparator = thousandsSeparator
        self.dateFormats = dateFormats
        self.localeIdentifier = localeIdentifier
        self.missingValueTokens = missingValueTokens
        self.emptyStringPolicy = emptyStringPolicy
        self.malformedRowPolicy = malformedRowPolicy
        self.invalidValuePolicy = invalidValuePolicy
        self.columnTypeOverrides = columnTypeOverrides
        self.previewRowLimit = previewRowLimit
        self.nestedValuePolicy = nestedValuePolicy
    }

    private enum CodingKeys: String, CodingKey {
        case format, delimiter, hasHeader, encodingRawValue, quoteCharacter, escapeCharacter
        case decimalSeparator, thousandsSeparator, dateFormats, localeIdentifier
        case missingValueTokens, emptyStringPolicy, malformedRowPolicy
        case invalidValuePolicy, columnTypeOverrides, previewRowLimit
        case nestedValuePolicy
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        func singleCharacter(_ value: String, _ key: CodingKeys) throws -> Character {
            guard value.count == 1, let character = value.first else {
                throw DecodingError.dataCorruptedError(
                    forKey: key,
                    in: container,
                    debugDescription: "Expected exactly one character"
                )
            }
            return character
        }

        let quote = try container.decode(String.self, forKey: .quoteCharacter)
        let escape = try container.decodeIfPresent(String.self, forKey: .escapeCharacter)
        let decimal = try container.decode(String.self, forKey: .decimalSeparator)
        let thousands = try container.decodeIfPresent(String.self, forKey: .thousandsSeparator)

        self.init(
            format: try container.decodeIfPresent(ImportFileFormat.self, forKey: .format) ?? .csv,
            delimiter: try container.decode(String.self, forKey: .delimiter),
            hasHeader: try container.decode(Bool.self, forKey: .hasHeader),
            encoding: String.Encoding(rawValue: try container.decode(UInt.self, forKey: .encodingRawValue)),
            quoteCharacter: try singleCharacter(quote, .quoteCharacter),
            escapeCharacter: try escape.map { try singleCharacter($0, .escapeCharacter) },
            decimalSeparator: try singleCharacter(decimal, .decimalSeparator),
            thousandsSeparator: try thousands.map { try singleCharacter($0, .thousandsSeparator) },
            dateFormats: try container.decode([String].self, forKey: .dateFormats),
            localeIdentifier: try container.decodeIfPresent(String.self, forKey: .localeIdentifier),
            missingValueTokens: try container.decode([String].self, forKey: .missingValueTokens),
            emptyStringPolicy: try container.decode(EmptyStringPolicy.self, forKey: .emptyStringPolicy),
            malformedRowPolicy: try container.decode(MalformedRowPolicy.self, forKey: .malformedRowPolicy),
            invalidValuePolicy: try container.decode(InvalidValuePolicy.self, forKey: .invalidValuePolicy),
            columnTypeOverrides: try container.decode([String: ColumnType].self, forKey: .columnTypeOverrides),
            previewRowLimit: try container.decodeIfPresent(Int.self, forKey: .previewRowLimit),
            nestedValuePolicy: try container.decodeIfPresent(NestedValuePolicy.self, forKey: .nestedValuePolicy)
                ?? .compactJSONString
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(format, forKey: .format)
        try container.encode(delimiter, forKey: .delimiter)
        try container.encode(hasHeader, forKey: .hasHeader)
        try container.encode(encoding.rawValue, forKey: .encodingRawValue)
        try container.encode(String(quoteCharacter), forKey: .quoteCharacter)
        try container.encodeIfPresent(escapeCharacter.map { String($0) }, forKey: .escapeCharacter)
        try container.encode(String(decimalSeparator), forKey: .decimalSeparator)
        try container.encodeIfPresent(thousandsSeparator.map { String($0) }, forKey: .thousandsSeparator)
        try container.encode(dateFormats, forKey: .dateFormats)
        try container.encodeIfPresent(localeIdentifier, forKey: .localeIdentifier)
        try container.encode(missingValueTokens, forKey: .missingValueTokens)
        try container.encode(emptyStringPolicy, forKey: .emptyStringPolicy)
        try container.encode(malformedRowPolicy, forKey: .malformedRowPolicy)
        try container.encode(invalidValuePolicy, forKey: .invalidValuePolicy)
        try container.encode(columnTypeOverrides, forKey: .columnTypeOverrides)
        try container.encodeIfPresent(previewRowLimit, forKey: .previewRowLimit)
        try container.encode(nestedValuePolicy, forKey: .nestedValuePolicy)
    }
}

/// Runtime memory-policy snapshot. `budgetBytes == 0` means unlimited.
public struct MemoryStatus: Equatable, Sendable {
    public let budgetBytes: Int
    public let residentBytes: Int
    public let residentDatasetCount: Int
    public let evictedDatasetCount: Int
    public let pinnedDatasetCount: Int
    public let isOverBudget: Bool

    public init(
        budgetBytes: Int,
        residentBytes: Int,
        residentDatasetCount: Int,
        evictedDatasetCount: Int,
        pinnedDatasetCount: Int,
        isOverBudget: Bool
    ) {
        self.budgetBytes = budgetBytes
        self.residentBytes = residentBytes
        self.residentDatasetCount = residentDatasetCount
        self.evictedDatasetCount = evictedDatasetCount
        self.pinnedDatasetCount = pinnedDatasetCount
        self.isOverBudget = isOverBudget
    }
}

/// Advisory recommendation from the pre-import memory check.
public enum ImportPreflightRecommendation: String, Codable, Sendable {
    case proceed
    case previewFirst
}

/// Advisory preflight computed before a full-file load (spec §4.2).
/// This is an estimate, not a RAM guarantee.
public struct ImportPreflight: Equatable, Sendable {
    public let fileSizeBytes: Int
    public let estimatedRows: Int
    public let estimatedColumnCount: Int
    public let estimatedResidentBytes: Int
    public let budgetBytes: Int
    public let currentResidentBytes: Int
    public let fitsBudget: Bool
    /// Transient peak during import (tokenizer/frame copies), not the resident
    /// footprint. Measured factors: CSV 2.76–3.15×, JSON 1.25× (P6-001-BENCH).
    public let estimatedPeakBytes: Int
    /// Memory the process can still allocate, when the platform can answer
    /// (`os_proc_available_memory`); 0 means "not measured".
    public let availableMemoryBytes: Int
    public let fitsAvailableMemory: Bool
    public let recommendation: ImportPreflightRecommendation
    public let note: String

    public init(
        fileSizeBytes: Int,
        estimatedRows: Int,
        estimatedColumnCount: Int,
        estimatedResidentBytes: Int,
        budgetBytes: Int,
        currentResidentBytes: Int,
        fitsBudget: Bool,
        estimatedPeakBytes: Int = 0,
        availableMemoryBytes: Int = 0,
        fitsAvailableMemory: Bool = true,
        recommendation: ImportPreflightRecommendation,
        note: String
    ) {
        self.fileSizeBytes = fileSizeBytes
        self.estimatedRows = estimatedRows
        self.estimatedColumnCount = estimatedColumnCount
        self.estimatedResidentBytes = estimatedResidentBytes
        self.budgetBytes = budgetBytes
        self.currentResidentBytes = currentResidentBytes
        self.fitsBudget = fitsBudget
        self.estimatedPeakBytes = estimatedPeakBytes
        self.availableMemoryBytes = availableMemoryBytes
        self.fitsAvailableMemory = fitsAvailableMemory
        self.recommendation = recommendation
        self.note = note
    }
}

// MARK: - Import report

/// A single diagnostic produced while importing.
public struct ImportIssue: Equatable, Codable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case malformedRow
        case unterminatedQuote
        case emptyRow
        case conversionFailed
        /// A nested JSON object/array was stored as a compact JSON string
        /// (DEC-BRIEF-22; runtime code `json.nestedValue`).
        case nestedValue
        /// A JSON column mixed incompatible value kinds and was stored as
        /// strings (runtime code `json.mixedTypes`).
        case mixedTypes
        /// A JSON integer did not fit the engine's Int column and was kept as
        /// its exact digit string (runtime code `json.numberOutOfRange`).
        case numberOutOfRange
    }

    /// Issue category.
    public let kind: Kind
    /// 1-based physical line in the source (CSV/TSV) or 1-based array index in
    /// the document (JSON); `0` means document-scoped.
    public let line: Int
    /// Column name when the issue is column-scoped.
    public let column: String?
    /// Human-readable explanation.
    public let message: String
    /// Original record text, kept for quarantine/inspection when available.
    public let rawLine: String?
    /// Number of values this issue applies to, when the engine counts them
    /// (DEC-BRIEF-25, ratified 2026-12-05: count over **loaded** rows; rows
    /// above the preview limit are not scanned). Only the JSON
    /// `numberOutOfRange` issue carries a count today; `nil` means "not
    /// counted" and must never be rendered as 0.
    public let affectedValues: Int?

    public init(kind: Kind, line: Int, column: String? = nil, message: String, rawLine: String? = nil, affectedValues: Int? = nil) {
        self.kind = kind
        self.line = line
        self.column = column
        self.message = message
        self.rawLine = rawLine
        self.affectedValues = affectedValues
    }
}

/// Outcome of attempting to convert one column to an explicit type (§4.4).
public struct ColumnConversionReport: Equatable, Codable, Sendable {
    public let column: String
    public let requestedType: ColumnType
    public let appliedType: ColumnType
    public let attempted: Int
    public let succeeded: Int
    public let failed: Int
    public let failedExamples: [String]
    public let policy: InvalidValuePolicy

    public init(
        column: String,
        requestedType: ColumnType,
        appliedType: ColumnType,
        attempted: Int,
        succeeded: Int,
        failed: Int,
        failedExamples: [String],
        policy: InvalidValuePolicy
    ) {
        self.column = column
        self.requestedType = requestedType
        self.appliedType = appliedType
        self.attempted = attempted
        self.succeeded = succeeded
        self.failed = failed
        self.failedExamples = failedExamples
        self.policy = policy
    }

    /// True when the requested conversion could not be applied and the
    /// column kept its original string values (`keepOriginal` policy).
    public var keptOriginalValues: Bool { requestedType != appliedType }
}

/// Bounded import report: counts plus diagnostics (spec §4.2).
///
/// Invariant: `rowsRead == rowsImported + rowsSkipped + rowsQuarantined + rowsOmitted`.
public struct ImportReport: Equatable, Codable, Sendable {
    /// Data rows scanned (header excluded), including skipped/quarantined.
    public let rowsRead: Int
    /// Rows materialized into the dataset.
    public let rowsImported: Int
    /// Rows dropped by the `skip` policy or blank-line handling.
    public let rowsSkipped: Int
    /// Rows dropped by the `quarantine` policy (raw text in `issues`).
    public let rowsQuarantined: Int
    /// Well-formed rows not materialized because `previewRowLimit` was hit.
    public let rowsOmitted: Int
    /// True when `previewRowLimit` truncated the dataset.
    public let isPartial: Bool
    /// Diagnostics; capped to keep the report bounded.
    public let issues: [ImportIssue]
    /// True when more issues were produced than were retained.
    public let issuesTruncated: Bool
    /// Explicit type-override attempts that had to report failures.
    public let conversions: [ColumnConversionReport]

    public init(
        rowsRead: Int,
        rowsImported: Int,
        rowsSkipped: Int,
        rowsQuarantined: Int,
        rowsOmitted: Int,
        isPartial: Bool,
        issues: [ImportIssue],
        issuesTruncated: Bool,
        conversions: [ColumnConversionReport]
    ) {
        self.rowsRead = rowsRead
        self.rowsImported = rowsImported
        self.rowsSkipped = rowsSkipped
        self.rowsQuarantined = rowsQuarantined
        self.rowsOmitted = rowsOmitted
        self.isPartial = isPartial
        self.issues = issues
        self.issuesTruncated = issuesTruncated
        self.conversions = conversions
    }

    /// Sum of rows accounted for; equals `rowsRead` when the invariant holds.
    public var rowsAccountedFor: Int {
        rowsImported + rowsSkipped + rowsQuarantined + rowsOmitted
    }
}

// MARK: - Export / handles / profiles

/// What may happen when an export destination already exists (spec §4.8:
/// overwriting requires explicit confirmation; the engine's default is safe).
public enum ExportOverwritePolicy: String, Codable, Sendable {
    /// Refuse to touch an existing file.
    case failIfExists
    /// Overwrite an existing destination after explicit caller confirmation.
    /// Never applies to the dataset's original source file.
    case overwrite
}

/// Settings for CSV export.
public struct CSVExportSettings: Equatable, Sendable {
    /// nil means inherit the dataset's recorded import delimiter (N-18).
    public var delimiter: String?
    public var includeHeader: Bool
    /// nil means inherit the dataset's recorded import encoding (N-22), so a
    /// non-UTF-8 import (e.g. isoLatin1) can be re-imported with its own
    /// recorded settings without mojibake. An explicit encoding always wins.
    public var encoding: String.Encoding?
    /// nil means inherit the dataset's recorded import quote character (N-22).
    /// The effective character is used both to quote fields and to double an
    /// embedded quote (RFC 4180 style) instead of a hardcoded `"`.
    public var quoteCharacter: Character?
    /// Text written for null values (escaped like any other field).
    public var nullRepresentation: String
    public var overwritePolicy: ExportOverwritePolicy
    /// Date formats used for date/datetime columns; empty means derive from
    /// the dataset's recorded import formats, else ISO8601.
    public var dateFormats: [String]
    public var localeIdentifier: String?
    /// Decimal separator for numeric output; nil inherits the import config.
    public var decimalSeparator: Character?
    /// Thousands separator for numeric output; nil inherits the import config.
    public var thousandsSeparator: Character?

    public init(
        delimiter: String? = nil,
        includeHeader: Bool = true,
        encoding: String.Encoding? = nil,
        quoteCharacter: Character? = nil,
        nullRepresentation: String = "",
        overwritePolicy: ExportOverwritePolicy = .failIfExists,
        dateFormats: [String] = [],
        localeIdentifier: String? = nil,
        decimalSeparator: Character? = nil,
        thousandsSeparator: Character? = nil
    ) {
        self.delimiter = delimiter
        self.includeHeader = includeHeader
        self.encoding = encoding
        self.quoteCharacter = quoteCharacter
        self.nullRepresentation = nullRepresentation
        self.overwritePolicy = overwritePolicy
        self.dateFormats = dateFormats
        self.localeIdentifier = localeIdentifier
        self.decimalSeparator = decimalSeparator
        self.thousandsSeparator = thousandsSeparator
    }
}

/// Metadata of a written export artifact.
public struct ExportArtifact: Equatable, Sendable {
    public let destination: String
    public let rowCount: Int
    public let columnCount: Int
    public let byteCount: Int

    public init(destination: String, rowCount: Int, columnCount: Int, byteCount: Int) {
        self.destination = destination
        self.rowCount = rowCount
        self.columnCount = columnCount
        self.byteCount = byteCount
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

/// Typed payload for a min/max statistic.
public enum ProfileValue: Hashable, Sendable {
    case integer(Int)
    case decimal(Double)
    case date(Date)

    public var intValue: Int? {
        if case .integer(let value) = self { return value }
        return nil
    }

    public var doubleValue: Double? {
        if case .decimal(let value) = self { return value }
        return nil
    }

    public var dateValue: Date? {
        if case .date(let value) = self { return value }
        return nil
    }
}

/// A min/max statistic. The basis is part of the value: a statistic computed
/// from a sample can never report `isExact == true` (spec §4.3, gate B-02).
public enum ProfileStatistic: Hashable, Sendable {
    case value(ProfileValue)
    case sampledValue(ProfileValue, sample: Int, total: Int)
    case notApplicable

    public var isExact: Bool {
        if case .value = self { return true }
        return false
    }

    public var isSampled: Bool {
        if case .sampledValue = self { return true }
        return false
    }

    public var value: ProfileValue? {
        switch self {
        case .value(let value): return value
        case .sampledValue(let value, _, _): return value
        case .notApplicable: return nil
        }
    }

    public var intValue: Int? { value?.intValue }
    public var doubleValue: Double? { value?.doubleValue }
    public var dateValue: Date? { value?.dateValue }
}

/// Basis label for all per-column statistics (row count, missing %, distinct,
/// min/max). Kept separate from the statistic payload so a sampled value can
/// never masquerade as exact (gate B-02).
public enum ProfileLabel: Hashable, Sendable {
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

/// Quick vs full profiling (spec §4.3).
public enum ProfileMode: String, Codable, CaseIterable, Sendable {
    case quick
    case full
}

/// Sampling policy for quick profiling. Recorded so a profile result can be
/// reproduced and so caches are keyed by configuration.
public struct ProfilingConfiguration: Codable, Equatable, Hashable, Sendable {
    public var quickRowThreshold: Int
    public var quickSampleSize: Int

    public init(quickRowThreshold: Int = 100_000, quickSampleSize: Int = 10_000) {
        self.quickRowThreshold = max(0, quickRowThreshold)
        self.quickSampleSize = max(1, quickSampleSize)
    }
}

/// Explicit basis for a profile result: how many rows were scanned and why.
public struct ProfileBasis: Codable, Equatable, Sendable {
    public let mode: ProfileMode
    public let rowsTotal: Int
    public let rowsScanned: Int
    public let isSampled: Bool
    public let configuration: ProfilingConfiguration

    public init(
        mode: ProfileMode,
        rowsTotal: Int,
        rowsScanned: Int,
        isSampled: Bool,
        configuration: ProfilingConfiguration
    ) {
        self.mode = mode
        self.rowsTotal = rowsTotal
        self.rowsScanned = rowsScanned
        self.isSampled = isSampled
        self.configuration = configuration
    }
}

/// Progress of a profiling run (per column).
public struct ProfileProgress: Codable, Equatable, Sendable {
    public let completedColumns: Int
    public let totalColumns: Int
    public let fraction: Double

    public init(completedColumns: Int, totalColumns: Int, fraction: Double) {
        self.completedColumns = completedColumns
        self.totalColumns = totalColumns
        self.fraction = fraction
    }
}

/// Request for a profile run.
public struct ProfileRequest: Codable, Equatable, Sendable {
    public var mode: ProfileMode
    public var configuration: ProfilingConfiguration

    public init(
        mode: ProfileMode = .quick,
        configuration: ProfilingConfiguration = ProfilingConfiguration()
    ) {
        self.mode = mode
        self.configuration = configuration
    }
}

/// Result of a profile run, with basis and cache provenance.
public struct ProfileResult: Equatable, Sendable {
    public let profiles: [ColumnProfile]
    public let basis: ProfileBasis
    public let generation: Int
    public let fromCache: Bool

    public init(
        profiles: [ColumnProfile],
        basis: ProfileBasis,
        generation: Int,
        fromCache: Bool
    ) {
        self.profiles = profiles
        self.basis = basis
        self.generation = generation
        self.fromCache = fromCache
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
    public let statLabel: ProfileLabel

    public init(
        columnName: String,
        columnType: ColumnType,
        missingCount: Int,
        missingPercent: Double,
        distinctCount: Int,
        topDistribution: [String: Int]?,
        min: ProfileStatistic,
        max: ProfileStatistic,
        statLabel: ProfileLabel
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

/// One preview cell. Null, empty string and invalid values are distinct so
/// the UI can render them differently (spec §3.5, gate M-02).
public enum PreviewCell: Hashable, Sendable {
    case value(String)
    case emptyString
    case null
    case invalid(original: String)

    public var displayString: String {
        switch self {
        case .value(let text): return text
        case .emptyString: return ""
        case .null: return ""
        case .invalid(let original): return original.isEmpty ? "<invalid>" : original
        }
    }

    public var invalidOriginal: String? {
        if case .invalid(let original) = self { return original }
        return nil
    }
}

/// A bounded page of preview rows for the Explore view.
///
/// `rowIDs` are stable source row indices (spec §3.5: stable internal row
/// identity for selection/lineage); `totalRows` is the count after
/// filter/search, before pagination. Rows are string-formatted for display;
/// the full dataset is never materialized as UI rows.
public struct PreviewPage: Sendable, Equatable {
    public let offset: Int
    public let limit: Int
    public let totalRows: Int
    public let columns: [String]
    /// Type of each projected column, parallel to `columns`. Empty when the
    /// caller constructed a page without schema context (old tests/fixtures).
    public let columnTypes: [ColumnType]
    public let rowIDs: [Int]
    /// Typed cell statuses (null / empty / invalid).
    public let cells: [[PreviewCell]]

    /// Display strings for compatibility; prefer `cells` in new UI code.
    public var rows: [[String]] {
        cells.map { row in row.map(\.displayString) }
    }

    public init(
        offset: Int,
        limit: Int,
        totalRows: Int,
        columns: [String],
        columnTypes: [ColumnType] = [],
        rowIDs: [Int],
        cells: [[PreviewCell]]
    ) {
        self.offset = offset
        self.limit = limit
        self.totalRows = totalRows
        self.columns = columns
        self.columnTypes = columnTypes
        self.rowIDs = rowIDs
        self.cells = cells
    }
}

/// Result of a CSV import: handle + initial metadata for UI.
public struct ImportResult: Sendable {
    public let handle: ResultHandle
    public let rowCount: Int
    public let columnCount: Int
    public let schema: [ColumnSpec]
    public let columnProfiles: [ColumnProfile]
    /// Basis for the quick profile computed after load (spec §4.3).
    public let profileBasis: ProfileBasis
    public let previewPages: [PreviewPage]
    public let generation: Int
    /// Effective, replayable import settings (including applied overrides).
    public let settings: CSVImportConfig
    /// Counts and diagnostics for skipped/quarantined/malformed rows.
    public let report: ImportReport

    public init(
        handle: ResultHandle,
        rowCount: Int,
        columnCount: Int,
        schema: [ColumnSpec],
        columnProfiles: [ColumnProfile],
        profileBasis: ProfileBasis,
        previewPages: [PreviewPage],
        generation: Int,
        settings: CSVImportConfig,
        report: ImportReport
    ) {
        self.handle = handle
        self.rowCount = rowCount
        self.columnCount = columnCount
        self.schema = schema
        self.columnProfiles = columnProfiles
        self.profileBasis = profileBasis
        self.previewPages = previewPages
        self.generation = generation
        self.settings = settings
        self.report = report
    }
}
