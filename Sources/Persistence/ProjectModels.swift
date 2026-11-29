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
    /// The only schema version so far.
    public static let current: Int = 1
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

/// MVP import formats (spec §4.2).
public enum SourceFormat: String, Codable, Sendable {
    case csv
    case tsv
}

/// Policy for malformed rows — never silently discard rows (spec §4.2).
public enum MalformedRowPolicy: String, Codable, Sendable {
    case fail
    case skipWithCount
    case quarantine
}

/// Reproducible import settings for one source (spec §4.2 "record import
/// settings so reopening or refreshing is reproducible").
public struct ImportConfiguration: Codable, Hashable, Sendable {
    public var format: SourceFormat
    public var delimiter: String
    public var hasHeaderRow: Bool
    public var encoding: String
    /// Optional date parsing format for date-typed columns (spec §4.2).
    public var dateFormat: String?
    public var nullTokens: [String]
    public var treatsEmptyStringsAsNull: Bool
    public var malformedRowPolicy: MalformedRowPolicy

    public init(format: SourceFormat,
                delimiter: String = ",",
                hasHeaderRow: Bool = true,
                encoding: String = "UTF-8",
                dateFormat: String? = nil,
                nullTokens: [String] = [],
                treatsEmptyStringsAsNull: Bool = false,
                malformedRowPolicy: MalformedRowPolicy = .fail) {
        self.format = format
        self.delimiter = delimiter
        self.hasHeaderRow = hasHeaderRow
        self.encoding = encoding
        self.dateFormat = dateFormat
        self.nullTokens = nullTokens
        self.treatsEmptyStringsAsNull = treatsEmptyStringsAsNull
        self.malformedRowPolicy = malformedRowPolicy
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
