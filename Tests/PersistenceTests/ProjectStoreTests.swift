// DataPrep Studio — Persistence unit tests (test matrix P1 §4; TASK-P1-003).
// Spec references: DPS-SSD-001 §8.1 (project storage), §4.1 (source handling).
// Phase 0 oracle: spikes/PersistenceSpike/main.swift (all 10 checks passed).

import XCTest
import Domain
@testable import Persistence

final class ProjectStoreTests: XCTestCase {

    private var store: ProjectStore!
    private var workdir: URL!

    override func setUpWithError() throws {
        store = ProjectStore()
        workdir = FileManager.default.temporaryDirectory
            .appendingPathComponent("dpstests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workdir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workdir)
    }

    // MARK: Helpers

    /// Deterministic package: one CSV source + input → output graph.
    private func makeFixture(sourceContent: String = "id,total\n1,10.5\n2,3.0\n") throws
        -> (snapshot: ProjectSnapshot, sourceURL: URL, package: URL) {
        let sourceURL = workdir.appendingPathComponent("orders.csv")
        try sourceContent.data(using: .utf8)!.write(to: sourceURL)

        let source = SourceReference(path: sourceURL, displayName: "orders.csv",
                                     fingerprint: store.fingerprint(of: sourceURL))

        let input = FlowNode(title: "Load orders", kind: .input)
        let output = FlowNode(title: "Result", kind: .output,
                              operation: .filter(column: "total", op: .greaterThan, value: "0"))
        let edge = FlowEdge(source: input.id, target: output.id)
        let workflow = WorkflowDocument(nodes: [input, output], edges: [edge])

        let package = workdir.appendingPathComponent("Test.dataprep")
        let snapshot = ProjectSnapshot(
            manifest: ProjectManifest(name: "Test", createdAt: Date(timeIntervalSince1970: 1_700_000_000),
                                      lastModified: Date(timeIntervalSince1970: 1_700_000_100)),
            sources: [source], workflow: workflow)
        return (snapshot, sourceURL, package)
    }

    private func manifest(of package: URL, schemaVersion: Int) throws -> ProjectManifest {
        let url = package.appendingPathComponent("manifest.json")
        var m = try JSONDecoder.dateConfigured().decode(ProjectManifest.self, from: Data(contentsOf: url))
        m.schemaVersion = schemaVersion
        try JSONEncoder.dateConfigured().encode(m).write(to: url)
        return m
    }

    private func expectOpenError<T: Error & Equatable>(_ error: T, at package: URL,
                                                      file: StaticString = #filePath,
                                                      line: UInt = #line) throws {
        XCTAssertThrowsError(try store.open(at: package), file: file, line: line) { thrown in
            XCTAssertEqual(thrown as? T, error, file: file, line: line)
        }
    }
}

private extension JSONDecoder {
    static func dateConfigured() -> JSONDecoder {
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d
    }
}

private extension JSONEncoder {
    static func dateConfigured() -> JSONEncoder {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; return e
    }
}

// MARK: 1. Save → open round-trip

extension ProjectStoreTests {

    func testSaveOpenRoundTripPreservesManifestSourcesWorkflow() throws {
        let (snapshot, _, package) = try makeFixture()
        try store.save(snapshot, to: package)
        let reopened = try store.open(at: package)

        // Manifest: schema version, IDs, name, timestamps (iso8601 second precision).
        // P4 bumps the format to v2 (replayable import settings); the fixture
        // authors the current version, so the round-trip must preserve it.
        XCTAssertEqual(reopened.manifest.schemaVersion, ProjectSchema.current)
        XCTAssertEqual(reopened.manifest.projectID, snapshot.manifest.projectID)
        XCTAssertEqual(reopened.manifest.name, snapshot.manifest.name)
        XCTAssertEqual(reopened.manifest.createdAt.timeIntervalSince1970,
                       snapshot.manifest.createdAt.timeIntervalSince1970, accuracy: 1)
        XCTAssertEqual(reopened.manifest.lastModified.timeIntervalSince1970,
                       snapshot.manifest.lastModified.timeIntervalSince1970, accuracy: 1)

        // Sources: reference path, display name, fingerprint preserved exactly.
        XCTAssertEqual(reopened.sources, snapshot.sources)

        // Workflow: nodes (incl. operation config) and edges preserved exactly.
        XCTAssertEqual(reopened.workflow.nodes, snapshot.workflow.nodes)
        XCTAssertEqual(reopened.workflow.edges, snapshot.workflow.edges)
    }
}

// MARK: 2–4. Source change detection + relink

extension ProjectStoreTests {

    func testUnchangedSourceDetectedAsUnchanged() throws {
        let (snapshot, sourceURL, package) = try makeFixture()
        try store.save(snapshot, to: package)
        let reopened = try store.open(at: package)

        XCTAssertEqual(store.checkSources(in: reopened),
                       [.ok(id: reopened.sources[0].id)])
        _ = sourceURL
    }

    func testModifiedSourceDetectedAsChanged() throws {
        let (snapshot, sourceURL, package) = try makeFixture()
        try store.save(snapshot, to: package)
        let reopened = try store.open(at: package)

        // Append rows → size and mtime change (mtime normalized to whole seconds).
        let appended = sourceContent(of: sourceURL) + "3,99.9\n4,5.5\n"
        try appended.data(using: .utf8)!.write(to: sourceURL)
        Thread.sleep(forTimeInterval: 1.2)

        XCTAssertEqual(store.checkSources(in: reopened),
                       [.changed(id: reopened.sources[0].id)])
    }

    func testMissingSourceDetectedAndRelinkUpdatesReferenceAndFingerprint() throws {
        let (snapshot, sourceURL, package) = try makeFixture()
        try store.save(snapshot, to: package)
        var reopened = try store.open(at: package)

        // Source disappears (moved by the user).
        let movedURL = workdir.appendingPathComponent("moved_orders.csv")
        try FileManager.default.moveItem(at: sourceURL, to: movedURL)
        XCTAssertEqual(store.checkSources(in: reopened),
                       [.missing(id: reopened.sources[0].id)])

        // Relink to the moved file → new reference + refreshed fingerprint.
        let oldFingerprint = reopened.sources[0].fingerprint
        reopened = try store.relink(source: reopened.sources[0].id,
                                    to: movedURL, in: reopened)
        XCTAssertEqual(reopened.sources[0].path, movedURL)
        // Fingerprint refreshed from the new location (a move preserves mtime,
        // so equality with the old fingerprint is legitimate).
        XCTAssertEqual(reopened.sources[0].fingerprint, store.fingerprint(of: movedURL))
        _ = oldFingerprint
        XCTAssertEqual(store.checkSources(in: reopened),
                       [.ok(id: reopened.sources[0].id)])

        // Relink to a nonexistent file fails cleanly.
        XCTAssertThrowsError(try store.relink(source: reopened.sources[0].id,
                                              to: workdir.appendingPathComponent("ghost.csv"),
                                              in: reopened)) { error in
            XCTAssertEqual(error as? ProjectStoreError,
                           .relinkTargetMissing(workdir.appendingPathComponent("ghost.csv")))
        }
    }
}

// MARK: 5–6. Clean failure on unknown version / corrupt files

extension ProjectStoreTests {

    func testUnknownFutureSchemaVersionRejected() throws {
        let (snapshot, _, package) = try makeFixture()
        try store.save(snapshot, to: package)
        _ = try manifest(of: package, schemaVersion: 99)

        try expectOpenError(ProjectStoreError.unsupportedSchemaVersion(found: 99), at: package)
    }

    func testCorruptWorkflowFailsCleanly() throws {
        let (snapshot, _, package) = try makeFixture()
        try store.save(snapshot, to: package)
        try "{broken json".data(using: .utf8)!.write(
            to: package.appendingPathComponent("workflow.json"))

        // Clean failure: a ProjectStoreError, never a crash or partial state.
        XCTAssertThrowsError(try store.open(at: package)) { error in
            guard case let .corruptProject(reason) = error as? ProjectStoreError else {
                return XCTFail("unexpected error: \(error)")
            }
            XCTAssertTrue(reason.hasPrefix("workflow.json"), "reason: \(reason)")
        }
    }
}

// MARK: 7. Atomic save

extension ProjectStoreTests {

    func testAtomicSaveLeavesNoTmpLeftoversAndNeverTearsPreviousProject() throws {
        let (snapshot, _, package) = try makeFixture()
        try store.save(snapshot, to: package)
        try store.save(snapshot, to: package) // overwrite previous project

        let entries = try FileManager.default.contentsOfDirectory(atPath: package.path)
        XCTAssertFalse(entries.contains { $0.contains(".tmp") },
                       "tmp leftovers: \(entries)")

        // Previous project still fully readable after overwrite (never torn).
        let reopened = try store.open(at: package)
        XCTAssertEqual(reopened.workflow.nodes, snapshot.workflow.nodes)
    }
}

// MARK: 8. Empty project

extension ProjectStoreTests {

    func testEmptyProjectRoundTrips() throws {
        let package = workdir.appendingPathComponent("Empty.dataprep")
        let snapshot = ProjectSnapshot(
            manifest: ProjectManifest(name: "Empty"),
            sources: [], workflow: WorkflowDocument(nodes: [], edges: []))
        try store.save(snapshot, to: package)

        let reopened = try store.open(at: package)
        XCTAssertTrue(reopened.sources.isEmpty)
        XCTAssertTrue(reopened.workflow.nodes.isEmpty)
        XCTAssertTrue(reopened.workflow.edges.isEmpty)
        XCTAssertEqual(reopened.manifest.name, "Empty")
    }
}

private func sourceContent(of url: URL) -> String {
    (try? String(contentsOf: url, encoding: .utf8)) ?? ""
}
