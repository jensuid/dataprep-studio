// DataPrep Studio — Explore (P2) tests: model ↔ engine contract.
//
// Golden path: import (partial + full) → pin → preview (cells, filter, sort) →
// quick/full profile → export (source protection, overwrite) and dataset
// lifecycle (evict / reload / source changed / source missing).

import XCTest
import Foundation
import Domain
import DataEngine
@testable import ExploreUI

@MainActor
final class ExploreModelTests: XCTestCase {

    // MARK: - Helpers

    private func makeDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ExploreUITests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    private func write(_ content: String, name: String = "orders.csv", in dir: URL) throws -> URL {
        let url = dir.appendingPathComponent(name)
        try content.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private func makeModel() -> ExploreModel {
        ExploreModel(
            engine: DataEngine(memoryBudgetBytes: 64 * 1024 * 1024),
            profilingConfiguration: ProfilingConfiguration(quickRowThreshold: 1_000, quickSampleSize: 100)
        )
    }

    /// 5 valid rows + 1 malformed row. Contains a null token (NA), an unquoted
    /// empty field, a quoted empty string, a quoted literal token and an invalid
    /// conversion value.
    private let ordersCSV = """
    order_id,total,status,note,items
    1,10.50,paid,gift wrap,2
    2,NA,refunded,"",unknown
    3,20.00,pending,,3
    4,5.00,paid,"NA",4
    5,7.00,paid,expedite,5
    broken,row,here
    """

    private var ordersConfig: CSVImportConfig {
        var config = CSVImportConfig()
        config.malformedRowPolicy = .skip
        config.columnTypeOverrides = ["items": .integer]
        config.invalidValuePolicy = .convertToNull
        return config
    }

    private func importedModel() async throws -> (model: ExploreModel, url: URL, dir: URL) {
        let dir = try makeDir()
        let url = try write(ordersCSV, in: dir)
        let model = makeModel()
        try await model.importFull(url: url, config: ordersConfig, name: "orders.csv")
        return (model, url, dir)
    }

    // MARK: - Golden path

    func testImportPinsActiveAndExposesMetadataOnly() async throws {
        let (model, _, _) = try await importedModel()

        XCTAssertEqual(model.sources.count, 1)
        XCTAssertEqual(model.activeSource?.name, "orders.csv")
        XCTAssertEqual(model.activeSource?.rowCount, 5)
        XCTAssertEqual(model.activeSource?.columnCount, 5)
        XCTAssertEqual(model.phase, .resident)
        XCTAssertTrue(model.activeSource?.isPinned == true)
        XCTAssertTrue(model.activeMetadata?.isPinned == true)
        XCTAssertEqual(model.activeSource?.report?.rowsRead, 6)
        XCTAssertEqual(model.activeSource?.report?.rowsImported, 5)
        XCTAssertEqual(model.activeSource?.report?.rowsSkipped, 1)
        XCTAssertEqual(Set(model.diagnostics.map(\.code)), ["malformedRow", "conversionFailed"])

        // UI state never holds a DataFrame (spec §5.3).
        let mirror = Mirror(reflecting: model)
        for child in mirror.children {
            let typeName = String(reflecting: type(of: child.value))
            XCTAssertFalse(typeName.contains("DataFrame"), "UI state leaked \(typeName)")
        }
        let handleCount = await model.engine.handleCount
        XCTAssertEqual(handleCount, 1)
    }

    func testPreviewCellsKeepNullEmptyInvalidDistinct() async throws {
        let (model, _, _) = try await importedModel()
        await model.capturePreviewNow()
        guard let page = model.page else { return XCTFail("no page") }

        XCTAssertEqual(page.columns, ["order_id", "total", "status", "note", "items"])
        XCTAssertEqual(page.totalRows, 5)
        XCTAssertEqual(page.rowIDs, [0, 1, 2, 3, 4])

        // Row 0: normal values.
        XCTAssertEqual(page.cells[0][3], .value("gift wrap"))
        // Row 1: NA null token, quoted empty string, invalid conversion.
        XCTAssertEqual(page.cells[1][1], .null)
        XCTAssertEqual(page.cells[1][3], .emptyString)
        XCTAssertEqual(page.cells[1][4], .invalid(original: "unknown"))
        // Row 2: unquoted empty field is null (emptyStringPolicy .missing).
        XCTAssertEqual(page.cells[2][3], .null)
        // Row 3: quoted "NA" is the literal text, not null (DEC-BRIEF-13).
        XCTAssertEqual(page.cells[3][3], .value("NA"))
    }

    func testFilterSortAndClearViewArePreviewOnly() async throws {
        let (model, _, _) = try await importedModel()
        await model.capturePreviewNow()
        let sourceOrder = model.page?.rowIDs

        model.setFiltersSortForSnapshot(
            filters: [PreviewFilter(column: "status", op: .equals, value: "paid")],
            sort: PreviewSort(column: "total", direction: .descending)
        )
        await model.capturePreviewNow()
        let filtered = model.page
        XCTAssertEqual(filtered?.totalRows, 3)
        // paid rows: 1 (10.5), 4 (5), 5 (7) → sorted desc by total.
        XCTAssertEqual(filtered?.cells.compactMap { $0[0] }, [.value("1"), .value("5"), .value("4")])
        XCTAssertTrue(model.isFiltered)
        XCTAssertNotNil(model.viewStripText)
        XCTAssertTrue(model.viewStripText?.contains("preview") == false)
        XCTAssertTrue(model.viewStripText?.contains("source unchanged") == true)

        model.clearView()
        await model.capturePreviewNow()
        XCTAssertEqual(model.page?.rowIDs, sourceOrder)
        XCTAssertEqual(model.page?.rowIDs, [0, 1, 2, 3, 4])
        XCTAssertNil(model.sort)
        XCTAssertTrue(model.filters.isEmpty)
    }

    func testNoMatchViewKeepsDataset() async throws {
        let (model, _, _) = try await importedModel()
        model.setFiltersSortForSnapshot(
            filters: [PreviewFilter(column: "status", op: .equals, value: "does-not-exist")],
            sort: nil
        )
        await model.capturePreviewNow()
        XCTAssertEqual(model.page?.totalRows, 0)
        XCTAssertEqual(model.page?.cells.count, 0)
        XCTAssertEqual(model.activeSource?.rowCount, 5, "the dataset is unchanged")
    }

    func testHiddenColumnsChangeProjectionOnly() async throws {
        let (model, _, _) = try await importedModel()
        model.toggleColumnVisibility("status")
        await model.capturePreviewNow()
        XCTAssertEqual(model.page?.columns, ["order_id", "total", "note", "items"])
        XCTAssertEqual(model.schema.map(\.name), ["order_id", "total", "status", "note", "items"])
        XCTAssertEqual(model.makeQuery().projection?.columnNames, ["order_id", "total", "note", "items"])
    }

    func testPartialPreviewReportInvariant() async throws {
        let dir = try makeDir()
        let url = try write(ordersCSV, in: dir)
        let model = makeModel()
        var config = ordersConfig
        config.previewRowLimit = 3
        try await model.importFull(url: url, config: config, name: "orders.csv")

        let report = try XCTUnwrap(model.activeSource?.report)
        XCTAssertTrue(report.isPartial)
        XCTAssertEqual(report.rowsRead, 6)
        XCTAssertEqual(report.rowsImported, 3)
        XCTAssertEqual(report.rowsSkipped, 1)
        XCTAssertEqual(report.rowsOmitted, 2)
        XCTAssertEqual(report.rowsAccountedFor, report.rowsRead)
        XCTAssertEqual(model.activeSource?.rowCount, 3)
        XCTAssertTrue(model.activeSource?.isPartial == true)
    }

    // MARK: - Profile basis

    func testQuickSampledAndFullExactLabels() async throws {
        let (model, _, _) = try await importedModel()
        let sampledConfig = ProfilingConfiguration(quickRowThreshold: 1, quickSampleSize: 2)
        await model.captureQuickProfileNow(configuration: sampledConfig)
        let quick = try XCTUnwrap(model.profileResult)
        XCTAssertEqual(model.profileMode, .quick)
        XCTAssertTrue(quick.basis.isSampled)
        XCTAssertEqual(quick.basis.rowsScanned, 2)
        XCTAssertEqual(quick.basis.rowsTotal, 5)
        let sampledProfile = try XCTUnwrap(quick.profiles.first { $0.columnName == "total" })
        XCTAssertTrue(sampledProfile.statLabel.isSampled)
        XCTAssertFalse(sampledProfile.min.isExact)
        XCTAssertTrue(ProfilePresentation(quick).chipText.hasPrefix("sampled"))
        XCTAssertTrue(ProfilePresentation(quick).statisticText(sampledProfile.min, type: .decimal).hasPrefix("~"))

        await model.captureFullProfileNow()
        let full = try XCTUnwrap(model.profileResult)
        XCTAssertEqual(model.profileMode, .full)
        XCTAssertFalse(full.basis.isSampled)
        XCTAssertEqual(full.basis.rowsScanned, 5)
        XCTAssertEqual(ProfilePresentation(full).chipText, "exact 5 / 5")
        XCTAssertTrue(full.profiles.allSatisfy { $0.statLabel.isExact })
    }

    // MARK: - Pin / evict / reload

    func testActiveDatasetMustStayPinned() async throws {
        let (model, _, _) = try await importedModel()
        let active = try XCTUnwrap(model.activeHandle)

        await model.togglePin(handle: active)
        XCTAssertTrue(model.activeSource?.isPinned == true)
        XCTAssertEqual(model.statusMessage?.kind, .info)

        await model.evict(handle: active)
        XCTAssertEqual(model.phase, .resident)
        XCTAssertTrue(model.activeSource?.isResident == true)
        XCTAssertEqual(model.statusMessage?.kind, .warning)
        let metadata = try await model.engine.runtimeMetadata(for: active)
        XCTAssertTrue(metadata.isResident)
    }

    func testEvictReloadAndSourceSafetyStates() async throws {
        let dir = try makeDir()
        let firstURL = try write(ordersCSV, in: dir)
        let secondURL = try write("a,b\n1,2\n", name: "second.csv", in: dir)

        let model = makeModel()
        try await model.importFull(url: firstURL, config: ordersConfig, name: "orders.csv")
        let first = try XCTUnwrap(model.activeHandle)
        try await model.importFull(url: secondURL, config: CSVImportConfig(), name: "second.csv")
        let second = try XCTUnwrap(model.activeHandle)

        // Switching pinned the new dataset first and unpinned the old one.
        XCTAssertTrue(model.sources.first { $0.handle == second }?.isPinned == true)
        XCTAssertFalse(model.sources.first { $0.handle == first }?.isPinned == true)

        await model.evict(handle: first)
        let evicted = try XCTUnwrap(model.sources.first { $0.handle == first })
        XCTAssertFalse(evicted.isResident)
        XCTAssertEqual(evicted.metadata.status, .stale)
        XCTAssertEqual(evicted.metadata.result.rowCount, 5)
        XCTAssertEqual(evicted.rowCount, 5)

        await model.select(handle: first)
        XCTAssertEqual(model.phase, .evicted)
        XCTAssertNil(model.page)
        XCTAssertNil(model.profileResult)
        XCTAssertFalse(model.sources.first { $0.handle == second }?.isPinned ?? true)

        await model.reload(handle: first)
        await model.capturePreviewNow()
        XCTAssertEqual(model.phase, .resident)
        XCTAssertTrue(model.activeSource?.isPinned == true)
        XCTAssertEqual(model.page?.totalRows, 5)

        // Source changed: evict, mutate the file, reload → rejected.
        _ = try await model.importFull(url: secondURL, config: CSVImportConfig(), name: "second.csv")
        await model.evict(handle: first)
        try append("tampered\n", to: firstURL)
        await model.select(handle: first)
        await model.reload(handle: first)
        guard case .sourceChanged = model.phase else {
            return XCTFail("expected sourceChanged, got \(model.phase)")
        }

        // Source missing: remove the file, reload → rejected with a distinct state.
        try FileManager.default.removeItem(at: firstURL)
        await model.reload(handle: first)
        guard case .sourceMissing = model.phase else {
            return XCTFail("expected sourceMissing, got \(model.phase)")
        }
    }

    func testMemoryStatusTracksPinnedAndEvicted() async throws {
        let dir = try makeDir()
        let firstURL = try write(ordersCSV, in: dir)
        let secondURL = try write("a,b\n1,2\n", name: "second.csv", in: dir)
        let model = makeModel()
        try await model.importFull(url: firstURL, config: ordersConfig, name: "orders.csv")
        let first = try XCTUnwrap(model.activeHandle)
        try await model.importFull(url: secondURL, config: CSVImportConfig(), name: "second.csv")
        await model.evict(handle: first)
        await model.refreshMemoryNow()

        XCTAssertEqual(model.memory?.residentDatasetCount, 1)
        XCTAssertEqual(model.memory?.evictedDatasetCount, 1)
        XCTAssertEqual(model.memory?.pinnedDatasetCount, 1)
        XCTAssertEqual(model.pinnedCount, 1)
        XCTAssertEqual(model.evictedCount, 1)
    }

    // MARK: - Export

    func testExportSuccessOverwriteAndSourceProtection() async throws {
        let (model, sourceURL, dir) = try await importedModel()
        let sourceBytes = try Data(contentsOf: sourceURL)
        let destination = dir.appendingPathComponent("orders_clean.csv")

        let maybeContext = await model.exportContext()
        let context = try XCTUnwrap(maybeContext)
        XCTAssertEqual(context.rowCount, 5)
        let draft = ExportDraft(context: context, engine: model.engine)
        draft.setDestination(destination)
        XCTAssertTrue(draft.canExport)
        XCTAssertEqual(draft.effectiveQuote, "\"")
        XCTAssertFalse(draft.nullAutomaticLabel.isEmpty)

        await draft.export()
        let artifact = try XCTUnwrap(draft.artifact)
        XCTAssertEqual(artifact.rowCount, 5)
        XCTAssertEqual(artifact.columnCount, 5)
        XCTAssertGreaterThan(artifact.byteCount, 0)
        XCTAssertEqual(try Data(contentsOf: sourceURL), sourceBytes, "source must never change")

        // Overwrite is a separate confirmation, never implicit.
        await draft.export()
        XCTAssertTrue(draft.awaitingOverwrite)
        XCTAssertNil(draft.errorMessage)
        await draft.confirmReplace()
        XCTAssertNotNil(draft.artifact)
        XCTAssertFalse(draft.awaitingOverwrite)

        // Source protection: the UI disables the action before the call.
        draft.setDestination(sourceURL)
        XCTAssertTrue(draft.sourceBlocked)
        XCTAssertFalse(draft.canExport)
        await draft.export()
        XCTAssertNil(draft.artifact)
        XCTAssertEqual(try Data(contentsOf: sourceURL), sourceBytes)
    }

    func testExportValidationRejectsSeparatorCollisions() async throws {
        let (model, _, dir) = try await importedModel()
        let maybeContext = await model.exportContext()
        let context = try XCTUnwrap(maybeContext)
        let draft = ExportDraft(context: context, engine: model.engine)
        draft.setDestination(dir.appendingPathComponent("out.csv"))
        XCTAssertNil(draft.validationMessage)

        draft.decimalSeparator = ","
        draft.validate()
        XCTAssertNotNil(draft.validationMessage)
        XCTAssertFalse(draft.canExport)
    }

    // MARK: - Import draft

    func testImportDraftPreviewAndStaleMarker() async throws {
        let dir = try makeDir()
        let url = try write(ordersCSV, in: dir)
        let engine = DataEngine(memoryBudgetBytes: 64 * 1024 * 1024)
        let draft = ImportDraft(engine: engine, initialURL: url, initialConfig: ordersConfig)
        draft.prepareIfNeeded()
        XCTAssertEqual(draft.fileInfo?.name, "orders.csv")
        XCTAssertFalse(draft.isPreviewRunning)

        await draft.capturePreviewForSnapshot()
        let result = try XCTUnwrap(draft.previewResult)
        XCTAssertEqual(result.report.rowsImported, 5)
        XCTAssertTrue(result.report.isPartial == false)
        XCTAssertFalse(draft.previewIsStale)
        XCTAssertNotNil(draft.previewRows)

        draft.config.hasHeader = false
        draft.configChanged()
        XCTAssertTrue(draft.previewIsStale)
        XCTAssertTrue(draft.canPreview)

        draft.finishAndCleanup()
        draft.cancelAndCleanup()
    }

    func testImportDraftEmptyFileError() async throws {
        let dir = try makeDir()
        let url = try write("", name: "empty.csv", in: dir)
        let draft = ImportDraft(engine: DataEngine(), initialURL: url, initialConfig: CSVImportConfig())
        draft.prepareIfNeeded()
        XCTAssertEqual(draft.fileError, "This file is empty.")

        await draft.capturePreviewForSnapshot()
        XCTAssertNotNil(draft.banner)
        XCTAssertEqual(draft.banner?.kind, .error)
    }

    // MARK: - Utilities

    private func append(_ text: String, to url: URL) throws {
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(text.utf8))
    }
}
