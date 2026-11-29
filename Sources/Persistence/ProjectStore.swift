// DataPrep Studio — ProjectStore: atomic save/open of `*.dataprep` packages.
//
// Package layout (spec §8.1; validated by Phase 0 persistence spike):
//
//   ExampleProject.dataprep/
//   ├── manifest.json    (schema version, IDs, timestamps)
//   ├── workflow.json    (nodes, edges, positions, operation configurations)
//   ├── sources.json     (source references + import settings + fingerprints)
//   └── cache/           (disposable, rebuildable — never authoritative)
//
// Guarantees: atomic writes (no torn projects, no `.tmp` leftovers), schema
// version gate with migration hook, clean failure on corrupt or
// unknown-version files, source change/missing detection, relink.
//
// Spec references: DPS-SSD-001 §4.1, §8.1, §8.2. Phase 0 evidence:
// spikes/PersistenceSpike/main.swift + spikes/benchmarks/persistence-spike-run1.txt.

import Foundation
import Domain
import CryptoKit

// MARK: - Errors

public enum ProjectStoreError: Error, Equatable, Sendable {
    /// Project written by a newer schema than this build supports (spec §8.1).
    case unsupportedSchemaVersion(found: Int)
    /// Required package file missing or undecodable — clean failure, no crash
    /// (test matrix P1 §4 item 6).
    case corruptProject(reason: String)
    /// Path is not a `*.dataprep` package (no manifest.json).
    case notADataprepPackage(URL)
    /// Relink target does not exist (spec §4.1 "offer relink / locate source").
    case relinkTargetMissing(URL)
}

// MARK: - Source status

/// Per-source result of `checkSources()` (spec §4.1 "on reopen, detect missing,
/// inaccessible, or modified sources").
public enum SourceStatus: Equatable, Sendable {
    case ok(id: UUID)
    case changed(id: UUID)
    case missing(id: UUID)
}

// MARK: - ProjectStore

public struct ProjectStore: Sendable {

    /// Current schema version this store reads and writes.
    public static let schemaVersion: Int = ProjectSchema.current

    private let fileManager: FileManager

    public init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
    }

    // MARK: JSON coding contract

    /// Single coding configuration for all package files: ISO-8601 dates,
    /// deterministic key order (Phase 0 spike convention).
    static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    // MARK: Save

    /// Writes the durable configuration of `snapshot` into a `*.dataprep`
    /// package at `packageURL`, replacing existing files atomically.
    /// `snapshot.manifest.schemaVersion` is authored by the caller and should
    /// be `ProjectStore.schemaVersion`.
    public func save(_ snapshot: ProjectSnapshot, to packageURL: URL) throws {
        try fileManager.createDirectory(at: packageURL, withIntermediateDirectories: true)

        let encoder = ProjectStore.makeEncoder()
        try atomicWrite(try encoder.encode(snapshot.manifest),
                        to: packageURL.appendingPathComponent("manifest.json"))
        try atomicWrite(try encoder.encode(snapshot.sources),
                        to: packageURL.appendingPathComponent("sources.json"))
        try atomicWrite(try encoder.encode(snapshot.workflow),
                        to: packageURL.appendingPathComponent("workflow.json"))
    }

    /// Writes `data` to a temporary file next to `target`, then swaps it in
    /// atomically via `replaceItemAt`. A crash mid-write leaves the previous
    /// file intact; no `.tmp` leftovers survive a completed call.
    private func atomicWrite(_ data: Data, to target: URL) throws {
        let tmp = target.deletingLastPathComponent()
            .appendingPathComponent("." + UUID().uuidString + ".tmp")
        do {
            try data.write(to: tmp, options: .atomic)
            _ = try fileManager.replaceItemAt(target, withItemAt: tmp)
        } catch {
            try? fileManager.removeItem(at: tmp)
            throw error
        }
    }

    // MARK: Open

    /// Reads and validates a `*.dataprep` package. Unknown future schema
    /// versions and corrupt files fail cleanly with `ProjectStoreError`
    /// (test matrix P1 §4 items 5–6).
    public func open(at packageURL: URL) throws -> ProjectSnapshot {
        let decoder = ProjectStore.makeDecoder()
        let manifestURL = packageURL.appendingPathComponent("manifest.json")
        guard fileManager.fileExists(atPath: manifestURL.path) else {
            throw ProjectStoreError.notADataprepPackage(packageURL)
        }

        // 1. Schema version gate (spec §8.1: include schema version, validate
        //    on open, support migration).
        let manifest: ProjectManifest
        do {
            manifest = try decoder.decode(ProjectManifest.self,
                                          from: try Data(contentsOf: manifestURL))
        } catch {
            throw ProjectStoreError.corruptProject(reason: "manifest.json: \(error)")
        }
        let migrated = try applyMigrations(manifest, at: packageURL)

        // 2. Workflow + sources.
        let workflow: WorkflowDocument
        do {
            workflow = try decoder.decode(WorkflowDocument.self,
                                          from: try Data(contentsOf:
                packageURL.appendingPathComponent("workflow.json")))
        } catch {
            throw ProjectStoreError.corruptProject(reason: "workflow.json: \(error)")
        }
        let sources: [SourceReference]
        do {
            sources = try decoder.decode([SourceReference].self,
                                         from: try Data(contentsOf:
                packageURL.appendingPathComponent("sources.json")))
        } catch {
            throw ProjectStoreError.corruptProject(reason: "sources.json: \(error)")
        }

        return ProjectSnapshot(manifest: migrated,
                               sources: sources,
                               workflow: workflow)
    }

    // MARK: Schema version gate + migration hook (stub)

    /// Migration hook (spec §8.1 "support migration between versions").
    /// Schema 1 is the only version so far, so this is a stub: versions newer
    /// than the build are rejected; versions older than 1 cannot exist. When a
    /// version 2 appears, add a migration step here AND a recoverable backup of
    /// the package before migrating (spec §8.1) — do not ship the step without
    /// its backup.
    private func applyMigrations(_ manifest: ProjectManifest,
                                 at packageURL: URL) throws -> ProjectManifest {
        if manifest.schemaVersion > ProjectStore.schemaVersion {
            throw ProjectStoreError.unsupportedSchemaVersion(found: manifest.schemaVersion)
        }
        // schemaVersion == 1: no migration needed. Older versions: unrepresentable.
        return manifest
    }

    // MARK: Source fingerprinting

    /// Fingerprint of a source file: size, whole-second mtime (Phase 0
    /// finding), and a cheap SHA-256 probe of the first and last 4 KB — not a
    /// full-file scan (spec §4.1 "optional content hash").
    public func fingerprint(of url: URL) -> SourceFingerprint? {
        let path = url.path
        guard let attrs = try? fileManager.attributesOfItem(atPath: path),
              let size = (attrs[.size] as? NSNumber)?.intValue
        else { return nil }
        let rawMTime = (attrs[.modificationDate] as? Date) ?? .distantPast

        var probe = Data()
        if let handle = try? FileHandle(forReadingFrom: url) {
            defer { try? handle.close() }
            probe = (try? handle.read(upToCount: 4096)) ?? Data()
            if size > 8192 {
                _ = try? handle.seek(toOffset: UInt64(size - 4096))
                if let tail = try? handle.read(upToCount: 4096) { probe.append(tail) }
            } else if let rest = try? handle.read(upToCount: 4096) {
                probe.append(rest)
            }
        }
        let hash = SHA256.hash(data: probe).map { String(format: "%02x", $0) }.joined()
        return SourceFingerprint(fileSize: size, modificationTime: rawMTime,
                                 contentHash: hash)
    }

    // MARK: Source change detection

    /// Detects missing and modified sources against stored fingerprints
    /// (spec §4.1; test matrix P1 §4 items 2–3).
    public func checkSources(in snapshot: ProjectSnapshot) -> [SourceStatus] {
        snapshot.sources.map { source in
            guard fileManager.fileExists(atPath: source.path.path) else {
                return .missing(id: source.id)
            }
            guard let current = fingerprint(of: source.path),
                  source.fingerprint == current
            else { return .changed(id: source.id) }
            return .ok(id: source.id)
        }
    }

    // MARK: Relink

    /// Points `sourceID` at a new file and refreshes its fingerprint
    /// (spec §4.1 "offer relink / locate source"; test matrix item 4).
    /// Returns the updated snapshot (value semantics — callers reassign).
    public func relink(source id: UUID,
                       to newURL: URL,
                       in snapshot: ProjectSnapshot) throws -> ProjectSnapshot {
        guard fileManager.fileExists(atPath: newURL.path) else {
            throw ProjectStoreError.relinkTargetMissing(newURL)
        }
        var updated = snapshot
        guard let index = updated.sources.firstIndex(where: { $0.id == id }) else {
            return updated
        }
        updated.sources[index].path = newURL
        updated.sources[index].fingerprint = fingerprint(of: newURL)
        return updated
    }
}
