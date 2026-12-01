// DataPrep Studio — Data Engine tests (P2).
// Covers: CSV/TSV import, schema inference + override, paginated preview,
// column profiling (exact vs sampled labels), result handles + memory policy,
// CSV export.

import Foundation
import XCTest
@testable import DataEngine
import Domain

final class DataEngineTests: XCTestCase {

    // MARK: - Helpers

    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("DataEngineTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    private func writeTempCSV(_ content: String, name: String = "test.csv") throws -> URL {
        let dir = try makeTempDir()
        let url = dir.appendingPathComponent(name)
        try content.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private func fixtureURL(_ name: String) -> URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<10 {
            url.deleteLastPathComponent()
            let candidate = url.appendingPathComponent("spikes/fixtures")
            if FileManager.default.fileExists(atPath: candidate.path) {
                return candidate.appendingPathComponent(name)
            }
        }
        return url.appendingPathComponent(name)
    }

    private func makeImportConfig(
        delimiter: String = ",",
        hasHeader: Bool = true,
        encoding: String.Encoding = .utf8
    ) -> CSVImportConfig {
        CSVImportConfig(delimiter: delimiter, hasHeader: hasHeader, encoding: encoding)
    }

    // MARK: - Import

    func testImportCSVSmall() async throws {
        let engine = DataEngine()
        let config = makeImportConfig()
        let (handle, result) = try await engine.importCSV(url: fixtureURL("small.csv"), config: config)

        XCTAssertEqual(result.rowCount, 10000)
        XCTAssertEqual(result.columnCount, 10)
        XCTAssertFalse(result.schema.isEmpty)
        XCTAssertEqual(result.schema.count, 10)
        XCTAssertEqual(result.columnProfiles.count, 10)
        XCTAssertFalse(result.previewPages.isEmpty)

        // handle is usable
        let rowCount = try await engine.rowCount(for: handle)
        XCTAssertEqual(rowCount, 10000)
    }

    func testImportCSVSchemaTypes() async throws {
        let csv = "id,name,age,score,active\n1,Alice,30,9.5,true\n2,Bob,25,8.0,false\n"
        let url = try writeTempCSV(csv)
        let engine = DataEngine()
        let (handle, result) = try await engine.importCSV(url: url, config: makeImportConfig())

        XCTAssertEqual(result.rowCount, 2)
        XCTAssertEqual(result.columnCount, 5)

        func typeFor(_ name: String) -> ColumnType? { result.schema.first(where: { $0.name == name })?.type }
        XCTAssertEqual(typeFor("id"), .integer)
        XCTAssertEqual(typeFor("name"), .string)
        XCTAssertEqual(typeFor("age"), .integer)
        XCTAssertEqual(typeFor("score"), .decimal)
        XCTAssertEqual(typeFor("active"), .boolean)

        _ = handle
    }

    func testImportTSV() async throws {
        let tsv = "id\tname\tvalue\n1\tAlice\t10\n2\tBob\t20\n"
        let url = try writeTempCSV(tsv, name: "test.tsv")
        let engine = DataEngine()
        let (_, result) = try await engine.importCSV(
            url: url,
            config: makeImportConfig(delimiter: "\t")
        )
        XCTAssertEqual(result.rowCount, 2)
        XCTAssertEqual(result.columnCount, 3)
    }

    func testImportHeaderless() async throws {
        let csv = "1,Alice,30\n2,Bob,25\n"
        let url = try writeTempCSV(csv)
        let engine = DataEngine()
        let (_, result) = try await engine.importCSV(
            url: url,
            config: makeImportConfig(hasHeader: false)
        )
        XCTAssertEqual(result.rowCount, 2)
        XCTAssertEqual(result.columnCount, 3)
        // Generated column names
        XCTAssertEqual(result.schema.map(\.name), ["column1", "column2", "column3"])
    }

    func testImportEmptyFileThrows() async throws {
        let url = try writeTempCSV("")
        let engine = DataEngine()
        do {
            _ = try await engine.importCSV(url: url, config: makeImportConfig())
            XCTFail("Expected error")
        } catch {
            // expected
        }
    }

    func testImportMissingValues() async throws {
        let csv = "id,name,score\n1,Alice,9.5\n2,NA,\n3,Bob,null\n"
        let url = try writeTempCSV(csv)
        let engine = DataEngine()
        let (_, result) = try await engine.importCSV(url: url, config: makeImportConfig())
        XCTAssertEqual(result.rowCount, 3)
        // name column should have NA treated as missing
        let nameProfile = result.columnProfiles.first(where: { $0.columnName == "name" })
        XCTAssertNotNil(nameProfile)
        XCTAssertEqual(nameProfile?.missingCount, 1)
    }

    // MARK: - Schema override

    func testSchemaOverrideCoercesValues() async throws {
        let csv = "id,value\n1,10\n2,20\n3,notanumber\n"
        let url = try writeTempCSV(csv)
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: url, config: makeImportConfig())

        let (schema, profile, conversion) = try await engine.schemaOverride(handle: handle, columnName: "value", newType: .integer)
        XCTAssertEqual(schema.first(where: { $0.name == "value" })?.type, .integer)
        XCTAssertEqual(profile.columnType, .integer)
        // "notanumber" becomes nil -> missing, but the failure is reported (not silent)
        XCTAssertEqual(profile.missingCount, 1)
        XCTAssertEqual(conversion.failed, 1)
        XCTAssertEqual(conversion.succeeded, 2)
        XCTAssertEqual(conversion.failedExamples, ["notanumber"])
        XCTAssertEqual(conversion.policy, .convertToNull)
    }

    func testSchemaOverrideNoOpSameType() async throws {
        let csv = "id,name\n1,Alice\n2,Bob\n"
        let url = try writeTempCSV(csv)
        let engine = DataEngine()
        let (handle, result) = try await engine.importCSV(url: url, config: makeImportConfig())
        let originalType = result.schema.first(where: { $0.name == "id" })?.type
        let (schema, _, _) = try await engine.schemaOverride(handle: handle, columnName: "id", newType: originalType ?? .integer)
        XCTAssertEqual(schema.first(where: { $0.name == "id" })?.type, originalType)
    }

    // MARK: - Preview

    func testPreviewPagination() async throws {
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: fixtureURL("small.csv"), config: makeImportConfig())

        let page0 = try await engine.preview(handle: handle, offset: 0, limit: 10)
        XCTAssertEqual(page0.rows.count, 10)
        XCTAssertEqual(page0.offset, 0)
        XCTAssertEqual(page0.limit, 10)

        let page1 = try await engine.preview(handle: handle, offset: 10, limit: 10)
        XCTAssertEqual(page1.rows.count, 10)
        XCTAssertNotEqual(page0.rows.first, page1.rows.first)

        let tail = try await engine.preview(handle: handle, offset: 9995, limit: 10)
        XCTAssertEqual(tail.rows.count, 5)
    }

    func testPreviewOutOfRange() async throws {
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: fixtureURL("small.csv"), config: makeImportConfig())
        let page = try await engine.preview(handle: handle, offset: 20000, limit: 10)
        XCTAssertEqual(page.rows.count, 0)
    }

    // MARK: - Profiling

    func testProfilingMissingAndDistinct() async throws {
        let csv = "id,name\n1,Alice\n2,\n3,Charlie\n4,\n5,Eve\n"
        let url = try writeTempCSV(csv)
        let engine = DataEngine()
        let (_, result) = try await engine.importCSV(url: url, config: makeImportConfig())

        let nameProfile = result.columnProfiles.first(where: { $0.columnName == "name" })
        XCTAssertNotNil(nameProfile)
        XCTAssertEqual(nameProfile?.missingCount, 2)
        XCTAssertEqual(nameProfile!.missingPercent, 40.0, accuracy: 0.01)
        XCTAssertEqual(nameProfile?.distinctCount, 3) // Alice, Charlie, Eve
    }

    func testProfilingNumericMinMax() async throws {
        let csv = "v\n10\n20\n5\n30\n15\n"
        let url = try writeTempCSV(csv)
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: url, config: makeImportConfig())
        let profiles = try await engine.profile(handle: handle)
        let p = profiles.first(where: { $0.columnName == "v" })
        XCTAssertNotNil(p)
        if case .exact(let min) = p?.min { XCTAssertEqual(min, 5) } else { XCTFail("expected exact min") }
        if case .exact(let max) = p?.max { XCTAssertEqual(max, 30) } else { XCTFail("expected exact max") }
    }

    func testProfilingExactVsSampledLabel() async throws {
        // Small dataset: should be exact
        let csv = "id\n1\n2\n3\n4\n5\n"
        let url = try writeTempCSV(csv)
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: url, config: makeImportConfig())
        let profiles = try await engine.profile(handle: handle)
        let p = profiles.first(where: { $0.columnName == "id" })
        XCTAssertNotNil(p)
        XCTAssertTrue(p?.statLabel.isExact == true)
    }

    // MARK: - Column operations

    func testReorderColumns() async throws {
        let csv = "a,b,c\n1,2,3\n4,5,6\n"
        let url = try writeTempCSV(csv)
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: url, config: makeImportConfig())

        let order = try await engine.reorderColumns(handle: handle, from: 2, to: 0)
        XCTAssertEqual(order, ["c", "a", "b"])
    }

    func testDropColumn() async throws {
        let csv = "a,b,c\n1,2,3\n4,5,6\n"
        let url = try writeTempCSV(csv)
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: url, config: makeImportConfig())

        let schema = try await engine.dropColumn(handle: handle, columnName: "b")
        XCTAssertEqual(schema.map(\.name), ["a", "c"])
        let colCount = try await engine.columnCount(for: handle)
        XCTAssertEqual(colCount, 2)
    }

    // MARK: - Export

    func testExportCSVRoundTrip() async throws {
        let csv = "id,name,score\n1,Alice,9.5\n2,Bob,8.0\n3,Charlie,7.5\n"
        let url = try writeTempCSV(csv)
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: url, config: makeImportConfig())

        let outDir = try makeTempDir()
        let outURL = outDir.appendingPathComponent("out.csv")
        try await engine.exportCSV(handle: handle, to: outURL, settings: CSVExportSettings())

        XCTAssertTrue(FileManager.default.fileExists(atPath: outURL.path))
        let outContent = try String(contentsOf: outURL, encoding: .utf8)
        XCTAssertTrue(outContent.contains("id"))
        XCTAssertTrue(outContent.contains("Alice"))
        XCTAssertTrue(outContent.contains("Bob"))
    }

    func testExportTSV() async throws {
        let csv = "id,name\n1,Alice\n2,Bob\n"
        let url = try writeTempCSV(csv)
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: url, config: makeImportConfig())

        let outDir = try makeTempDir()
        let outURL = outDir.appendingPathComponent("out.tsv")
        try await engine.exportCSV(handle: handle, to: outURL, settings: CSVExportSettings(delimiter: "\t", includeHeader: true))

        let outContent = try String(contentsOf: outURL, encoding: .utf8)
        XCTAssertTrue(outContent.contains("\t"))
        XCTAssertTrue(outContent.contains("Alice"))
    }

    // MARK: - Handles & lifecycle

    func testMultipleHandles() async throws {
        let csv1 = "a\n1\n2\n"
        let csv2 = "b\n3\n4\n5\n"
        let url1 = try writeTempCSV(csv1, name: "a.csv")
        let url2 = try writeTempCSV(csv2, name: "b.csv")
        let engine = DataEngine()
        let (h1, r1) = try await engine.importCSV(url: url1, config: makeImportConfig())
        let (h2, r2) = try await engine.importCSV(url: url2, config: makeImportConfig())

        XCTAssertNotEqual(h1.id, h2.id)
        XCTAssertEqual(r1.rowCount, 2)
        XCTAssertEqual(r2.rowCount, 3)
        let rc_h1 = try await engine.rowCount(for: h1)
        XCTAssertEqual(rc_h1, 2)
        let rc_h2 = try await engine.rowCount(for: h2)
        XCTAssertEqual(rc_h2, 3)
    }

    func testRemoveDataset() async throws {
        let csv = "a\n1\n"
        let url = try writeTempCSV(csv)
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: url, config: makeImportConfig())
        await engine.removeDataset(handle: handle)
        do {
            _ = try await engine.rowCount(for: handle)
            XCTFail("Expected datasetNotFound")
        } catch {
            // expected
        }
    }

    func testBudgetEvictionPolicy() async throws {
        // Tiny policy budget: every resident dataset exceeds it, so a second
        // import evicts the first (budget + LRU, not a fixed dataset count).
        let engine = DataEngine(memoryBudgetBytes: 1)
        let csv = "a\n1\n"
        let u1 = try writeTempCSV(csv, name: "1.csv")
        let u2 = try writeTempCSV(csv, name: "2.csv")
        let u3 = try writeTempCSV(csv, name: "3.csv")

        let (h1, _) = try await engine.importCSV(url: u1, config: makeImportConfig())
        let (h2, _) = try await engine.importCSV(url: u2, config: makeImportConfig())
        let (h3, _) = try await engine.importCSV(url: u3, config: makeImportConfig())

        // Metadata survives eviction; data access does not.
        let meta1 = try await engine.runtimeMetadata(for: h1)
        XCTAssertFalse(meta1.isResident)
        XCTAssertEqual(meta1.status, .stale)
        let evictedRowCount = try await engine.rowCount(for: h1)
        XCTAssertEqual(evictedRowCount, 1)
        do {
            _ = try await engine.preview(handle: h1, offset: 0, limit: 10)
            XCTFail("h1 should be evicted")
        } catch let error as EngineError {
            guard case .datasetEvicted = error else { return XCTFail("Unexpected: \(error)") }
        }

        let meta3 = try await engine.runtimeMetadata(for: h3)
        XCTAssertTrue(meta3.isResident)
        let status = await engine.memoryStatus()
        XCTAssertEqual(status.evictedDatasetCount, 2)
        XCTAssertEqual(status.residentDatasetCount, 1)
        XCTAssertTrue(status.isOverBudget)
        _ = h2
    }

    func testSchemaAndColumnOrderAccessors() async throws {
        let csv = "id,name,age\n1,Alice,30\n2,Bob,25\n"
        let url = try writeTempCSV(csv)
        let engine = DataEngine()
        let (handle, result) = try await engine.importCSV(url: url, config: makeImportConfig())
        let schema = try await engine.schema(for: handle)
        let order = try await engine.columnOrder(for: handle)
        XCTAssertEqual(schema.count, result.schema.count)
        XCTAssertEqual(order, ["id", "name", "age"])
    }
}
