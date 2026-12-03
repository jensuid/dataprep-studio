// DataPrep Studio — P5 reshape UI evidence runner (TASK-P5-005).
//
// Usage: swift run DataPrepApp --p5-snapshots [--output <dir>]
// Writes 1280×820 and 1100×700 light/dark captures of the Aggregate/Unpivot
// slice: empty config, configured Group by + Measures, real preview, NULL-key
// warning, unpivot config, mixed-type warning and real run result. Uses the
// real WorkspaceModel, DataEngine import and Execution engine — no mock data.

import Foundation
import SwiftUI
import AppKit
import Domain
import DataEngine
import Execution
import Persistence
import ExploreUI

public enum WorkspaceP5SnapshotRunner {
    public static func run() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let delegate = WorkspaceP5SnapshotDelegate()
        app.delegate = delegate
        app.run()
    }
}

private final class WorkspaceP5SnapshotDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { @MainActor in
            do {
                try await WorkspaceP5SnapshotJob().run()
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("p5 snapshots failed: \(error)\n".utf8))
                exit(1)
            }
        }
    }
}

@MainActor
private final class WorkspaceP5SnapshotJob {
    private let outputDirectory: URL
    private let workingDirectory: URL
    private var written: [String] = []

    init() {
        var output = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("docs/phase-5/ui-evidence", isDirectory: true)
        let arguments = CommandLine.arguments
        if let index = arguments.firstIndex(of: "--output"), index + 1 < arguments.count {
            output = URL(fileURLWithPath: arguments[index + 1])
        }
        self.outputDirectory = output
        self.workingDirectory = URL(fileURLWithPath: "/tmp/dataprep-p5-fixtures",
                                    isDirectory: true)
    }

    func run() async throws {
        try FileManager.default.createDirectory(at: outputDirectory,
                                                withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: workingDirectory)
        try FileManager.default.createDirectory(at: workingDirectory,
                                                withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workingDirectory) }

        print("p5-snapshot: output \(outputDirectory.path)")
        // 8,000 written rows → 7,992 imported (8 malformed rows skipped), the
        // same fixture/rule as the FROZEN P5 prototype (C4).
        let fixtures = try SnapshotFixture.writeAll(to: workingDirectory, orderRows: 8_000)
        let engine = DataEngine(memoryBudgetBytes: 128 * 1024 * 1024, maxPreviewRows: 500)
        // Recovery lives under the temporary fixture directory: the evidence
        // run must not touch ~/Library/Application Support (and must not show a
        // sandbox autosave banner that has nothing to do with the slice).
        let recoveryStore = RecoveryStore(directory: workingDirectory
            .appendingPathComponent("Recovery", isDirectory: true))
        let model = WorkspaceModel(dataEngine: engine, recoveryStore: recoveryStore)

        let orders = try await engine.importCSV(url: fixtures.orders,
                                                config: SnapshotFixture.ordersConfig)
        guard let input = await model.addInput(result: orders.result,
                                               name: "orders.csv",
                                               url: fixtures.orders) else {
            throw SnapshotError.noNode
        }
        model.selectNode(input)
        guard let aggregate = model.addStep(kind: .aggregate) else {
            throw SnapshotError.noNode
        }
        print("p5-snapshot: input \(orders.result.rowCount) rows × \(orders.result.columnCount) columns")

        // 01/02 — Aggregate before configuration: explicit validation, not an
        // invented result. The node itself still has a default operation.
        model.updateDraft { draft in
            draft.groupBy = []
            draft.measures = []
        }
        model.inspectorTab = .config
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light,
                      name: "01-aggregate-empty-1280x820-light.png")
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .dark,
                      name: "02-aggregate-empty-1280x820-dark.png")

        // 03/04/05/06 — configured Group by channel + status, three measures.
        configureAggregate(model)
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light,
                      name: "03-aggregate-config-1280x820-light.png")
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .dark,
                      name: "04-aggregate-config-1280x820-dark.png")
        await capture(WorkspaceRootView(model: model), size: minSize, scheme: .light,
                      name: "05-aggregate-config-1100x700-light.png")
        await capture(WorkspaceRootView(model: model), size: minSize, scheme: .dark,
                      name: "06-aggregate-config-1100x700-dark.png")

        // 07/08/09 — real Preview changes (7,992 → 9 rows; 12 → 5 columns).
        model.previewChanges()
        await waitForPreview(model)
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light,
                      name: "07-aggregate-preview-1280x820-light.png")
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .dark,
                      name: "08-aggregate-preview-1280x820-dark.png")
        await capture(WorkspaceRootView(model: model), size: minSize, scheme: .light,
                      name: "09-aggregate-preview-1100x700-light.png")
        await capture(WorkspaceRootView(model: model), size: minSize, scheme: .dark,
                      name: "09b-aggregate-preview-1100x700-dark.png")

        // 10/11 — real NULL group-key warning (`aggregate.nullGroupKeys`).
        model.updateDraft { draft in
            draft.groupBy = ["discount"]
            draft.measures = [AggregateMeasure(function: .countStar)]
        }
        model.previewChanges()
        await waitForPreview(model)
        print("p5-snapshot: null-key warning diagnostics "
              + "\(model.previewOutcome?.result.diagnostics.map(\.code) ?? [])")
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .dark,
                      name: "10-aggregate-null-warning-1280x820-dark.png")
        await capture(WorkspaceRootView(model: model), size: minSize, scheme: .light,
                      name: "11-aggregate-null-warning-1100x700-light.png")

        // Apply + run the golden-path aggregate configuration.
        configureAggregate(model)
        model.applyDraft()
        model.run()
        await waitForRun(model)
        print("p5-snapshot: aggregate result \(model.results[aggregate]?.rowCount ?? -1) rows")

        // 12/13/14 — Unpivot configured on the real aggregate result.
        guard let unpivot = model.addStep(kind: .unpivot) else {
            throw SnapshotError.noNode
        }
        configureUnpivot(model, columns: ["sum_total", "avg_total"])
        model.inspectorTab = .config
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light,
                      name: "12-unpivot-config-1280x820-light.png")
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .dark,
                      name: "13-unpivot-config-1280x820-dark.png")
        await capture(WorkspaceRootView(model: model), size: minSize, scheme: .light,
                      name: "14-unpivot-config-1100x700-light.png")
        await capture(WorkspaceRootView(model: model), size: minSize, scheme: .dark,
                      name: "14b-unpivot-config-1100x700-dark.png")

        // 15/16/17 — integer + decimal selection: string fallback + warning,
        // Apply stays enabled (safe fallback, not a blocking error).
        configureUnpivot(model, columns: ["count", "sum_total"])
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light,
                      name: "15-unpivot-type-conflict-1280x820-light.png")
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .dark,
                      name: "16-unpivot-type-conflict-1280x820-dark.png")
        await capture(WorkspaceRootView(model: model), size: minSize, scheme: .light,
                      name: "17-unpivot-type-conflict-1100x700-light.png")

        // 18/19/20 — real unpivot result (9 → 18 rows, 5 → 5 columns).
        configureUnpivot(model, columns: ["sum_total", "avg_total"])
        model.applyDraft()
        model.run()
        await waitForRun(model)
        model.selectNode(unpivot)
        model.inspectorTab = .preview
        await model.loadNodePreview(unpivot)
        print("p5-snapshot: unpivot result \(model.results[unpivot]?.rowCount ?? -1) rows")
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light,
                      name: "18-unpivot-result-1280x820-light.png")
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .dark,
                      name: "19-unpivot-result-1280x820-dark.png")
        await capture(WorkspaceRootView(model: model), size: minSize, scheme: .light,
                      name: "20-unpivot-result-1100x700-light.png")
        await capture(WorkspaceRootView(model: model), size: minSize, scheme: .dark,
                      name: "20b-unpivot-result-1100x700-dark.png")

        // 21/22 — whole flow: neutral Aggregate/Unpivot cards (Q1 pending),
        // labelled and icon-bearing, never the “Unknown step” fallback.
        model.selectNode(aggregate)
        model.inspectorTab = .config
        model.setZoom(0.85)
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light,
                      name: "21-flow-reshape-nodes-1280x820-light.png")
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .dark,
                      name: "22-flow-reshape-nodes-1280x820-dark.png")

        print("p5-snapshot: wrote \(written.count) images to \(outputDirectory.path)")
        for name in written { print("  • \(name)") }
    }

    // MARK: - Configuration helpers

    private func configureAggregate(_ model: WorkspaceModel) {
        model.updateDraft { draft in
            draft.groupBy = ["channel", "status"]
            draft.measures = [
                AggregateMeasure(function: .countStar),
                AggregateMeasure(function: .sum, column: "total"),
                AggregateMeasure(function: .average, column: "total")
            ]
        }
    }

    private func configureUnpivot(_ model: WorkspaceModel, columns: [String]) {
        model.updateDraft { draft in
            draft.selectedColumns = Set(columns)
            draft.unpivotColumnOrder = columns
            draft.nameColumn = "metric"
            draft.valueColumn = "value"
        }
    }

    // MARK: - Waiting / capture

    private func waitForPreview(_ model: WorkspaceModel, timeout: TimeInterval = 120) async {
        await wait(timeout: timeout) {
            !model.isPreviewing
                && (model.previewOutcome != nil || model.previewError != nil)
        }
    }

    private func waitForRun(_ model: WorkspaceModel, timeout: TimeInterval = 120) async {
        await wait(timeout: timeout) { model.runPhase != .running }
    }

    private func wait(timeout: TimeInterval, _ condition: @escaping () -> Bool) async {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        FileHandle.standardError.write(Data("p5-snapshot: timed out waiting for state\n".utf8))
    }

    private var designSize: CGSize { DesignTokens.Control.designWindow }
    private var minSize: CGSize { DesignTokens.Control.minWindow }

    private func capture<V: View>(_ content: V, size: CGSize, scheme: ColorScheme,
                                  name: String, settleMilliseconds: UInt64 = 200) async {
        let contentRect = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: contentRect, styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: content
            .frame(width: size.width, height: size.height)
            .environment(\.colorScheme, scheme)
            .environment(\.palette, Palette(scheme: scheme))
            .preferredColorScheme(scheme))
        host.frame = contentRect
        window.contentView = host
        window.setContentSize(size)
        host.layoutSubtreeIfNeeded()
        try? await Task.sleep(nanoseconds: settleMilliseconds * 1_000_000)
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()

        guard let representation = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
            FileHandle.standardError.write(Data("p5-snapshot: cannot allocate \(name)\n".utf8))
            window.close()
            return
        }
        host.cacheDisplay(in: host.bounds, to: representation)
        guard let png = representation.representation(using: .png, properties: [:]) else {
            window.close()
            return
        }
        do {
            try png.write(to: outputDirectory.appendingPathComponent(name))
            written.append(name)
            print("p5-snapshot: \(name) \(representation.pixelsWide)x\(representation.pixelsHigh)")
        } catch {
            FileHandle.standardError.write(Data("p5-snapshot: write failed \(name): \(error)\n".utf8))
        }
        window.close()
    }

    private enum SnapshotError: Error {
        case noNode
    }
}
