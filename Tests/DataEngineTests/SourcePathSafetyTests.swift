// DataPrep Studio — source path hardening + direct CSVExport contract
// (TASK-P4-009). Covers case-variant paths, hardlinks, directories, and the
// low-level writer that used to be unprotected (gate UI C-02).

import XCTest
import Foundation
import TabularData
import Domain
import DataEngine

final class SourcePathSafetyTests: XCTestCase {
    private var workdir: URL!

    override func setUpWithError() throws {
        workdir = FileManager.default.temporaryDirectory
            .appendingPathComponent("p4-paths-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workdir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let workdir { try? FileManager.default.removeItem(at: workdir) }
    }

    private func makeCSV() throws -> URL {
        let url = workdir.appendingPathComponent("orders.csv")
        try """
        id,status
        1,paid
        2,pending
        """.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    func testHardlinkExportIsRejectedAsSourceOverwrite() async throws {
        let source = try makeCSV()
        let engine = DataEngine()
        let imported = try await engine.importCSV(url: source, config: CSVImportConfig())
        let link = workdir.appendingPathComponent("orders-hardlink.csv")
        try FileManager.default.linkItem(at: source, to: link)

        var settings = CSVExportSettings()
        settings.overwritePolicy = .overwrite
        do {
            _ = try await engine.exportCSV(handle: imported.result.handle,
                                           to: link, settings: settings)
            XCTFail("hardlink to a source must be refused")
        } catch let error as EngineError {
            guard case .exportWouldOverwriteSource = error else {
                return XCTFail("unexpected error \(error)")
            }
        }
        XCTAssertEqual(try String(contentsOf: source, encoding: .utf8),
                       "id,status\n1,paid\n2,pending")
    }

    func testCaseVariantPathIsRejected() async throws {
        let source = try makeCSV()
        let engine = DataEngine()
        let imported = try await engine.importCSV(url: source, config: CSVImportConfig())
        let variant = URL(fileURLWithPath: source.path.uppercased())
        var settings = CSVExportSettings()
        settings.overwritePolicy = .overwrite
        do {
            _ = try await engine.exportCSV(handle: imported.result.handle,
                                           to: variant, settings: settings)
            XCTFail("case-variant source path must be refused")
        } catch let error as EngineError {
            guard case .exportWouldOverwriteSource = error else {
                return XCTFail("unexpected error \(error)")
            }
        }
    }

    func testDirectCSVExportRejectsProtectedURLAndDirectoryAndExistingFile() throws {
        let source = try makeCSV()
        var frame = DataFrame()
        frame.append(column: Column<Int>(name: "id", contents: [1, 2]))
        let schema = [ColumnSpec(name: "id", type: .integer)]
        let exporter = CSVExport()

        // 1. Protected source URL passed directly.
        XCTAssertThrowsError(try exporter.export(
            frame: frame, schema: schema, columnOrder: ["id"], to: source,
            settings: CSVExportSettings(overwritePolicy: .overwrite),
            protectedURLs: [source]
        ))
        let target = workdir.appendingPathComponent("out.csv")

        // 2. Directory destination.
        let directory = workdir.appendingPathComponent("folder", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        XCTAssertThrowsError(try exporter.export(
            frame: frame, schema: schema, columnOrder: ["id"], to: directory,
            settings: CSVExportSettings(overwritePolicy: .overwrite)
        ))

        // 3. Existing file without explicit overwrite.
        try "existing".write(to: target, atomically: true, encoding: .utf8)
        XCTAssertThrowsError(try exporter.export(
            frame: frame, schema: schema, columnOrder: ["id"], to: target,
            settings: CSVExportSettings()
        ))
        XCTAssertEqual(try String(contentsOf: target, encoding: .utf8), "existing")

        // 4. Explicit overwrite writes atomically.
        try exporter.export(
            frame: frame, schema: schema, columnOrder: ["id"], to: target,
            settings: CSVExportSettings(overwritePolicy: .overwrite)
        )
        XCTAssertEqual(try String(contentsOf: target, encoding: .utf8), "id\n1\n2\n")
    }

    func testAtomicExclusiveCreateBranchRejectsRaceAppearingFile() throws {
        let exporter = CSVExport()
        var frame = DataFrame()
        frame.append(column: Column<Int>(name: "id", contents: [1]))
        let schema = [ColumnSpec(name: "id", type: .integer)]
        let destination = workdir.appendingPathComponent("race.csv")

        XCTAssertThrowsError(try exporter.export(
            frame: frame, schema: schema, columnOrder: ["id"], to: destination,
            settings: CSVExportSettings(), // failIfExists
            beforeCommit: {
                // Appears after the preflight check; RENAME_EXCL must refuse it.
                try "raced".write(to: destination, atomically: true, encoding: .utf8)
            }
        ))
        XCTAssertEqual(try String(contentsOf: destination, encoding: .utf8), "raced")
    }

    func testPreviewExposesColumnTypesForDisplayFormatting() async throws {
        let source = try makeCSV()
        let engine = DataEngine()
        let imported = try await engine.importCSV(url: source, config: CSVImportConfig())
        let page = try await engine.preview(handle: imported.result.handle, offset: 0, limit: 2)
        let types = Dictionary(uniqueKeysWithValues: zip(page.columns, page.columnTypes))
        XCTAssertEqual(types["id"], .integer)
        XCTAssertEqual(types["status"], .string)
        XCTAssertEqual(page.columnTypes.count, page.columns.count)
    }
}
