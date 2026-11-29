// DataPrep Studio — TASK-P1-REM-1: tests for gate round-1 findings
// (B-1 validation on open/save, M-2 package-level atomicity, M-6 reopen→validate
// matrix item, m-12 weak assertions). Existing tests are untouched (A4).
//
// Spec references: Spek §8.1 (validated on open, recover safely from
// incomplete writes), §3.3 (invalid connections rejected before saving),
// DEC-BRIEF-4/5/6 (owner-ratified opsi A).

import XCTest
import Domain
@testable import Persistence

final class GateRemediationPersistenceTests: XCTestCase {

    private var store: ProjectStore!
    private var workdir: URL!

    override func setUpWithError() throws {
        store = ProjectStore()
        workdir = FileManager.default.temporaryDirectory
            .appendingPathComponent("dpsrem-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workdir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workdir)
    }

    // MARK: Helpers

    /// Valid fixture: input → output (filter). Returns parts for mutation.
    private func makeValidFixture() throws -> (snapshot: ProjectSnapshot, package: URL) {
        let sourceURL = workdir.appendingPathComponent("orders.csv")
        try "id,total\n1,10.5\n2,3.0\n".data(using: .utf8)!.write(to: sourceURL)
        let source = SourceReference(path: sourceURL, displayName: "orders.csv",
                                     fingerprint: store.fingerprint(of: sourceURL))
        let input = FlowNode(title: "Load orders", kind: .input)
        let output = FlowNode(title: "Result", kind: .output)
        let workflow = WorkflowDocument(nodes: [input, output],
                                        edges: [FlowEdge(source: input.id, target: output.id)])
        let package = workdir.appendingPathComponent("Test.dataprep")
        let snapshot = ProjectSnapshot(manifest: ProjectManifest(name: "Test"),
                                       sources: [source], workflow: workflow)
        return (snapshot, package)
    }

    /// Cyclic snapshot: input → output → input (2 nodes, 2 edges).
    private func cyclicSnapshot(name: String) -> ProjectSnapshot {
        let input = FlowNode(title: "Load", kind: .input)
        let output = FlowNode(title: "Result", kind: .output)
        let e1 = FlowEdge(source: input.id, target: output.id)
        let e2 = FlowEdge(source: output.id, target: input.id) // cycle
        return ProjectSnapshot(manifest: ProjectManifest(name: name),
                               sources: [],
                               workflow: WorkflowDocument(nodes: [input, output],
                                                          edges: [e1, e2]))
    }

    // MARK: B-1 / M-6 — save rejects blocking graph errors (Spek §3.3)

    func testSaveRejectsGraphWithCycle() {
        let package = workdir.appendingPathComponent("Cyclic.dataprep")
        XCTAssertThrowsError(try store.save(cyclicSnapshot(name: "Cyclic"), to: package)) {
            error in
            guard case let .invalidGraph(blocking) = error as? ProjectStoreError else {
                return XCTFail("unexpected error: \(error)")
            }
            XCTAssertTrue(blocking.contains(.cycleDetected))
            XCTAssertTrue(blocking.allSatisfy(\.isBlocking))
        }
        // Nothing was written: the package must not exist (no partial state).
        XCTAssertFalse(FileManager.default.fileExists(atPath: package.path))
    }

    // MARK: B-1 / M-6 — open validates (exit criterion: reopened AND validated)

    func testReopenRejectsCorruptedGraphIntegrity() throws {
        let (snapshot, package) = try makeValidFixture()
        try store.save(snapshot, to: package)
        let reopened = try store.open(at: package) // valid → opens
        XCTAssertEqual(reopened.workflow.nodes.count, 2)

        // Inject a cycle into the persisted file (simulates a bad external edit).
        let workflowURL = package.appendingPathComponent("workflow.json")
        var doc = try JSONDecoder.dateConfigured()
            .decode(WorkflowDocument.self, from: Data(contentsOf: workflowURL))
        guard let input = doc.nodes.first(where: { $0.kind == .input }),
              let output = doc.nodes.first(where: { $0.kind == .output }) else {
            return XCTFail("fixture nodes missing")
        }
        doc.edges.append(FlowEdge(source: output.id, target: input.id))
        try JSONEncoder.dateConfigured().encode(doc).write(to: workflowURL)

        XCTAssertThrowsError(try store.open(at: package)) { error in
            guard case let .invalidGraph(blocking) = error as? ProjectStoreError else {
                return XCTFail("unexpected error: \(error)")
            }
            XCTAssertTrue(blocking.contains(.cycleDetected))
        }
    }

    func testReopenReportsUnderConstructionWarningsWithoutBlocking() throws {
        // join with a single input = warning (under construction), not blocking.
        let input = FlowNode(title: "Load", kind: .input)
        let join = FlowNode(title: "Join", kind: .join)
        let snapshot = ProjectSnapshot(
            manifest: ProjectManifest(name: "Incomplete"),
            sources: [],
            workflow: WorkflowDocument(nodes: [input, join],
                                       edges: [FlowEdge(source: input.id, target: join.id)]))
        let package = workdir.appendingPathComponent("Incomplete.dataprep")
        try store.save(snapshot, to: package) // warning must not block save

        let diagnostics = try store.openWithDiagnostics(at: package)
        XCTAssertTrue(diagnostics.warnings.contains(.incompatibleInputCount(
            node: join.id, kind: .join, required: 2, found: 1)))
        XCTAssertFalse(diagnostics.warnings.contains { $0.isBlocking })
        XCTAssertEqual(diagnostics.snapshot.workflow.nodes.count, 2)
    }

    // MARK: M-2 — package-level atomicity (DEC-BRIEF-6)

    func testPackageLevelAtomicSaveLeavesNoStagingOrBackupDirs() throws {
        let (snapshot, package) = try makeValidFixture()
        try store.save(snapshot, to: package)
        try store.save(snapshot, to: package) // swap path with existing package

        let entries = try FileManager.default.contentsOfDirectory(atPath: workdir.path)
        XCTAssertFalse(entries.contains { $0.contains(".staging-") || $0.contains(".backup-") },
                       "leftover swap dirs: \(entries)")
        let reopened = try store.open(at: package)
        XCTAssertEqual(reopened.workflow.nodes, snapshot.workflow.nodes)
    }

    func testRecoveryRestoresPackageAfterInterruptedSwap() throws {
        let (snapshot, package) = try makeValidFixture()
        try store.save(snapshot, to: package)

        // Simulate a crash between "package → backup" and "staging → package":
        // move the package aside into a `.backup-` sibling.
        let backup = workdir.appendingPathComponent(".\(package.lastPathComponent).backup-test")
        try FileManager.default.moveItem(at: package, to: backup)
        XCTAssertFalse(FileManager.default.fileExists(atPath: package.path))

        let restored = store.recoverIfNeeded(at: package)
        XCTAssertTrue(restored)
        XCTAssertTrue(FileManager.default.fileExists(atPath: package.path))
        let reopened = try store.open(at: package) // must not throw notADataprepPackage
        XCTAssertEqual(reopened.manifest.name, "Test")

        // Stale staging dirs are discarded by recovery.
        let staging = workdir.appendingPathComponent(".\(package.lastPathComponent).staging-old")
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        _ = store.recoverIfNeeded(at: package)
        XCTAssertFalse(FileManager.default.fileExists(atPath: staging.path))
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
