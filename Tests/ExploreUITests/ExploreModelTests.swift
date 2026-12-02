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

// MARK: - Gate round 1 remediation regressions (contract reviewer M-01..M-05)

@MainActor
final class GateRemediationTests: XCTestCase {

    private func makeDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GateRemediation-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    private func write(_ text: String, _ name: String, in dir: URL) throws -> URL {
        let url = dir.appendingPathComponent(name)
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private let csv = "order_id,status,total\n1,paid,10.5\n2,refunded,3.0\n3,paid,7.5\n"

    /// M-01: reloading a non-active dataset must not switch datasets or wipe the
    /// active preview when the source is missing/changed.
    func testReloadNonActiveDatasetDoesNotDisturbActiveView() async throws {
        let dir = try makeDir()
        let a = try write(csv, "a.csv", in: dir)
        let b = try write(csv, "b.csv", in: dir)
        let model = ExploreModel(engine: DataEngine(memoryBudgetBytes: 64 * 1024 * 1024))
        try await model.importFull(url: a, config: CSVImportConfig(), name: "a.csv")
        let aHandle = try XCTUnwrap(model.activeHandle)
        try await model.importFull(url: b, config: CSVImportConfig(), name: "b.csv")
        let bHandle = try XCTUnwrap(model.activeHandle)
        await model.capturePreviewNow()
        let activePageRows = model.page?.totalRows
        XCTAssertEqual(model.phase, .resident)

        await model.evict(handle: aHandle)
        try FileManager.default.removeItem(at: a)
        await model.reload(handle: aHandle)

        XCTAssertEqual(model.activeHandle, bHandle)
        XCTAssertEqual(model.phase, .resident)
        XCTAssertEqual(model.page?.totalRows, activePageRows)
        XCTAssertEqual(model.statusMessage?.kind, .warning)
        XCTAssertFalse(model.sources.first { $0.handle == aHandle }?.isResident ?? true)
    }

    /// M-02: switching datasets resets filters/sort; a filter from the previous
    /// schema must not poison the new preview.
    func testSelectResetsFilterFromPreviousSchema() async throws {
        let dir = try makeDir()
        let orders = try write(csv, "orders.csv", in: dir)
        let other = try write("a,b\n1,2\n", "other.csv", in: dir)
        let model = ExploreModel(engine: DataEngine(memoryBudgetBytes: 64 * 1024 * 1024))
        try await model.importFull(url: orders, config: CSVImportConfig(), name: "orders.csv")
        let ordersHandle = try XCTUnwrap(model.activeHandle)
        model.setFiltersSortForSnapshot(
            filters: [PreviewFilter(column: "status", op: .equals, value: "paid")],
            sort: PreviewSort(column: "total")
        )
        _ = try await model.importFull(url: other, config: CSVImportConfig(), name: "other.csv")
        let otherHandle = try XCTUnwrap(model.activeHandle)
        await model.select(handle: ordersHandle)
        XCTAssertEqual(model.activeHandle, ordersHandle)
        await model.capturePreviewNow()
        XCTAssertEqual(model.page?.totalRows, 3)
        model.setFiltersSortForSnapshot(
            filters: [PreviewFilter(column: "status", op: .equals, value: "paid")],
            sort: nil
        )
        await model.select(handle: otherHandle)
        XCTAssertEqual(model.activeHandle, otherHandle)
        XCTAssertTrue(model.filters.isEmpty)
        XCTAssertNil(model.sort)
        XCTAssertNil(model.previewError)
    }

    /// M-03: automatic budget eviction must be visible to the sidebar, not just
    /// in the engine.
    func testAutomaticBudgetEvictionRefreshesSidebarMetadata() async throws {
        let dir = try makeDir()
        var big = "id,name,note\n"
        for i in 1...200 { big += "\(i),name_\(i),note \(i) lorem ipsum dolor sit amet\n" }
        let a = try write(big, "a.csv", in: dir)
        let b = try write(big, "b.csv", in: dir)
        let model = ExploreModel(engine: DataEngine(memoryBudgetBytes: 4 * 1024))
        try await model.importFull(url: a, config: CSVImportConfig(), name: "a.csv")
        let aHandle = try XCTUnwrap(model.activeHandle)
        try await model.importFull(url: b, config: CSVImportConfig(), name: "b.csv")

        let aSource = try XCTUnwrap(model.sources.first { $0.handle == aHandle })
        XCTAssertFalse(aSource.isResident, "auto-evicted dataset must not claim to be resident")
        let engineMetadata = try await model.engine.runtimeMetadata(for: aHandle)
        XCTAssertFalse(engineMetadata.isResident)

        await model.select(handle: aHandle)
        XCTAssertEqual(model.phase, .evicted)
        XCTAssertNil(model.page)
    }

    /// M-05: exporting a partial dataset must carry the partial warning.
    func testPartialDatasetExportIsLabelled() async throws {
        let dir = try makeDir()
        var rows = "order_id,status,total\n"
        for i in 1...10 { rows += "\(i),paid,\(i).0\n" }
        let url = try write(rows, "partial.csv", in: dir)
        let model = ExploreModel(engine: DataEngine(memoryBudgetBytes: 64 * 1024 * 1024))
        var config = CSVImportConfig()
        config.previewRowLimit = 4
        try await model.importFull(url: url, config: config, name: "partial.csv")
        XCTAssertTrue(model.activeSource?.isPartial == true)

        let maybeContext = await model.exportContext()
        let context = try XCTUnwrap(maybeContext)
        XCTAssertTrue(context.isPartial)
        XCTAssertEqual(context.rowsRead, 10)
        let draft = ExportDraft(context: context, engine: model.engine)
        XCTAssertTrue(draft.isPartial)
        XCTAssertEqual(draft.partialWarning?.contains("Partial dataset"), true)
        XCTAssertEqual(draft.artifact == nil, true)
        draft.setDestination(dir.appendingPathComponent("partial_clean.csv"))
        await draft.export()
        XCTAssertEqual(draft.artifact?.rowCount, 4)
    }

    /// Custom delimiter must actually be selectable from the "Other" option.
    func testCustomDelimiterSelection() {
        let draft = ImportDraft(engine: DataEngine(), initialConfig: CSVImportConfig())
        XCTAssertFalse(draft.usesCustomDelimiter)
        draft.setDelimiterChoice(.other)
        XCTAssertTrue(draft.usesCustomDelimiter)
        draft.setCustomDelimiter("^")
        XCTAssertEqual(draft.config.delimiter, "^")
        draft.setDelimiterChoice(.semicolon)
        XCTAssertFalse(draft.usesCustomDelimiter)
        XCTAssertEqual(draft.config.delimiter, ";")
    }
}

// MARK: - Gate round 2 remediation (REM-6)

@MainActor
final class GateRound2RemediationTests: XCTestCase {
    private func makeDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GateR2-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    private func write(_ text: String, _ name: String, in dir: URL) throws -> URL {
        let url = dir.appendingPathComponent(name)
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private let csv = "order_id,status,total\n1,paid,10.5\n2,refunded,3.0\n3,paid,7.5\n"

    /// M-02R: switching to an evicted tombstone (and then reloading it) must
    /// reset view state from the previous schema.
    func testEvictedSwitchAndReloadResetFilters() async throws {
        let dir = try makeDir()
        let a = try write(csv, "a.csv", in: dir)
        let b = try write("x,y\n1,2\n", "b.csv", in: dir)
        let model = ExploreModel(engine: DataEngine(memoryBudgetBytes: 64 * 1024 * 1024))
        try await model.importFull(url: a, config: CSVImportConfig(), name: "a.csv")
        let aHandle = try XCTUnwrap(model.activeHandle)
        try await model.importFull(url: b, config: CSVImportConfig(), name: "b.csv")
        model.setFiltersSortForSnapshot(
            filters: [PreviewFilter(column: "status", op: .equals, value: "paid")],
            sort: PreviewSort(column: "total")
        )
        await model.evict(handle: aHandle)
        await model.select(handle: aHandle)
        XCTAssertEqual(model.phase, .evicted)
        XCTAssertTrue(model.filters.isEmpty, "evicted switch must clear the previous schema's filters")
        XCTAssertNil(model.sort)
        XCTAssertNil(model.profileResult)
        XCTAssertFalse(model.isProfileRunning)

        await model.reload(handle: aHandle)
        await model.capturePreviewNow()
        XCTAssertEqual(model.phase, .resident)
        XCTAssertTrue(model.filters.isEmpty)
        XCTAssertNil(model.previewError)
        XCTAssertEqual(model.page?.totalRows, 3)
    }

    /// B-01 (round 2): a folder destination is rejected and can never reach the
    /// overwrite step.
    func testFolderDestinationIsRejected() async throws {
        let dir = try makeDir()
        let source = try write(csv, "a.csv", in: dir)
        let model = ExploreModel(engine: DataEngine())
        try await model.importFull(url: source, config: CSVImportConfig(), name: "a.csv")
        let maybeContext = await model.exportContext()
        let context = try XCTUnwrap(maybeContext)
        let folder = dir.appendingPathComponent("folder", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let draft = ExportDraft(context: context, engine: model.engine)
        draft.setDestination(folder)
        XCTAssertTrue(draft.destinationIsDirectory)
        XCTAssertFalse(draft.canExport)
        XCTAssertNotNil(draft.validationMessage)
        XCTAssertNil(draft.existingFileInfo, "a folder must not look like an existing file")
        await draft.export()
        XCTAssertNil(draft.artifact)
        XCTAssertFalse(draft.awaitingOverwrite)

        // Engine-level guard as well (defense in depth).
        do {
            _ = try await model.engine.exportCSV(handle: context.handle, to: folder, settings: CSVExportSettings())
            XCTFail("engine must reject a directory destination")
        } catch let error as EngineError {
            guard case .invalidOperation = error else { return XCTFail("unexpected engine error \(error)") }
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.path))
    }

    /// B-02 (round 1) regression: a preview of a file smaller than the limit is
    /// labelled `preview`, never `partial`.
    func testSmallFilePreviewIsNotLabelledPartial() async throws {
        let dir = try makeDir()
        let url = try write(csv, "small.csv", in: dir)
        let draft = ImportDraft(engine: DataEngine(), initialURL: url, initialConfig: CSVImportConfig())
        draft.prepareIfNeeded()
        await draft.capturePreviewForSnapshot()
        let result = try XCTUnwrap(draft.previewResult)
        XCTAssertFalse(result.report.isPartial)
        XCTAssertEqual(draft.previewCountsLine, "preview · 3 loaded / 3 read")
        XCTAssertEqual(draft.previewIsPartial, false)
    }

    /// Profile running state must not survive a dataset switch.
    func testProfileRunningStateResetsOnSwitch() async throws {
        let dir = try makeDir()
        let a = try write(csv, "a.csv", in: dir)
        let b = try write("x,y\n1,2\n", "b.csv", in: dir)
        let model = ExploreModel(engine: DataEngine())
        try await model.importFull(url: a, config: CSVImportConfig(), name: "a.csv")
        let aHandle = try XCTUnwrap(model.activeHandle)
        try await model.importFull(url: b, config: CSVImportConfig(), name: "b.csv")
        model.setProfileRunningForSnapshot(
            progress: ProfileProgress(completedColumns: 2, totalColumns: 10, fraction: 0.2),
            running: true
        )
        await model.select(handle: aHandle)
        XCTAssertFalse(model.isProfileRunning)
        XCTAssertNil(model.profileProgress)
    }
}
