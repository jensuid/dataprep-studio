// DataPrep Studio — Persistence layer: durable project configuration models.
// Runtime DataFrames, caches, execution state, and transient UI state are NEVER
// serialized as project configuration (spec §4.1, §5.3, §8.1).
//
// Spec references: DPS-SSD-001 §4.1 (project management), §4.2 (import),
// §5.3 (persistent models), §8.1 (project storage).
// Phase 0 findings: mtime must be normalized to whole seconds because ISO-8601
// JSON round-trips lose sub-second precision (spikes/PersistenceSpike).

import Foundation
import Domain

// MARK: - Manifest

/// Schema version of the current project format (spec §8.1).
/// Bump on any format change; migrations are routed through ProjectStore's
/// migration hook.
public enum ProjectSchema {
    /// v1: initial P1 package (minimal import configuration).
    /// v2: P4 — replayable import configuration (quote/escape/decimal/thousands,
    ///     date formats, locale, invalid-value policy, type overrides, preview
    ///     limit, explicit empty-string policy). Migration v1→v2 fills defaults
    ///     and keeps a recoverable package backup (spec §8.1).
    /// v3: P5 — `Operation.aggregate` (Group By + aggregations). The enum case
    ///     is the only format change, so v2 workflows decode unchanged; v2→v3
    ///     rewrites the manifest and keeps a recoverable backup. A v3 package
    ///     that contains an aggregate step is intentionally unreadable by a v2
    ///     build (it fails cleanly on the unknown operation case).
    /// v4: P5 — `Operation.unpivot` (selected columns → name/value rows). Same
    ///     additive-vocabulary rule as v3: a v3 package (including one with an
    ///     aggregate step) decodes unchanged, is rewritten to v4, and keeps a
    ///     recoverable `.pre-migration-v3-*` backup. A v4 package containing an
    ///     unpivot step is intentionally unreadable by a v3 build.
    /// v5: P5 — `JoinKind.right` / `JoinKind.full` (outer join vocabulary).
    ///     A v4 package containing inner/left joins (including aggregate and
    ///     unpivot steps) decodes unchanged, is rewritten to v5, and keeps a
    ///     recoverable `.pre-migration-v4-*` backup. A v5 package containing a
    ///     right/full join is intentionally unreadable by a v4 build.
    /// v6: P5-008 — JSON sources become persisted vocabulary: `SourceFormat.json`
    ///     and `ImportConfiguration.nestedValuePolicy` (DEC-BRIEF-22). A v5
    ///     package (CSV/TSV sources only) decodes unchanged, is rewritten to v6,
    ///     and keeps a recoverable `.pre-migration-v5-*` backup. A v6 package
    ///     with a `.json` source is intentionally unreadable by a v5 build.
    /// v7: P6-002 — `Operation.pivot` + `NodeKind.pivot` (DEC-BRIEF-28). Same
    ///     additive-vocabulary rule as v3–v6: a v6 package decodes unchanged,
    ///     is rewritten to v7, and keeps a recoverable `.pre-migration-v6-*`
    ///     backup. A v7 package containing a pivot step is intentionally
    ///     unreadable by a v6 build (version gate, clean error).
    /// v8: P6-011 — `Operation.calculatedField` + `NodeKind.calculatedField`
    ///     (DEC-BRIEF-26). The expression is persisted as the original **text**
    ///     (not an AST), so older builds can still display and revalidate it.
    ///     Same additive-vocabulary rule: a v7 package decodes unchanged, is
    ///     rewritten to v8, and keeps a recoverable `.pre-migration-v7-*`
    ///     backup. A v8 package containing a calculated-field step is
    ///     intentionally unreadable by a v7 build (version gate, clean error).
    public static let current: Int = 8
}

/// Top-level project metadata stored in `manifest.json`.
public struct ProjectManifest: Codable, Hashable, Sendable {
    public var schemaVersion: Int
    public var projectID: UUID
    public var name: String
    public var createdAt: Date
    public var lastModified: Date

    public init(name: String,
                schemaVersion: Int = ProjectSchema.current,
                projectID: UUID = UUID(),
                createdAt: Date = Date(),
                lastModified: Date = Date()) {
        self.schemaVersion = schemaVersion
        self.projectID = projectID
        self.name = name
        self.createdAt = createdAt
        self.lastModified = lastModified
    }
}

// MARK: - Source references

/// Metadata sufficient to detect likely changes of a source file
/// (spec §4.1 "source fingerprint metadata"). `contentHash` is optional and
/// covers a cheap head/tail probe, not a full-file scan.
/// `modificationTime` is normalized to whole seconds (Phase 0 finding).
public struct SourceFingerprint: Codable, Hashable, Sendable {
    public var fileSize: Int
    public var modificationTime: Date
    public var contentHash: String?

    public init(fileSize: Int, modificationTime: Date, contentHash: String? = nil) {
        self.fileSize = fileSize
        // ISO-8601 JSON round-trips lose sub-second precision; normalize here so
        // a fingerprint always compares equal after a save/open cycle.
        self.modificationTime = Date(timeIntervalSince1970:
            modificationTime.timeIntervalSince1970.rounded())
        self.contentHash = contentHash
    }
}

/// MVP import formats (spec §4.2) plus JSON (P5-008, DEC-BRIEF-22).
/// Adding a case is a persisted-vocabulary change → schema v6.
public enum SourceFormat: String, Codable, Sendable {
    case csv
    case tsv
    case json
}

/// Policy for malformed rows — never silently discard rows (spec §4.2).
/// Named `ImportMalformedRowPolicy` to avoid colliding with the engine's
/// `MalformedRowPolicy` in modules that import both (P4 project IO bridge).
public enum ImportMalformedRowPolicy: String, Codable, Hashable, Sendable {
    case fail
    case skipWithCount
    case quarantine
}

/// How an empty unquoted field is interpreted (v2; spec §4.2). Schema v1 only
/// had the boolean `treatsEmptyStringsAsNull`; the decoder accepts either.
public enum ImportEmptyStringPolicy: String, Codable, Hashable, Sendable {
    case missing
    case emptyString
}

/// Persisted policy for nested JSON values (v6, DEC-BRIEF-22). Mirrors the
/// engine's `NestedValuePolicy`; the persistence layer deliberately does not
/// depend on `DataEngine`, so the bridge lives in `WorkspaceProjectIO`.
public enum ImportNestedValuePolicy: String, Codable, Hashable, Sendable {
    case compactJSONString
}

/// Reproducible import settings for one source (spec §4.2 "record import
/// settings so reopening or refreshing is reproducible").
///
/// v2 is a complete mirror of the engine's `CSVImportConfig`. The decoder is
/// deliberately tolerant so v1 packages (and hand-written v1 fixtures) still
/// open; `ProjectStore` migrates them to v2 with a backup.
public struct ImportConfiguration: Codable, Hashable, Sendable {
    public var format: SourceFormat
    public var delimiter: String
    public var hasHeaderRow: Bool
    /// Human-readable encoding name (UTF-8, ISO-8859-1, ...). Kept as a string
    /// so package files stay inspectable; `WorkspaceProjectIO` maps it to the
    /// engine's `String.Encoding`.
    public var encoding: String
    /// Legacy single date format (v1). `dateFormats` supersedes it.
    public var dateFormat: String?
    public var nullTokens: [String]
    /// v1 compatibility: true means empty unquoted fields are null.
    public var treatsEmptyStringsAsNull: Bool
    public var malformedRowPolicy: ImportMalformedRowPolicy

    // MARK: v2 replayable fields
    public var emptyStringPolicy: ImportEmptyStringPolicy
    public var quoteCharacter: String
    public var escapeCharacter: String?
    public var decimalSeparator: String
    public var thousandsSeparator: String?
    public var dateFormats: [String]
    public var localeIdentifier: String?
    public var invalidValuePolicy: InvalidValuePolicy
    public var columnTypeOverrides: [String: ColumnType]
    public var previewRowLimit: Int?
    /// v6: nested JSON object/array policy (meaningful for `.json` sources).
    public var nestedValuePolicy: ImportNestedValuePolicy

    public init(format: SourceFormat,
                delimiter: String = ",",
                hasHeaderRow: Bool = true,
                encoding: String = "UTF-8",
                dateFormat: String? = nil,
                nullTokens: [String] = [],
                treatsEmptyStringsAsNull: Bool = false,
                malformedRowPolicy: ImportMalformedRowPolicy = .fail,
                emptyStringPolicy: ImportEmptyStringPolicy? = nil,
                quoteCharacter: String = "\"",
                escapeCharacter: String? = nil,
                decimalSeparator: String = ".",
                thousandsSeparator: String? = nil,
                dateFormats: [String] = [],
                localeIdentifier: String? = nil,
                invalidValuePolicy: InvalidValuePolicy = .convertToNull,
                columnTypeOverrides: [String: ColumnType] = [:],
                previewRowLimit: Int? = nil,
                nestedValuePolicy: ImportNestedValuePolicy = .compactJSONString) {
        self.format = format
        self.delimiter = delimiter
        self.hasHeaderRow = hasHeaderRow
        self.encoding = encoding
        self.dateFormat = dateFormat
        self.nullTokens = nullTokens
        self.treatsEmptyStringsAsNull = treatsEmptyStringsAsNull
        self.malformedRowPolicy = malformedRowPolicy
        self.emptyStringPolicy = emptyStringPolicy
            ?? (treatsEmptyStringsAsNull ? .missing : .emptyString)
        self.quoteCharacter = quoteCharacter
        self.escapeCharacter = escapeCharacter
        self.decimalSeparator = decimalSeparator
        self.thousandsSeparator = thousandsSeparator
        self.dateFormats = dateFormats.isEmpty
            ? (dateFormat.map { [$0] } ?? [])
            : dateFormats
        self.localeIdentifier = localeIdentifier
        self.invalidValuePolicy = invalidValuePolicy
        self.columnTypeOverrides = columnTypeOverrides
        self.previewRowLimit = previewRowLimit
        self.nestedValuePolicy = nestedValuePolicy
    }

    private enum CodingKeys: String, CodingKey {
        case format, delimiter, hasHeaderRow, encoding, dateFormat, nullTokens
        case treatsEmptyStringsAsNull, malformedRowPolicy
        case emptyStringPolicy, quoteCharacter, escapeCharacter
        case decimalSeparator, thousandsSeparator, dateFormats, localeIdentifier
        case invalidValuePolicy, columnTypeOverrides, previewRowLimit
        case nestedValuePolicy
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let legacyEmpty = try c.decodeIfPresent(Bool.self, forKey: .treatsEmptyStringsAsNull) ?? false
        let legacyDateFormat = try c.decodeIfPresent(String.self, forKey: .dateFormat)
        self.init(
            format: try c.decode(SourceFormat.self, forKey: .format),
            delimiter: try c.decodeIfPresent(String.self, forKey: .delimiter) ?? ",",
            hasHeaderRow: try c.decodeIfPresent(Bool.self, forKey: .hasHeaderRow) ?? true,
            encoding: try c.decodeIfPresent(String.self, forKey: .encoding) ?? "UTF-8",
            dateFormat: legacyDateFormat,
            nullTokens: try c.decodeIfPresent([String].self, forKey: .nullTokens) ?? [],
            treatsEmptyStringsAsNull: legacyEmpty,
            malformedRowPolicy: try c.decodeIfPresent(ImportMalformedRowPolicy.self, forKey: .malformedRowPolicy) ?? .fail,
            emptyStringPolicy: try c.decodeIfPresent(ImportEmptyStringPolicy.self, forKey: .emptyStringPolicy)
                ?? (legacyEmpty ? .missing : .emptyString),
            quoteCharacter: try c.decodeIfPresent(String.self, forKey: .quoteCharacter) ?? "\"",
            escapeCharacter: try c.decodeIfPresent(String.self, forKey: .escapeCharacter),
            decimalSeparator: try c.decodeIfPresent(String.self, forKey: .decimalSeparator) ?? ".",
            thousandsSeparator: try c.decodeIfPresent(String.self, forKey: .thousandsSeparator),
            dateFormats: try c.decodeIfPresent([String].self, forKey: .dateFormats)
                ?? legacyDateFormat.map { [$0] } ?? [],
            localeIdentifier: try c.decodeIfPresent(String.self, forKey: .localeIdentifier),
            invalidValuePolicy: try c.decodeIfPresent(InvalidValuePolicy.self, forKey: .invalidValuePolicy)
                ?? .convertToNull,
            columnTypeOverrides: try c.decodeIfPresent([String: ColumnType].self, forKey: .columnTypeOverrides)
                ?? [:],
            previewRowLimit: try c.decodeIfPresent(Int.self, forKey: .previewRowLimit),
            nestedValuePolicy: try c.decodeIfPresent(ImportNestedValuePolicy.self, forKey: .nestedValuePolicy)
                ?? .compactJSONString
        )
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(format, forKey: .format)
        try c.encode(delimiter, forKey: .delimiter)
        try c.encode(hasHeaderRow, forKey: .hasHeaderRow)
        try c.encode(encoding, forKey: .encoding)
        try c.encodeIfPresent(dateFormat, forKey: .dateFormat)
        try c.encode(nullTokens, forKey: .nullTokens)
        try c.encode(emptyStringPolicy == .missing, forKey: .treatsEmptyStringsAsNull)
        try c.encode(malformedRowPolicy, forKey: .malformedRowPolicy)
        try c.encode(emptyStringPolicy, forKey: .emptyStringPolicy)
        try c.encode(quoteCharacter, forKey: .quoteCharacter)
        try c.encodeIfPresent(escapeCharacter, forKey: .escapeCharacter)
        try c.encode(decimalSeparator, forKey: .decimalSeparator)
        try c.encodeIfPresent(thousandsSeparator, forKey: .thousandsSeparator)
        try c.encode(dateFormats, forKey: .dateFormats)
        try c.encodeIfPresent(localeIdentifier, forKey: .localeIdentifier)
        try c.encode(invalidValuePolicy, forKey: .invalidValuePolicy)
        try c.encode(columnTypeOverrides, forKey: .columnTypeOverrides)
        try c.encodeIfPresent(previewRowLimit, forKey: .previewRowLimit)
        try c.encode(nestedValuePolicy, forKey: .nestedValuePolicy)
    }
}

/// A reference to an external source file. The file is NOT copied into the
/// project; only the path reference and reproducible import settings are stored
/// (spec §4.1 source handling, §8.1). Security-scoped bookmarks are deferred
/// (distribution decision: local development, no sandbox for now).
public struct SourceReference: Codable, Hashable, Sendable {
    public let id: UUID
    public var path: URL
    public var displayName: String
    public var importConfiguration: ImportConfiguration
    public var fingerprint: SourceFingerprint?

    public init(id: UUID = UUID(),
                path: URL,
                displayName: String,
                importConfiguration: ImportConfiguration = ImportConfiguration(format: .csv),
                fingerprint: SourceFingerprint? = nil) {
        self.id = id
        self.path = path
        self.displayName = displayName
        self.importConfiguration = importConfiguration
        self.fingerprint = fingerprint
    }
}

// MARK: - Workflow document

/// The persistent graph configuration, decoupled from FlowGraph's mutation
/// machinery. Rebuild a FlowGraph via `addNode` + `addEdgeUnsafe` (edges come
/// from already-validated, persisted graphs; spec §3.3 / TASK-P1-002).
public struct WorkflowDocument: Codable, Hashable, Sendable {
    public var nodes: [FlowNode]
    public var edges: [FlowEdge]

    public init(nodes: [FlowNode] = [], edges: [FlowEdge] = []) {
        self.nodes = nodes
        self.edges = edges
    }

    public init(graph: FlowGraph) {
        self.nodes = graph.nodes.values.sorted { $0.id.uuidString < $1.id.uuidString }
        self.edges = graph.edges
    }

    /// Rebuilds a `FlowGraph` from the persisted nodes and edges, PRESERVING
    /// the persisted port IDs (gate r2 N-1: resetting them corrupted valid
    /// join/union graphs into `duplicateTargetPort`). Edges are added without
    /// `connect()` rules; they are re-checked by `GraphValidator` at
    /// `ProjectStore.open`/`save` (spec §8.1 "be validated on open",
    /// DEC-BRIEF-4).
    public func asGraph() -> FlowGraph {
        var g = FlowGraph()
        for node in nodes { g.addNode(node) }
        for edge in edges { g.addEdgeUnsafe(edge) }
        return g
    }
}

// MARK: - Project snapshot

/// The complete durable configuration of one project — everything that goes
/// into `manifest.json`, `sources.json`, and `workflow.json`. Contains no
/// runtime state (spec §4.1: DataFrames, handles, tasks, caches, transient UI
/// state must not be serialized).
public struct ProjectSnapshot: Codable, Hashable, Sendable {
    public var manifest: ProjectManifest
    public var sources: [SourceReference]
    public var workflow: WorkflowDocument

    public init(manifest: ProjectManifest,
                sources: [SourceReference] = [],
                workflow: WorkflowDocument = WorkflowDocument()) {
        self.manifest = manifest
        self.sources = sources
        self.workflow = workflow
    }
}
