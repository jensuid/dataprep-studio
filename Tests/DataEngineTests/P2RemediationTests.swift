// DataPrep Studio — P2 gate round 1 remediation regressions.
// Tests that must be RED on the reviewed commit and GREEN after the fixes.
// B-01 header collision, B-02 sampled labels, B-03 cancellation, B-04 reload,
// M-01 failure counts, M-02 null/empty cells, M-03 round-trip semantics,
// M-04 date/decimal parity.

import Foundation
import TabularData
import XCTest
@testable import DataEngine
import Domain

final class P2RemediationTests: XCTestCase {

    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("P2RemediationTests-\(UUID().uuidString)", isDirectory: true)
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

    // MARK: - B-01: header collision must never trap

    func testHeaderCollisionWithGeneratedSuffixIsMadeUnique() async throws {
        let cases: [(header: String, expected: [String])] = [
            ("a,a,a_2", ["a", "a_2", "a_2_2"]),
            ("a,a_2,a", ["a", "a_2", "a_3"]),
            ("a,a,a_2,a_2", ["a", "a_2", "a_2_2", "a_2_3"]),
        ]
        for testCase in cases {
            let row = Array(repeating: "1", count: testCase.expected.count).joined(separator: ",")
            let url = try writeTempFile("\(testCase.header)\n\(row)\n")
            let engine = DataEngine()
            let (_, result) = try await engine.importCSV(url: url, config: CSVImportConfig())
            XCTAssertEqual(result.schema.map(\.name), testCase.expected, "header \(testCase.header)")
        }
    }

    // MARK: - B-02: sampled min/max must never be labeled exact

    func testSampledMinMaxAreNeverExact() async throws {
        var csv = "v\n"
        for index in 0..<20 { csv += "\(index)\n" }
        let url = try writeTempFile(csv)
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: url, config: CSVImportConfig())

        let sampled = try await engine.profileResult(
            handle: handle,
            request: ProfileRequest(
                mode: .quick,
                configuration: ProfilingConfiguration(quickRowThreshold: 5, quickSampleSize: 3)
            )
        )
        let sampledColumn = try XCTUnwrap(sampled.profiles.first)
        XCTAssertTrue(sampled.basis.isSampled)
        XCTAssertTrue(sampledColumn.statLabel.isSampled)
        XCTAssertFalse(sampledColumn.min.isExact)
        XCTAssertFalse(sampledColumn.max.isExact)
        XCTAssertTrue(sampledColumn.min.isSampled)
        XCTAssertTrue(sampledColumn.max.isSampled)
        if case .sampledValue = sampledColumn.min {} else { XCTFail("expected sampledValue min") }
        if case .sampledValue = sampledColumn.max {} else { XCTFail("expected sampledValue max") }

        let exact = try await engine.profileResult(
            handle: handle,
            request: ProfileRequest(mode: .full)
        )
        let exactColumn = try XCTUnwrap(exact.profiles.first)
        XCTAssertTrue(exactColumn.min.isExact)
        XCTAssertTrue(exactColumn.max.isExact)
        if case .value(.integer(let min)) = exactColumn.min {
            XCTAssertEqual(min, 0)
        } else {
            XCTFail("expected exact integer min")
        }
    }

    // MARK: - B-03: cancellation must propagate, never trap

    func testSchemaOverrideCancellationThrowsInsteadOfTrapping() async throws {
        let url = try writeTempFile("v\n1\nabc\n")
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: url, config: CSVImportConfig())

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
        }
    }

    // MARK: - B-04: reload must reproduce transform state

    func testReloadPreservesDroppedColumnsAndOrder() async throws {
        let url = try writeTempFile("a,b,c\n1,2,3\n")
        let engine = DataEngine(memoryBudgetBytes: 0)
        let (handle, _) = try await engine.importCSV(url: url, config: CSVImportConfig())

        _ = try await engine.dropColumn(handle: handle, columnName: "b")
        _ = try await engine.reorderColumns(handle: handle, from: 1, to: 0)
        let before = try await engine.preview(handle: handle, offset: 0, limit: 10)
        XCTAssertEqual(before.columns, ["c", "a"])

        try await engine.evict(handle: handle)
        let evictedMeta = try await engine.runtimeMetadata(for: handle)
        XCTAssertEqual(evictedMeta.result.columnCount, 2)

        let reloaded = try await engine.reload(handle: handle)
        XCTAssertEqual(reloaded.result.columnCount, 2)
        let after = try await engine.preview(handle: handle, offset: 0, limit: 10)
        XCTAssertEqual(after.columns, ["c", "a"])
        XCTAssertEqual(after.rows, before.rows)

        let schema = try await engine.schema(for: handle)
        // N-09: schema order now follows the explicit column order too.
        XCTAssertEqual(schema.map(\.name), ["c", "a"])
    }

    func testReloadPreservesKeepOriginalOverride() async throws {
        let url = try writeTempFile("v\n1\nabc\n")
        let engine = DataEngine(memoryBudgetBytes: 0)
        let (handle, _) = try await engine.importCSV(url: url, config: CSVImportConfig())

        _ = try await engine.schemaOverride(
            handle: handle,
            columnName: "v",
            newType: .integer,
            policy: .keepOriginal
        )
        let before = try await engine.preview(handle: handle, offset: 0, limit: 10)
        XCTAssertEqual(before.rows, [["1"], ["abc"]])

        try await engine.evict(handle: handle)
        _ = try await engine.reload(handle: handle)

        let schema = try await engine.schema(for: handle)
        XCTAssertEqual(schema.first(where: { $0.name == "v" })?.type, .string)
        let after = try await engine.preview(handle: handle, offset: 0, limit: 10)
        XCTAssertEqual(after.rows, [["1"], ["abc"]])
    }

    func testReloadAfterMultipleTransformsKeepsCountsConsistent() async throws {
        let url = try writeTempFile("a,b,c\n1,2,3\n4,5,6\n")
        let engine = DataEngine(memoryBudgetBytes: 0)
        let (handle, _) = try await engine.importCSV(url: url, config: CSVImportConfig())

        _ = try await engine.dropColumn(handle: handle, columnName: "c")
        _ = try await engine.reorderColumns(handle: handle, from: 1, to: 0) // b,a
        _ = try await engine.schemaOverride(handle: handle, columnName: "b", newType: .string)

        let before = try await engine.runtimeMetadata(for: handle)
        try await engine.evict(handle: handle)
        _ = try await engine.reload(handle: handle)
        let after = try await engine.runtimeMetadata(for: handle)

        XCTAssertEqual(after.isResident, true)
        XCTAssertEqual(after.result.rowCount, before.result.rowCount)
        XCTAssertEqual(after.result.columnCount, before.result.columnCount)
        let page = try await engine.preview(handle: handle, offset: 0, limit: 10)
        XCTAssertEqual(page.columns, ["b", "a"])
        XCTAssertEqual(page.totalRows, 2)
    }

    // MARK: - M-02: preview cells distinguish null / empty / invalid

    func testPreviewCellsDistinguishNullEmptyAndInvalid() async throws {
        let url = try writeTempFile("id,name\n1,NA\n2,\n")
        let engine = DataEngine()
        let config = CSVImportConfig(emptyStringPolicy: .emptyString)
        let (handle, _) = try await engine.importCSV(url: url, config: config)

        let page = try await engine.preview(handle: handle, offset: 0, limit: 10)
        XCTAssertEqual(page.cells[0][1], .null)
        XCTAssertEqual(page.cells[1][1], .emptyString)
        XCTAssertEqual(page.rows[0][1], "")
        XCTAssertEqual(page.rows[1][1], "")

        let invalidURL = try writeTempFile("v\n1\nabc\n")
        let (invalidHandle, _) = try await engine.importCSV(
            url: invalidURL,
            config: CSVImportConfig(columnTypeOverrides: ["v": .integer])
        )
        let invalidPage = try await engine.preview(handle: invalidHandle, offset: 0, limit: 10)
        XCTAssertEqual(invalidPage.cells[1][0], .invalid(original: "abc"))
    }

    // MARK: - M-03: null / empty / literal token round-trip

    func testNullEmptyAndLiteralTokenRoundTrip() async throws {
        let csv = "id,name\n1,NA\n2,\"\"\n3,\"NA\"\n"
        let source = try writeTempFile(csv)
        let engine = DataEngine()
        let config = CSVImportConfig()
        let (handle, _) = try await engine.importCSV(url: source, config: config)

        let original = try await engine.preview(handle: handle, offset: 0, limit: 10)
        XCTAssertEqual(original.cells[0][1], .null)
        XCTAssertEqual(original.cells[1][1], .emptyString)
        XCTAssertEqual(original.cells[2][1], .value("NA"))

        let destination = try makeTempDir().appendingPathComponent("roundtrip.csv")
        _ = try await engine.exportCSV(
            handle: handle,
            to: destination,
            settings: CSVExportSettings(nullRepresentation: "")
        )
        let (roundTripped, _) = try await engine.importCSV(url: destination, config: config)
        let after = try await engine.preview(handle: roundTripped, offset: 0, limit: 10)
        XCTAssertEqual(after.cells, original.cells)
    }

    // MARK: - M-04: date and decimal parity

    func testDateAndDecimalParityRoundTrip() async throws {
        let csv = "d,v\n2024-01-02,8.0\n2024-03-04,9.0\n"
        let source = try writeTempFile(csv)
        let engine = DataEngine()
        let config = CSVImportConfig(dateFormats: ["yyyy-MM-dd"])
        let (handle, originalResult) = try await engine.importCSV(url: source, config: config)
        XCTAssertEqual(originalResult.schema.map(\.type), [.date, .decimal])

        let destination = try makeTempDir().appendingPathComponent("dates.csv")
        _ = try await engine.exportCSV(
            handle: handle,
            to: destination,
            settings: CSVExportSettings()
        )
        let exported = try String(contentsOf: destination, encoding: .utf8)
        XCTAssertTrue(exported.contains("2024-01-02"))
        XCTAssertTrue(exported.contains("8.0"))
        XCTAssertFalse(exported.contains("2024-01-02T00:00:00Z"))

        let (roundTripped, result) = try await engine.importCSV(url: destination, config: config)
        XCTAssertEqual(result.schema.map(\.type), [.date, .decimal])

        let original = try await engine.preview(handle: handle, offset: 0, limit: 10)
        let after = try await engine.preview(handle: roundTripped, offset: 0, limit: 10)
        XCTAssertEqual(after.rows, original.rows)
    }

    // MARK: - M-01: failed count is exact, examples stay capped

    func testConversionFailureCountIsExactWhileExamplesAreCapped() async throws {
        var csv = "v\n1\n"
        for _ in 0..<7 { csv += "bad\n" }
        let url = try writeTempFile(csv)
        let config = CSVImportConfig(columnTypeOverrides: ["v": .integer])
        let engine = DataEngine()
        let (_, result) = try await engine.importCSV(url: url, config: config)

        let report = try XCTUnwrap(result.report.conversions.first)
        XCTAssertEqual(report.attempted, 8)
        XCTAssertEqual(report.succeeded, 1)
        XCTAssertEqual(report.failed, 7)
        XCTAssertEqual(report.failedExamples.count, 5)
    }

    func testRejectPolicyReportsExactFailureCount() async throws {
        var csv = "v\n"
        for _ in 0..<7 { csv += "bad\n" }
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
            guard case .conversionRejected(_, let failed, let examples) = error as? ImportError else {
                return XCTFail("Unexpected error: \(error)")
            }
            XCTAssertEqual(failed, 7)
            XCTAssertEqual(examples.count, 5)
        }
    }
}
