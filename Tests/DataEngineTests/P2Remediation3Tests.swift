// DataPrep Studio — P2 gate round 3 remediation regressions (N-12..N-18).

import Foundation
import TabularData
import XCTest
@testable import DataEngine
import Domain

final class P2Remediation3Tests: XCTestCase {

    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("P2Remediation3Tests-\(UUID().uuidString)", isDirectory: true)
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

    // MARK: - N-12: exponent magnitude decimals round-trip

    func testExponentMagntitudeDecimalsRoundTrip() async throws {
        let csv = "v\n0.00001\n10000000000000000.0\n100000000000000000.0\n-0.00002\n"
        let source = try writeTempFile(csv)
        let engine = DataEngine()
        let (handle, originalResult) = try await engine.importCSV(url: source, config: CSVImportConfig())
        XCTAssertEqual(originalResult.schema.first?.type, .decimal)

        let destination = try makeTempDir().appendingPathComponent("exponents.csv")
        _ = try await engine.exportCSV(handle: handle, to: destination, settings: CSVExportSettings())
        let exported = try String(contentsOf: destination, encoding: .utf8)
        XCTAssertFalse(exported.lowercased().contains("e-"), exported)
        XCTAssertFalse(exported.lowercased().contains("e+"), exported)
        XCTAssertTrue(exported.contains("0.00001"), exported)
        XCTAssertTrue(exported.contains("100000000000000000.0"), exported)

        let (roundTripped, result) = try await engine.importCSV(url: destination, config: CSVImportConfig())
        XCTAssertEqual(result.schema.first?.type, .decimal)
        let original = try await engine.preview(handle: handle, offset: 0, limit: 10)
        let after = try await engine.preview(handle: roundTripped, offset: 0, limit: 10)
        XCTAssertEqual(after.rows, original.rows)
    }

    func testExponentMagntitudeDecimalsRoundTripWithLocaleSeparators() async throws {
        let csv = "v\n0,00001\n10000000000000000,0\n-0,00002\n"
        let source = try writeTempFile(csv)
        let config = CSVImportConfig(delimiter: ";", decimalSeparator: ",", thousandsSeparator: ".")
        let engine = DataEngine()
        let (handle, originalResult) = try await engine.importCSV(url: source, config: config)
        XCTAssertEqual(originalResult.schema.first?.type, .decimal)

        let destination = try makeTempDir().appendingPathComponent("exponents-locale.csv")
        _ = try await engine.exportCSV(handle: handle, to: destination, settings: CSVExportSettings())
        let exported = try String(contentsOf: destination, encoding: .utf8)
        XCTAssertFalse(exported.lowercased().contains("e-"), exported)
        XCTAssertFalse(exported.lowercased().contains("e+"), exported)
        XCTAssertTrue(exported.contains("0,00001"), exported)

        let (roundTripped, result) = try await engine.importCSV(url: destination, config: config)
        XCTAssertEqual(result.schema.first?.type, .decimal)
        let original = try await engine.preview(handle: handle, offset: 0, limit: 10)
        let after = try await engine.preview(handle: roundTripped, offset: 0, limit: 10)
        XCTAssertEqual(after.rows, original.rows)
    }

    // MARK: - N-13: missing source is distinct from changed source

    func testMissingSourceIsReportedSeparately() async throws {
        let source = try writeTempFile("v\n1\n2\n")
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: source, config: CSVImportConfig())
        try await engine.evict(handle: handle)
        try FileManager.default.removeItem(at: source)

        do {
            _ = try await engine.reload(handle: handle)
            XCTFail("Expected sourceMissingOnReload")
        } catch let error as EngineError {
            guard case .sourceMissingOnReload = error else { return XCTFail("Unexpected: \(error)") }
        }
        let metadata = try await engine.runtimeMetadata(for: handle)
        XCTAssertFalse(metadata.isResident)
        XCTAssertEqual(metadata.status, .stale)
    }

    // MARK: - N-14: invalid empty has a distinguishable display

    func testInvalidEmptyCellDisplayIsSentinel() async throws {
        let source = try writeTempFile("v\n\"\"\n")
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(
            url: source,
            config: CSVImportConfig(columnTypeOverrides: ["v": .integer])
        )
        let page = try await engine.preview(handle: handle, offset: 0, limit: 10)
        XCTAssertEqual(page.cells[0][0], .invalid(original: ""))
        XCTAssertEqual(page.cells[0][0].invalidOriginal, "")
        XCTAssertEqual(page.rows[0][0], "<invalid>")

        let nullSource = try writeTempFile("v\n\n")
        let (nullHandle, _) = try await engine.importCSV(url: nullSource, config: CSVImportConfig())
        let nullPage = try await engine.preview(handle: nullHandle, offset: 0, limit: 10)
        XCTAssertEqual(nullPage.rows[0][0], "")
        XCTAssertNotEqual(nullPage.rows[0][0], page.rows[0][0])
    }

    // MARK: - N-17: conflicting export separators are rejected

    func testConflictingExportSeparatorsAreRejected() async throws {
        let source = try writeTempFile("v\n1.234,5\n")
        let config = CSVImportConfig(delimiter: ";", decimalSeparator: ",", thousandsSeparator: ".")
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: source, config: config)
        let destination = try makeTempDir().appendingPathComponent("bad-separators.csv")

        do {
            _ = try await engine.exportCSV(
                handle: handle,
                to: destination,
                settings: CSVExportSettings(decimalSeparator: ".", thousandsSeparator: ".")
            )
            XCTFail("Expected invalidOperation")
        } catch let error as EngineError {
            guard case .invalidOperation = error else { return XCTFail("Unexpected: \(error)") }
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path))
    }

    // MARK: - N-18: export inherits the import delimiter by default

    func testExportInheritsImportDelimiterByDefault() async throws {
        let source = try writeTempFile("id;name\n1;\"a;b\"\n")
        let config = CSVImportConfig(delimiter: ";")
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: source, config: config)
        let original = try await engine.preview(handle: handle, offset: 0, limit: 10)

        let destination = try makeTempDir().appendingPathComponent("semicolon.csv")
        _ = try await engine.exportCSV(handle: handle, to: destination, settings: CSVExportSettings())
        let exported = try String(contentsOf: destination, encoding: .utf8)
        XCTAssertTrue(exported.contains("id;name"), exported)
        XCTAssertTrue(exported.contains("\"a;b\""), exported)

        let (roundTripped, _) = try await engine.importCSV(url: destination, config: config)
        let after = try await engine.preview(handle: roundTripped, offset: 0, limit: 10)
        XCTAssertEqual(after.rows, original.rows)
    }
}
