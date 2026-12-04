// DataPrep Studio — P5-008 Workspace bridge tests (JSON projects).
// TASK-P5-008 is an engine/persistence card (stream B): these tests prove the
// persisted JSON vocabulary is replayed when a project is opened and a source is
// reloaded. No new JSON import/export UI is introduced (no FROZEN design).

import XCTest
import Foundation
import Domain
import DataEngine
import Execution
import Persistence
@testable import WorkspaceUI

@MainActor
final class JSONProjectSliceTests: XCTestCase {

    private var workdir: URL!
    private var recoveryDir: URL!

    override func setUpWithError() throws {
        workdir = FileManager.default.temporaryDirectory
            .appendingPathComponent("p5-008-\(UUID().uuidString)", isDirectory: true)
        recoveryDir = workdir.appendingPathComponent("Recovery", isDirectory: true)
        try FileManager.default.createDirectory(at: workdir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let workdir { try? FileManager.default.removeItem(at: workdir) }
    }

    private func makeModel() -> WorkspaceModel {
        WorkspaceModel(
            dataEngine: DataEngine(memoryBudgetBytes: 0, maxPreviewRows: 100),
            recoveryStore: RecoveryStore(directory: recoveryDir),
            autosaveInterval: 3_600
        )
    }

    // MARK: - Replayable settings bridge

    func testJSONImportConfigurationRoundTripsFormatAndNestedPolicy() {
        let engineConfig = CSVImportConfig(
            format: .json,
            encoding: .utf8,
            dateFormats: ["yyyy-MM-dd"],
            missingValueTokens: ["NA"],
            malformedRowPolicy: .quarantine,
            invalidValuePolicy: .keepOriginal,
            columnTypeOverrides: ["id": .string],
            previewRowLimit: 25,
            nestedValuePolicy: .compactJSONString
        )
        let persisted = WorkspaceProjectIO.importConfiguration(
            from: engineConfig,
            format: .json
        )
        XCTAssertEqual(persisted.format, .json)
        XCTAssertEqual(persisted.nestedValuePolicy, .compactJSONString)

        let replayed = WorkspaceProjectIO.importConfig(from: persisted)
        XCTAssertEqual(replayed, engineConfig)
        XCTAssertEqual(replayed.format, .json)
        XCTAssertEqual(replayed.nestedValuePolicy, .compactJSONString)

        XCTAssertEqual(
            WorkspaceProjectIO.format(
                for: URL(fileURLWithPath: "/tmp/orders.json"),
                delimiter: ","
            ),
            .json
        )
    }

    // MARK: - Project open / reload replay

    func testRelinkAcrossFormatsUpdatesPersistedFormat() async throws {
        let csvURL = workdir.appendingPathComponent("orders.csv")
        try "id,name\n1,Alice\n".write(to: csvURL, atomically: true, encoding: .utf8)
        let jsonURL = workdir.appendingPathComponent("orders.json")
        try "[{\"id\":2,\"name\":\"Bob\"}]".write(to: jsonURL, atomically: true, encoding: .utf8)

        let model = makeModel()
        let imported = try await model.dataEngine.importCSV(
            url: csvURL,
            config: CSVImportConfig()
        )
        guard let node = await model.addInput(
            result: imported.result,
            name: "orders.csv",
            url: csvURL
        ) else {
            return XCTFail("addInput failed")
        }
        XCTAssertEqual(model.sources.first?.config?.format, .csv)

        // Locate/relink to a JSON file must switch the replay vocabulary, not
        // keep tokenizing the new file as CSV.
        await model.relinkSource(node, to: jsonURL)
        XCTAssertEqual(model.sources.first?.config?.format, .json)
        XCTAssertEqual(model.sources.first?.rowCount, 1)
        XCTAssertEqual(model.sources.first?.schema.map(\.name), ["id", "name"])
        XCTAssertEqual(model.sourceReferences[node]?.importConfiguration.format, .json)
    }

    func testProjectWithJSONSourceOpensAndReloadsThroughJSONContract() async throws {
        let jsonText = """
        [
          {"id":1,"name":"Alice","meta":{"b":2,"a":1},"note":""},
          {"id":2,"name":"Bob","meta":{"b":3,"a":0},"note":null}
        ]
        """
        let sourceURL = workdir.appendingPathComponent("orders.json")
        try jsonText.write(to: sourceURL, atomically: true, encoding: .utf8)

        let model = makeModel()
        let imported = try await model.dataEngine.importJSON(
            url: sourceURL,
            config: CSVImportConfig()
        )
        XCTAssertEqual(imported.result.settings.format, .json)

        guard let node = await model.addInput(
            result: imported.result,
            name: "orders.json",
            url: sourceURL
        ) else {
            return XCTFail("addInput failed")
        }
        XCTAssertEqual(model.sources.first?.config?.format, .json)

        let package = workdir.appendingPathComponent("JSONDemo.dataprep", isDirectory: true)
        let saved = await model.saveProject(to: package, name: "JSON demo")
        XCTAssertTrue(saved)

        let sourcesJSON = try String(
            contentsOf: package.appendingPathComponent("sources.json"),
            encoding: .utf8
        )
        XCTAssertTrue(sourcesJSON.contains("\"json\""))
        XCTAssertTrue(sourcesJSON.contains("\"compactJSONString\""))

        // A fresh model must replay the JSON contract (not the CSV tokenizer).
        let opened = makeModel()
        let didOpen = await opened.openProject(at: package)
        XCTAssertTrue(didOpen, "JSON project must open")
        XCTAssertEqual(opened.sources.count, 1)
        guard let source = opened.sources.first else {
            return XCTFail("source not loaded")
        }
        XCTAssertEqual(source.nodeID, node)
        XCTAssertEqual(source.rowCount, 2)
        XCTAssertEqual(source.config?.format, .json)
        XCTAssertEqual(source.schema.map(\.name), ["id", "name", "meta", "note"])
        XCTAssertEqual(source.schema.first(where: { $0.name == "id" })?.type, .integer)
        XCTAssertEqual(source.schema.first(where: { $0.name == "meta" })?.type, .string)

        // Reload goes through the same dispatch and keeps the JSON schema.
        await opened.reloadSource(node)
        XCTAssertEqual(opened.sources.first?.rowCount, 2)
        XCTAssertEqual(opened.sources.first?.config?.format, .json)
        XCTAssertEqual(opened.sources.first?.schema.map(\.name), ["id", "name", "meta", "note"])
    }
}
