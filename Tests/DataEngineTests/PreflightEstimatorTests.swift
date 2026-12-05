// DataPrep Studio — DataEngineTests (P6-004): preflight estimator 2.0.
// Spec references: DPS-SSD-001 §4.2 (advisory preflight), §9.4 (memory).
// Decisions: DEC-BRIEF-27 R4 (JSON columns + 8× floor) and R6 (peak vs free RAM),
// ratified 2026-12-05; measured evidence docs/phase-6/data-engine-benchmarks.md.

import Foundation
import XCTest
@testable import DataEngine
import Domain

final class PreflightEstimatorTests: XCTestCase {

    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PreflightEstimator-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    private func write(_ text: String, name: String, in dir: URL) throws -> URL {
        let url = dir.appendingPathComponent(name)
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    /// 12-key rows (same shape as the benchmark fixture), optionally pretty.
    private func jsonRows(count: Int, pretty: Bool) -> String {
        let rows = (0..<count).map { index in
            "{\"id\":\(index),\"name\":\"user_\(index)\",\"v1\":\(index % 1000),"
                + "\"v2\":\(index % 500),\"f1\":1.5,\"f2\":2.5,\"date\":\"2024-01-01\","
                + "\"flag\":true,\"region\":\"region_\(index % 8)\","
                + "\"status\":\"status_\(index % 6)\",\"text\":\"text_\(index) lorem ipsum\","
                + "\"score\":9.5}"
        }
        if pretty {
            return "[\n  " + rows.joined(separator: ",\n  ") + "\n]\n"
        }
        return "[" + rows.joined(separator: ",") + "]"
    }

    private func jsonConfig() -> CSVImportConfig {
        var config = CSVImportConfig()
        config.format = .json
        return config
    }

    // MARK: - JSON above 1 MiB

    func testJSONAboveOneMiBInfersColumnsAndRowLength() async throws {
        let dir = try makeTempDir()
        let rows = 6_000
        let url = try write(jsonRows(count: rows, pretty: false), name: "big.json", in: dir)
        let fileSize = try XCTUnwrap(
            (FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue
        )
        XCTAssertGreaterThan(fileSize, 1_048_576)

        let engine = DataEngine(memoryBudgetBytes: 4 * 1024 * 1024 * 1024)
        let preflight = try await engine.preflightImport(url: url, config: jsonConfig())

        // Real columns, not the old placeholder 1.
        XCTAssertEqual(preflight.estimatedColumnCount, 12)
        // Rows within 20 % of the real count (separator bytes make this a
        // strict upper bound on accuracy, not a guess).
        let rowError = abs(Double(preflight.estimatedRows - rows)) / Double(rows)
        XCTAssertLessThan(rowError, 0.20, "estimatedRows=\(preflight.estimatedRows)")

        // 8× file-size floor and the measured peak factor.
        XCTAssertGreaterThanOrEqual(preflight.estimatedResidentBytes, fileSize * 8)
        XCTAssertEqual(
            preflight.estimatedPeakBytes,
            Int((Double(preflight.estimatedResidentBytes) * DataEngine.jsonPeakFactor).rounded(.up))
        )
        XCTAssertTrue(preflight.fitsBudget)
        XCTAssertEqual(preflight.recommendation, preflight.fitsAvailableMemory ? .proceed : .previewFirst)
        if preflight.availableMemoryBytes > 0 {
            XCTAssertEqual(
                preflight.fitsAvailableMemory,
                preflight.estimatedPeakBytes <= preflight.availableMemoryBytes
            )
        }
    }

    func testPrettyPrintedJSONScansTheSameColumns() async throws {
        let dir = try makeTempDir()
        let rows = 6_000
        let url = try write(jsonRows(count: rows, pretty: true), name: "pretty.json", in: dir)
        let engine = DataEngine(memoryBudgetBytes: 4 * 1024 * 1024 * 1024)
        let preflight = try await engine.preflightImport(url: url, config: jsonConfig())

        XCTAssertEqual(preflight.estimatedColumnCount, 12)
        let rowError = abs(Double(preflight.estimatedRows - rows)) / Double(rows)
        XCTAssertLessThan(rowError, 0.20)
    }

    func testHugeSingleObjectFallsBackConservatively() async throws {
        let dir = try makeTempDir()
        // One object whose text is larger than the 4 MiB prefix scan: the
        // scanner cannot finish a record, so the fallback must stay
        // conservative (8× file size) instead of the old 1-column placeholder
        // under-estimate.
        let blob = String(repeating: "x", count: 5_000_000)
        let text = "[{\"id\":1,\"blob\":\"\(blob)\"}]"
        let url = try write(text, name: "huge-object.json", in: dir)
        let fileSize = try XCTUnwrap(
            (FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue
        )
        XCTAssertGreaterThan(fileSize, 4 * 1024 * 1024)

        let engine = DataEngine(memoryBudgetBytes: 4 * 1024 * 1024 * 1024)
        let preflight = try await engine.preflightImport(url: url, config: jsonConfig())

        XCTAssertEqual(preflight.estimatedColumnCount, 1)
        XCTAssertGreaterThanOrEqual(preflight.estimatedResidentBytes, fileSize * 8)
        XCTAssertGreaterThan(preflight.estimatedPeakBytes, preflight.estimatedResidentBytes)
    }

    // MARK: - CSV floor + peak

    func testSmallCSVUsesTheFileSizeFloor() async throws {
        let dir = try makeTempDir()
        var csv = "id,name\n"
        for index in 0..<100 { csv += "\(index),name_\(index)\n" }
        let url = try write(csv, name: "small.csv", in: dir)
        let fileSize = try XCTUnwrap(
            (FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue
        )

        let engine = DataEngine(memoryBudgetBytes: 64 * 1024 * 1024)
        let preflight = try await engine.preflightImport(url: url, config: CSVImportConfig())

        // rows×cols×16 + file is far below 8× file for a narrow CSV.
        XCTAssertGreaterThanOrEqual(preflight.estimatedResidentBytes, fileSize * 8)
        XCTAssertEqual(
            preflight.estimatedPeakBytes,
            Int((Double(preflight.estimatedResidentBytes) * DataEngine.csvPeakFactor).rounded(.up))
        )
        XCTAssertLessThanOrEqual(preflight.estimatedPeakBytes, preflight.estimatedResidentBytes * 4)
    }

    func testAvailableMemoryIsReportedWhenTheKernelAnswers() {
        let available = DataEngine.availableMemoryBytes()
        // The Mach call normally succeeds; 0 is the documented "unknown" value.
        XCTAssertGreaterThanOrEqual(available, 0)
        if available > 0 {
            XCTAssertEqual(available % Int(vm_page_size), 0)
        }
    }

    func testTinyBudgetStillRecommendsPreview() async throws {
        let dir = try makeTempDir()
        let url = try write(jsonRows(count: 6_000, pretty: false), name: "big.json", in: dir)
        let engine = DataEngine(memoryBudgetBytes: 1)
        let preflight = try await engine.preflightImport(url: url, config: jsonConfig())

        XCTAssertFalse(preflight.fitsBudget)
        XCTAssertEqual(preflight.recommendation, .previewFirst)
        XCTAssertTrue(preflight.note.contains("exceeds"))
    }
}
