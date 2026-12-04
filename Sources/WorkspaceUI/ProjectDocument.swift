// DataPrep Studio — project document mapping (TASK-P4-002).
//
// The persistence layer deliberately does not depend on `DataEngine`, so the
// bridge between the engine's replayable `CSVImportConfig` and the package's
// `ImportConfiguration` lives here. Every engine field is persisted; opening an
// old v1 package still works because `ImportConfiguration`'s decoder fills the
// v2 defaults (ProjectStore migrates the package with a backup).

import Foundation
import Domain
import DataEngine
import Persistence

public enum WorkspaceProjectIO {

    // MARK: - Import configuration bridge

    public static func importConfiguration(
        from config: CSVImportConfig,
        format: SourceFormat
    ) -> ImportConfiguration {
        ImportConfiguration(
            format: format,
            delimiter: config.delimiter,
            hasHeaderRow: config.hasHeader,
            encoding: encodingName(config.encoding),
            dateFormat: config.dateFormats.first,
            nullTokens: config.missingValueTokens,
            treatsEmptyStringsAsNull: config.emptyStringPolicy == .missing,
            malformedRowPolicy: malformedPolicy(config.malformedRowPolicy),
            emptyStringPolicy: config.emptyStringPolicy == .missing
                ? ImportEmptyStringPolicy.missing : ImportEmptyStringPolicy.emptyString,
            quoteCharacter: String(config.quoteCharacter),
            escapeCharacter: config.escapeCharacter.map { String($0) },
            decimalSeparator: String(config.decimalSeparator),
            thousandsSeparator: config.thousandsSeparator.map { String($0) },
            dateFormats: config.dateFormats,
            localeIdentifier: config.localeIdentifier,
            invalidValuePolicy: config.invalidValuePolicy,
            columnTypeOverrides: config.columnTypeOverrides,
            previewRowLimit: config.previewRowLimit,
            nestedValuePolicy: nestedPolicy(config.nestedValuePolicy)
        )
    }

    public static func importConfig(from config: ImportConfiguration) -> CSVImportConfig {
        var replay = CSVImportConfig(
            format: engineFormat(config.format),
            delimiter: config.delimiter,
            hasHeader: config.hasHeaderRow,
            encoding: encoding(from: config.encoding),
            quoteCharacter: singleCharacter(config.quoteCharacter, fallback: "\""),
            escapeCharacter: config.escapeCharacter.map { singleCharacter($0, fallback: "\"") },
            decimalSeparator: singleCharacter(config.decimalSeparator, fallback: "."),
            thousandsSeparator: config.thousandsSeparator.map { singleCharacter($0, fallback: ",") },
            dateFormats: config.dateFormats.isEmpty
                ? (config.dateFormat.map { [$0] } ?? [])
                : config.dateFormats,
            localeIdentifier: config.localeIdentifier,
            missingValueTokens: config.nullTokens,
            emptyStringPolicy: config.emptyStringPolicy == .missing
                ? EmptyStringPolicy.missing : EmptyStringPolicy.emptyString,
            malformedRowPolicy: malformedPolicy(config.malformedRowPolicy),
            invalidValuePolicy: config.invalidValuePolicy,
            columnTypeOverrides: config.columnTypeOverrides,
            previewRowLimit: config.previewRowLimit,
            nestedValuePolicy: nestedPolicy(config.nestedValuePolicy)
        )
        // v1 packages stored the empty-string intent only in the boolean; keep
        // the two fields consistent when the new key was absent.
        if replay.emptyStringPolicy != (config.treatsEmptyStringsAsNull
            ? EmptyStringPolicy.missing : EmptyStringPolicy.emptyString) {
            replay.emptyStringPolicy = config.treatsEmptyStringsAsNull
                ? EmptyStringPolicy.missing : EmptyStringPolicy.emptyString
        }
        return replay
    }

    public static func format(for url: URL, delimiter: String) -> SourceFormat {
        if url.pathExtension.lowercased() == "json" { return .json }
        if url.pathExtension.lowercased() == "tsv" { return .tsv }
        return delimiter == "\t" ? .tsv : .csv
    }

    // MARK: - Format / nested-policy bridge

    public static func engineFormat(_ format: SourceFormat) -> ImportFileFormat {
        switch format {
        case .csv: return .csv
        case .tsv: return .tsv
        case .json: return .json
        }
    }

    public static func nestedPolicy(_ policy: NestedValuePolicy) -> ImportNestedValuePolicy {
        switch policy {
        case .compactJSONString: return .compactJSONString
        }
    }

    public static func nestedPolicy(_ policy: ImportNestedValuePolicy) -> NestedValuePolicy {
        switch policy {
        case .compactJSONString: return .compactJSONString
        }
    }

    // MARK: - Encoding

    public static func encodingName(_ encoding: String.Encoding) -> String {
        switch encoding {
        case .utf8: return "UTF-8"
        case .isoLatin1: return "ISO-8859-1"
        case .utf16: return "UTF-16"
        case .utf16LittleEndian: return "UTF-16LE"
        case .utf16BigEndian: return "UTF-16BE"
        case .windowsCP1252: return "Windows-1252"
        case .ascii: return "US-ASCII"
        default: return "UTF-8"
        }
    }

    public static func encoding(from name: String) -> String.Encoding {
        switch name.uppercased() {
        case "UTF-8", "UTF8": return .utf8
        case "ISO-8859-1", "ISOLATIN1", "LATIN1": return .isoLatin1
        case "UTF-16", "UTF16": return .utf16
        case "UTF-16LE": return .utf16LittleEndian
        case "UTF-16BE": return .utf16BigEndian
        case "WINDOWS-1252", "CP1252": return .windowsCP1252
        case "US-ASCII", "ASCII": return .ascii
        default: return .utf8
        }
    }

    // MARK: - Policies

    private static func malformedPolicy(
        _ policy: MalformedRowPolicy
    ) -> Persistence.ImportMalformedRowPolicy {
        switch policy {
        case .fail: return .fail
        case .skip: return .skipWithCount
        case .quarantine: return .quarantine
        }
    }

    private static func malformedPolicy(
        _ policy: Persistence.ImportMalformedRowPolicy
    ) -> MalformedRowPolicy {
        switch policy {
        case .fail: return .fail
        case .skipWithCount: return .skip
        case .quarantine: return .quarantine
        }
    }

    private static func singleCharacter(_ text: String, fallback: Character) -> Character {
        guard text.count == 1, let character = text.first else { return fallback }
        return character
    }

    // MARK: - Snapshot construction

    /// Builds the durable package snapshot from the live model state.
    /// SourceReference.id intentionally equals the input node id so open can
    /// rebind `bindings[nodeID]` without a second mapping table.
    public static func makeSnapshot(
        projectID: UUID,
        name: String,
        createdAt: Date,
        graph: FlowGraph,
        sources: [WorkspaceSource],
        references: [NodeID: SourceReference] = [:],
        fileManager: FileManager = .default
    ) -> (snapshot: ProjectSnapshot, missingSourceNodeIDs: [NodeID]) {
        var sourceReferences: [SourceReference] = []
        var missing: [NodeID] = []
        let inputNodes = graph.nodes.values.filter { $0.kind == .input }

        // Loaded sources: refresh path/config/fingerprint from the live engine.
        for source in sources {
            guard let url = source.sourceURL,
                  let config = source.config else {
                missing.append(source.nodeID)
                continue
            }
            let fingerprint = WorkspaceProjectIO.fingerprint(of: url, fileManager: fileManager)
            sourceReferences.append(SourceReference(
                id: source.nodeID,
                path: url,
                displayName: source.name,
                importConfiguration: WorkspaceProjectIO.importConfiguration(
                    from: config,
                    format: WorkspaceProjectIO.format(for: url, delimiter: config.delimiter)
                ),
                fingerprint: fingerprint
            ))
        }

        // Missing/unloaded sources keep their last known reference so a project
        // can still be saved after opening with a missing file.
        let loadedNodeIDs = Set(sources.map(\.nodeID))
        for node in inputNodes where !loadedNodeIDs.contains(node.id) {
            if let reference = references[node.id] {
                sourceReferences.append(SourceReference(
                    id: reference.id,
                    path: reference.path,
                    displayName: reference.displayName,
                    importConfiguration: reference.importConfiguration,
                    fingerprint: reference.fingerprint
                ))
            } else {
                missing.append(node.id)
            }
        }
        let manifest = ProjectManifest(
            name: name,
            schemaVersion: ProjectStore.schemaVersion,
            projectID: projectID,
            createdAt: createdAt,
            lastModified: Date()
        )
        let snapshot = ProjectSnapshot(
            manifest: manifest,
            sources: sourceReferences,
            workflow: WorkflowDocument(graph: graph)
        )
        return (snapshot, missing)
    }

    /// Same shape/fingerprint rules as `ProjectStore.fingerprint`, exposed for
    /// snapshot construction so saving does not read the file twice.
    public static func fingerprint(of url: URL,
                                   fileManager: FileManager = .default) -> SourceFingerprint? {
        ProjectStore(fileManager: fileManager).fingerprint(of: url)
    }
}

public enum ProjectDocumentError: Error, LocalizedError, Sendable {
    case sourceWithoutFilePath([NodeID])

    public var errorDescription: String? {
        switch self {
        case .sourceWithoutFilePath(let nodes):
            return "Input step(s) \(nodes.map(\.uuidString).joined(separator: ", ")) have no source file path."
        }
    }
}
