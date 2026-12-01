// DataPrep Studio — P2-002 runtime-metadata boundary tests (spec §5.3).
// Proves the UI-facing snapshot carries metadata only (never a DataFrame),
// reflects warnings/cache state, and is invalidated by dataset mutations.

import Foundation
import XCTest
@testable import DataEngine
import Domain

final class RuntimeMetadataTests: XCTestCase {

    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("RuntimeMetadataTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    private func writeTempFile(_ content: String) throws -> URL {
        let dir = try makeTempDir()
        let url = dir.appendingPathComponent("meta.csv")
        try content.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    func testCleanImportMetadata() async throws {
        let url = try writeTempFile("id,name\n1,Alice\n2,Bob\n")
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: url, config: CSVImportConfig())

        let metadata = try await engine.runtimeMetadata(for: handle)
        XCTAssertEqual(metadata.handle, handle)
        XCTAssertEqual(metadata.status, .succeeded)
        XCTAssertEqual(metadata.result.rowCount, 2)
        XCTAssertEqual(metadata.result.columnCount, 2)
        XCTAssertEqual(metadata.result.generation, 0)
        XCTAssertEqual(metadata.diagnostics, [])
        XCTAssertEqual(metadata.cache.cachedProfileModes, [.quick])
        XCTAssertEqual(metadata.cache.cachedProfileGeneration, 0)
        XCTAssertEqual(metadata.cache.cachedDatasetCount, 1)
        XCTAssertTrue(metadata.isResident)
        XCTAssertFalse(metadata.isPinned)
        XCTAssertGreaterThan(metadata.estimatedFootprintBytes, 0)
        XCTAssertEqual(metadata.sourceDisplayName, "meta.csv")
    }

    func testImportWithSkippedRowsReportsWarningMetadata() async throws {
        let url = try writeTempFile("a,b\n1,2\n3\n")
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(
            url: url,
            config: CSVImportConfig(malformedRowPolicy: .skip)
        )

        let metadata = try await engine.runtimeMetadata(for: handle)
        XCTAssertEqual(metadata.status, .succeededWithWarnings)
        XCTAssertEqual(metadata.diagnostics.count, 1)
        XCTAssertEqual(metadata.diagnostics.first?.code, "malformedRow")
        XCTAssertEqual(metadata.diagnostics.first?.severity, .warning)
    }

    func testFailedOverrideAddsWarningAndClearsProfileCache() async throws {
        let url = try writeTempFile("v\n1\nabc\n")
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: url, config: CSVImportConfig())

        _ = try await engine.profileResult(handle: handle)
        let before = try await engine.runtimeMetadata(for: handle)
        XCTAssertEqual(before.cache.cachedProfileModes, [.quick])

        _ = try await engine.schemaOverride(
            handle: handle,
            columnName: "v",
            newType: .integer,
            policy: .convertToNull
        )

        let after = try await engine.runtimeMetadata(for: handle)
        XCTAssertEqual(after.status, .succeededWithWarnings)
        XCTAssertTrue(after.diagnostics.contains { $0.code == "type_conversion_failed" })
        XCTAssertEqual(after.cache.cachedProfileModes, [])
        XCTAssertNil(after.cache.cachedProfileGeneration)
        XCTAssertEqual(after.result.generation, 1)
    }

    func testRuntimeMetadataContainsNoDataFrame() async throws {
        let url = try writeTempFile("id,name\n1,Alice\n")
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: url, config: CSVImportConfig())
        _ = try await engine.profileResult(handle: handle)
        let metadata = try await engine.runtimeMetadata(for: handle)

        // Structural audit: the snapshot exposes exactly metadata fields.
        let labels = Mirror(reflecting: metadata).children.compactMap(\.label)
        XCTAssertEqual(
            labels,
            [
                "handle", "status", "result", "diagnostics", "cache",
                "isResident", "isPinned", "estimatedFootprintBytes", "sourceDisplayName",
            ]
        )

        // Recursive audit: no value in the metadata graph is a DataFrame.
        assertNoDataFrame(metadata)

        // Metadata must remain Equatable (UI-observable) without data payloads.
        XCTAssertEqual(metadata, metadata)
    }

    /// Recursively checks the reflected type names of the metadata graph.
    private func assertNoDataFrame(_ value: Any, path: String = "metadata", depth: Int = 0) {
        guard depth < 8 else { return }
        let typeName = String(describing: type(of: value))
        XCTAssertFalse(typeName.contains("DataFrame"), "\(path) carries \(typeName)")

        let mirror = Mirror(reflecting: value)
        switch mirror.displayStyle {
        case .struct, .class, .collection, .optional, .tuple:
            for (index, child) in mirror.children.enumerated() {
                assertNoDataFrame(
                    child.value,
                    path: "\(path).\(child.label ?? "\(index)")",
                    depth: depth + 1
                )
            }
        default:
            break
        }
    }
}
