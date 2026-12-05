// DataPrep Studio — P5-008 JSON import/export contract tests.
// Spec references: DPS-SSD-001 §4.2 (import), §4.8 (export), §8.1 (persistence
// vocabulary); owner DEC-BRIEF-22.
//
// Covers: array-of-objects contract, explicit JSON-kind inference, nested value
// policy (`json.nestedValue`), null vs empty string, ISO dates, mixed types,
// Int64 overflow preservation, malformed policy (fail/skip/quarantine), bounded
// preview, export native types + column order, source safety/overwrite, JSON
// reload replay, and CSV↔JSON export parity.

import Foundation
import CoreFoundation
import TabularData
import XCTest
@testable import DataEngine
import Domain

final class JSONContractTests: XCTestCase {

    // MARK: - Helpers

    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("JSONContractTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    private func write(_ text: String, name: String = "input.json", in dir: URL? = nil) throws -> URL {
        let directory = try dir ?? makeTempDir()
        let url = directory.appendingPathComponent(name)
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private func makeEngine() -> DataEngine {
        DataEngine(memoryBudgetBytes: 0, maxPreviewRows: 100)
    }

    private func schemaType(_ schema: [ColumnSpec], _ column: String) -> ColumnType? {
        schema.first(where: { $0.name == column })?.type
    }

    private func cell(_ page: PreviewPage, row: Int, column: String) -> PreviewCell? {
        guard let index = page.columns.firstIndex(of: column) else { return nil }
        return page.cells[row][index]
    }

    private func preview(_ engine: DataEngine, _ handle: ResultHandle) async throws -> PreviewPage {
        try await engine.preview(handle: handle, offset: 0, limit: 100)
    }

    // MARK: - Import contract

    func testJSONArrayOfObjectsInfersTypesAndPreservesNullAndEmpty() async throws {
        let url = try write("""
        [
          {"id":1,"name":"Alice","active":true,"score":1.5,"note":"","meta":{"b":2,"a":1},"tags":[1,2],"when":"2024-01-02"},
          {"id":2,"name":"Bob","active":false,"score":2.25,"note":null,"meta":{"b":3,"a":0},"tags":[],"when":"2024-01-03"},
          {"id":3,"name":"Cara","active":true,"note":"hi","meta":{"b":4,"a":2},"tags":[3],"when":"2024-01-04"}
        ]
        """)
        let engine = makeEngine()
        let imported = try await engine.importJSON(url: url, config: CSVImportConfig())
        let result = imported.result

        // Union of keys in source order: the scanner preserves the order the
        // file actually has, so JSON export → import keeps column order.
        XCTAssertEqual(result.schema.map(\.name),
                       ["id", "name", "active", "score", "note", "meta", "tags", "when"])
        XCTAssertEqual(schemaType(result.schema, "active"), .boolean)
        XCTAssertEqual(schemaType(result.schema, "id"), .integer)
        XCTAssertEqual(schemaType(result.schema, "score"), .decimal)
        XCTAssertEqual(schemaType(result.schema, "note"), .string)
        XCTAssertEqual(schemaType(result.schema, "meta"), .string)
        XCTAssertEqual(schemaType(result.schema, "tags"), .string)
        XCTAssertEqual(schemaType(result.schema, "when"), .date)

        // Nested objects/arrays are compact JSON strings (deterministic sorted
        // keys), never flattened into columns.
        let page = try await preview(engine, result.handle)
        XCTAssertEqual(cell(page, row: 0, column: "meta"), .value("{\"a\":1,\"b\":2}"))
        XCTAssertEqual(cell(page, row: 1, column: "tags"), .value("[]"))
        XCTAssertEqual(cell(page, row: 0, column: "tags"), .value("[1,2]"))

        // `""` and null stay distinct all the way through preview.
        XCTAssertEqual(cell(page, row: 0, column: "note"), .emptyString)
        XCTAssertEqual(cell(page, row: 1, column: "note"), .null)
        XCTAssertEqual(cell(page, row: 2, column: "note"), .value("hi"))
        // Missing key is null, not an error.
        XCTAssertEqual(cell(page, row: 2, column: "score"), .null)

        // Nested warnings are explicit and per column.
        let metadata = try await engine.runtimeMetadata(for: result.handle)
        let codes = metadata.diagnostics.map(\.code)
        XCTAssertEqual(codes.filter { $0 == "json.nestedValue" }.count, 2)
        XCTAssertEqual(Set(metadata.diagnostics.compactMap(\.column)), ["meta", "tags"])
        XCTAssertEqual(result.report.rowsImported, 3)
        XCTAssertEqual(result.report.rowsRead, 3)
        XCTAssertEqual(result.report.rowsAccountedFor, result.report.rowsRead)
        XCTAssertEqual(result.settings.format, .json)
    }

    func testJSONRespectsExplicitStringTypeAndDoesNotGuessNumbers() async throws {
        let url = try write("""
        [{"code":"00123","amount":1,"label":"2024-01-02"},{"code":"00456","amount":2.5,"label":"2024-01-03"}]
        """)
        let engine = makeEngine()
        let imported = try await engine.importJSON(url: url, config: CSVImportConfig())
        XCTAssertEqual(schemaType(imported.result.schema, "code"), .string)
        XCTAssertEqual(schemaType(imported.result.schema, "amount"), .decimal)
        XCTAssertEqual(schemaType(imported.result.schema, "label"), .date)
        let page = try await preview(engine, imported.result.handle)
        XCTAssertEqual(cell(page, row: 0, column: "code"), .value("00123"))
    }

    func testJSONMixedTypesAndLargeIntegersStayStrings() async throws {
        let url = try write("""
        [
          {"mixed":1,"big":12345678901234567890},
          {"mixed":"two","big":1}
        ]
        """)
        let engine = makeEngine()
        let imported = try await engine.importJSON(url: url, config: CSVImportConfig())
        XCTAssertEqual(schemaType(imported.result.schema, "mixed"), .string)
        XCTAssertEqual(schemaType(imported.result.schema, "big"), .string)

        let page = try await preview(engine, imported.result.handle)
        XCTAssertEqual(cell(page, row: 0, column: "mixed"), .value("1"))
        XCTAssertEqual(cell(page, row: 1, column: "mixed"), .value("two"))
        // Exact digits, never a wrapped/rounded Int64.
        XCTAssertEqual(cell(page, row: 0, column: "big"), .value("12345678901234567890"))
        XCTAssertEqual(cell(page, row: 1, column: "big"), .value("1"))

        let metadata = try await engine.runtimeMetadata(for: imported.result.handle)
        let codes = Set(metadata.diagnostics.map(\.code))
        XCTAssertTrue(codes.contains("json.mixedTypes"))
        XCTAssertTrue(codes.contains("json.numberOutOfRange"))
        XCTAssertTrue(codes.contains("json.nestedValue") == false)
    }

    func testJSONNumberOutOfRangeReportsAffectedValueCount() async throws {
        // DEC-BRIEF-25 (ratified 2026-12-05): the out-of-range issue carries
        // the count of affected values over **loaded** rows.
        let url = try write("""
        [
          {"event_ref": 9223372036854775808, "label": "web"},
          {"event_ref": 9223372036854775809, "label": 12},
          {"event_ref": 9223372036854775810, "label": true},
          {"event_ref": 9223372036854775811, "label": "store"}
        ]
        """)
        let engine = makeEngine()
        let imported = try await engine.importJSON(url: url, config: CSVImportConfig())
        let issues = imported.result.report.issues
        let outOfRange = issues.first { $0.kind == .numberOutOfRange }
        XCTAssertEqual(outOfRange?.column, "event_ref")
        XCTAssertEqual(outOfRange?.affectedValues, 4)
        // Only the out-of-range issue is counted today; other kinds stay nil
        // ("not counted", never 0).
        XCTAssertNil(issues.first { $0.kind == .mixedTypes }?.affectedValues)
        let nested = issues.first { $0.kind == .nestedValue }
        XCTAssertNil(nested)

        // Preview limit: rows above the limit are omitted before the scan, so
        // the count covers the loaded rows only (owner decision Q2).
        var previewConfig = CSVImportConfig()
        previewConfig.previewRowLimit = 2
        let previewed = try await engine.importJSON(url: url, config: previewConfig)
        XCTAssertEqual(previewed.result.report.rowsImported, 2)
        let previewIssue = previewed.result.report.issues.first { $0.kind == .numberOutOfRange }
        XCTAssertEqual(previewIssue?.affectedValues, 2)
    }

    func testImportIssueCountIsAdditiveAndCSVIssuesStayUncounted() async throws {
        // Legacy payload without the key decodes with affectedValues == nil.
        let legacy = Data("{\"kind\":\"numberOutOfRange\",\"line\":1,\"column\":\"a\",\"message\":\"m\"}".utf8)
        let decoded = try JSONDecoder().decode(ImportIssue.self, from: legacy)
        XCTAssertNil(decoded.affectedValues)

        // CSV issues never carry a count (the counter is JSON-scoped).
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("JSONContract-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let csv = dir.appendingPathComponent("orders.csv")
        try "order_id,total\n1,10.50\nbroken,row,extra\n".write(to: csv, atomically: true, encoding: .utf8)
        var config = CSVImportConfig()
        config.malformedRowPolicy = .skip
        let engine = makeEngine()
        let imported = try await engine.importCSV(url: csv, config: config)
        let csvIssues = imported.result.report.issues
        XCTAssertFalse(csvIssues.isEmpty)
        XCTAssertTrue(csvIssues.allSatisfy { $0.affectedValues == nil })
    }

    func testJSONMalformedDocumentAndRowPolicies() async throws {
        let engine = makeEngine()

        // Invalid JSON text.
        let invalid = try write("{not json", name: "invalid.json")
        do {
            _ = try await engine.importJSON(url: invalid, config: CSVImportConfig())
            XCTFail("expected invalidJSON")
        } catch let error as ImportError {
            guard case .invalidJSON = error else {
                return XCTFail("expected invalidJSON, got \(error)")
            }
        }

        // Top-level object / JSON Lines is rejected.
        let object = try write("{\"a\":1}", name: "object.json")
        do {
            _ = try await engine.importJSON(url: object, config: CSVImportConfig())
            XCTFail("expected jsonTopLevelNotArray")
        } catch let error as ImportError {
            XCTAssertEqual(error, .jsonTopLevelNotArray)
        }

        // Empty array and keyless rows have no schema.
        for (name, text) in [("empty.json", "[]"), ("objects.json", "[{},{}]")] {
            let url = try write(text, name: name)
            do {
                _ = try await engine.importJSON(url: url, config: CSVImportConfig())
                XCTFail("expected emptyFile for \(name)")
            } catch let error as ImportError {
                XCTAssertEqual(error, .emptyFile)
            }
        }

        // Non-object elements follow the shared malformed policy.
        let mixed = try write("""
        [{"a":1}, 2, ["x"], {"a":3}]
        """, name: "mixed.json")

        do {
            _ = try await engine.importJSON(url: mixed, config: CSVImportConfig(malformedRowPolicy: .fail))
            XCTFail("expected jsonRowNotObject")
        } catch let error as ImportError {
            XCTAssertEqual(error, .jsonRowNotObject(index: 2))
        }

        let skipped = try await engine.importJSON(
            url: mixed,
            config: CSVImportConfig(malformedRowPolicy: .skip)
        )
        XCTAssertEqual(skipped.result.report.rowsRead, 4)
        XCTAssertEqual(skipped.result.report.rowsImported, 2)
        XCTAssertEqual(skipped.result.report.rowsSkipped, 2)
        XCTAssertEqual(skipped.result.report.rowsAccountedFor, 4)
        XCTAssertEqual(skipped.result.report.issues.map(\.line), [2, 3])

        let quarantined = try await engine.importJSON(
            url: mixed,
            config: CSVImportConfig(malformedRowPolicy: .quarantine)
        )
        XCTAssertEqual(quarantined.result.report.rowsQuarantined, 2)
        XCTAssertEqual(quarantined.result.report.rowsImported, 2)
        XCTAssertEqual(quarantined.result.report.issues.first?.rawLine, "2")

        // Preview limit is bounded and accounted for.
        let many = try write("""
        [{"a":1},{"a":2},{"a":3},{"a":4},{"a":5}]
        """, name: "many.json")
        let bounded = try await engine.importJSON(
            url: many,
            config: CSVImportConfig(previewRowLimit: 2)
        )
        XCTAssertEqual(bounded.result.report.rowsImported, 2)
        XCTAssertEqual(bounded.result.report.rowsOmitted, 3)
        XCTAssertTrue(bounded.result.report.isPartial)
        XCTAssertEqual(bounded.result.report.rowsAccountedFor, 5)
    }

    func testJSONNumericExponentsStayDecimal() async throws {
        let url = try write("""
        [{"big":1e20,"small":1e-7,"plain":8.0}]
        """)
        let engine = makeEngine()
        let imported = try await engine.importJSON(url: url, config: CSVImportConfig())
        for column in ["big", "small", "plain"] {
            XCTAssertEqual(schemaType(imported.result.schema, column), .decimal)
        }
        XCTAssertTrue(imported.result.report.conversions.isEmpty)

        let dataset = try await engine.dataset(handle: imported.result.handle)
        XCTAssertEqual(dataset.frame["big", Double.self][0], 1e20)
        XCTAssertEqual(dataset.frame["small", Double.self][0], 1e-7)
        XCTAssertEqual(dataset.frame["plain", Double.self][0], 8.0)
    }

    func testJSONEmptyAndCollidingKeysGetUniqueColumns() async throws {
        let url = try write("""
        [{"":1,"column1":2}]
        """)
        let engine = makeEngine()
        let imported = try await engine.importJSON(url: url, config: CSVImportConfig())
        XCTAssertEqual(imported.result.schema.map(\.name), ["column1", "column1_2"])
        let page = try await preview(engine, imported.result.handle)
        XCTAssertEqual(cell(page, row: 0, column: "column1"), .value("1"))
        XCTAssertEqual(cell(page, row: 0, column: "column1_2"), .value("2"))
    }

    // MARK: - Export contract

    func testJSONExportUsesNativeTypesAndColumnOrder() async throws {
        let dir = try makeTempDir()
        let source = try write("""
        [
          {"id":1,"name":"Alice","active":true,"score":1.5,"empty":"","missing":null,
           "when":"2024-01-02","at":"2024-01-02T10:30:00Z","meta":{"b":2,"a":1}},
          {"id":2,"name":"Bob","active":false,"score":2.25,"empty":"","missing":null,
           "when":"2024-01-03","at":"2024-01-03T11:00:00Z","meta":{"b":3,"a":0}}
        ]
        """, name: "in.json", in: dir)
        let engine = makeEngine()
        let imported = try await engine.importJSON(url: source, config: CSVImportConfig())
        let destination = dir.appendingPathComponent("out.json")
        let artifact = try await engine.exportJSON(
            handle: imported.result.handle,
            to: destination,
            settings: JSONExportSettings()
        )
        XCTAssertEqual(artifact.rowCount, 2)
        XCTAssertEqual(artifact.columnCount, imported.result.schema.count)

        let text = try String(contentsOf: destination, encoding: .utf8)
        XCTAssertTrue(text.hasSuffix("]\n"))
        // Column order is the dataset order (source order, not alphabetical).
        let idRange = try XCTUnwrap(text.range(of: "\"id\":")?.lowerBound)
        let nameRange = try XCTUnwrap(text.range(of: "\"name\":")?.lowerBound)
        let whenRange = try XCTUnwrap(text.range(of: "\"when\":")?.lowerBound)
        let atRange = try XCTUnwrap(text.range(of: "\"at\":")?.lowerBound)
        let metaRange = try XCTUnwrap(text.range(of: "\"meta\":")?.lowerBound)
        XCTAssertLessThan(idRange, nameRange)
        XCTAssertLessThan(nameRange, whenRange)
        XCTAssertLessThan(whenRange, atRange)
        XCTAssertLessThan(atRange, metaRange)

        let root = try XCTUnwrap(
            JSONSerialization.jsonObject(with: Data(text.utf8)) as? [[String: Any]]
        )
        XCTAssertEqual(root.count, 2)
        let first = root[0]
        XCTAssertEqual(first["empty"] as? String, "")
        XCTAssertTrue(first["missing"] is NSNull)
        XCTAssertEqual(first["active"] as? Bool, true)
        XCTAssertEqual(first["when"] as? String, "2024-01-02")
        XCTAssertEqual(first["at"] as? String, "2024-01-02T10:30:00Z")
        XCTAssertEqual(first["name"] as? String, "Alice")
        XCTAssertEqual(first["meta"] as? String, "{\"a\":1,\"b\":2}")

        let id = try XCTUnwrap(first["id"] as? NSNumber)
        XCTAssertFalse(CFNumberIsFloatType(id), "integer must be a JSON integer")
        let score = try XCTUnwrap(first["score"] as? NSNumber)
        XCTAssertTrue(CFNumberIsFloatType(score), "decimal must be a JSON number")

        // Round-trip: re-import the exported document and compare schema + cells.
        let reimported = try await engine.importJSON(url: destination, config: CSVImportConfig())
        XCTAssertEqual(reimported.result.schema.map(\.name), imported.result.schema.map(\.name))
        XCTAssertEqual(reimported.result.schema.map(\.type), imported.result.schema.map(\.type))
        let before = try await preview(engine, imported.result.handle)
        let after = try await preview(engine, reimported.result.handle)
        XCTAssertEqual(before.cells, after.cells)
    }

    func testJSONExportEmptyDatasetIsValidJSON() async throws {
        let dir = try makeTempDir()
        let engine = makeEngine()
        let handle = await engine.storeDataset(frame: DataFrame(), schema: [])
        let destination = dir.appendingPathComponent("empty.json")
        _ = try await engine.exportJSON(
            handle: handle,
            to: destination,
            settings: JSONExportSettings()
        )
        let data = try Data(contentsOf: destination)
        let root = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [Any]
        )
        XCTAssertTrue(root.isEmpty)
    }

    func testJSONExportDestinationSafety() async throws {
        let dir = try makeTempDir()
        let source = try write("[{\"a\":1}]", name: "source.json", in: dir)
        let engine = makeEngine()
        let imported = try await engine.importJSON(url: source, config: CSVImportConfig())

        // Never overwrite the source file.
        do {
            _ = try await engine.exportJSON(
                handle: imported.result.handle,
                to: source,
                settings: JSONExportSettings(overwritePolicy: .overwrite)
            )
            XCTFail("expected exportWouldOverwriteSource")
        } catch let error as EngineError {
            guard case .exportWouldOverwriteSource = error else {
                return XCTFail("expected exportWouldOverwriteSource, got \(error)")
            }
        }

        // Existing destination requires explicit overwrite.
        let existing = dir.appendingPathComponent("existing.json")
        try "[{\"old\":true}]".write(to: existing, atomically: true, encoding: .utf8)
        do {
            _ = try await engine.exportJSON(
                handle: imported.result.handle,
                to: existing,
                settings: JSONExportSettings()
            )
            XCTFail("expected exportDestinationExists")
        } catch let error as EngineError {
            guard case .exportDestinationExists = error else {
                return XCTFail("expected exportDestinationExists, got \(error)")
            }
        }
        _ = try await engine.exportJSON(
            handle: imported.result.handle,
            to: existing,
            settings: JSONExportSettings(overwritePolicy: .overwrite)
        )

        // Directories are rejected.
        let folder = dir.appendingPathComponent("folder", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            _ = try await engine.exportJSON(
                handle: imported.result.handle,
                to: folder,
                settings: JSONExportSettings()
            )
            XCTFail("expected directory rejection")
        } catch let error as EngineError {
            if case .invalidOperation = error { } else {
                XCTFail("expected invalidOperation, got \(error)")
            }
        }
    }

    // MARK: - Parity + replay

    func testCSVAndJSONExportsAgreeAfterReimport() async throws {
        let dir = try makeTempDir()
        let csv = dir.appendingPathComponent("orders.csv")
        try """
        id,name,amount,active,note
        1,Alice,10.50,true,
        2,Bob,20.00,false,""
        3,Cara,30.25,,
        """.write(to: csv, atomically: true, encoding: .utf8)

        let engine = makeEngine()
        let config = CSVImportConfig()
        let imported = try await engine.importCSV(url: csv, config: config)

        let csvOut = dir.appendingPathComponent("out.csv")
        let jsonOut = dir.appendingPathComponent("out.json")
        _ = try await engine.exportCSV(handle: imported.result.handle, to: csvOut,
                                       settings: CSVExportSettings())
        _ = try await engine.exportJSON(handle: imported.result.handle, to: jsonOut,
                                        settings: JSONExportSettings())

        let fromCSV = try await engine.importCSV(url: csvOut, config: config)
        let fromJSON = try await engine.importJSON(url: jsonOut, config: config)

        XCTAssertEqual(fromCSV.result.schema.map(\.name), fromJSON.result.schema.map(\.name))
        XCTAssertEqual(fromCSV.result.schema.map(\.type), fromJSON.result.schema.map(\.type))
        XCTAssertEqual(fromCSV.result.rowCount, fromJSON.result.rowCount)

        let csvPage = try await preview(engine, fromCSV.result.handle)
        let jsonPage = try await preview(engine, fromJSON.result.handle)
        XCTAssertEqual(csvPage.columns, jsonPage.columns)
        XCTAssertEqual(csvPage.cells, jsonPage.cells)
    }

    func testJSONImportSettingsAreRecordedAndReplayedOnReload() async throws {
        let dir = try makeTempDir()
        let source = try write("""
        [{"id":1,"meta":{"b":2,"a":1},"note":""},{"id":2,"meta":{"b":3,"a":0},"note":null}]
        """, name: "replay.json", in: dir)
        let engine = makeEngine()
        let imported = try await engine.importJSON(url: source, config: CSVImportConfig())

        let recorded = try await engine.importConfig(for: imported.result.handle)
        XCTAssertEqual(recorded.format, .json)
        XCTAssertEqual(recorded.nestedValuePolicy, .compactJSONString)

        let before = try await preview(engine, imported.result.handle)
        try await engine.evict(handle: imported.result.handle)
        let metadata = try await engine.reload(handle: imported.result.handle)
        XCTAssertTrue(metadata.isResident)
        let after = try await preview(engine, imported.result.handle)
        XCTAssertEqual(before.cells, after.cells)
        XCTAssertEqual(after.columns, ["id", "meta", "note"])

        // Preflight dispatches to the JSON sniffer instead of the CSV one.
        let preflight = try await engine.preflightImport(url: source, config: configJSON())
        XCTAssertGreaterThanOrEqual(preflight.estimatedRows, 1)
        XCTAssertGreaterThanOrEqual(preflight.estimatedColumnCount, 1)
    }

    private func configJSON() -> CSVImportConfig {
        CSVImportConfig(format: .json)
    }

    func testJSONLargeFilePreflightMeasuresRowLength() async throws {
        // TASK-P6-004 (DEC-BRIEF-27 R4) replaced the fixed “fileSize/128”
        // heuristic with a real prefix scan. This file has 120,000 one-key
        // objects of ~11.5 B each: the estimate must now be close to the real
        // row count instead of the old ~10k (an order of magnitude under).
        let items = (1...120_000).map { "{\"id\":\($0)}" }.joined(separator: ",")
        let text = "[" + items + "]"
        XCTAssertGreaterThan(text.utf8.count, 1_048_576)
        let url = try write(text, name: "large.json")
        let engine = makeEngine()
        let preflight = try await engine.preflightImport(
            url: url,
            config: CSVImportConfig(format: .json)
        )
        XCTAssertEqual(preflight.estimatedColumnCount, 1)
        XCTAssertEqual(Double(preflight.estimatedRows), 120_000, accuracy: 12_000)
        XCTAssertGreaterThanOrEqual(preflight.estimatedResidentBytes, preflight.fileSizeBytes * 8)
    }

    func testImportCSVRejectsJSONFormat() async throws {
        let url = try write("[{\"a\":1}]")
        let engine = makeEngine()
        do {
            _ = try await engine.importCSV(url: url, config: CSVImportConfig(format: .json))
            XCTFail("expected invalidConfiguration")
        } catch let error as ImportError {
            if case .invalidConfiguration = error { } else {
                XCTFail("expected invalidConfiguration, got \(error)")
            }
        }
    }
}
