// DataPrep Studio — P4 project lifecycle, undo/redo, autosave, recovery tests.
// TASK-P4-001/002/003. Real engine + real packages; temporary directories only.

import XCTest
import Foundation
import Domain
import DataEngine
import Execution
import Persistence
@testable import WorkspaceUI

@MainActor
final class ProjectLifecycleTests: XCTestCase {

    private var workdir: URL!
    private var recoveryDir: URL!

    override func setUpWithError() throws {
        workdir = FileManager.default.temporaryDirectory
            .appendingPathComponent("p4-lifecycle-\(UUID().uuidString)", isDirectory: true)
        recoveryDir = workdir.appendingPathComponent("Recovery", isDirectory: true)
        try FileManager.default.createDirectory(at: workdir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let workdir { try? FileManager.default.removeItem(at: workdir) }
    }

    private func makeCSV(name: String = "orders.csv", body: String? = nil) throws -> URL {
        let text = body ?? """
        id,name,status,total
        1,Alice,paid,10.50
        2,Bob,paid,20.00
        3,Cara,pending,30.00
        4,Dan,refunded,40.00
        """
        let url = workdir.appendingPathComponent(name)
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private func makeModel(autosaveInterval: TimeInterval = 2.0) -> WorkspaceModel {
        WorkspaceModel(
            dataEngine: DataEngine(memoryBudgetBytes: 64 * 1024 * 1024, maxPreviewRows: 100),
            recoveryStore: RecoveryStore(directory: recoveryDir),
            autosaveInterval: autosaveInterval
        )
    }

    private func waitUntil(timeout: TimeInterval = 5,
                           _ condition: @escaping () -> Bool) async {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return }
            try? await Task.sleep(nanoseconds: 30_000_000)
        }
    }

    private func makeSavedProject(_ model: WorkspaceModel,
                                  url: URL? = nil) async throws -> URL {
        let source = try makeCSV()
        let imported = try await model.dataEngine.importCSV(url: source, config: CSVImportConfig())
        guard let input = await model.addInput(result: imported.result,
                                               name: "orders.csv", url: source) else {
            throw XCTSkip("input not added")
        }
        model.selectNode(input)
        guard let filter = model.addStep(kind: .filter) else {
            throw XCTSkip("filter not added")
        }
        model.updateDraft { $0.column = "status"; $0.filterOperator = .equals; $0.value = "paid" }
        model.applyDraft()
        let package = url ?? workdir.appendingPathComponent("Demo.dataprep", isDirectory: true)
        let saved = await model.saveProject(to: package, name: "Demo")
        XCTAssertTrue(saved)
        return package
    }

    // MARK: - TASK-P4-002: replayable import configuration

    func testImportConfigurationRoundTripsEveryEngineField() {
        // TASK-P5-008 added `format`/`nestedValuePolicy` to the replayable
        // engine config; the fixture carries the format it persists so the
        // "every field" assertion stays exact rather than being weakened.
        let engineConfig = CSVImportConfig(
            format: .tsv,
            delimiter: ";",
            hasHeader: false,
            encoding: .isoLatin1,
            quoteCharacter: "'",
            escapeCharacter: "\\",
            decimalSeparator: ",",
            thousandsSeparator: ".",
            dateFormats: ["yyyy-MM-dd", "dd/MM/yyyy"],
            localeIdentifier: "id_ID",
            missingValueTokens: ["NULL", "-"],
            emptyStringPolicy: .emptyString,
            malformedRowPolicy: .skip,
            invalidValuePolicy: .keepOriginal,
            columnTypeOverrides: ["id": .integer, "total": .decimal],
            previewRowLimit: 50,
            nestedValuePolicy: .compactJSONString
        )
        let persisted = WorkspaceProjectIO.importConfiguration(from: engineConfig, format: .tsv)
        let replayed = WorkspaceProjectIO.importConfig(from: persisted)
        XCTAssertEqual(replayed, engineConfig)
        XCTAssertEqual(persisted.format, .tsv)
        XCTAssertEqual(replayed.format, .tsv)
        XCTAssertEqual(persisted.nestedValuePolicy, .compactJSONString)
        XCTAssertEqual(persisted.quoteCharacter, "'")
        XCTAssertEqual(persisted.escapeCharacter, "\\")
        XCTAssertEqual(persisted.dateFormats, ["yyyy-MM-dd", "dd/MM/yyyy"])
    }

    func testProjectSaveOpenPreservesWorkflowAndSources() async throws {
        let model = makeModel()
        let package = try await makeSavedProject(model)
        XCTAssertEqual(model.projectName, "Demo")
        XCTAssertFalse(model.isDirty)
        XCTAssertNotNil(model.lastSavedAt)

        let opened = makeModel()
        let ok = await opened.openProject(at: package)
        XCTAssertTrue(ok)
        XCTAssertEqual(opened.projectName, "Demo")
        XCTAssertEqual(opened.graph.nodes.count, 2)
        XCTAssertEqual(opened.sources.count, 1)
        XCTAssertEqual(opened.sources.first?.sourceURL?.lastPathComponent, "orders.csv")
        let filter = opened.graph.nodes.values.first { $0.kind == .filter }
        XCTAssertEqual(filter?.operation, .filter(column: "status", op: .equals, value: "paid"))
        XCTAssertEqual(opened.statuses[filter!.id], .idle)
    }

    func testSchemaV1PackageMigratesWithBackup() throws {
        // Hand-written v1 package: minimal import config, no v2 keys.
        let package = workdir.appendingPathComponent("Legacy.dataprep", isDirectory: true)
        try FileManager.default.createDirectory(at: package, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let source = try makeCSV()
        let manifest = ProjectManifest(name: "Legacy", schemaVersion: 1)
        let sourceJSON: [[String: Any]] = [[
            "id": UUID().uuidString,
            "path": source.absoluteString,
            "displayName": "orders.csv",
            "importConfiguration": [
                "format": "csv",
                "delimiter": ",",
                "hasHeaderRow": true,
                "encoding": "UTF-8",
                "nullTokens": ["NA"],
                "treatsEmptyStringsAsNull": true,
                "malformedRowPolicy": "fail",
            ],
            "fingerprint": [
                "fileSize": 1,
                "modificationTime": "2026-01-01T00:00:00Z",
            ],
        ]]
        let workflow: [String: Any] = [
            "nodes": [[
                "id": UUID().uuidString,
                "title": "orders.csv",
                "kind": "input",
                "position": ["x": 0, "y": 0],
                "isEnabled": true,
            ]],
            "edges": [],
        ]
        var manifestJSON: [String: Any] = [
            "schemaVersion": 1,
            "projectID": manifest.projectID.uuidString,
            "name": "Legacy",
            "createdAt": "2026-01-01T00:00:00Z",
            "lastModified": "2026-01-01T00:00:00Z",
        ]
        try JSONSerialization.data(withJSONObject: manifestJSON,
                                   options: [.prettyPrinted, .sortedKeys])
            .write(to: package.appendingPathComponent("manifest.json"))
        try JSONSerialization.data(withJSONObject: sourceJSON, options: [.prettyPrinted, .sortedKeys])
            .write(to: package.appendingPathComponent("sources.json"))
        try JSONSerialization.data(withJSONObject: workflow, options: [.prettyPrinted, .sortedKeys])
            .write(to: package.appendingPathComponent("workflow.json"))

        let store = ProjectStore()
        let migrated = try store.open(at: package)
        XCTAssertEqual(migrated.manifest.schemaVersion, ProjectStore.schemaVersion)
        XCTAssertEqual(migrated.sources.first?.importConfiguration.emptyStringPolicy, .missing)
        let backups = try FileManager.default.contentsOfDirectory(atPath: workdir.path)
            .filter { $0.contains("pre-migration-v1") }
        XCTAssertEqual(backups.count, 1, "recoverable backup must be kept")
        // Reopen (now v2) must also work.
        XCTAssertEqual(try store.open(at: package).manifest.schemaVersion,
                       ProjectStore.schemaVersion)
    }

    func testPackageRoundTripPreservesNonDefaultImportConfiguration() throws {
        let source = try makeCSV()
        let config = ImportConfiguration(
            format: .tsv,
            delimiter: "\t",
            hasHeaderRow: false,
            encoding: "ISO-8859-1",
            dateFormat: nil,
            nullTokens: ["NULL", "-"],
            treatsEmptyStringsAsNull: false,
            malformedRowPolicy: .quarantine,
            emptyStringPolicy: .emptyString,
            quoteCharacter: "'",
            escapeCharacter: "\\",
            decimalSeparator: ",",
            thousandsSeparator: ".",
            dateFormats: ["yyyy-MM-dd", "dd/MM/yyyy"],
            localeIdentifier: "id_ID",
            invalidValuePolicy: .keepOriginal,
            columnTypeOverrides: ["id": .integer, "total": .decimal],
            previewRowLimit: 25
        )
        let nodeID = NodeID()
        var graph = FlowGraph()
        graph.addNode(FlowNode(id: nodeID, title: "orders.csv", kind: .input))
        let reference = SourceReference(id: nodeID, path: source,
                                        displayName: "orders.csv",
                                        importConfiguration: config,
                                        fingerprint: nil)
        let snapshot = ProjectSnapshot(manifest: ProjectManifest(name: "NonDefault"),
                                       sources: [reference],
                                       workflow: WorkflowDocument(graph: graph))
        let package = workdir.appendingPathComponent("NonDefault.dataprep", isDirectory: true)
        let store = ProjectStore()
        try store.save(snapshot, to: package)
        let reopened = try store.open(at: package)
        XCTAssertEqual(reopened.sources.first?.importConfiguration, config)
    }

    // MARK: - TASK-P4-001: undo/redo

    func testHistoryIsBoundedAndContainsNoDataFrame() {
        var history = WorkspaceHistory(limit: 2)
        let source = WorkspaceSource(
            handle: ResultHandle(),
            nodeID: NodeID(),
            name: "orders.csv",
            schema: [ColumnSpec(name: "id", type: .integer)],
            rowCount: 4,
            columnCount: 1
        )
        let snapshot = WorkspaceHistorySnapshot(
            workflow: WorkflowDocument(),
            sources: [source],
            selection: nil
        )
        for _ in 0..<5 { history.record(snapshot) }
        XCTAssertEqual(history.undoStack.count, 2)
        XCTAssertTrue(history.canUndo)
        XCTAssertFalse(history.canRedo)

        func containsDataFrame(_ value: Any, depth: Int = 0) -> Bool {
            guard depth < 6 else { return false }
            let mirror = Mirror(reflecting: value)
            if String(describing: mirror.subjectType).contains("DataFrame") { return true }
            return mirror.children.contains { containsDataFrame($0.value, depth: depth + 1) }
        }
        XCTAssertFalse(containsDataFrame(snapshot),
                       "history snapshots must hold handles/metadata, never DataFrames")
    }

    func testUndoRedoRestoresAppliedOperation() async throws {
        let model = makeModel()
        let source = try makeCSV()
        let imported = try await model.dataEngine.importCSV(url: source, config: CSVImportConfig())
        guard let input = await model.addInput(result: imported.result, name: "orders.csv", url: source) else {
            return XCTFail("no input")
        }
        model.selectNode(input)
        guard let filter = model.addStep(kind: .filter) else { return XCTFail("no filter") }
        let beforeApply = model.graph.node(filter)?.operation
        model.updateDraft { $0.column = "status"; $0.filterOperator = .equals; $0.value = "paid" }
        model.applyDraft()
        let applied = model.graph.node(filter)?.operation
        XCTAssertTrue(model.canUndo)
        model.undo()
        XCTAssertEqual(model.graph.node(filter)?.operation, beforeApply)
        XCTAssertTrue(model.canRedo)
        model.redo()
        XCTAssertEqual(model.graph.node(filter)?.operation, applied)
    }

    func testUndoDeleteRestoresNodeBindingAndSourceReference() async throws {
        let model = makeModel()
        let source = try makeCSV()
        let imported = try await model.dataEngine.importCSV(url: source, config: CSVImportConfig())
        guard let input = await model.addInput(result: imported.result, name: "orders.csv", url: source) else {
            return XCTFail("no input")
        }
        XCTAssertNotNil(model.bindings[input])
        model.deleteNode(input)
        XCTAssertNil(model.bindings[input])
        XCTAssertTrue(model.sources.isEmpty)
        model.undo()
        XCTAssertNotNil(model.graph.node(input))
        XCTAssertNotNil(model.bindings[input])
        XCTAssertEqual(model.sources.first?.nodeID, input)
        XCTAssertEqual(model.sourceReferences[input]?.path.lastPathComponent, "orders.csv")
    }

    func testWholeDragIsOneUndoStep() async throws {
        let model = makeModel()
        let source = try makeCSV()
        let imported = try await model.dataEngine.importCSV(url: source, config: CSVImportConfig())
        guard let input = await model.addInput(result: imported.result, name: "orders.csv", url: source) else {
            return XCTFail("no input")
        }
        let start = model.graph.node(input)!.position
        model.beginNodeDrag(input)
        model.moveNode(input, to: PointCodable(x: 50, y: 50))
        model.moveNode(input, to: PointCodable(x: 80, y: 90))
        model.moveNode(input, to: PointCodable(x: 120, y: 140))
        model.endNodeDrag()
        XCTAssertEqual(model.graph.node(input)?.position, PointCodable(x: 120, y: 140))
        model.undo()
        XCTAssertEqual(model.graph.node(input)?.position, start)
    }

    // MARK: - TASK-P4-003: autosave + recovery

    func testAutosaveCoalescesBurstsAndSaveClearsRecovery() async throws {
        let model = makeModel(autosaveInterval: 0.12)
        _ = try await makeSavedProject(model)
        let package = model.projectURL!
        let recovery = model.recoveryStore

        model.resetAutosaveWriteCountForTesting()
        model.renameNode(model.graph.nodes.keys.first!, to: "Renamed A")
        model.renameNode(model.graph.nodes.keys.first!, to: "Renamed B")
        model.renameNode(model.graph.nodes.keys.first!, to: "Renamed C")
        XCTAssertTrue(model.isDirty)
        await waitUntil { model.autosaveWriteCount == 1 }
        XCTAssertEqual(model.autosaveWriteCount, 1,
                       "a burst of edits must coalesce into exactly one write")
        XCTAssertNotNil(model.lastAutosavedAt)
        XCTAssertEqual(recovery.pendingRecoveries().count, 1)

        // Negative control: a second burst must produce exactly one more write,
        // so the counter is not simply stuck at 1.
        model.renameNode(model.graph.nodes.keys.first!, to: "Renamed D")
        model.renameNode(model.graph.nodes.keys.first!, to: "Renamed E")
        await waitUntil { model.autosaveWriteCount == 2 }
        XCTAssertEqual(model.autosaveWriteCount, 2)
        XCTAssertEqual(model.saveStatusText.contains("Autosaved"), true)

        let savedAgain = await model.saveProject()
        XCTAssertTrue(savedAgain)
        XCTAssertFalse(model.isDirty)
        XCTAssertTrue(recovery.pendingRecoveries().isEmpty,
                      "a successful save clears the recovery copy")
        XCTAssertEqual(model.projectURL, package)
    }

    func testRecoveryAfterSimulatedCrashLoadsSources() async throws {
        let model = makeModel()
        let package = try await makeSavedProject(model)
        let snapshot = try ProjectStore().open(at: package)
        let store = model.recoveryStore
        try store.write(snapshot, originalURL: package)

        let recovered = makeModel()
        recovered.checkForRecovery()
        XCTAssertNotNil(recovered.pendingRecovery)
        let ok = await recovered.recoverPendingProject()
        XCTAssertTrue(ok)
        XCTAssertTrue(recovered.isRecovered)
        XCTAssertTrue(recovered.isDirty)
        XCTAssertEqual(recovered.projectURL, package)
        XCTAssertEqual(recovered.sources.count, 1)
        XCTAssertNotNil(recovered.bindings[recovered.sources[0].nodeID])
        XCTAssertNil(recovered.pendingRecovery)
    }

    func testDiscardRecoveryRemovesPackage() async throws {
        let model = makeModel()
        let package = try await makeSavedProject(model)
        try model.recoveryStore.write(try ProjectStore().open(at: package),
                                      originalURL: package)
        let fresh = makeModel()
        fresh.checkForRecovery()
        XCTAssertNotNil(fresh.pendingRecovery)
        fresh.discardPendingRecovery()
        XCTAssertNil(fresh.pendingRecovery)
        XCTAssertTrue(fresh.recoveryStore.pendingRecoveries().isEmpty)
    }

    func testReloadRewritesHistoryHandlesSoUndoRunStillWorks() async throws {
        let model = makeModel()
        let source = try makeCSV()
        let imported = try await model.dataEngine.importCSV(url: source, config: CSVImportConfig())
        guard let input = await model.addInput(result: imported.result, name: "orders.csv", url: source) else {
            return XCTFail("no input")
        }
        model.selectNode(input)
        guard let filter = model.addStep(kind: .filter) else { return XCTFail("no filter") }
        model.updateDraft { $0.column = "status"; $0.filterOperator = .equals; $0.value = "paid" }
        model.applyDraft()

        // Change the file, reload (new handle), then make an undoable edit.
        try """
        id,name,status,total
        1,Alice,paid,10.50
        2,Bob,paid,20.00
        3,Cara,pending,30.00
        4,Dan,refunded,40.00
        5,New,paid,99.00
        """.write(to: source, atomically: true, encoding: .utf8)
        await model.reloadSource(input)
        model.renameNode(filter, to: "Filter Reloaded A")
        model.renameNode(filter, to: "Filter Reloaded B")
        model.undo() // B → A
        model.undo() // A → state after Apply (snapshot created pre-reload)

        model.run(targets: [filter])
        await waitUntil(timeout: 10) { model.runPhase == .idle }
        XCTAssertEqual(model.statuses[filter], .succeeded,
                       "undo after reload must keep a live source handle")
        XCTAssertNotNil(model.results[filter])
        XCTAssertEqual(model.results[filter]?.rowCount, 3)
    }

    func testOpenSameProjectWithRecoveryRequiresExplicitConfirmation() async throws {
        let model = makeModel()
        let package = try await makeSavedProject(model)
        try model.recoveryStore.write(try ProjectStore().open(at: package),
                                      originalURL: package)
        let target = makeModel()
        target.checkForRecovery()
        XCTAssertNotNil(target.pendingRecovery)
        target.openWithoutRecoveryConfirmationOverride = { false }
        let opened = await target.openProject(at: package)
        XCTAssertFalse(opened, "opening must abort when the recovery discard is not confirmed")
        XCTAssertNotNil(target.pendingRecovery)
        XCTAssertFalse(target.recoveryStore.pendingRecoveries().isEmpty)

        target.openWithoutRecoveryConfirmationOverride = { true }
        let openedAgain = await target.openProject(at: package)
        XCTAssertTrue(openedAgain)
        XCTAssertNil(target.pendingRecovery)
        XCTAssertTrue(target.recoveryStore.pendingRecoveries().isEmpty)
    }

    func testRecoverPendingProjectRespectsDirtyConfirmation() async throws {
        let model = makeModel()
        let package = try await makeSavedProject(model)
        try model.recoveryStore.write(try ProjectStore().open(at: package),
                                      originalURL: package)
        let target = makeModel()
        target.checkForRecovery()
        XCTAssertNotNil(target.pendingRecovery)
        // Make the active document dirty and force the confirmation to "Cancel".
        target.replaceGraphForSnapshot(graph: {
            var graph = FlowGraph()
            graph.addNode(FlowNode(title: "Filter", kind: .filter))
            return graph
        }())
        target.discardConfirmationOverride = { false }
        _ = target.addStep(kind: .filter)
        XCTAssertTrue(target.isDirty)
        let recovered = await target.recoverPendingProject()
        XCTAssertFalse(recovered)
        XCTAssertNotNil(target.pendingRecovery)
    }

    // MARK: - Source change / missing

    func testOpenDetectsChangedAndMissingSources() async throws {
        let model = makeModel()
        let package = try await makeSavedProject(model)
        let source = model.sources[0].sourceURL!

        try """
        id,name,status,total
        1,Alice,paid,10.50
        2,Bob,paid,20.00
        3,Cara,pending,30.00
        4,Dan,refunded,40.00
        5,New,paid,99.00
        """.write(to: source, atomically: true, encoding: .utf8)

        let changed = makeModel()
        let changedOpened = await changed.openProject(at: package)
        XCTAssertTrue(changedOpened)
        XCTAssertEqual(changed.sourceLoadStates[changed.sources.first!.nodeID], .changed)

        try FileManager.default.removeItem(at: source)
        let missing = makeModel()
        let missingOpened = await missing.openProject(at: package)
        XCTAssertTrue(missingOpened)
        let missingNode = missing.graph.nodes.values.first { $0.kind == .input }!.id
        XCTAssertEqual(missing.sourceLoadStates[missingNode], .missing)
        XCTAssertNil(missing.bindings[missingNode])
        XCTAssertEqual(missing.statuses[missingNode], .failed)
    }

    func testRelinkMissingSourceThenReload() async throws {
        let model = makeModel()
        let package = try await makeSavedProject(model)
        let input = model.graph.nodes.values.first { $0.kind == .input }!.id
        let source = model.sources[0].sourceURL!
        try FileManager.default.removeItem(at: source)
        let replacement = try makeCSV(name: "orders-new.csv")
        await model.relinkSource(input, to: replacement)
        await waitUntil { model.sourceLoadStates[input] == .loaded }
        XCTAssertEqual(model.sourceLoadStates[input], .loaded)
        XCTAssertNotNil(model.bindings[input])
        XCTAssertEqual(model.sourceReferences[input]?.path, replacement)
    }
}
