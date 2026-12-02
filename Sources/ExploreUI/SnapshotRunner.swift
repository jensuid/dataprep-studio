// DataPrep Studio — Explore (P2): snapshot runner for UI evidence.
//
// Renders real SwiftUI views through AppKit (`NSHostingView` +
// `cacheDisplay`), so native controls (fields, pickers, checkboxes) and the
// custom focus ring are captured exactly as the app draws them. Output is
// 1:1 logical pixels at 1280×820 / 1100×700 (and sheet sizes).
//
// Usage: swift run DataPrepApp --snapshots [--output <directory>]

import Foundation
import SwiftUI
import AppKit
import Domain
import DataEngine

public enum SnapshotRunner {
    public static func run() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let delegate = SnapshotAppDelegate()
        app.delegate = delegate
        app.run()
    }
}

private final class SnapshotAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { @MainActor in
            do {
                try await SnapshotJob().run()
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("snapshot failed: \(error)\n".utf8))
                exit(1)
            }
        }
    }
}

@MainActor
private final class SnapshotJob {
    private let outputDirectory: URL
    private let workingDirectory: URL
    private var written: [String] = []

    init() {
        var output = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("docs/phase-2/ui-evidence", isDirectory: true)
        let arguments = CommandLine.arguments
        if let index = arguments.firstIndex(of: "--output"), index + 1 < arguments.count {
            output = URL(fileURLWithPath: arguments[index + 1])
        }
        self.outputDirectory = output
        self.workingDirectory = URL(fileURLWithPath: "/tmp/dataprep-ui-fixtures", isDirectory: true)
    }

    func run() async throws {
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: workingDirectory)
        try FileManager.default.createDirectory(at: workingDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workingDirectory) }

        print("snapshot: output \(outputDirectory.path)")
        let fixtures = try SnapshotFixture.writeAll(to: workingDirectory)

        // S0 — empty workspace (before any import).
        let empty = ExploreModel(engine: DataEngine())
        await capture(ExploreRootView(model: empty), size: designSize, scheme: .light, name: "01-empty-1280x820-light.png")
        await capture(ExploreRootView(model: empty), size: designSize, scheme: .dark, name: "02-empty-1280x820-dark.png")

        // Explore workspace.
        let engine = DataEngine(memoryBudgetBytes: 64 * 1024 * 1024, maxPreviewRows: 500)
        let model = ExploreModel(engine: engine, profilingConfiguration: SnapshotFixture.sampledProfiling)

        _ = try await model.importFull(url: fixtures.customers, config: SnapshotFixture.customersConfig, name: "customers.csv")
        let returns = try await model.importFull(url: fixtures.returns, config: SnapshotFixture.returnsConfig, name: "returns_2025.csv")
        let orders = try await model.importFull(url: fixtures.orders, config: SnapshotFixture.ordersConfig, name: "orders.csv")

        print("snapshot: orders conversions \(orders.report.conversions.map { "\($0.column):\($0.failed)" }) diagnostics \(model.diagnostics.map(\.code))")
        print("snapshot: sources \(model.sources.map { "\($0.name)[pinned=\($0.isPinned),resident=\($0.isResident)]" })")
        if let customersHandle = model.sources.first(where: { $0.name == "customers.csv" })?.handle {
            await model.evict(handle: customersHandle)
        }
        await model.captureQuickProfileNow(configuration: SnapshotFixture.sampledProfiling)
        await model.refreshMemoryNow()

        model.setFiltersSortForSnapshot(
            filters: [PreviewFilter(column: "status", op: .equals, value: "paid")],
            sort: PreviewSort(column: "total", direction: .descending)
        )
        await model.capturePreviewNow()
        if let page = model.page, page.rowIDs.count > 3 {
            let rowID = page.rowIDs[3]
            model.setSelectionForSnapshot(
                rowIDs: [rowID],
                focused: CellFocus(rowID: rowID, column: "status"),
                column: "status"
            )
        }
        model.inspectorTab = .profile

        await capture(ExploreRootView(model: model), size: designSize, scheme: .light, name: "03-workspace-1280x820-light.png")
        await capture(ExploreRootView(model: model), size: designSize, scheme: .dark, name: "04-workspace-1280x820-dark.png")
        await capture(ExploreRootView(model: model), size: minSize, scheme: .light, name: "05-workspace-1100x700-light.png")
        await capture(ExploreRootView(model: model), size: minSize, scheme: .dark, name: "06-workspace-1100x700-dark.png")

        // Full profile — exact.
        await model.captureFullProfileNow()
        model.setFiltersSortForSnapshot(filters: [], sort: nil)
        await model.capturePreviewNow()
        model.setSelectionForSnapshot(rowIDs: [], focused: nil, column: "status")
        await capture(ExploreRootView(model: model), size: designSize, scheme: .light, name: "07-workspace-exact-profile-light.png")

        // Full profile — running + cancelled on top of the quick sampled profile.
        await model.captureQuickProfileNow(configuration: SnapshotFixture.sampledProfiling)
        model.setProfileRunningForSnapshot(
            progress: ProfileProgress(completedColumns: 4, totalColumns: 12, fraction: 4.0 / 12.0),
            running: true
        )
        await capture(ExploreRootView(model: model), size: designSize, scheme: .light, name: "08-profile-full-running-light.png")
        model.setProfileRunningForSnapshot(progress: nil, running: false)
        model.setProfileNoticeForSnapshot(.cancelled)
        await capture(ExploreRootView(model: model), size: designSize, scheme: .light, name: "09-profile-full-cancelled-light.png")
        model.setProfileNoticeForSnapshot(nil)

        // Diagnostics tab (badge counts codes, not items).
        model.inspectorTab = .diagnostics
        await capture(ExploreRootView(model: model), size: designSize, scheme: .light, name: "10-diagnostics-light.png")
        model.inspectorTab = .profile

        // No-match filter state.
        model.setFiltersSortForSnapshot(
            filters: [PreviewFilter(column: "status", op: .equals, value: "does-not-exist")],
            sort: nil
        )
        await model.capturePreviewNow()
        await capture(ExploreRootView(model: model), size: designSize, scheme: .light, name: "11-no-match-light.png")

        // Partial preview dataset (banner + Load full file).
        model.setFiltersSortForSnapshot(filters: [], sort: nil)
        await model.select(handle: returns.handle)
        await model.capturePreviewNow()
        await capture(ExploreRootView(model: model), size: designSize, scheme: .light, name: "12-partial-preview-light.png")

        // Evicted dataset (metadata only).
        await model.select(handle: orders.handle)
        await model.capturePreviewNow()
        if let customersHandle = model.sources.first(where: { $0.name == "customers.csv" })?.handle {
            await model.select(handle: customersHandle)
        }
        await capture(ExploreRootView(model: model), size: designSize, scheme: .light, name: "13-evicted-light.png")

        // Source changed (real reload rejection).
        if let customersHandle = model.sources.first(where: { $0.name == "customers.csv" })?.handle {
            try "tampered\n".appendToFile(at: fixtures.customers)
            await model.reload(handle: customersHandle)
            await capture(ExploreRootView(model: model), size: designSize, scheme: .light, name: "14-source-changed-light.png")
        }

        // Source missing (real reload rejection).
        if let returnsHandle = model.sources.first(where: { $0.name == "returns_2025.csv" })?.handle {
            await model.evict(handle: returnsHandle)
            try? FileManager.default.removeItem(at: fixtures.returns)
            await model.select(handle: returnsHandle)
            await model.reload(handle: returnsHandle)
            await capture(ExploreRootView(model: model), size: designSize, scheme: .light, name: "15-source-missing-light.png")
        }

        // Import sheet — empty, preview, error, focus ring.
        let sheetEngine = DataEngine(memoryBudgetBytes: 64 * 1024 * 1024)
        let emptyDraft = ImportDraft(engine: sheetEngine, initialURL: fixtures.orders, initialConfig: SnapshotFixture.ordersConfig)
        emptyDraft.prepareIfNeeded()
        await capture(
            ImportSheetView(draft: emptyDraft, demoFocusRingEnabled: false, onFinished: { _, _, _ in }, onClose: {}),
            size: DesignTokens.Sheet.importSize,
            scheme: .light,
            name: "16-import-sheet-empty-light.png"
        )
        await capture(
            ImportSheetView(draft: emptyDraft, demoFocusRingEnabled: true, onFinished: { _, _, _ in }, onClose: {}),
            size: DesignTokens.Sheet.importSize,
            scheme: .light,
            name: "17-import-sheet-focus-light.png"
        )

        let previewDraft = ImportDraft(engine: sheetEngine, initialURL: fixtures.orders, initialConfig: SnapshotFixture.ordersConfig)
        previewDraft.prepareIfNeeded()
        await previewDraft.capturePreviewForSnapshot()
        print("snapshot: import draft stale=\(previewDraft.previewIsStale) preview=\(previewDraft.previewResult != nil)")
        await capture(
            ImportSheetView(draft: previewDraft, demoFocusRingEnabled: false, onFinished: { _, _, _ in }, onClose: {}),
            size: DesignTokens.Sheet.importSize,
            scheme: .light,
            name: "18-import-sheet-preview-light.png"
        )
        await capture(
            ImportSheetView(draft: previewDraft, demoFocusRingEnabled: false, onFinished: { _, _, _ in }, onClose: {}),
            size: DesignTokens.Sheet.importSize,
            scheme: .dark,
            name: "19-import-sheet-preview-dark.png"
        )
        previewDraft.present(error: ImportError.malformedRow(line: 4_201, expectedColumns: 12, actualColumns: 13))
        await capture(
            ImportSheetView(draft: previewDraft, demoFocusRingEnabled: false, onFinished: { _, _, _ in }, onClose: {}),
            size: DesignTokens.Sheet.importSize,
            scheme: .light,
            name: "20-import-sheet-error-light.png"
        )

        // Export sheet — form, source protection, overwrite, success.
        await model.select(handle: orders.handle)
        await model.captureQuickProfileNow(configuration: SnapshotFixture.sampledProfiling)
        model.setSelectionForSnapshot(rowIDs: [], focused: nil, column: "discount")
        await model.refreshMemoryNow()
        guard let context = await model.exportContext() else { throw SnapshotError.missingExportContext }
        let export = ExportDraft(context: context, engine: engine)
        export.setDestination(workingDirectory.appendingPathComponent("orders_clean.csv"))
        await capture(
            ExportSheetView(draft: export, onClose: {}),
            size: DesignTokens.Sheet.exportSize,
            scheme: .light,
            name: "21-export-sheet-light.png"
        )

        export.setDestination(fixtures.orders)
        await capture(
            ExportSheetView(draft: export, onClose: {}),
            size: DesignTokens.Sheet.exportSize,
            scheme: .light,
            name: "22-export-source-protection-light.png"
        )

        let existing = workingDirectory.appendingPathComponent("orders_clean.csv")
        try "existing export\n".write(to: existing, atomically: true, encoding: .utf8)
        export.setDestination(existing)
        await export.export()
        await capture(
            ExportSheetView(draft: export, demoFocusRingEnabled: true, onClose: {}),
            size: DesignTokens.Sheet.exportSize,
            scheme: .light,
            name: "23-export-overwrite-light.png"
        )

        await export.confirmReplace()
        await capture(
            ExportSheetView(draft: export, onClose: {}),
            size: DesignTokens.Sheet.exportSize,
            scheme: .light,
            name: "24-export-success-light.png"
        )

        // 25 — quarantine policy > 0 (P0).
        var quarantineConfig = SnapshotFixture.ordersConfig
        quarantineConfig.malformedRowPolicy = .quarantine
        let quarantineDraft = ImportDraft(engine: sheetEngine, initialURL: fixtures.orders, initialConfig: quarantineConfig)
        quarantineDraft.prepareIfNeeded()
        await quarantineDraft.capturePreviewForSnapshot()
        await capture(
            ImportSheetView(draft: quarantineDraft, onFinished: { _, _, _ in }, onClose: {}),
            size: DesignTokens.Sheet.importSize,
            scheme: .light,
            name: "25-import-quarantine-light.png"
        )

        // 26 — empty-string cell visible (note column) and null in the same view.
        await model.select(handle: orders.handle)
        model.setFiltersSortForSnapshot(
            filters: [],
            sort: nil,
            hidden: ["customer_id", "total", "discount", "items", "order_date", "city", "channel", "priority", "updated_at"]
        )
        await model.capturePreviewNow()
        if let page = model.page,
           let noteIndex = page.columns.firstIndex(of: "note"),
           let rowIndex = page.cells.firstIndex(where: { $0[safe: noteIndex] == .emptyString }) {
            let rowID = page.rowIDs[rowIndex]
            model.setSelectionForSnapshot(
                rowIDs: [rowID],
                focused: CellFocus(rowID: rowID, column: "note"),
                column: "note"
            )
        }
        await capture(ExploreRootView(model: model), size: designSize, scheme: .light, name: "26-preview-empty-string-light.png")

        // 27 — diagnostics empty (clean import). Recreate the fixtures first:
        // the lifecycle snapshots above deliberately mutated/deleted customers
        // and returns to reach the real source-changed/missing states.
        _ = try SnapshotFixture.writeAll(to: workingDirectory)

        let cleanEngine = DataEngine(memoryBudgetBytes: 64 * 1024 * 1024)
        let cleanModel = ExploreModel(engine: cleanEngine)
        _ = try await cleanModel.importFull(url: fixtures.customers, config: SnapshotFixture.customersConfig, name: "customers.csv")
        await cleanModel.capturePreviewNow()
        cleanModel.inspectorTab = .diagnostics
        await capture(ExploreRootView(model: cleanModel), size: designSize, scheme: .light, name: "27-diagnostics-empty-light.png")

        // 28 — real over-budget banner (engine budget 1 KB, dataset exceeds it).
        let overEngine = DataEngine(memoryBudgetBytes: 1_024)
        let overModel = ExploreModel(engine: overEngine)
        _ = try await overModel.importFull(url: fixtures.customers, config: SnapshotFixture.customersConfig, name: "customers.csv")
        await overModel.capturePreviewNow()
        await overModel.refreshMemoryNow()
        await capture(ExploreRootView(model: overModel), size: designSize, scheme: .light, name: "28-over-budget-light.png")

        // 29 — reload in flight (state set from the production view contract).
        model.setPhaseForSnapshot(.reloading)
        await capture(ExploreRootView(model: model), size: designSize, scheme: .light, name: "29-reload-running-light.png")
        model.setPhaseForSnapshot(.resident)

        // 30 — real export write failure: read-only parent directory.
        await model.captureQuickProfileNow(configuration: SnapshotFixture.sampledProfiling)
        if let context = await model.exportContext() {
            let readOnlyDir = URL(fileURLWithPath: "/tmp/dataprep-ui-readonly", isDirectory: true)
            try? FileManager.default.removeItem(at: readOnlyDir)
            try FileManager.default.createDirectory(at: readOnlyDir, withIntermediateDirectories: true)
            try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: readOnlyDir.path)
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: readOnlyDir.path) }
            let failing = ExportDraft(context: context, engine: engine)
            failing.setDestination(readOnlyDir.appendingPathComponent("orders_clean.csv"))
            await failing.export()
            await capture(
                ExportSheetView(draft: failing, onClose: {}),
                size: DesignTokens.Sheet.exportSize,
                scheme: .light,
                name: "30-export-write-failure-light.png"
            )
        }

        // 31 — policies: null tokens, empty-string, malformed, invalid-value.
        previewDraft.dismissBanner()
        await capture(
            ImportSheetView(
                draft: previewDraft,
                demoScrollAnchor: "form-malformed",
                onFinished: { _, _, _ in },
                onClose: {}
            ),
            size: DesignTokens.Sheet.importSize,
            scheme: .light,
            name: "31-import-sheet-policies-light.png",
            settleMilliseconds: 600
        )

        // 33 — column types + conversion warnings.
        await capture(
            ImportSheetView(
                draft: previewDraft,
                demoScrollAnchor: "form-types",
                onFinished: { _, _, _ in },
                onClose: {}
            ),
            size: DesignTokens.Sheet.importSize,
            scheme: .light,
            name: "33-import-sheet-types-light.png",
            settleMilliseconds: 600
        )

        // 32 — focus ring, dark (A2 light+dark).
        await capture(
            ImportSheetView(draft: emptyDraft, demoFocusRingEnabled: true, onFinished: { _, _, _ in }, onClose: {}),
            size: DesignTokens.Sheet.importSize,
            scheme: .dark,
            name: "32-import-sheet-focus-dark.png"
        )

        print("snapshot: wrote \(written.count) images to \(outputDirectory.path)")
        for name in written { print("  • \(name)") }
    }

    // MARK: - Capture

    private var designSize: CGSize { DesignTokens.Control.designWindow }
    private var minSize: CGSize { DesignTokens.Control.minWindow }

    private func capture<V: View>(
        _ content: V,
        size: CGSize,
        scheme: ColorScheme,
        name: String,
        settleMilliseconds: UInt64 = 120
    ) async {
        let contentRect = NSRect(origin: .zero, size: size)
        let window = NSWindow(
            contentRect: contentRect,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        window.isReleasedWhenClosed = false

        let host = NSHostingView(
            rootView: content
                .frame(width: size.width, height: size.height)
                .environment(\.colorScheme, scheme)
                .environment(\.palette, Palette(scheme: scheme))
                .preferredColorScheme(scheme)
        )
        host.frame = contentRect
        window.contentView = host
        window.setContentSize(size)
        host.layoutSubtreeIfNeeded()

        // Let SwiftUI lay out and draw once before caching the display.
        try? await Task.sleep(nanoseconds: settleMilliseconds * 1_000_000)
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()

        guard let representation = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
            FileHandle.standardError.write(Data("snapshot: cannot allocate bitmap for \(name)\n".utf8))
            window.close()
            return
        }
        host.cacheDisplay(in: host.bounds, to: representation)

        guard let png = representation.representation(using: .png, properties: [:]) else {
            FileHandle.standardError.write(Data("snapshot: cannot encode \(name)\n".utf8))
            window.close()
            return
        }
        let target = outputDirectory.appendingPathComponent(name)
        do {
            try png.write(to: target, options: .atomic)
            written.append(name)
            print("snapshot: \(name) \(representation.pixelsWide)x\(representation.pixelsHigh)")
        } catch {
            FileHandle.standardError.write(Data("snapshot: write failed for \(name): \(error)\n".utf8))
        }
        window.close()
    }

    private enum SnapshotError: Error {
        case missingExportContext
    }
}

private extension String {
    func appendToFile(at url: URL) throws {
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(self.utf8))
    }
}
