// DataPrep Studio — P2-003 lifecycle/memory/export tests (spec §5.4, §5.6, §4.8).
// Covers: budget+LRU eviction, pin protection, evicted metadata + reload from
// source/config, pipeline datasets never auto-evicted, preflight signals, and
// export source-safety/overwrite/parity.

import Foundation
import TabularData
import XCTest
@testable import DataEngine
import Domain

final class LifecycleMemoryExportTests: XCTestCase {

    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("LifecycleMemoryTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    private func writeTempFile(_ content: String, name: String = "input.csv") throws -> URL {
        let dir = try makeTempDir()
        let url = dir.appendingPathComponent(name)
        try content.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private func importSmall(_ engine: DataEngine, rows: Int = 3) async throws -> ResultHandle {
        var csv = "id,name\n"
        for index in 0..<rows { csv += "\(index),name_\(index)\n" }
        let url = try writeTempFile(csv)
        let (handle, _) = try await engine.importCSV(url: url, config: CSVImportConfig())
        return handle
    }

    // MARK: - Pin / eviction

    func testPinPreventsBudgetEvictionAndUnpinReleasesIt() async throws {
        let engine = DataEngine(memoryBudgetBytes: 1)
        let first = try await importSmall(engine)
        try await engine.pin(handle: first)

        let second = try await importSmall(engine)
        let metaFirst = try await engine.runtimeMetadata(for: first)
        XCTAssertTrue(metaFirst.isResident)
        XCTAssertTrue(metaFirst.isPinned)

        // Both resident, over budget, because the pinned one may not be evicted.
        let status = await engine.memoryStatus()
        XCTAssertEqual(status.residentDatasetCount, 2)
        XCTAssertEqual(status.pinnedDatasetCount, 1)
        XCTAssertTrue(status.isOverBudget)

        await engine.unpin(handle: first)
        let third = try await importSmall(engine)

        let afterFirst = try await engine.runtimeMetadata(for: first)
        let afterSecond = try await engine.runtimeMetadata(for: second)
        XCTAssertFalse(afterFirst.isResident)
        XCTAssertFalse(afterSecond.isResident)
        let metaThird = try await engine.runtimeMetadata(for: third)
        XCTAssertTrue(metaThird.isResident)
        XCTAssertEqual(afterFirst.status, .stale)
    }

    func testPinnedDatasetCannotBeExplicitlyEvicted() async throws {
        let engine = DataEngine(memoryBudgetBytes: 0)
        let handle = try await importSmall(engine)
        try await engine.pin(handle: handle)

        do {
            try await engine.evict(handle: handle)
            XCTFail("Expected datasetPinned")
        } catch let error as EngineError {
            guard case .datasetPinned = error else { return XCTFail("Unexpected: \(error)") }
        }

        await engine.unpin(handle: handle)
        try await engine.evict(handle: handle)
        let metadata = try await engine.runtimeMetadata(for: handle)
        XCTAssertFalse(metadata.isResident)
    }

    func testPipelineDatasetIsNeverAutoEvicted() async throws {
        let engine = DataEngine(memoryBudgetBytes: 1)
        var frame = DataFrame()
        frame.append(column: Column<Int>(name: "x", contents: [1, 2, 3]))
        let pipelineHandle = await engine.storeDataset(
            frame: frame,
            schema: [ColumnSpec(name: "x", type: .integer)]
        )

        _ = try await importSmall(engine)

        let metadata = try await engine.runtimeMetadata(for: pipelineHandle)
        XCTAssertTrue(metadata.isResident)
        XCTAssertEqual(metadata.sourceDisplayName, nil)
        let status = await engine.memoryStatus()
        XCTAssertEqual(status.evictedDatasetCount, 0)
        XCTAssertTrue(status.isOverBudget)
    }

    // MARK: - Evicted metadata + reload

    func testEvictedMetadataStaysAvailableButDataQueriesFail() async throws {
        let engine = DataEngine(memoryBudgetBytes: 1)
        let first = try await importSmall(engine)
        _ = try await importSmall(engine)

        // Metadata and settings are available.
        let metadata = try await engine.runtimeMetadata(for: first)
        XCTAssertFalse(metadata.isResident)
        XCTAssertEqual(metadata.status, .stale)
        XCTAssertEqual(metadata.result.rowCount, 3)
        XCTAssertEqual(metadata.result.columnCount, 2)
        let evictedSchema = try await engine.schema(for: first)
        let evictedOrder = try await engine.columnOrder(for: first)
        XCTAssertEqual(evictedSchema.map(\.name), ["id", "name"])
        XCTAssertEqual(evictedOrder, ["id", "name"])
        _ = try await engine.importConfig(for: first)

        // Data access is explicit, never silently empty.
        let operations: [() async throws -> Void] = [
            { _ = try await engine.preview(handle: first, offset: 0, limit: 5) },
            { _ = try await engine.profileResult(handle: first) },
            { _ = try await engine.dataset(handle: first) },
        ]
        for operation in operations {
            do {
                try await operation()
                XCTFail("Expected datasetEvicted")
            } catch let error as EngineError {
                guard case .datasetEvicted = error else { return XCTFail("Unexpected: \(error)") }
            }
        }
    }

    func testReloadRecomputesEvictedDatasetFromSourceAndConfig() async throws {
        let engine = DataEngine(memoryBudgetBytes: 1)
        let first = try await importSmall(engine, rows: 4)
        let original = try await engine.preview(handle: first, offset: 0, limit: 10)
        _ = try await importSmall(engine)
        let evictedMeta = try await engine.runtimeMetadata(for: first)
        XCTAssertFalse(evictedMeta.isResident)

        let reloaded = try await engine.reload(handle: first)
        XCTAssertTrue(reloaded.isResident)
        XCTAssertEqual(reloaded.status, .succeeded)
        XCTAssertEqual(reloaded.result.rowCount, 4)
        XCTAssertEqual(reloaded.sourceDisplayName, "input.csv")

        let after = try await engine.preview(handle: first, offset: 0, limit: 10)
        XCTAssertEqual(after.rows, original.rows)
        XCTAssertEqual(after.columns, original.columns)
        XCTAssertEqual(after.totalRows, 4)

        // Reload of an already-resident handle is a no-op.
        let resident = try await engine.reload(handle: first)
        XCTAssertTrue(resident.isResident)
    }

    func testRemoveEvictedHandleDropsMetadata() async throws {
        let engine = DataEngine(memoryBudgetBytes: 1)
        let first = try await importSmall(engine)
        _ = try await importSmall(engine)
        await engine.removeDataset(handle: first)

        do {
            _ = try await engine.runtimeMetadata(for: first)
            XCTFail("Expected datasetNotFound")
        } catch let error as EngineError {
            guard case .datasetNotFound = error else { return XCTFail("Unexpected: \(error)") }
        }
    }

    // MARK: - Preflight

    func testPreflightProceedsWithinBudget() async throws {
        var csv = "id,name\n"
        for index in 0..<50 { csv += "\(index),name_\(index)\n" }
        let url = try writeTempFile(csv)
        let engine = DataEngine(memoryBudgetBytes: 64 * 1024 * 1024)

        let preflight = try await engine.preflightImport(url: url, config: CSVImportConfig())
        XCTAssertTrue(preflight.fitsBudget)
        XCTAssertEqual(preflight.recommendation, .proceed)
        XCTAssertEqual(preflight.estimatedColumnCount, 2)
        XCTAssertGreaterThan(preflight.estimatedRows, 0)
        XCTAssertGreaterThan(preflight.estimatedResidentBytes, preflight.fileSizeBytes)
        XCTAssertTrue(preflight.note.contains("fits"))
    }

    func testPreflightWarnsWhenBudgetIsTooSmall() async throws {
        let url = try writeTempFile("id,name\n1,Alice\n2,Bob\n")
        let engine = DataEngine(memoryBudgetBytes: 1)

        let preflight = try await engine.preflightImport(url: url, config: CSVImportConfig())
        XCTAssertFalse(preflight.fitsBudget)
        XCTAssertEqual(preflight.recommendation, .previewFirst)
        XCTAssertTrue(preflight.note.contains("exceeds"))
        XCTAssertEqual(preflight.budgetBytes, 1)
    }

    // MARK: - DEC-BRIEF-27 ratified defaults

    func testDefaultMemoryBudgetIsOneGiB() async {
        // DEC-BRIEF-27 R1 (owner-ratified 2026-12-05): a 1M×12 CSV import
        // measured ~850 MiB resident, so the 256 MB default was raised.
        let status = await DataEngine().memoryStatus()
        XCTAssertEqual(status.budgetBytes, 1024 * 1024 * 1024)
    }

    func testPreflightJSONAboveOneMiBInfersRealColumns() async throws {
        // TASK-P6-004 replaced the interim “never proceed” guard with a real
        // prefix scan (DEC-BRIEF-27 R4): the same file now reports its real
        // column count instead of the placeholder 1, so the estimate is usable.
        var json = "["
        var index = 0
        while json.utf8.count < 1_100_000 {
            if index > 0 { json += "," }
            json += "{\"id\":\(index),\"name\":\"name_\(index)\",\"score\":\(index % 100)}"
            index += 1
        }
        json += "]"
        let url = try writeTempFile(json, name: "big.json")

        var config = CSVImportConfig()
        config.format = .json
        let engine = DataEngine(memoryBudgetBytes: 1024 * 1024 * 1024)
        let preflight = try await engine.preflightImport(url: url, config: config)

        XCTAssertGreaterThan(preflight.fileSizeBytes, 1_048_576)
        XCTAssertEqual(preflight.estimatedColumnCount, 3)
        XCTAssertGreaterThanOrEqual(
            preflight.estimatedResidentBytes, preflight.fileSizeBytes * 8
        )
        XCTAssertFalse(preflight.note.contains("JSON estimate is not reliable"))
    }

    func testPreflightJSONAtOrBelowOneMiBStillProceeds() async throws {
        // The interim guard is size-scoped: small JSON is parsed by the
        // sniffer, so the estimate (and the proceed advice) stays usable.
        let url = try writeTempFile("[{\"id\":1,\"name\":\"a\"},{\"id\":2,\"name\":\"b\"}]",
                                    name: "small.json")
        var config = CSVImportConfig()
        config.format = .json
        let engine = DataEngine(memoryBudgetBytes: 1024 * 1024 * 1024)

        let preflight = try await engine.preflightImport(url: url, config: config)
        XCTAssertLessThanOrEqual(preflight.fileSizeBytes, 1_048_576)
        XCTAssertTrue(preflight.fitsBudget)
        XCTAssertEqual(preflight.recommendation, .proceed)
        XCTAssertEqual(preflight.estimatedColumnCount, 2)
    }

    // MARK: - Export safety

    func testExportRefusesExistingDestinationByDefault() async throws {
        let engine = DataEngine()
        let handle = try await importSmall(engine)
        let destination = try writeTempFile("keep me", name: "existing.csv")

        do {
            _ = try await engine.exportCSV(handle: handle, to: destination, settings: CSVExportSettings())
            XCTFail("Expected exportDestinationExists")
        } catch let error as EngineError {
            guard case .exportDestinationExists = error else { return XCTFail("Unexpected: \(error)") }
        }
        XCTAssertEqual(try String(contentsOf: destination, encoding: .utf8), "keep me")
    }

    func testExportOverwritePolicyRequiresExplicitOptIn() async throws {
        let engine = DataEngine()
        let handle = try await importSmall(engine)
        let destination = try writeTempFile("old", name: "existing.csv")

        let artifact = try await engine.exportCSV(
            handle: handle,
            to: destination,
            settings: CSVExportSettings(overwritePolicy: .overwrite)
        )
        XCTAssertEqual(artifact.rowCount, 3)
        XCTAssertEqual(artifact.columnCount, 2)
        XCTAssertGreaterThan(artifact.byteCount, 0)
        let content = try String(contentsOf: destination, encoding: .utf8)
        XCTAssertTrue(content.contains("name_0"))
        XCTAssertFalse(content.contains("old"))
    }

    func testExportNeverOverwritesSourceFile() async throws {
        let engine = DataEngine()
        var csv = "id,name\n1,Alice\n2,Bob\n"
        let source = try writeTempFile(csv)
        let (handle, _) = try await engine.importCSV(url: source, config: CSVImportConfig())
        let before = try Data(contentsOf: source)

        do {
            _ = try await engine.exportCSV(
                handle: handle,
                to: source,
                settings: CSVExportSettings(overwritePolicy: .overwrite)
            )
            XCTFail("Expected exportWouldOverwriteSource")
        } catch let error as EngineError {
            guard case .exportWouldOverwriteSource = error else { return XCTFail("Unexpected: \(error)") }
        }

        XCTAssertEqual(try Data(contentsOf: source), before)
        XCTAssertEqual(try String(contentsOf: source, encoding: .utf8), csv)
    }

    func testExportParityRoundTripWithQuotesNewlinesNullsAndUnicode() async throws {
        let csv = "id,text,note\n"
            + "1,\"a,b\",\"line1\nline2\"\n"
            + "2,\"café\",\"say \"\"hi\"\"\"\n"
            + "3,NA,\n"
        let source = try writeTempFile(csv)
        let engine = DataEngine()
        let (original, originalResult) = try await engine.importCSV(url: source, config: CSVImportConfig())
        let sourceBytes = try Data(contentsOf: source)

        let outDir = try makeTempDir()
        let destination = outDir.appendingPathComponent("export.csv")
        let artifact = try await engine.exportCSV(
            handle: original,
            to: destination,
            settings: CSVExportSettings(nullRepresentation: "NA")
        )
        XCTAssertEqual(artifact.rowCount, 3)

        // Source file is untouched by export.
        XCTAssertEqual(try Data(contentsOf: source), sourceBytes)

        let (reimported, reimportedResult) = try await engine.importCSV(
            url: destination,
            config: CSVImportConfig()
        )
        XCTAssertEqual(reimportedResult.rowCount, originalResult.rowCount)
        XCTAssertEqual(reimportedResult.schema, originalResult.schema)

        let originalPage = try await engine.preview(handle: original, offset: 0, limit: 10)
        let reimportedPage = try await engine.preview(handle: reimported, offset: 0, limit: 10)
        XCTAssertEqual(originalPage.totalRows, reimportedPage.totalRows)
        XCTAssertEqual(originalPage.columns, reimportedPage.columns)
        XCTAssertEqual(originalPage.rows, reimportedPage.rows)
    }

    func testExportEncodingAndNullRepresentation() async throws {
        let source = try writeTempFile("id,name\n1,café\n2,\n")
        let engine = DataEngine()
        var tokens = CSVImportConfig().missingValueTokens
        tokens.append("NULL")
        let (handle, _) = try await engine.importCSV(
            url: source,
            config: CSVImportConfig(missingValueTokens: tokens)
        )

        let outDir = try makeTempDir()
        let destination = outDir.appendingPathComponent("latin1.csv")
        _ = try await engine.exportCSV(
            handle: handle,
            to: destination,
            settings: CSVExportSettings(encoding: .isoLatin1, nullRepresentation: "NULL")
        )

        let data = try Data(contentsOf: destination)
        let text = try XCTUnwrap(String(data: data, encoding: .isoLatin1))
        XCTAssertTrue(text.contains("café"))
        XCTAssertTrue(text.contains("NULL"))
        XCTAssertFalse(text.contains("\u{FFFD}"))
    }

    func testExportFromEvictedHandleThrows() async throws {
        let engine = DataEngine(memoryBudgetBytes: 1)
        let first = try await importSmall(engine)
        _ = try await importSmall(engine)

        let destination = try makeTempDir().appendingPathComponent("out.csv")
        do {
            _ = try await engine.exportCSV(handle: first, to: destination, settings: CSVExportSettings())
            XCTFail("Expected datasetEvicted")
        } catch let error as EngineError {
            guard case .datasetEvicted = error else { return XCTFail("Unexpected: \(error)") }
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path))
    }
}
