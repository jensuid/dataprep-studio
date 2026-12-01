// DataPrep Studio — P2 gate round 4 remediation regressions (N-21/N-22).
//
// N-22: a default export must inherit the recorded import encoding and quote
// character so a non-default import config (isoLatin1, quote `'`) can be
// re-imported with those same recorded settings.
// N-21: numeric separators that would produce an artifact no valid import
// config can read (newline / delimiter / quote character) must be rejected
// before any output file is created.

import Foundation
import TabularData
import XCTest
@testable import DataEngine
import Domain

final class P2Remediation4Tests: XCTestCase {

    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("P2Remediation4Tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    private func writeTempFile(
        _ content: String,
        name: String = "input.csv",
        encoding: String.Encoding = .utf8
    ) throws -> URL {
        let dir = try makeTempDir()
        let url = dir.appendingPathComponent(name)
        guard let data = content.data(using: encoding, allowLossyConversion: false) else {
            throw NSError(
                domain: "P2Remediation4Tests",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Content not representable in \(encoding)"]
            )
        }
        try data.write(to: url)
        return url
    }

    private func assertInvalidExport(
        _ engine: DataEngine,
        handle: ResultHandle,
        destination: URL,
        settings: CSVExportSettings,
        _ label: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async throws {
        do {
            _ = try await engine.exportCSV(handle: handle, to: destination, settings: settings)
            XCTFail("Expected invalidOperation for \(label)", file: file, line: line)
        } catch let error as EngineError {
            guard case .invalidOperation = error else {
                return XCTFail("Unexpected error for \(label): \(error)", file: file, line: line)
            }
        }
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: destination.path),
            "No output file may exist for \(label)",
            file: file,
            line: line
        )
    }

    // MARK: - N-22: encoding inheritance

    func testExportInheritsRecordedIsoLatin1EncodingForRoundTrip() async throws {
        let source = try writeTempFile("id,name\n1,café\n", encoding: .isoLatin1)
        let config = CSVImportConfig(encoding: .isoLatin1)
        let engine = DataEngine()
        let (handle, originalResult) = try await engine.importCSV(url: source, config: config)

        let recorded = try await engine.importConfig(for: handle)
        XCTAssertEqual(recorded.encoding, .isoLatin1)
        let original = try await engine.preview(handle: handle, offset: 0, limit: 10)
        XCTAssertEqual(original.rows, [["1", "café"]])

        let destination = try makeTempDir().appendingPathComponent("latin1-out.csv")
        _ = try await engine.exportCSV(handle: handle, to: destination, settings: CSVExportSettings())

        let data = try Data(contentsOf: destination)
        XCTAssertTrue(
            data.contains(0xE9),
            "é must be written as a single isoLatin1 byte, got \(data.map { String(format: "%02x", $0) })"
        )
        XCTAssertFalse(
            data.contains(0xC3),
            "Default export must not silently switch to UTF-8 (mojibake source)"
        )
        let text = try XCTUnwrap(String(data: data, encoding: .isoLatin1))
        XCTAssertEqual(text, "id,name\n1,café\n")

        // Re-import with the recorded config: same schema and same values.
        let (roundTripped, result) = try await engine.importCSV(url: destination, config: config)
        XCTAssertEqual(result.schema, originalResult.schema)
        let after = try await engine.preview(handle: roundTripped, offset: 0, limit: 10)
        XCTAssertEqual(after.rows, original.rows)
        XCTAssertEqual(after.cells, original.cells)
        XCTAssertEqual(after.rows[0][1], "café")
    }

    // MARK: - N-22: quote character inheritance

    func testExportInheritsRecordedQuoteCharacterForRoundTrip() async throws {
        let source = try writeTempFile("id,text\n1,'a,b'\n2,'it''s'\n")
        let config = CSVImportConfig(quoteCharacter: "'")
        let engine = DataEngine()
        let (handle, originalResult) = try await engine.importCSV(url: source, config: config)
        let original = try await engine.preview(handle: handle, offset: 0, limit: 10)
        XCTAssertEqual(original.rows, [["1", "a,b"], ["2", "it's"]])

        let destination = try makeTempDir().appendingPathComponent("quote-out.csv")
        _ = try await engine.exportCSV(handle: handle, to: destination, settings: CSVExportSettings())

        let text = try String(contentsOf: destination, encoding: .utf8)
        XCTAssertEqual(text, "id,text\n1,'a,b'\n2,'it''s'\n")
        XCTAssertFalse(text.contains("\"a,b\""), "Export must use the inherited quote, got \(text)")

        let (roundTripped, result) = try await engine.importCSV(url: destination, config: config)
        XCTAssertEqual(result.schema, originalResult.schema)
        let after = try await engine.preview(handle: roundTripped, offset: 0, limit: 10)
        XCTAssertEqual(after.rows, original.rows)
        XCTAssertEqual(after.cells, original.cells)
    }

    // MARK: - Explicit settings win over inheritance

    func testExplicitEncodingQuoteAndDelimiterOverrideInheritedSettings() async throws {
        let source = try writeTempFile("id;text\n1;'café|x'\n", encoding: .isoLatin1)
        let inherited = CSVImportConfig(delimiter: ";", encoding: .isoLatin1, quoteCharacter: "'")
        let engine = DataEngine()
        let (handle, originalResult) = try await engine.importCSV(url: source, config: inherited)
        let original = try await engine.preview(handle: handle, offset: 0, limit: 10)
        XCTAssertEqual(original.rows, [["1", "café|x"]])

        let destination = try makeTempDir().appendingPathComponent("explicit-out.csv")
        _ = try await engine.exportCSV(
            handle: handle,
            to: destination,
            settings: CSVExportSettings(delimiter: "|", encoding: .utf8, quoteCharacter: "\"")
        )

        let data = try Data(contentsOf: destination)
        XCTAssertFalse(data.contains(0xE9), "Explicit UTF-8 must win over inherited isoLatin1")
        let text = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertEqual(text, "id|text\n1|\"café|x\"\n")

        // Re-import with the explicit settings, not the inherited ones.
        let explicit = CSVImportConfig(delimiter: "|", encoding: .utf8, quoteCharacter: "\"")
        let (roundTripped, result) = try await engine.importCSV(url: destination, config: explicit)
        XCTAssertEqual(result.schema, originalResult.schema)
        let after = try await engine.preview(handle: roundTripped, offset: 0, limit: 10)
        XCTAssertEqual(after.rows, original.rows)
    }

    // MARK: - N-21: numeric separators must be round-trippable

    func testExportRejectsUnroundTrippableNumericSeparators() async throws {
        let source = try writeTempFile("id,v\n1,1234\n")
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: source, config: CSVImportConfig())
        let dir = try makeTempDir()

        // Default delimiter `,` and default quote `"` in this dataset.
        let cases: [(String, CSVExportSettings)] = [
            ("newline decimal", CSVExportSettings(decimalSeparator: "\n")),
            ("newline thousands", CSVExportSettings(thousandsSeparator: "\n")),
            ("delimiter decimal", CSVExportSettings(decimalSeparator: ",")),
            ("delimiter thousands", CSVExportSettings(thousandsSeparator: ",")),
            ("quote decimal", CSVExportSettings(decimalSeparator: "\"")),
            ("quote thousands", CSVExportSettings(thousandsSeparator: "\""))
        ]
        for (index, item) in cases.enumerated() {
            let destination = dir.appendingPathComponent("bad-separator-\(index).csv")
            try await assertInvalidExport(
                engine,
                handle: handle,
                destination: destination,
                settings: item.1,
                item.0
            )
        }
    }

    func testInheritedQuoteCharacterConflictsWithNumericSeparator() async throws {
        let source = try writeTempFile("id,v\n1,'a,b'\n")
        let config = CSVImportConfig(quoteCharacter: "'")
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: source, config: config)
        let dir = try makeTempDir()

        try await assertInvalidExport(
            engine,
            handle: handle,
            destination: dir.appendingPathComponent("bad-decimal.csv"),
            settings: CSVExportSettings(decimalSeparator: "'"),
            "inherited quote as decimal separator"
        )
        try await assertInvalidExport(
            engine,
            handle: handle,
            destination: dir.appendingPathComponent("bad-thousands.csv"),
            settings: CSVExportSettings(thousandsSeparator: "'"),
            "inherited quote as thousands separator"
        )
    }

    // MARK: - Null representation stays consistent with quote/delimiter

    func testNullRepresentationIsValidatedAgainstEffectiveQuoteCharacter() async throws {
        var tokens = CSVImportConfig().missingValueTokens
        tokens.append("MISS'ING")
        tokens.append("MISS\"ING")
        let config = CSVImportConfig(quoteCharacter: "'", missingValueTokens: tokens)
        // The token itself contains a double quote, which is literal when the
        // quote character is `'`; only the effective quote must be rejected.
        let source = try writeTempFile("id,name\n1,MISS\"ING\n")
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: source, config: config)
        let original = try await engine.preview(handle: handle, offset: 0, limit: 10)
        XCTAssertEqual(original.cells[0][1], .null)

        let dir = try makeTempDir()
        try await assertInvalidExport(
            engine,
            handle: handle,
            destination: dir.appendingPathComponent("bad-null.csv"),
            settings: CSVExportSettings(nullRepresentation: "MISS'ING"),
            "null token containing the effective quote character"
        )

        let good = dir.appendingPathComponent("good-null.csv")
        _ = try await engine.exportCSV(
            handle: handle,
            to: good,
            settings: CSVExportSettings(nullRepresentation: "MISS\"ING")
        )
        let text = try String(contentsOf: good, encoding: .utf8)
        XCTAssertEqual(text, "id,name\n1,MISS\"ING\n")

        let (roundTripped, _) = try await engine.importCSV(url: good, config: config)
        let after = try await engine.preview(handle: roundTripped, offset: 0, limit: 10)
        XCTAssertEqual(after.cells, original.cells)
        XCTAssertEqual(after.cells[0][1], .null)
    }

    // MARK: - Quote character validation

    func testExportRejectsInvalidQuoteCharacters() async throws {
        let source = try writeTempFile("id;v\n1;'a;b'\n")
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(
            url: source,
            config: CSVImportConfig(delimiter: ";", quoteCharacter: "'")
        )
        let dir = try makeTempDir()

        try await assertInvalidExport(
            engine,
            handle: handle,
            destination: dir.appendingPathComponent("newline-quote.csv"),
            settings: CSVExportSettings(quoteCharacter: "\n"),
            "newline quote character"
        )
        try await assertInvalidExport(
            engine,
            handle: handle,
            destination: dir.appendingPathComponent("delimiter-quote.csv"),
            settings: CSVExportSettings(quoteCharacter: ";"),
            "quote character equal to the inherited delimiter"
        )
        try await assertInvalidExport(
            engine,
            handle: handle,
            destination: dir.appendingPathComponent("comma-quote.csv"),
            settings: CSVExportSettings(delimiter: ",", quoteCharacter: ","),
            "quote character equal to an explicit delimiter"
        )
    }

    // MARK: - Existing behavior: export never touches the source file

    func testExportLeavesSourceBytesUntouched() async throws {
        let source = try writeTempFile("id,name\n1,café\n", encoding: .isoLatin1)
        let config = CSVImportConfig(encoding: .isoLatin1)
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: source, config: config)
        let before = try Data(contentsOf: source)

        let destination = try makeTempDir().appendingPathComponent("out.csv")
        _ = try await engine.exportCSV(handle: handle, to: destination, settings: CSVExportSettings())

        XCTAssertEqual(try Data(contentsOf: source), before)
        let stillReadable = try String(contentsOf: source, encoding: .isoLatin1)
        XCTAssertEqual(stillReadable, "id,name\n1,café\n")
    }
}
