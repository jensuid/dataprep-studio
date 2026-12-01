// DataPrep Studio — P2 gate round 2 remediation regressions (N-01..N-11).
// Each test asserts the value/state contract, not merely absence of a crash.

import Foundation
import TabularData
import XCTest
@testable import DataEngine
import Domain

final class P2Remediation2Tests: XCTestCase {

    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("P2Remediation2Tests-\(UUID().uuidString)", isDirectory: true)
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

    private func importFixture(_ engine: DataEngine, _ csv: String, config: CSVImportConfig = CSVImportConfig()) async throws -> ResultHandle {
        let url = try writeTempFile(csv)
        return try await engine.importCSV(url: url, config: config).handle
    }

    // MARK: - N-01: emptyStringPolicy round-trip

    func testEmptyStringPolicyRoundTripPreservesNullAndEmpty() async throws {
        let source = try writeTempFile("id,name\n1,NA\n2,\n3,\"NA\"\n")
        let config = CSVImportConfig(emptyStringPolicy: .emptyString)
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: source, config: config)

        let original = try await engine.preview(handle: handle, offset: 0, limit: 10)
        XCTAssertEqual(original.cells[0][1], .null)
        XCTAssertEqual(original.cells[1][1], .emptyString)
        XCTAssertEqual(original.cells[2][1], .value("NA"))

        let destination = try makeTempDir().appendingPathComponent("roundtrip.csv")
        _ = try await engine.exportCSV(handle: handle, to: destination, settings: CSVExportSettings())

        let (roundTripped, _) = try await engine.importCSV(url: destination, config: config)
        let after = try await engine.preview(handle: roundTripped, offset: 0, limit: 10)
        XCTAssertEqual(after.cells, original.cells)
    }

    // MARK: - N-02: custom null representation must not collide

    func testCustomNullRepresentationMustBeARecordedToken() async throws {
        let engine = DataEngine()
        let source = try writeTempFile("id,name\n1,\n2,\"MISSING\"\n")
        let (imported, _) = try await engine.importCSV(url: source, config: CSVImportConfig())

        let destination = try makeTempDir().appendingPathComponent("nulls.csv")
        do {
            _ = try await engine.exportCSV(
                handle: imported,
                to: destination,
                settings: CSVExportSettings(nullRepresentation: "MISSING")
            )
            XCTFail("Expected invalidOperation for an unrecorded null token")
        } catch let error as EngineError {
            guard case .invalidOperation = error else { return XCTFail("Unexpected: \(error)") }
        }
    }

    func testCustomNullRepresentationRoundTripsWhenRecordedAsToken() async throws {
        var tokens = CSVImportConfig().missingValueTokens
        tokens.append("MISSING")
        let config = CSVImportConfig(missingValueTokens: tokens)
        let source = try writeTempFile("id,name\n1,\n2,\"MISSING\"\n")
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: source, config: config)

        let original = try await engine.preview(handle: handle, offset: 0, limit: 10)
        XCTAssertEqual(original.cells[0][1], .null)
        XCTAssertEqual(original.cells[1][1], .value("MISSING"))

        let destination = try makeTempDir().appendingPathComponent("nulls.csv")
        _ = try await engine.exportCSV(
            handle: handle,
            to: destination,
            settings: CSVExportSettings(nullRepresentation: "MISSING")
        )
        let (roundTripped, _) = try await engine.importCSV(url: destination, config: config)
        let after = try await engine.preview(handle: roundTripped, offset: 0, limit: 10)
        XCTAssertEqual(after.cells, original.cells)
    }

    // MARK: - N-03: decimal / thousands separators

    func testDecimalAndThousandsSeparatorsAreHonoredOnExport() async throws {
        let source = try writeTempFile("v\n1.234,5\n8,5\n")
        let config = CSVImportConfig(delimiter: ";", decimalSeparator: ",", thousandsSeparator: ".")
        let engine = DataEngine()
        let (handle, originalResult) = try await engine.importCSV(url: source, config: config)
        XCTAssertEqual(originalResult.schema.first?.type, .decimal)

        let destination = try makeTempDir().appendingPathComponent("locale.csv")
        _ = try await engine.exportCSV(handle: handle, to: destination, settings: CSVExportSettings())
        let exported = try String(contentsOf: destination, encoding: .utf8)
        XCTAssertTrue(exported.contains("1.234,5"), exported)
        XCTAssertTrue(exported.contains("8,5"), exported)

        let (roundTripped, result) = try await engine.importCSV(url: destination, config: config)
        XCTAssertEqual(result.schema.first?.type, .decimal)
        let original = try await engine.preview(handle: handle, offset: 0, limit: 10)
        let after = try await engine.preview(handle: roundTripped, offset: 0, limit: 10)
        XCTAssertEqual(after.rows, original.rows)
    }

    // MARK: - N-04: cancellation must not commit a partial override

    func testCancelledSchemaOverrideLeavesDatasetUntouched() async throws {
        let source = try writeTempFile("v\n1\nabc\n")
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: source, config: CSVImportConfig())

        let beforeSchema = try await engine.schema(for: handle)
        let beforePreview = try await engine.preview(handle: handle, offset: 0, limit: 10)
        let beforeConfig = try await engine.importConfig(for: handle)

        for newType in [ColumnType.integer, .string] {
            let task = Task { () -> ColumnConversionReport in
                while !Task.isCancelled { await Task.yield() }
                let (_, _, report) = try await engine.schemaOverride(
                    handle: handle,
                    columnName: "v",
                    newType: newType
                )
                return report
            }
            task.cancel()
            do {
                _ = try await task.value
                XCTFail("Expected CancellationError for \(newType)")
            } catch is CancellationError {
                // expected
            }

            let afterSchema = try await engine.schema(for: handle)
            let afterPreview = try await engine.preview(handle: handle, offset: 0, limit: 10)
            let afterConfig = try await engine.importConfig(for: handle)
            XCTAssertEqual(afterSchema, beforeSchema)
            XCTAssertEqual(afterPreview, beforePreview)
            XCTAssertEqual(afterConfig, beforeConfig)
        }
    }

    // MARK: - N-05: reload with rejectOperation config + keepOriginal override

    func testReloadSucceedsForRejectConfigWithKeepOriginalOverride() async throws {
        let source = try writeTempFile("v\n1\nabc\n")
        let config = CSVImportConfig(invalidValuePolicy: .rejectOperation)
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: source, config: config)

        _ = try await engine.schemaOverride(
            handle: handle,
            columnName: "v",
            newType: .integer,
            policy: .keepOriginal
        )
        let before = try await engine.preview(handle: handle, offset: 0, limit: 10)
        try await engine.evict(handle: handle)

        let reloaded = try await engine.reload(handle: handle)
        XCTAssertTrue(reloaded.isResident)
        let schema = try await engine.schema(for: handle)
        XCTAssertEqual(schema.first?.type, .string)
        let after = try await engine.preview(handle: handle, offset: 0, limit: 10)
        XCTAssertEqual(after.rows, before.rows)
        XCTAssertEqual(after.rows, [["1"], ["abc"]])
    }

    // MARK: - N-06 / M-05: source fingerprint

    func testReloadRejectsChangedSourceFile() async throws {
        let source = try writeTempFile("v\n1\n2\n")
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: source, config: CSVImportConfig())
        try await engine.evict(handle: handle)

        try "v\n1\n2\n3\n4\n".write(to: source, atomically: true, encoding: .utf8)

        do {
            _ = try await engine.reload(handle: handle)
            XCTFail("Expected sourceChangedOnReload")
        } catch let error as EngineError {
            guard case .sourceChangedOnReload = error else { return XCTFail("Unexpected: \(error)") }
        }
        let metadata = try await engine.runtimeMetadata(for: handle)
        XCTAssertFalse(metadata.isResident)
        XCTAssertEqual(metadata.status, .stale)
    }

    // MARK: - N-07: quoted fields are literal (owner-ratified)

    func testQuotedFieldsAreLiteralAndUnquotedTokensAreNull() async throws {
        let source = try writeTempFile("v\nNA\n\"NA\"\n\"\"\n")
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: source, config: CSVImportConfig())

        let page = try await engine.preview(handle: handle, offset: 0, limit: 10)
        XCTAssertEqual(page.cells[0][0], .null)
        XCTAssertEqual(page.cells[1][0], .value("NA"))
        XCTAssertEqual(page.cells[2][0], .emptyString)
    }

    func testQuotedEmptyOnIntegerOverrideIsInvalidNotSilentlyNull() async throws {
        let source = try writeTempFile("v\n\"\"\n")
        let config = CSVImportConfig(columnTypeOverrides: ["v": .integer])
        let engine = DataEngine()
        let (handle, result) = try await engine.importCSV(url: source, config: config)

        XCTAssertEqual(result.report.conversions.first?.failed, 1)
        let page = try await engine.preview(handle: handle, offset: 0, limit: 10)
        XCTAssertEqual(page.cells[0][0], .invalid(original: ""))
        XCTAssertEqual(page.cells[0][0].displayString, "<invalid>")
    }

    // MARK: - N-08: invalid display exposes original

    func testInvalidCellDisplayStringKeepsOriginal() async throws {
        let source = try writeTempFile("v\nabc\n")
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(
            url: source,
            config: CSVImportConfig(columnTypeOverrides: ["v": .integer])
        )
        let page = try await engine.preview(handle: handle, offset: 0, limit: 10)
        XCTAssertEqual(page.cells[0][0], .invalid(original: "abc"))
        XCTAssertEqual(page.cells[0][0].displayString, "abc")
    }

    // MARK: - N-09: schema order follows column order

    func testReorderUpdatesSchemaOrder() async throws {
        let source = try writeTempFile("a,b,c\n1,2,3\n")
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: source, config: CSVImportConfig())

        let order = try await engine.reorderColumns(handle: handle, from: 2, to: 0)
        let schema = try await engine.schema(for: handle)
        XCTAssertEqual(order, ["c", "a", "b"])
        XCTAssertEqual(schema.map(\.name), ["c", "a", "b"])
    }

    // MARK: - N-10: import preview honors maxPreviewRows

    func testImportPreviewHonorsMaxPreviewRows() async throws {
        var csv = "v\n"
        for index in 0..<20 { csv += "\(index)\n" }
        let source = try writeTempFile(csv)
        let engine = DataEngine(maxPreviewRows: 3)
        let (_, result) = try await engine.importCSV(url: source, config: CSVImportConfig())

        let page = try XCTUnwrap(result.previewPages.first)
        XCTAssertEqual(page.limit, 3)
        XCTAssertEqual(page.rows.count, 3)
        XCTAssertEqual(page.totalRows, 20)
    }
}
