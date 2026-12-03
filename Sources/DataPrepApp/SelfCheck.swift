// DataPrep Studio — packaging self-check (TASK-P4-007).
//
// `DataPrep Studio.app/Contents/MacOS/DataPrepStudio --self-check` exercises
// the bundled code paths without a window; `scripts/build-app.sh` runs it after
// signing. Exit 0 = PASS. Covers: import → execute → export (source unchanged)
// and project save → reopen with replayable import settings (P4-002).

import Foundation
import Domain
import DataEngine
import Execution
import Persistence
import WorkspaceUI

enum SelfCheck {
    static func run() -> Never {
        Task {
            let passed = await perform()
            exit(passed ? 0 : 1)
        }
        dispatchMain()
    }

    private static func perform() async -> Bool {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("dataprep-selfcheck-\(UUID().uuidString)",
                                    isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        do {
            try FileManager.default.createDirectory(at: directory,
                                                    withIntermediateDirectories: true)
            let source = directory.appendingPathComponent("orders.csv")
            let csv = """
            id,name,status,total
            1,Alice,paid,10.50
            2,Bob,paid,20.00
            3,Cara,pending,30.00
            """
            try csv.write(to: source, atomically: true, encoding: .utf8)
            let originalSource = try Data(contentsOf: source)

            let engine = DataEngine(memoryBudgetBytes: 64 * 1024 * 1024)
            let config = CSVImportConfig(previewRowLimit: nil)
            let imported = try await engine.importCSV(url: source, config: config)
            guard imported.result.rowCount == 3 else {
                return fail("import row count \(imported.result.rowCount) != 3")
            }

            let execution = ExecutionEngine(dataEngine: engine)
            let filtered = try await execution.executeOperation(
                .filter(column: "status", op: .equals, value: "paid"),
                on: imported.result.handle,
                nodeID: NodeID()
            )
            guard filtered.rowCount == 2 else {
                return fail("filter row count \(filtered.rowCount) != 2")
            }

            var settings = CSVExportSettings()
            settings.overwritePolicy = .failIfExists
            let destination = directory.appendingPathComponent("paid.csv")
            let artifact = try await engine.exportCSV(handle: filtered.handle,
                                                      to: destination,
                                                      settings: settings)
            guard artifact.rowCount == 2 else {
                return fail("exported rows \(artifact.rowCount) != 2")
            }
            guard try Data(contentsOf: source) == originalSource else {
                return fail("source file was modified by export")
            }

            // Project persistence round-trip with the full replayable config.
            let importConfig = WorkspaceProjectIO.importConfiguration(from: config, format: .csv)
            let fingerprint = ProjectStore().fingerprint(of: source)
            let reference = SourceReference(id: NodeID(), path: source,
                                            displayName: "orders.csv",
                                            importConfiguration: importConfig,
                                            fingerprint: fingerprint)
            var graph = FlowGraph()
            let inputID = reference.id
            graph.addNode(FlowNode(id: inputID, title: "orders.csv", kind: .input))
            graph.addNode(FlowNode(title: "Paid", kind: .filter,
                                   operation: .filter(column: "status", op: .equals, value: "paid")))
            let manifest = ProjectManifest(name: "Self Check")
            let snapshot = ProjectSnapshot(manifest: manifest,
                                           sources: [reference],
                                           workflow: WorkflowDocument(graph: graph))
            let package = directory.appendingPathComponent("SelfCheck.dataprep",
                                                           isDirectory: true)
            let store = ProjectStore()
            try store.save(snapshot, to: package)
            let reopened = try store.open(at: package)
            guard reopened.manifest.schemaVersion == ProjectStore.schemaVersion else {
                return fail("schema version \(reopened.manifest.schemaVersion) != \(ProjectStore.schemaVersion)")
            }
            guard reopened.sources.first?.importConfiguration.quoteCharacter == "\"" else {
                return fail("import quote character did not round-trip")
            }
            guard reopened.workflow.nodes.count == 2 else {
                return fail("workflow node count \(reopened.workflow.nodes.count) != 2")
            }

            print("SELF-CHECK PASS: import 3 rows, filter 2 rows, export 2 rows, source unchanged, project v\(ProjectStore.schemaVersion) round-trip")
            return true
        } catch {
            return fail("\(error)")
        }
    }

    private static func fail(_ message: String) -> Bool {
        FileHandle.standardError.write(Data("SELF-CHECK FAIL: \(message)\n".utf8))
        return false
    }
}
