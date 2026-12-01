// DataPrep Studio — P2-002 profiling-contract tests (spec §4.3).
// Covers: quick vs full basis, deterministic configurable sampling,
// exact/sampled labeling, typed min/max, cache by version+configuration,
// progress reporting, and cancellation.

import Foundation
import XCTest
@testable import DataEngine
import Domain

final class ProfilingContractTests: XCTestCase {

    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ProfilingContractTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    private func writeTempFile(_ content: String, name: String = "profile.csv") throws -> URL {
        let dir = try makeTempDir()
        let url = dir.appendingPathComponent(name)
        try content.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private func writeRows(_ count: Int) throws -> URL {
        var csv = "id,v\n"
        for index in 0..<count { csv += "\(index),\(index)\n" }
        return try writeTempFile(csv)
    }

    func testQuickProfileIsExactBelowThreshold() async throws {
        let url = try writeTempFile("v\n1\n2\n3\n4\n5\n")
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: url, config: CSVImportConfig())

        let configuration = ProfilingConfiguration(quickRowThreshold: 10, quickSampleSize: 5)
        let result = try await engine.profileResult(
            handle: handle,
            request: ProfileRequest(mode: .quick, configuration: configuration)
        )
        XCTAssertEqual(result.basis.mode, .quick)
        XCTAssertEqual(result.basis.rowsTotal, 5)
        XCTAssertEqual(result.basis.rowsScanned, 5)
        XCTAssertFalse(result.basis.isSampled)
        XCTAssertTrue(result.profiles.allSatisfy { $0.statLabel.isExact })
    }

    func testQuickProfileSamplesAboveThresholdAndNeverLabelsExact() async throws {
        let url = try writeRows(20)
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: url, config: CSVImportConfig())

        let configuration = ProfilingConfiguration(quickRowThreshold: 5, quickSampleSize: 3)
        let result = try await engine.profileResult(
            handle: handle,
            request: ProfileRequest(mode: .quick, configuration: configuration)
        )

        XCTAssertEqual(result.basis.rowsTotal, 20)
        XCTAssertEqual(result.basis.rowsScanned, 3)
        XCTAssertTrue(result.basis.isSampled)
        XCTAssertTrue(result.profiles.allSatisfy { $0.statLabel.isSampled })
        XCTAssertTrue(result.profiles.allSatisfy { !$0.statLabel.isExact })
        for profile in result.profiles {
            XCTAssertEqual(profile.statLabel, .sampled(sample: 3, total: 20))
        }
    }

    func testQuickSampleCoveringAllRowsStaysExact() async throws {
        let url = try writeRows(5)
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: url, config: CSVImportConfig())

        let result = try await engine.profileResult(
            handle: handle,
            request: ProfileRequest(
                mode: .quick,
                configuration: ProfilingConfiguration(quickRowThreshold: 0, quickSampleSize: 100)
            )
        )
        XCTAssertFalse(result.basis.isSampled)
        XCTAssertEqual(result.basis.rowsScanned, 5)
        XCTAssertTrue(result.profiles.allSatisfy { $0.statLabel == .exact(5) })
    }

    func testFullProfileScansEveryRowEvenAboveThreshold() async throws {
        let url = try writeRows(20)
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: url, config: CSVImportConfig())

        let configuration = ProfilingConfiguration(quickRowThreshold: 5, quickSampleSize: 3)
        let result = try await engine.profileResult(
            handle: handle,
            request: ProfileRequest(mode: .full, configuration: configuration)
        )

        XCTAssertEqual(result.basis.mode, .full)
        XCTAssertEqual(result.basis.rowsScanned, 20)
        XCTAssertFalse(result.basis.isSampled)
        XCTAssertTrue(result.profiles.allSatisfy { $0.statLabel == .exact(20) })
        XCTAssertEqual(result.basis.configuration, configuration)
    }

    func testSamplingIsDeterministicAndConfigurable() async throws {
        let url = try writeRows(20)
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: url, config: CSVImportConfig())

        let small = ProfilingConfiguration(quickRowThreshold: 5, quickSampleSize: 3)
        let larger = ProfilingConfiguration(quickRowThreshold: 5, quickSampleSize: 7)

        let first = try await engine.profileResult(handle: handle, request: ProfileRequest(mode: .quick, configuration: small))
        let second = try await engine.profileResult(handle: handle, request: ProfileRequest(mode: .quick, configuration: small))
        XCTAssertEqual(first.profiles, second.profiles)
        XCTAssertEqual(first.basis, second.basis)

        let bigger = try await engine.profileResult(handle: handle, request: ProfileRequest(mode: .quick, configuration: larger))
        XCTAssertEqual(bigger.basis.rowsScanned, 7)
        XCTAssertNotEqual(bigger.basis.rowsScanned, first.basis.rowsScanned)
    }

    func testDecimalMinMaxKeepsFractionalValues() async throws {
        let url = try writeTempFile("v\n9.5\n7.25\n8.0\n")
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: url, config: CSVImportConfig())

        let result = try await engine.profileResult(handle: handle)
        let profile = result.profiles.first(where: { $0.columnName == "v" })
        XCTAssertEqual(profile?.columnType, .decimal)
        XCTAssertEqual(profile?.min.doubleValue, 7.25)
        XCTAssertEqual(profile?.max.doubleValue, 9.5)
        XCTAssertTrue(profile?.min.isExact == true)
    }

    func testDateMinMaxUsesDatesNotEpochIntegers() async throws {
        let url = try writeTempFile("d\n2024-01-02\n2024-03-04\n")
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(
            url: url,
            config: CSVImportConfig(dateFormats: ["yyyy-MM-dd"])
        )

        let result = try await engine.profileResult(handle: handle)
        let profile = result.profiles.first(where: { $0.columnName == "d" })
        XCTAssertEqual(profile?.columnType, .date)
        XCTAssertNotNil(profile?.min.dateValue)
        XCTAssertNotNil(profile?.max.dateValue)
        XCTAssertLessThan(profile!.min.dateValue!, profile!.max.dateValue!)
        XCTAssertEqual(profile?.min.intValue, nil)
    }

    func testImportCarriesQuickProfileBasisAndSeedsCache() async throws {
        let url = try writeRows(5)
        let engine = DataEngine()
        let (handle, result) = try await engine.importCSV(url: url, config: CSVImportConfig())

        XCTAssertEqual(result.profileBasis.mode, .quick)
        XCTAssertFalse(result.profileBasis.isSampled)
        XCTAssertEqual(result.profileBasis.rowsScanned, 5)

        let cached = try await engine.profileResult(handle: handle)
        XCTAssertTrue(cached.fromCache)
        XCTAssertEqual(cached.basis, result.profileBasis)
    }

    func testProfileCacheIsKeyedByGenerationAndConfiguration() async throws {
        let url = try writeRows(20)
        let engine = DataEngine(maxPreviewRows: 10)
        let (handle, _) = try await engine.importCSV(url: url, config: CSVImportConfig())

        let base = ProfilingConfiguration(quickRowThreshold: 5, quickSampleSize: 3)
        let first = try await engine.profileResult(handle: handle, request: ProfileRequest(mode: .quick, configuration: base))
        XCTAssertFalse(first.fromCache)

        let hit = try await engine.profileResult(handle: handle, request: ProfileRequest(mode: .quick, configuration: base))
        XCTAssertTrue(hit.fromCache)

        let otherMode = try await engine.profileResult(handle: handle, request: ProfileRequest(mode: .full, configuration: base))
        XCTAssertFalse(otherMode.fromCache)

        let metadata = try await engine.runtimeMetadata(for: handle)
        XCTAssertTrue(metadata.cache.cachedProfileModes.contains(.quick))
        XCTAssertTrue(metadata.cache.cachedProfileModes.contains(.full))
        XCTAssertEqual(metadata.cache.cachedProfileGeneration, 0)

        // A dataset mutation bumps generation and invalidates cached profiles.
        _ = try await engine.schemaOverride(handle: handle, columnName: "id", newType: .string)
        let afterMutation = try await engine.profileResult(handle: handle, request: ProfileRequest(mode: .quick, configuration: base))
        XCTAssertFalse(afterMutation.fromCache)
        XCTAssertEqual(afterMutation.generation, 1)

        let metadataAfter = try await engine.runtimeMetadata(for: handle)
        XCTAssertEqual(metadataAfter.cache.cachedProfileGeneration, 1)
    }

    func testProfileProgressReportsEveryColumn() async throws {
        let url = try writeTempFile("a,b,c\n1,2,3\n4,5,6\n")
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: url, config: CSVImportConfig())

        let box = ProgressBox()
        let result = try await engine.profileResult(
            handle: handle,
            request: ProfileRequest(mode: .full),
            progress: { box.append($0) }
        )

        let events = box.snapshot()
        XCTAssertEqual(result.profiles.count, 3)
        XCTAssertEqual(events.map(\.completedColumns), [1, 2, 3])
        XCTAssertEqual(events.map(\.totalColumns), [3, 3, 3])
        XCTAssertEqual(events.map(\.fraction), [1.0 / 3.0, 2.0 / 3.0, 1.0])
    }

    func testProfileCancellationThrows() async throws {
        let url = try writeRows(50)
        let engine = DataEngine()
        let (handle, _) = try await engine.importCSV(url: url, config: CSVImportConfig())

        let task = Task { () -> ProfileResult in
            // Park until cancelled, then enter the engine with the cancellation
            // flag already set so the contract is deterministic.
            while !Task.isCancelled { await Task.yield() }
            return try await engine.profileResult(
                handle: handle,
                request: ProfileRequest(mode: .full)
            )
        }
        task.cancel()

        do {
            _ = try await task.value
            XCTFail("Expected CancellationError")
        } catch is CancellationError {
            // expected
        }
    }
}

/// Thread-safe progress collector for the @Sendable callback.
private final class ProgressBox: @unchecked Sendable {
    private let lock = NSLock()
    private var events: [ProfileProgress] = []

    func append(_ event: ProfileProgress) {
        lock.lock()
        events.append(event)
        lock.unlock()
    }

    func snapshot() -> [ProfileProgress] {
        lock.lock()
        defer { lock.unlock() }
        return events
    }
}
