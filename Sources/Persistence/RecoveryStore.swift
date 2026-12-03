// DataPrep Studio — Recovery store (TASK-P4-003).
//
// Autosave writes the FULL durable project configuration into a recovery
// package (same `*.dataprep` format, atomic writes from `ProjectStore`). The
// recovery package is intentionally a normal project package: it can be opened
// even if this app never returns, and it is never used as the user's saved
// project until they choose Recovery or Save.
//
// Layout (under Application Support by default):
//
//   DataPrepStudio/Recovery/
//   ├── <projectID>.dataprep/          (manifest/workflow/sources)
//   └── <projectID>.recovery.json      (name, original path, timestamp)
//
// Clean shutdown/save removes the pair. A crash leaves them in place, which is
// exactly what `latestRecovery()` looks for on the next launch (spec §8.2).

import Foundation
import Domain

// MARK: - Metadata

public struct RecoveryMetadata: Codable, Hashable, Sendable {
    public var projectID: UUID
    public var projectName: String
    /// Where the user last saved this project (nil for a never-saved project).
    public var originalURL: URL?
    public var savedAt: Date

    public init(projectID: UUID, projectName: String,
                originalURL: URL?, savedAt: Date = Date()) {
        self.projectID = projectID
        self.projectName = projectName
        self.originalURL = originalURL
        self.savedAt = savedAt
    }
}

public struct RecoveryRecord: Sendable {
    public let packageURL: URL
    public let metadataURL: URL?
    public let metadata: RecoveryMetadata
    public let snapshot: ProjectSnapshot

    public init(packageURL: URL, metadataURL: URL?,
                metadata: RecoveryMetadata, snapshot: ProjectSnapshot) {
        self.packageURL = packageURL
        self.metadataURL = metadataURL
        self.metadata = metadata
        self.snapshot = snapshot
    }
}

// MARK: - Store

public struct RecoveryStore: Sendable {

    /// Default directory: `~/Library/Application Support/DataPrepStudio/Recovery`.
    public static func defaultDirectory(
        fileManager: FileManager = .default
    ) -> URL {
        let base = fileManager.urls(for: .applicationSupportDirectory,
                                    in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return base
            .appendingPathComponent("DataPrepStudio", isDirectory: true)
            .appendingPathComponent("Recovery", isDirectory: true)
    }

    public let directory: URL
    public let store: ProjectStore
    private let fileManager: FileManager

    public init(directory: URL? = nil,
                store: ProjectStore = ProjectStore(),
                fileManager: FileManager = .default) {
        self.directory = directory ?? RecoveryStore.defaultDirectory(fileManager: fileManager)
        self.store = store
        self.fileManager = fileManager
    }

    private func packageURL(for projectID: UUID) -> URL {
        directory.appendingPathComponent("\(projectID.uuidString).dataprep",
                                         isDirectory: true)
    }

    private func metadataURL(for projectID: UUID) -> URL {
        directory.appendingPathComponent("\(projectID.uuidString).recovery.json")
    }

    private static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    /// Writes an atomic recovery package + metadata. Errors are thrown so the
    /// caller can show "Autosave failed" instead of silently pretending.
    @discardableResult
    public func write(_ snapshot: ProjectSnapshot,
                      originalURL: URL?,
                      savedAt: Date = Date()) throws -> RecoveryMetadata {
        try fileManager.createDirectory(at: directory,
                                        withIntermediateDirectories: true)
        let id = snapshot.manifest.projectID
        try store.save(snapshot, to: packageURL(for: id))

        let metadata = RecoveryMetadata(
            projectID: id,
            projectName: snapshot.manifest.name,
            originalURL: originalURL,
            savedAt: savedAt
        )
        let data = try RecoveryStore.makeEncoder().encode(metadata)
        try data.write(to: metadataURL(for: id), options: .atomic)
        return metadata
    }

    /// All recovery pairs currently on disk, newest first.
    public func pendingRecoveries() -> [RecoveryRecord] {
        let entries = (try? fileManager.contentsOfDirectory(
            atPath: directory.path)) ?? []
        var records: [RecoveryRecord] = []
        for entry in entries where entry.hasSuffix(".dataprep") {
            let package = directory.appendingPathComponent(entry)
            guard let id = UUID(uuidString: String(entry.dropLast(".dataprep".count))) else {
                continue
            }
            let metaURL = metadataURL(for: id)
            let metadata: RecoveryMetadata
            if let data = try? Data(contentsOf: metaURL),
               let decoded = try? RecoveryStore.makeDecoder().decode(RecoveryMetadata.self,
                                                                     from: data) {
                metadata = decoded
            } else {
                // Package without metadata (e.g. crash between the two writes):
                // read the manifest so the user still sees a real name.
                guard let snapshot = try? store.open(at: package) else { continue }
                let attrs = try? fileManager.attributesOfItem(atPath: package.path)
                metadata = RecoveryMetadata(
                    projectID: snapshot.manifest.projectID,
                    projectName: snapshot.manifest.name,
                    originalURL: nil,
                    savedAt: (attrs?[.modificationDate] as? Date) ?? Date()
                )
            }
            guard let snapshot = try? store.open(at: package) else { continue }
            let hasMetadata = (try? Data(contentsOf: metaURL)) != nil
            records.append(RecoveryRecord(
                packageURL: package,
                metadataURL: hasMetadata ? metaURL : nil,
                metadata: metadata,
                snapshot: snapshot
            ))
        }
        return records.sorted { $0.metadata.savedAt > $1.metadata.savedAt }
    }

    public func latestRecovery() -> RecoveryRecord? {
        pendingRecoveries().first
    }

    public func recovery(for projectID: UUID) -> RecoveryRecord? {
        guard let snapshot = try? store.open(at: packageURL(for: projectID)) else {
            return nil
        }
        let metadata: RecoveryMetadata
        if let data = try? Data(contentsOf: metadataURL(for: projectID)),
           let decoded = try? RecoveryStore.makeDecoder().decode(RecoveryMetadata.self,
                                                                 from: data) {
            metadata = decoded
        } else {
            metadata = RecoveryMetadata(projectID: projectID,
                                        projectName: snapshot.manifest.name,
                                        originalURL: nil,
                                        savedAt: Date())
        }
        return RecoveryRecord(packageURL: packageURL(for: projectID),
                              metadataURL: metadataURL(for: projectID),
                              metadata: metadata,
                              snapshot: snapshot)
    }

    /// Removes the recovery package + metadata for one project.
    public func clear(projectID: UUID) {
        try? fileManager.removeItem(at: packageURL(for: projectID))
        try? fileManager.removeItem(at: metadataURL(for: projectID))
    }

    public func clearAll() {
        let entries = (try? fileManager.contentsOfDirectory(
            atPath: directory.path)) ?? []
        for entry in entries
        where entry.hasSuffix(".dataprep") || entry.hasSuffix(".recovery.json") {
            try? fileManager.removeItem(at: directory.appendingPathComponent(entry))
        }
    }
}
