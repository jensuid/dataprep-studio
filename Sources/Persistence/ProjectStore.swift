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
    /// Graph integrity errors found at persistence time (DEC-BRIEF-4):
    /// `save()` rejects them before writing, `open()` rejects them before
    /// returning state — a corrupt graph never enters the app (Spek §3.3,
    /// §8.1 "be validated on open"). Contains only BLOCKING errors.
    case invalidGraph([GraphValidationError])
    /// A v1→v2 (or future) migration could not create the required recoverable
    /// backup. The project is NOT rewritten: the caller gets the original data
    /// untouched (spec §8.1 "maintain a recoverable backup before migrations").
    case migrationBackupFailed(reason: String)
    /// Migration was backed up but the rewritten package could not be written.
    /// The backup path is reported so the user can recover manually.
    case migrationWriteFailed(reason: String, backup: URL?)
}

/// Result of opening a package: the snapshot plus non-blocking diagnostics
/// (e.g. nodes under construction) so the UI can surface them (Spek §3.8:
/// diagnostics must be re-openable, not only color-coded).
public struct OpenDiagnostics: Sendable {
    public let snapshot: ProjectSnapshot
    public let warnings: [GraphValidationError]

    public init(snapshot: ProjectSnapshot, warnings: [GraphValidationError]) {
        self.snapshot = snapshot
        self.warnings = warnings
    }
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

    /// Validates then writes the durable configuration of `snapshot` into a
    /// `*.dataprep` package at `packageURL` (DEC-BRIEF-4: invalid connections
    /// are rejected BEFORE anything is saved — Spek §3.3).
    ///
    /// Package-level atomicity (DEC-BRIEF-6): all files are written to a
    /// staging directory first, then swapped in one move; a crash mid-swap
    /// leaves the previous package intact and recoverable via `recoverIfNeeded`.
    /// `snapshot.manifest.schemaVersion` is authored by the caller and should
    /// be `ProjectStore.schemaVersion`.
    public func save(_ snapshot: ProjectSnapshot, to packageURL: URL) throws {
        try recoverIfNeeded(at: packageURL)

        // Gate: blocking graph errors must never reach disk (Spek §3.3, §8.1).
        let blocking = GraphValidator.validate(graph: snapshot.workflow.asGraph())
            .filter(\.isBlocking)
        guard blocking.isEmpty else {
            throw ProjectStoreError.invalidGraph(blocking)
        }
        try writePackage(snapshot, to: packageURL)
    }

    /// Writes a package without running `recoverIfNeeded` again. Used by
    /// `save` and by the migration path (which has already backed up the old
    /// package; spec §8.1).
    private func writePackage(_ snapshot: ProjectSnapshot, to packageURL: URL) throws {
        let encoder = ProjectStore.makeEncoder()
        let parent = packageURL.deletingLastPathComponent()
        let staging = parent.appendingPathComponent(
            ".\(packageURL.lastPathComponent).staging-\(UUID().uuidString)")
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
        try encoder.encode(snapshot.manifest).write(
            to: staging.appendingPathComponent("manifest.json"), options: .atomic)
        try encoder.encode(snapshot.sources).write(
            to: staging.appendingPathComponent("sources.json"), options: .atomic)
        try encoder.encode(snapshot.workflow).write(
            to: staging.appendingPathComponent("workflow.json"), options: .atomic)

        try swapIn(staging: staging, package: packageURL)
    }

    /// Swaps the fully-written staging directory into place in one move.
    /// Order: package → backup, staging → package, remove backup. A crash
    /// between the two moves leaves package missing + backup present, which
    /// `recoverIfNeeded` restores on the next open/save.
    private func swapIn(staging: URL, package: URL) throws {
        let parent = package.deletingLastPathComponent()
        if fileManager.fileExists(atPath: package.path) {
            let backup = parent.appendingPathComponent(
                ".\(package.lastPathComponent).backup-\(UUID().uuidString)")
            try fileManager.moveItem(at: package, to: backup)
            do {
                try fileManager.moveItem(at: staging, to: package)
                try? fileManager.removeItem(at: backup)
            } catch {
                // Restore old package rather than leaving nothing.
                try? fileManager.moveItem(at: backup, to: package)
                try? fileManager.removeItem(at: staging)
                throw error
            }
        } else {
            try fileManager.moveItem(at: staging, to: package)
        }
        cleanupStaleTempDirs(for: package)
    }

    /// Restores a package left behind by an interrupted swap (DEC-BRIEF-6):
    /// package directory missing but a `.backup-` sibling exists → move it
    /// back. Stale `.staging-` directories and orphaned backups (swap already
    /// completed — gate r2 N-8) are discarded. Returns true if a recovery
    /// actually happened (false when the restore move failed).
    /// Known limitation (documented): no inter-process lock (concurrent saves
    /// from two processes are undefined) and no fsync (power-loss durability
    /// is not guaranteed; process-crash durability is).
    @discardableResult
    public func recoverIfNeeded(at packageURL: URL) -> Bool {
        let parent = packageURL.deletingLastPathComponent()
        let prefix = ".\(packageURL.lastPathComponent)."
        let entries = (try? fileManager.contentsOfDirectory(
            atPath: parent.path)) ?? []

        var restored = false
        if !fileManager.fileExists(atPath: packageURL.path) {
            if let backup = entries.first(where: { $0.hasPrefix(prefix + "backup-") }) {
                do {
                    try fileManager.moveItem(
                        at: parent.appendingPathComponent(backup), to: packageURL)
                    restored = true
                } catch {
                    // Leave the backup in place; caller sees open() fail with
                    // notADataprepPackage rather than a lost package.
                    return false
                }
            }
        }
        for entry in entries where entry.hasPrefix(prefix + "staging-") {
            try? fileManager.removeItem(at: parent.appendingPathComponent(entry))
        }
        // Orphaned backups: the package exists again, so any remaining backup
        // belongs to an already-completed swap (gate r2 N-8).
        if fileManager.fileExists(atPath: packageURL.path) {
            for entry in entries where entry.hasPrefix(prefix + "backup-") {
                try? fileManager.removeItem(at: parent.appendingPathComponent(entry))
            }
        }
        return restored
    }

    /// Removes leftover `.staging-`/`.backup-` siblings after a completed swap.
    private func cleanupStaleTempDirs(for package: URL) {
        let parent = package.deletingLastPathComponent()
        let prefix = ".\(package.lastPathComponent)."
        let entries = (try? fileManager.contentsOfDirectory(atPath: parent.path)) ?? []
        for entry in entries
        where entry.hasPrefix(prefix + "staging-") || entry.hasPrefix(prefix + "backup-") {
            try? fileManager.removeItem(at: parent.appendingPathComponent(entry))
        }
    }

    // MARK: Open

    /// Reads and validates a `*.dataprep` package (DEC-BRIEF-4): the graph is
    /// validated against BLOCKING errors before the snapshot is returned, so
    /// a corrupt/integrity-broken project never enters the app (Spek §8.1
    /// "be validated on open"). Unknown future schema versions and corrupt
    /// files fail cleanly with `ProjectStoreError` (matrix P1 §4 items 5–6).
    /// Use `openWithDiagnostics` to also receive non-blocking warnings.
    public func open(at packageURL: URL) throws -> ProjectSnapshot {
        try openWithDiagnostics(at: packageURL).snapshot
    }

    /// Same as `open`, plus the list of non-blocking warnings (nodes under
    /// construction) surfaced as diagnostics.
    public func openWithDiagnostics(at packageURL: URL) throws -> OpenDiagnostics {
        try recoverIfNeeded(at: packageURL)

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
        guard manifest.schemaVersion <= ProjectStore.schemaVersion else {
            throw ProjectStoreError.unsupportedSchemaVersion(found: manifest.schemaVersion)
        }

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

        var snapshot = ProjectSnapshot(manifest: manifest,
                                       sources: sources,
                                       workflow: workflow)

        // Validation on open (DEC-BRIEF-4): blocking integrity errors abort;
        // under-construction warnings are surfaced as diagnostics.
        let errors = GraphValidator.validate(graph: workflow.asGraph())
        let blocking = errors.filter(\.isBlocking)
        guard blocking.isEmpty else {
            throw ProjectStoreError.invalidGraph(blocking)
        }

        // Migration after successful validation: never rewrite an invalid
        // package. A recoverable sibling backup is made first (spec §8.1).
        if manifest.schemaVersion < ProjectStore.schemaVersion {
            snapshot = try migrate(snapshot, at: packageURL)
        }
        return OpenDiagnostics(snapshot: snapshot, warnings: errors)
    }

    // MARK: Schema migration

    /// Migrates an older package to `ProjectStore.schemaVersion`.
    ///
    /// v1→v2 only adds replayable import fields; `ImportConfiguration`'s
    /// decoder already supplies defaults, so the migration is a re-encode with
    /// the new manifest version. v2→v3 only adds `Operation.aggregate` to the
    /// persisted vocabulary: a v2 workflow contains no aggregate case, so it
    /// decodes and re-encodes unchanged (TASK-P5-001). v3→v4 only adds
    /// `Operation.unpivot`: a v3 workflow — including one containing an
    /// aggregate step — decodes unchanged (TASK-P5-002). v4→v5 adds
    /// `JoinKind.right`/`.full`; older joins decode unchanged (TASK-P5-007).
    /// v5→v6 adds `SourceFormat.json` + `ImportConfiguration.nestedValuePolicy`
    /// (TASK-P5-008): a v5 package has CSV/TSV sources only, so it decodes
    /// unchanged and the decoder supplies the default nested policy. v6→v7 adds
    /// `Operation.pivot`/`NodeKind.pivot` (TASK-P6-002) and v7→v8 adds
    /// `Operation.calculatedField`/`NodeKind.calculatedField` (TASK-P6-011):
    /// both are additive vocabulary, so an older workflow decodes unchanged.
    /// The old package is copied to a sibling `.pre-migration-v<old>-<uuid>`
    /// directory and kept on disk.
    private func migrate(_ snapshot: ProjectSnapshot, at packageURL: URL) throws -> ProjectSnapshot {
        let from = snapshot.manifest.schemaVersion
        let parent = packageURL.deletingLastPathComponent()
        let backup = parent.appendingPathComponent(
            ".\(packageURL.lastPathComponent).pre-migration-v\(from)-\(UUID().uuidString)")
        do {
            try fileManager.copyItem(at: packageURL, to: backup)
        } catch {
            throw ProjectStoreError.migrationBackupFailed(reason: "\(error)")
        }

        var migrated = snapshot
        migrated.manifest.schemaVersion = ProjectStore.schemaVersion
        migrated.manifest.lastModified = Date()
        do {
            try writePackage(migrated, to: packageURL)
        } catch {
            throw ProjectStoreError.migrationWriteFailed(reason: "\(error)", backup: backup)
        }
        return migrated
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
