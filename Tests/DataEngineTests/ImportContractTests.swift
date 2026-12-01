// DataPrep Studio — P2-001 import-contract tests (spec §4.2, §4.4).
// Covers: replayable settings, quote/escape/multiline parsing, malformed-row
// policies, bounded reports, full-row inference, separators, dates, empty-string
// policy, type overrides, and preservation of original source values.

import Foundation
import TabularData
import XCTest
@testable import DataEngine
import Domain

final class ImportContractTests: XCTestCase {

    // MARK: - Helpers

    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ImportContractTests-\(UUID().uuidString)", isDirectory: true)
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

    private func typedValue<T>(_ frame: DataFrame, _ column: String, _ row: Int, as type: T.Type) -> T? {
        frame[column][row] as? T
    }

    private func schemaType(_ schema: [ColumnSpec], _ column: String) -> ColumnType? {
        schema.first(where: { $0.name == column })?.type
    }

    private func importError(_ error: Error) -> ImportError? {
        error as? ImportError
    }

    // MARK: - Settings capture

    func testSettingsCodableRoundTrip() throws {
        let config = CSVImportConfig(
            delimiter: ";",
            hasHeader: false,
            encoding: .isoLatin1,
            quoteCharacter: "'",
            escapeCharacter: "\\",
            decimalSeparator: ",",
            thousandsSeparator: ".",
            dateFormats: ["dd.MM.yyyy", "dd.MM.yyyy HH:mm"],
            localeIdentifier: "de_DE",
            missingValueTokens: ["NA", "n/a", "—"],
            emptyStringPolicy: .emptyString,
            malformedRowPolicy: .quarantine,
            invalidValuePolicy: .rejectOperation,
            columnTypeOverrides: ["amount": .decimal, "code": .string],
            previewRowLimit: 25
        )

        let data = try JSONEncoder().encode(config)
        let decoded = try JSONDecoder().decode(CSVImportConfig.self, from: data)
        XCTAssertEqual(decoded, config)
    }

    func testDecodedSettingsReplayImportIdentically() async throws {
        let csv = "id;name;amount\n1;Alice;1.234,56\n2;Bob;7,5\n"
        let url = try writeTempFile(csv)
        let config = CSVImportConfig(
            delimiter: ";",
            decimalSeparator: ",",
            thousandsSeparator: "."
        )
        let decoded = try JSONDecoder().decode(
            CSVImportConfig.self,
            from: JSONEncoder().encode(config)
        )

        let engine = DataEngine()
        let (handleA, resultA) = try await engine.importCSV(url: url, config: config)
        let (handleB, resultB) = try await engine.importCSV(url: url, config: decoded)

        XCTAssertEqual(resultA.schema, resultB.schema)
        XCTAssertEqual(resultA.report, resultB.report)
        let pageA = try await engine.preview(handle: handleA, offset: 0, limit: 10).rows
        let pageB = try await engine.preview(handle: handleB, offset: 0, limit: 10).rows
        XCTAssertEqual(pageA, pageB)
        let recordedConfig = try await engine.importConfig(for: handleA)
        XCTAssertEqual(recordedConfig, config)
    }

    // MARK: - Parser robustness (quote / escape / multiline)

    func testQuotedFieldWithDelimiterAndDoubledQuotes() async throws {
        let csv = "id,note\n1,\"a,b\"\n2,\"say \"\"hi\"\"\"\n"
        let url = try writeTempFile(csv)
        let engine = DataEngine()
        let (handle, result) = try await engine.importCSV(url: url, config: CSVImportConfig())

        XCTAssertEqual(result.rowCount, 2)
        let (frame, _, _, _) = try await engine.dataset(handle: handle)
        XCTAssertEqual(typedValue(frame, "note", 0, as: String.self), "a,b")
        XCTAssertEqual(typedValue(frame, "note", 1, as: String.self), "say \"hi\"")
    }

    func testCustomEscapeCharacterInsideQuotes() async throws {
        let csv = "id,note\n1,\"a \\\"quoted\\\" b\"\n"
        let url = try writeTempFile(csv)
        let engine = DataEngine()
        let config = CSVImportConfig(escapeCharacter: "\\")
        let (handle, result) = try await engine.importCSV(url: url, config: config)

        XCTAssertEqual(result.rowCount, 1)
        let (frame, _, _, _) = try await engine.dataset(handle: handle)
        XCTAssertEqual(typedValue(frame, "note", 0, as: String.self), "a \"quoted\" b")
    }

    func testQuotedFieldWithEmbeddedNewline() async throws {
        let csv = "id,note\n1,\"line one\nline two\"\n2,plain\n"
        let url = try writeTempFile(csv)
        let engine = DataEngine()
        let (handle, result) = try await engine.importCSV(url: url, config: CSVImportConfig())

        XCTAssertEqual(result.rowCount, 2)
        XCTAssertEqual(result.columnCount, 2)
        let (frame, _, _, _) = try await engine.dataset(handle: handle)
        XCTAssertEqual(typedValue(frame, "note", 0, as: String.self), "line one\nline two")
        XCTAssertEqual(typedValue(frame, "note", 1, as: String.self), "plain")
        XCTAssertEqual(result.report.issues, [])
    }

    func testUnterminatedQuoteFailsByDefault() async throws {
        let csv = "a,b\n1,\"unterminated\n"
        let url = try writeTempFile(csv)
        let engine = DataEngine()
        do {
            _ = try await engine.importCSV(url: url, config: CSVImportConfig())
            XCTFail("Expected unterminatedQuote")
        } catch {
            guard case .unterminatedQuote(let line) = importError(error) else {
                return XCTFail("Unexpected error: \(error)")
            }
            XCTAssertEqual(line, 2)
        }
    }

    func testUnterminatedQuoteSkipIsCountedAndReported() async throws {
        let csv = "a,b\n0,ok\n1,\"unterminated\n"
        let url = try writeTempFile(csv)
        let engine = DataEngine()
        let config = CSVImportConfig(malformedRowPolicy: .skip)
        let (handle, result) = try await engine.importCSV(url: url, config: config)

        XCTAssertEqual(result.rowCount, 1)
        XCTAssertEqual(result.report.rowsRead, 2)
        XCTAssertEqual(result.report.rowsSkipped, 1)
        XCTAssertEqual(result.report.rowsQuarantined, 0)
        let issue = result.report.issues.first
        XCTAssertEqual(issue?.kind, .unterminatedQuote)
        XCTAssertEqual(issue?.line, 3)
        XCTAssertEqual(result.report.rowsAccountedFor, result.report.rowsRead)
        _ = handle
    }

    // MARK: - Malformed rows (fail / skip / quarantine)

    func testMalformedRowFailsWithLineAndShape() async throws {
        let csv = "a,b\n1,2\n3\n4,5,6\n"
        let url = try writeTempFile(csv)
        let engine = DataEngine()
        do {
            _ = try await engine.importCSV(url: url, config: CSVImportConfig())
            XCTFail("Expected malformedRow")
        } catch {
            XCTAssertEqual(
                importError(error),
                .malformedRow(line: 3, expectedColumns: 2, actualColumns: 1)
            )
        }
    }

    func testMalformedRowSkipCountsRowsAndReportsIssues() async throws {
        let csv = "a,b\n1,2\n3\n4,5,6\n7,8\n"
        let url = try writeTempFile(csv)
        let engine = DataEngine()
        let config = CSVImportConfig(malformedRowPolicy: .skip)
        let (_, result) = try await engine.importCSV(url: url, config: config)

        XCTAssertEqual(result.rowCount, 2)
        XCTAssertEqual(result.report.rowsRead, 4)
        XCTAssertEqual(result.report.rowsSkipped, 2)
        XCTAssertEqual(result.report.rowsQuarantined, 0)
        XCTAssertEqual(result.report.isPartial, false)
        XCTAssertEqual(result.report.rowsAccountedFor, 4)
        XCTAssertEqual(result.report.issues.map(\.kind), [.malformedRow, .malformedRow])
        XCTAssertEqual(result.report.issues.map(\.line), [3, 4])
        XCTAssertEqual(result.report.issues.compactMap(\.rawLine), ["3", "4,5,6"])
    }

    func testMalformedRowQuarantineRetainsRawText() async throws {
        let csv = "a,b\n1,2\n3\n"
        let url = try writeTempFile(csv)
        let engine = DataEngine()
        let config = CSVImportConfig(malformedRowPolicy: .quarantine)
        let (_, result) = try await engine.importCSV(url: url, config: config)

        XCTAssertEqual(result.rowCount, 1)
        XCTAssertEqual(result.report.rowsQuarantined, 1)
        XCTAssertEqual(result.report.rowsSkipped, 0)
        XCTAssertEqual(result.report.issues.first?.kind, .malformedRow)
        XCTAssertEqual(result.report.issues.first?.rawLine, "3")
    }

    func testBlankLinesAreCountedNotSilentlyDiscarded() async throws {
        let csv = "a,b\n1,2\n\n3,4\n"
        let url = try writeTempFile(csv)
        let engine = DataEngine()
        let (_, result) = try await engine.importCSV(url: url, config: CSVImportConfig())

        XCTAssertEqual(result.rowCount, 2)
        XCTAssertEqual(result.report.rowsRead, 3)
        XCTAssertEqual(result.report.rowsSkipped, 1)
        XCTAssertEqual(result.report.issues.first?.kind, .emptyRow)
    }

    // MARK: - Inference

    func testInferenceScansAllRowsNotJustTheFirstValue() async throws {
        let csv = "v\n1\n2\nabc\n"
        let url = try writeTempFile(csv)
        let engine = DataEngine()
        let (handle, result) = try await engine.importCSV(url: url, config: CSVImportConfig())

        XCTAssertEqual(schemaType(result.schema, "v"), .string)
        XCTAssertEqual(result.columnProfiles.first?.missingCount, 0)
        let (frame, _, _, _) = try await engine.dataset(handle: handle)
        XCTAssertEqual(typedValue(frame, "v", 2, as: String.self), "abc")
    }

    func testDecimalAndThousandsSeparators() async throws {
        let csv = "qty;amount\n1.234;1.234,56\n2.000;7,50\n"
        let url = try writeTempFile(csv, name: "input.csv")
        let engine = DataEngine()
        let config = CSVImportConfig(
            delimiter: ";",
            decimalSeparator: ",",
            thousandsSeparator: "."
        )
        let (handle, result) = try await engine.importCSV(url: url, config: config)

        XCTAssertEqual(schemaType(result.schema, "qty"), .integer)
        XCTAssertEqual(schemaType(result.schema, "amount"), .decimal)
        let (frame, _, _, _) = try await engine.dataset(handle: handle)
        XCTAssertEqual(typedValue(frame, "qty", 0, as: Int.self), 1234)
        XCTAssertEqual(typedValue(frame, "amount", 0, as: Double.self), 1234.56)
        XCTAssertEqual(typedValue(frame, "amount", 1, as: Double.self), 7.5)
    }

    func testInvalidGroupingFallsBackToString() async throws {
        let csv = "v\n1.23.456\n"
        let url = try writeTempFile(csv)
        let engine = DataEngine()
        let config = CSVImportConfig(delimiter: ";", decimalSeparator: ",", thousandsSeparator: ".")
        let (_, result) = try await engine.importCSV(url: url, config: config)
        XCTAssertEqual(schemaType(result.schema, "v"), .string)
    }

    func testDateAndDatetimeInferenceRequiresExplicitFormats() async throws {
        let csv = "d,dt\n01.02.2024,01.02.2024 13:45\n03.04.2024,05.06.2024 08:30\n"
        let url = try writeTempFile(csv)
        let engine = DataEngine()
        let config = CSVImportConfig(
            dateFormats: ["dd.MM.yyyy", "dd.MM.yyyy HH:mm"],
            localeIdentifier: "en_US_POSIX"
        )
        let (handle, result) = try await engine.importCSV(url: url, config: config)

        XCTAssertEqual(schemaType(result.schema, "d"), .date)
        XCTAssertEqual(schemaType(result.schema, "dt"), .datetime)
        let (frame, _, _, _) = try await engine.dataset(handle: handle)
        XCTAssertNotNil(typedValue(frame, "d", 0, as: Date.self))
        XCTAssertNotNil(typedValue(frame, "dt", 0, as: Date.self))

        // Without configured formats, dates are not guessed.
        let (_, plain) = try await engine.importCSV(url: url, config: CSVImportConfig())
        XCTAssertEqual(schemaType(plain.schema, "d"), .string)
    }

    func testEmptyStringPolicyIsDistinctFromNull() async throws {
        let csv = "a,b\nx,\n,y\n"
        let url = try writeTempFile(csv)
        let engine = DataEngine()

        // Empty field = missing (default)
        let (handleMissing, resultMissing) = try await engine.importCSV(
            url: url,
            config: CSVImportConfig()
        )
        XCTAssertEqual(resultMissing.columnProfiles.first(where: { $0.columnName == "a" })?.missingCount, 1)
        XCTAssertEqual(resultMissing.columnProfiles.first(where: { $0.columnName == "b" })?.missingCount, 1)
        _ = handleMissing

        // Empty field = empty string
        let (handleEmpty, resultEmpty) = try await engine.importCSV(
            url: url,
            config: CSVImportConfig(emptyStringPolicy: .emptyString)
        )
        XCTAssertEqual(resultEmpty.columnProfiles.first(where: { $0.columnName == "a" })?.missingCount, 0)
        XCTAssertEqual(resultEmpty.columnProfiles.first(where: { $0.columnName == "b" })?.missingCount, 0)
        let (frame, _, _, _) = try await engine.dataset(handle: handleEmpty)
        XCTAssertEqual(typedValue(frame, "b", 0, as: String.self), "")
        XCTAssertEqual(typedValue(frame, "a", 1, as: String.self), "")
    }

    func testUTF8ByteOrderMarkIsStripped() async throws {
        let csv = "\u{FEFF}id,name\n1,Alice\n"
        let url = try writeTempFile(csv)
        let engine = DataEngine()
        let (_, result) = try await engine.importCSV(url: url, config: CSVImportConfig())
        XCTAssertEqual(result.schema.map(\.name), ["id", "name"])
    }

    func testCRLFLineEndingsAreParsedAsRecords() async throws {
        let csv = "a,b\r\n1,2\r\n3,4\r\n"
        let url = try writeTempFile(csv)
        let engine = DataEngine()
        let (handle, result) = try await engine.importCSV(url: url, config: CSVImportConfig())
        XCTAssertEqual(result.rowCount, 2)
        XCTAssertEqual(result.report.issues, [])
        let (frame, _, _, _) = try await engine.dataset(handle: handle)
        XCTAssertEqual(typedValue(frame, "a", 1, as: Int.self), 3)
    }

    func testReportIssuesAreBoundedAndTruncationFlagged() async throws {
        var csv = "a,b\n0,ok\n"
        for _ in 0..<1_100 { csv += "1\n" }
        let url = try writeTempFile(csv)
        let engine = DataEngine()
        let config = CSVImportConfig(malformedRowPolicy: .skip)
        let (_, result) = try await engine.importCSV(url: url, config: config)

        XCTAssertEqual(result.report.rowsSkipped, 1_100)
        XCTAssertEqual(result.report.issues.count, 1_000)
        XCTAssertTrue(result.report.issuesTruncated)
        XCTAssertEqual(result.report.rowsAccountedFor, result.report.rowsRead)
    }

    // MARK: - Header handling

    func testDuplicateAndEmptyHeaderNamesAreMadeUnique() async throws {
        let csv = "a,a,,b\n1,2,3,4\n"
        let url = try writeTempFile(csv)
        let engine = DataEngine()
        let (_, result) = try await engine.importCSV(url: url, config: CSVImportConfig())
        XCTAssertEqual(result.schema.map(\.name), ["a", "a_2", "column3", "b"])
    }

    // MARK: - Type override + source preservation

    func testSourceValuesPreservedAcrossTypeOverrides() async throws {
        let csv = "code\n0001\n1\n"
        let url = try writeTempFile(csv)
        let engine = DataEngine()
        let (handle, result) = try await engine.importCSV(url: url, config: CSVImportConfig())
        XCTAssertEqual(schemaType(result.schema, "code"), .integer)

        let (stringSchema, _, toText) = try await engine.schemaOverride(
            handle: handle, columnName: "code", newType: .string
        )
        XCTAssertEqual(schemaType(stringSchema, "code"), .string)
        XCTAssertEqual(toText.succeeded, 2)
        let textDataset = try await engine.dataset(handle: handle)
        XCTAssertEqual(typedValue(textDataset.frame, "code", 0, as: String.self), "0001")
        XCTAssertEqual(typedValue(textDataset.frame, "code", 1, as: String.self), "1")

        let (intSchema, _, toNumber) = try await engine.schemaOverride(
            handle: handle, columnName: "code", newType: .integer
        )
        XCTAssertEqual(schemaType(intSchema, "code"), .integer)
        XCTAssertEqual(toNumber.succeeded, 2)
        let numberDataset = try await engine.dataset(handle: handle)
        XCTAssertEqual(typedValue(numberDataset.frame, "code", 0, as: Int.self), 1)

        // The recorded config replays the final override reproducibly.
        let recorded = try await engine.importConfig(for: handle)
        XCTAssertEqual(recorded.columnTypeOverrides["code"], .integer)
        let (_, replay) = try await engine.importCSV(url: url, config: recorded)
        XCTAssertEqual(schemaType(replay.schema, "code"), .integer)
    }

    func testImportOverrideFailuresAreReportedNotSilent() async throws {
        let csv = "v\n1\nabc\n"
        let url = try writeTempFile(csv)
        let config = CSVImportConfig(columnTypeOverrides: ["v": .integer])
        let engine = DataEngine()
        let (handle, result) = try await engine.importCSV(url: url, config: config)

        XCTAssertEqual(schemaType(result.schema, "v"), .integer)
        XCTAssertEqual(result.report.conversions.count, 1)
        XCTAssertEqual(result.report.conversions.first?.failed, 1)
        XCTAssertEqual(result.report.conversions.first?.failedExamples, ["abc"])
        XCTAssertEqual(result.report.issues.last?.kind, .conversionFailed)
        let (frame, _, _, _) = try await engine.dataset(handle: handle)
        XCTAssertNil(typedValue(frame, "v", 1, as: Int.self))
    }

    func testKeepOriginalPolicyFallsBackToString() async throws {
        let csv = "v\n1\nabc\n"
        let url = try writeTempFile(csv)
        let config = CSVImportConfig(
            invalidValuePolicy: .keepOriginal,
            columnTypeOverrides: ["v": .integer]
        )
        let engine = DataEngine()
        let (handle, result) = try await engine.importCSV(url: url, config: config)

        XCTAssertEqual(schemaType(result.schema, "v"), .string)
        XCTAssertEqual(result.report.conversions.first?.keptOriginalValues, true)
        let (frame, _, _, _) = try await engine.dataset(handle: handle)
        XCTAssertEqual(typedValue(frame, "v", 1, as: String.self), "abc")
    }

    func testRejectOperationPolicyThrows() async throws {
        let csv = "v\n1\nabc\n"
        let url = try writeTempFile(csv)
        let config = CSVImportConfig(
            invalidValuePolicy: .rejectOperation,
            columnTypeOverrides: ["v": .integer]
        )
        let engine = DataEngine()
        do {
            _ = try await engine.importCSV(url: url, config: config)
            XCTFail("Expected conversionRejected")
        } catch {
            guard case .conversionRejected(let column, let failed, let examples) = importError(error) else {
                return XCTFail("Unexpected error: \(error)")
            }
            XCTAssertEqual(column, "v")
            XCTAssertEqual(failed, 1)
            XCTAssertEqual(examples, ["abc"])
        }
    }

    // MARK: - Preview scope + validation

    func testPreviewRowLimitIsExplicitAndCounted() async throws {
        let csv = "v\n1\n2\n3\n4\n5\n"
        let url = try writeTempFile(csv)
        let engine = DataEngine()
        let config = CSVImportConfig(previewRowLimit: 2)
        let (_, result) = try await engine.importCSV(url: url, config: config)

        XCTAssertEqual(result.rowCount, 2)
        XCTAssertEqual(result.report.rowsRead, 5)
        XCTAssertEqual(result.report.rowsImported, 2)
        XCTAssertEqual(result.report.rowsOmitted, 3)
        XCTAssertTrue(result.report.isPartial)
        XCTAssertEqual(result.report.rowsAccountedFor, 5)
    }

    func testInvalidConfigurationIsRejected() async throws {
        let url = try writeTempFile("a\n1\n")
        let engine = DataEngine()
        for config in [
            CSVImportConfig(delimiter: ";;"),
            CSVImportConfig(previewRowLimit: 0),
            CSVImportConfig(decimalSeparator: ","),
        ] {
            do {
                _ = try await engine.importCSV(url: url, config: config)
                XCTFail("Expected invalidConfiguration for \(config)")
            } catch {
                guard case .invalidConfiguration = importError(error) else {
                    return XCTFail("Unexpected error: \(error)")
                }
            }
        }
    }

    func testNoValidRowsReportsCounts() async throws {
        let csv = "a,b\n3\n4\n"
        let url = try writeTempFile(csv)
        let engine = DataEngine()
        let config = CSVImportConfig(malformedRowPolicy: .skip)
        do {
            _ = try await engine.importCSV(url: url, config: config)
            XCTFail("Expected noValidRows")
        } catch {
            XCTAssertEqual(importError(error), .noValidRows(skipped: 2, quarantined: 0))
        }
    }
}
