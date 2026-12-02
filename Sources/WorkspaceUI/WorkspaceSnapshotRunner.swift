// DataPrep Studio — Workspace (P3): offscreen UI evidence runner.
//
// Usage: swift run DataPrepApp --workspace-snapshots [--output <dir>]
// Renders the real SwiftUI views through NSHostingView/cacheDisplay at
// 1280×820 and 1100×700, light and dark, into docs/phase-3/ui-evidence.

import Foundation
import SwiftUI
import AppKit
import Domain
import DataEngine
import ExploreUI

public enum WorkspaceSnapshotRunner {
    public static func run() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let delegate = WorkspaceSnapshotDelegate()
        app.delegate = delegate
        app.run()
    }
}

private final class WorkspaceSnapshotDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { @MainActor in
            do {
                try await WorkspaceSnapshotJob().run()
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("workspace snapshots failed: \(error)\n".utf8))
                exit(1)
            }
        }
    }
}

@MainActor
private final class WorkspaceSnapshotJob {
    private let outputDirectory: URL
    private let workingDirectory: URL
    private var written: [String] = []

    init() {
        var output = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("docs/phase-3/ui-evidence", isDirectory: true)
        let arguments = CommandLine.arguments
        if let index = arguments.firstIndex(of: "--output"), index + 1 < arguments.count {
            output = URL(fileURLWithPath: arguments[index + 1])
        }
        self.outputDirectory = output
        self.workingDirectory = URL(fileURLWithPath: "/tmp/dataprep-workspace-fixtures", isDirectory: true)
    }

    func run() async throws {
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: workingDirectory)
        try FileManager.default.createDirectory(at: workingDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workingDirectory) }

        print("workspace-snapshot: output \(outputDirectory.path)")
        let fixtures = try SnapshotFixture.writeAll(to: workingDirectory, orderRows: 2_000)

        let engine = DataEngine(memoryBudgetBytes: 128 * 1024 * 1024, maxPreviewRows: 500)
        let model = WorkspaceModel(dataEngine: engine)

        // 01/02 — empty flow.
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light, name: "01-empty-1280x820-light.png")
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .dark, name: "02-empty-1280x820-dark.png")

        // Real imports (orders + customers).
        let orders = try await engine.importCSV(url: fixtures.orders, config: SnapshotFixture.ordersConfig)
        guard let ordersNode = await model.addInput(result: orders.result, name: "orders.csv", url: fixtures.orders) else { throw SnapshotError.noNode }
        let customers = try await engine.importCSV(url: fixtures.customers, config: SnapshotFixture.customersConfig)
        guard let customersNode = await model.addInput(result: customers.result, name: "customers.csv", url: fixtures.customers) else { throw SnapshotError.noNode }
        model.selectNode(ordersNode)

        // Filter → Select → Join → Output.
        guard let filterNode = model.addStep(kind: .filter) else { throw SnapshotError.noNode }
        await configureFilter(model, node: filterNode, value: "paid")
        guard let selectNode = model.addStep(kind: .selectColumns) else { throw SnapshotError.noNode }
        model.applyDraft()
        guard let joinNode = model.addStep(kind: .join) else { throw SnapshotError.noNode }
        model.selectNode(joinNode)
        _ = model.connect(source: customersNode, target: joinNode)
        model.updateDraft { draft in
            draft.joinKind = .inner
            let left = model.draftLeftSchema.first(where: { $0.name == "customer_id" })?.name
                ?? model.draftLeftSchema.first?.name ?? ""
            let right = model.draftRightSchema?.first(where: { $0.name == "customer_id" })?.name
                ?? model.draftRightSchema?.first?.name ?? ""
            draft.joinKeys = [JoinKeyPair(leftColumn: left, rightColumn: right)]
        }
        model.applyDraft()
        _ = model.addStep(kind: .output)

        // Run the whole flow for real.
        model.run()
        var waited = 0
        while model.runPhase == .running, waited < 600 {
            try? await Task.sleep(nanoseconds: 100_000_000)
            waited += 1
        }
        print("workspace-snapshot: run finished after \(waited) ticks; nodes \(model.graph.nodes.values.map { "\($0.title)=\(model.statuses[$0.id]?.rawValue ?? "nil")" }) issues \(model.issues.map(\.message))")

        // 03/04 — flow + selected Filter config, dirty draft.
        model.selectNode(filterNode)
        model.updateDraft { $0.value = "refunded" }
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light, name: "03-flow-config-1280x820-light.png")
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .dark, name: "04-flow-config-1280x820-dark.png")

        // 05 — before/after from an uncommitted Preview changes.
        model.previewChanges()
        for _ in 0..<40 where model.previewOutcome == nil {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light, name: "05-before-after-light.png")

        // 05b — committed result preview (stale-free).
        model.revertDraft()
        model.inspectorTab = .preview
        await model.loadNodePreview(filterNode)
        model.setStatusForSnapshot(.succeeded, node: filterNode)
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light, name: "06-result-preview-light.png")

        // 06 — join inspector + diagnostics.
        model.selectNode(joinNode)
        model.inspectorTab = .config
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light, name: "07-join-config-light.png")
        model.inspectorTab = .preview
        await model.loadNodePreview(joinNode)
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light, name: "08-join-diagnostics-light.png")

        // 07 — diagnostics (real execution diagnostics when available).
        model.selectNode(filterNode)
        model.inspectorTab = .diagnostics
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light, name: "09-diagnostics-light.png")
        model.inspectorTab = .config

        // 08 — stale + disabled.
        model.markStale(nodes: [filterNode, selectNode], change: nil)
        model.toggleEnabled(selectNode)
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light, name: "10-stale-disabled-light.png")
        if model.graph.node(selectNode)?.isEnabled == false { model.toggleEnabled(selectNode) }

        // 09 — running + queued (state-only; engine is too fast to catch).
        model.setStatusForSnapshot(.running, node: filterNode)
        model.setStatusForSnapshot(.queued, node: joinNode)
        model.setRunPhaseForSnapshot(.running)
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light, name: "11-running-light.png")
        model.setRunPhaseForSnapshot(.idle)
        model.setStatusForSnapshot(.succeeded, node: filterNode)
        model.setStatusForSnapshot(.succeeded, node: joinNode)

        // 10 — connect mode hint.
        model.selectNode(filterNode)
        model.beginConnection(from: filterNode)
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light, name: "12-connect-mode-light.png")
        model.cancelConnection()

        // 11 — minimum window, light + dark (inspector collapsed for canvas space).
        model.inspectorCollapsed = true
        await capture(WorkspaceRootView(model: model), size: minSize, scheme: .light, name: "13-minimum-1100x700-light.png")
        await capture(WorkspaceRootView(model: model), size: minSize, scheme: .dark, name: "14-minimum-1100x700-dark.png")
        model.inspectorCollapsed = false

        // 12 — empty result (real filter that matches nothing).
        await configureFilter(model, node: filterNode, value: "does-not-exist")
        model.applyDraft()
        model.run(targets: [filterNode])
        var waited2 = 0
        while model.runPhase == .running, waited2 < 600 {
            try? await Task.sleep(nanoseconds: 100_000_000)
            waited2 += 1
        }
        model.inspectorTab = .preview
        await model.loadNodePreview(filterNode)
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light, name: "15-empty-result-light.png")

        // 13 — source + canvas at design size, dark, for theme parity.
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .dark, name: "16-flow-1280x820-dark.png")

        print("workspace-snapshot: wrote \(written.count) images to \(outputDirectory.path)")
        for name in written { print("  • \(name)") }
    }

    // MARK: - Configuration helpers

    private func configureFilter(_ model: WorkspaceModel, node: NodeID, value: String) async {
        model.selectNode(node)
        model.updateDraft { draft in
            draft.column = "status"
            draft.filterOperator = .equals
            draft.value = value
        }
        model.applyDraft()
    }

    // MARK: - Capture

    private var designSize: CGSize { DesignTokens.Control.designWindow }
    private var minSize: CGSize { DesignTokens.Control.minWindow }

    private func capture<V: View>(
        _ content: V,
        size: CGSize,
        scheme: ColorScheme,
        name: String,
        settleMilliseconds: UInt64 = 150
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

        try? await Task.sleep(nanoseconds: settleMilliseconds * 1_000_000)
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()

        guard let representation = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
            FileHandle.standardError.write(Data("workspace-snapshot: cannot allocate bitmap for \(name)\n".utf8))
            window.close()
            return
        }
        host.cacheDisplay(in: host.bounds, to: representation)

        guard let png = representation.representation(using: .png, properties: [:]) else {
            FileHandle.standardError.write(Data("workspace-snapshot: cannot encode \(name)\n".utf8))
            window.close()
            return
        }
        do {
            try png.write(to: outputDirectory.appendingPathComponent(name), options: .atomic)
            written.append(name)
            print("workspace-snapshot: \(name) \(representation.pixelsWide)x\(representation.pixelsHigh)")
        } catch {
            FileHandle.standardError.write(Data("workspace-snapshot: write failed for \(name): \(error)\n".utf8))
        }
        window.close()
    }

    private enum SnapshotError: Error {
        case noNode
    }
}
