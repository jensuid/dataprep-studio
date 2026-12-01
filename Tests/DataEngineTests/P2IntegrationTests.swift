// DataPrep Studio — P2-004 integration tests (spec §4.2/§4.3/§4.8/§5.3/§5.6).
// End-to-end: import -> quick profile -> full profile -> preview query ->
// export -> re-import parity; sampled-vs-exact labels; memory/handle contract;
// main-thread responsiveness guard.

import Foundation
import TabularData
import XCTest
@testable import DataEngine
import Domain

final class P2IntegrationTests: XCTestCase {

    // MARK: - Helpers

    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("P2IntegrationTests-\(UUID().uuidString)", isDirectory: true)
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

    /// Representative fixture from the Phase-0 corpus.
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

    private let pipelineCSV = """
    id,name,score,active,note
    1,Alice,9.5,true,"hello, world"
    2,Bob,7.25,false,
    3,Carol,NA,true,"line1
    line2"
    """

    // MARK: - End-to-end pipeline

    func testEndToEndImportProfilePreviewExportRoundTrip() async throws {
        let engine = DataEngine(memoryBudgetBytes: 64 * 1024 * 1024)
        let source = try writeTempFile(pipelineCSV)
        let sourceBytes = try Data(contentsOf: source)

        // 1. Import: metadata, schema inference, bounded report.
        let (handle, imported) = try await engine.importCSV(url: source, config: CSVImportConfig())
        XCTAssertEqual(imported.rowCount, 3)
        XCTAssertEqual(imported.columnCount, 5)
        XCTAssertEqual(imported.report.rowsRead, 3)
        XCTAssertEqual(imported.report.rowsImported, 3)
        XCTAssertEqual(imported.report.rowsSkipped, 0)
        XCTAssertEqual(imported.report.issues, [])
        XCTAssertEqual(imported.schema.map(\.type), [.integer, .string, .decimal, .boolean, .string])
        XCTAssertEqual(imported.profileBasis.mode, .quick)
        XCTAssertFalse(imported.profileBasis.isSampled)

        // 2. Profiles: quick (cached from import), then full exact.
        let quick = try await engine.profileResult(handle: handle)
        XCTAssertTrue(quick.fromCache)
        let full = try await engine.profileResult(handle: handle, request: ProfileRequest(mode: .full))
        XCTAssertFalse(full.fromCache)
        XCTAssertFalse(full.basis.isSampled)
        XCTAssertEqual(full.basis.rowsScanned, 3)
        XCTAssertTrue(full.profiles.allSatisfy { $0.statLabel.isExact })
        let cachedFull = try await engine.profileResult(handle: handle, request: ProfileRequest(mode: .full))
        XCTAssertTrue(cachedFull.fromCache)

        // 3. Preview query: filter + sort + projection + bounded page.
        let page = try await engine.preview(
            handle: handle,
            query: PreviewQuery(
                projection: PreviewProjection(["id", "name"]),
                filters: [PreviewFilter(column: "score", op: .greaterThanOrEqual, value: "7.25")],
                sort: PreviewSort(column: "id", direction: .descending),
                offset: 0,
                limit: 10
            )
        )
        XCTAssertEqual(page.totalRows, 2)
        XCTAssertEqual(page.rowIDs, [1, 0])
        XCTAssertEqual(page.rows, [["2", "Bob"], ["1", "Alice"]])

        // 4. Export to a new artifact; source untouched.
        let outDir = try makeTempDir()
        let destination = outDir.appendingPathComponent("roundtrip.csv")
        let artifact = try await engine.exportCSV(
            handle: handle,
            to: destination,
            settings: CSVExportSettings(nullRepresentation: "NA")
        )
        XCTAssertEqual(artifact.rowCount, 3)
        XCTAssertEqual(artifact.columnCount, 5)
        XCTAssertGreaterThan(artifact.byteCount, 0)
        XCTAssertEqual(try Data(contentsOf: source), sourceBytes)

        // 5. Round-trip parity: re-import the artifact and compare.
        let (reimportedHandle, reimported) = try await engine.importCSV(
            url: destination,
            config: CSVImportConfig()
        )
        XCTAssertEqual(reimported.rowCount, imported.rowCount)
        XCTAssertEqual(reimported.schema, imported.schema)

        let original = try await engine.preview(handle: handle, offset: 0, limit: 10)
        let roundTripped = try await engine.preview(handle: reimportedHandle, offset: 0, limit: 10)
        XCTAssertEqual(original.totalRows, roundTripped.totalRows)
        XCTAssertEqual(original.columns, roundTripped.columns)
        XCTAssertEqual(original.rows, roundTripped.rows)
    }

    // MARK: - Sampled vs exact on the representative fixture

    func testSampledVersusExactLabelingOnRepresentativeFixture() async throws {
        let engine = DataEngine(memoryBudgetBytes: 128 * 1024 * 1024)
        let source = fixtureURL("small.csv")
        let (handle, imported) = try await engine.importCSV(
            url: source,
            config: CSVImportConfig()
        )
        XCTAssertEqual(imported.rowCount, 10_000)
        XCTAssertFalse(imported.profileBasis.isSampled) // 10k < default 100k threshold

        let quickConfiguration = ProfilingConfiguration(quickRowThreshold: 1_000, quickSampleSize: 250)
        let sampled = try await engine.profileResult(
            handle: handle,
            request: ProfileRequest(mode: .quick, configuration: quickConfiguration)
        )
        XCTAssertTrue(sampled.basis.isSampled)
        XCTAssertEqual(sampled.basis.rowsTotal, 10_000)
        XCTAssertEqual(sampled.basis.rowsScanned, 250)
        XCTAssertTrue(sampled.profiles.allSatisfy { $0.statLabel.isSampled })
        XCTAssertTrue(sampled.profiles.allSatisfy { !$0.statLabel.isExact })
        XCTAssertEqual(sampled.profiles.first?.statLabel, ProfileStatistic.sampled(sample: 250, total: 10_000))

        let exact = try await engine.profileResult(
            handle: handle,
            request: ProfileRequest(mode: .full, configuration: quickConfiguration)
        )
        XCTAssertFalse(exact.basis.isSampled)
        XCTAssertEqual(exact.basis.rowsScanned, 10_000)
        XCTAssertTrue(exact.profiles.allSatisfy { $0.statLabel == .exact(10_000) })

        // The two configurations are cached independently.
        let cachedSampled = try await engine.profileResult(
            handle: handle,
            request: ProfileRequest(mode: .quick, configuration: quickConfiguration)
        )
        XCTAssertTrue(cachedSampled.fromCache)
        XCTAssertEqual(cachedSampled.basis.rowsScanned, 250)
    }

    // MARK: - Memory / handle contract

    func testMemoryHandleContractIntegration() async throws {
        let engine = DataEngine(memoryBudgetBytes: 1)
        let source = try writeTempFile(pipelineCSV)
        let first = try await engine.importCSV(url: source, config: CSVImportConfig()).handle
        let second = try await engine.importCSV(url: source, config: CSVImportConfig()).handle

        let evictedMeta = try await engine.runtimeMetadata(for: first)
        XCTAssertFalse(evictedMeta.isResident)
        XCTAssertEqual(evictedMeta.status, .stale)
        XCTAssertEqual(evictedMeta.result.rowCount, 3)
        let evictedRowCount = try await engine.rowCount(for: first)
        XCTAssertEqual(evictedRowCount, 3)

        do {
            _ = try await engine.preview(handle: first, offset: 0, limit: 5)
            XCTFail("Expected datasetEvicted")
        } catch let error as EngineError {
            guard case .datasetEvicted = error else { return XCTFail("Unexpected: \(error)") }
        }

        let reloaded = try await engine.reload(handle: first)
        XCTAssertTrue(reloaded.isResident)
        let page = try await engine.preview(handle: first, offset: 0, limit: 10)
        XCTAssertEqual(page.totalRows, 3)

        try await engine.pin(handle: first)
        let third = try await engine.importCSV(url: source, config: CSVImportConfig()).handle
        let pinnedMeta = try await engine.runtimeMetadata(for: first)
        XCTAssertTrue(pinnedMeta.isResident)

        let status = await engine.memoryStatus()
        XCTAssertEqual(status.pinnedDatasetCount, 1)
        XCTAssertTrue(status.isOverBudget)
        _ = second
        _ = third
    }

    // MARK: - Main-thread responsiveness

    /// Import, full profiling and export must not block the main actor
    /// (spec §3.5/§9.2). A ticker runs on the MainActor; if the engine did its
    /// work on the main actor, the tick count would stay at zero.
    @MainActor
    func testImportProfileExportDoNotBlockMainActor() async throws {
        let engine = DataEngine(memoryBudgetBytes: 128 * 1024 * 1024)
        let ticker = MainActorTicker()
        let source = fixtureURL("small.csv")
        let sourceBytes = try Data(contentsOf: source)

        // Import
        ticker.start()
        await Task.yield()
        ticker.reset()
        let (handle, imported) = try await engine.importCSV(
            url: source,
            config: CSVImportConfig()
        )
        ticker.stop()
        XCTAssertGreaterThan(ticker.ticks, 0, "import blocked the main actor")

        // Full profile
        ticker.start()
        await Task.yield()
        ticker.reset()
        let profiles = try await engine.profileResult(
            handle: handle,
            request: ProfileRequest(mode: .full)
        )
        ticker.stop()
        XCTAssertGreaterThan(ticker.ticks, 0, "profiling blocked the main actor")
        XCTAssertEqual(profiles.basis.rowsScanned, imported.rowCount)

        // Export
        let destination = try makeTempDir().appendingPathComponent("responsive.csv")
        ticker.start()
        await Task.yield()
        ticker.reset()
        let artifact = try await engine.exportCSV(
            handle: handle,
            to: destination,
            settings: CSVExportSettings()
        )
        ticker.stop()
        XCTAssertGreaterThan(ticker.ticks, 0, "export blocked the main actor")
        XCTAssertEqual(artifact.rowCount, imported.rowCount)

        // Source file unchanged by the export.
        XCTAssertEqual(try Data(contentsOf: source), sourceBytes)
    }
}

/// Ticker that proves the main actor is free while engine work runs elsewhere.
@MainActor
private final class MainActorTicker {
    private(set) var ticks = 0
    private var task: Task<Void, Never>?

    func start() {
        task = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                self?.ticks += 1
                try? await Task.sleep(nanoseconds: 500_000)
            }
        }
    }

    func reset() { ticks = 0 }

    func stop() {
        task?.cancel()
        task = nil
    }
}
