// DataPrep Studio — P4 QA visual evidence runner (TASK-P4-006).
//
// Usage: swift run DataPrepApp --p4-snapshots [--output <dir>]
// Writes light+dark 1280×820 and 1100×700 captures of the P4 states:
// saved / dirty / autosaved / undo-redo / recovery / source changed / missing /
// long session. Uses the real model, real engine, real project packages.

import Foundation
import SwiftUI
import AppKit
import Domain
import DataEngine
import Execution
import Persistence
import ExploreUI

public enum WorkspaceP4SnapshotRunner {
    public static func run() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let delegate = WorkspaceP4SnapshotDelegate()
        app.delegate = delegate
        app.run()
    }
}

private final class WorkspaceP4SnapshotDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { @MainActor in
            do {
                try await WorkspaceP4SnapshotJob().run()
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("p4 snapshots failed: \(error)\n".utf8))
                exit(1)
            }
        }
    }
}

@MainActor
private final class WorkspaceP4SnapshotJob {
    private let outputDirectory: URL
    private let workingDirectory: URL
    private var written: [String] = []

    init() {
        var output = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("docs/phase-4/ui-evidence", isDirectory: true)
        let arguments = CommandLine.arguments
        if let index = arguments.firstIndex(of: "--output"), index + 1 < arguments.count {
            output = URL(fileURLWithPath: arguments[index + 1])
        }
        self.outputDirectory = output
        self.workingDirectory = URL(fileURLWithPath: "/tmp/dataprep-p4-fixtures",
                                    isDirectory: true)
    }

    func run() async throws {
        try FileManager.default.createDirectory(at: outputDirectory,
                                                withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: workingDirectory)
        try FileManager.default.createDirectory(at: workingDirectory,
                                                withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workingDirectory) }

        print("p4-snapshot: output \(outputDirectory.path)")
        let fixtures = try SnapshotFixture.writeAll(to: workingDirectory, orderRows: 2_000)
        let recoveryDirectory = workingDirectory.appendingPathComponent("Recovery",
                                                                       isDirectory: true)
        let recoveryStore = RecoveryStore(directory: recoveryDirectory)
        let projectURL = workingDirectory.appendingPathComponent("P4 Demo.dataprep",
                                                                 isDirectory: true)

        let engine = DataEngine(memoryBudgetBytes: 128 * 1024 * 1024, maxPreviewRows: 500)
        let model = WorkspaceModel(dataEngine: engine,
                                   recoveryStore: recoveryStore,
                                   autosaveInterval: 2.0)

        // 01/02 — empty project.
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light,
                      name: "01-empty-1280x820-light.png")
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .dark,
                      name: "02-empty-1280x820-dark.png")

        // Build a real flow.
        let orders = try await engine.importCSV(url: fixtures.orders,
                                                config: SnapshotFixture.ordersConfig)
        let ordersNode = await model.addInput(result: orders.result, name: "orders.csv",
                                              url: fixtures.orders)
        guard let ordersNode else { throw SnapshotError.noNode }
        model.selectNode(ordersNode)
        guard let filter = model.addStep(kind: .filter) else { throw SnapshotError.noNode }
        await configureFilter(model, node: filter, value: "paid")
        guard let select = model.addStep(kind: .selectColumns) else { throw SnapshotError.noNode }
        model.applyDraft()
        let customers = try await engine.importCSV(url: fixtures.customers,
                                                   config: SnapshotFixture.customersConfig)
        let customersNode = await model.addInput(result: customers.result, name: "customers.csv",
                                                 url: fixtures.customers)
        guard let customersNode else { throw SnapshotError.noNode }
        model.selectNode(select)
        guard let join = model.addStep(kind: .join) else { throw SnapshotError.noNode }
        _ = model.connect(source: customersNode, target: join)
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

        // 03/04 — saved project, clean state.
        guard await model.saveProject(to: projectURL, name: "P4 Demo") else {
            throw SnapshotError.saveFailed
        }
        model.selectNode(filter)
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light,
                      name: "03-saved-1280x820-light.png")
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .dark,
                      name: "04-saved-1280x820-dark.png")

        // 05 — dirty edit + undo available.
        await configureFilter(model, node: filter, value: "pending")
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light,
                      name: "05-unsaved-undo-available-light.png")

        // 06 — autosaved recovery copy (dirty until saved).
        await model.performAutosave()
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light,
                      name: "06-autosaved-light.png")

        // 07 — undo/redo enabled after undo.
        model.undo()
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light,
                      name: "07-undo-redo-enabled-light.png")

        // 08 — save again (clean, shortened status).
        guard await model.saveProject() else { throw SnapshotError.saveFailed }
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light,
                      name: "08-saved-again-light.png")

        // 09/10 — recovery banner on a fresh model (real recovery package).
        let savedSnapshot = try ProjectStore().open(at: projectURL)
        try recoveryStore.write(savedSnapshot, originalURL: projectURL)
        let recoveryModel = WorkspaceModel(dataEngine: engine,
                                           recoveryStore: recoveryStore,
                                           autosaveInterval: 2.0)
        recoveryModel.checkForRecovery()
        await capture(WorkspaceRootView(model: recoveryModel), size: designSize, scheme: .light,
                      name: "09-recovery-banner-1280x820-light.png")
        await capture(WorkspaceRootView(model: recoveryModel), size: designSize, scheme: .dark,
                      name: "10-recovery-banner-1280x820-dark.png")

        // 11 — recovered project (dirty, sources imported).
        _ = await recoveryModel.recoverPendingProject()
        await capture(WorkspaceRootView(model: recoveryModel), size: designSize, scheme: .light,
                      name: "11-recovered-project-light.png")
        recoveryModel.discardPendingRecovery()

        // 12 — source changed on disk.
        let ordersBytes = try Data(contentsOf: fixtures.orders)
        try (String(decoding: ordersBytes, as: UTF8.self) + "\n9001,New,paid,1.00\n")
            .write(to: fixtures.orders, atomically: true, encoding: .utf8)
        let changedModel = WorkspaceModel(dataEngine: engine, recoveryStore: recoveryStore)
        _ = await changedModel.openProject(at: projectURL)
        await capture(WorkspaceRootView(model: changedModel), size: designSize, scheme: .light,
                      name: "12-source-changed-light.png")

        // 13 — source missing.
        try FileManager.default.removeItem(at: fixtures.customers)
        let missingModel = WorkspaceModel(dataEngine: engine, recoveryStore: recoveryStore)
        _ = await missingModel.openProject(at: projectURL)
        await capture(WorkspaceRootView(model: missingModel), size: designSize, scheme: .light,
                      name: "13-source-missing-light.png")

        // 14/15 — minimum window, saved flow.
        model.inspectorCollapsed = true
        await capture(WorkspaceRootView(model: model), size: minSize, scheme: .light,
                      name: "14-minimum-1100x700-light.png")
        await capture(WorkspaceRootView(model: model), size: minSize, scheme: .dark,
                      name: "15-minimum-1100x700-dark.png")
        model.inspectorCollapsed = false

        // 16 — long session (12-step flow, fit-ish zoom).
        let longEngine = DataEngine(memoryBudgetBytes: 128 * 1024 * 1024, maxPreviewRows: 200)
        let longModel = WorkspaceModel(dataEngine: longEngine, recoveryStore: recoveryStore)
        let longOrders = try await longEngine.importCSV(url: fixtures.orders,
                                                        config: SnapshotFixture.ordersConfig)
        let longInput = await longModel.addInput(result: longOrders.result,
                                                 name: "orders.csv", url: fixtures.orders)
        guard let longInput else { throw SnapshotError.noNode }
        longModel.selectNode(longInput)
        for index in 0..<10 {
            let kind: NodeKind = index.isMultiple(of: 2) ? .filter : .selectColumns
            guard let node = longModel.addStep(kind: kind) else { break }
            longModel.updateDraft { draft in
                if kind == .filter {
                    draft.column = "status"
                    draft.filterOperator = index.isMultiple(of: 4) ? .equals : .notEquals
                    draft.value = "paid"
                }
                _ = node
            }
            longModel.applyDraft()
        }
        longModel.setZoom(0.55)
        await capture(WorkspaceRootView(model: longModel), size: designSize, scheme: .light,
                      name: "16-long-session-light.png")

        // 17/18 — running/queued (state-only; engine is fast).
        model.setStatusForSnapshot(.running, node: filter)
        model.setStatusForSnapshot(.queued, node: join)
        model.setRunPhaseForSnapshot(.running)
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light,
                      name: "17-running-1280x820-light.png")
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .dark,
                      name: "18-running-1280x820-dark.png")
        model.setRunPhaseForSnapshot(.idle)

        // 19/20 — open error (native package missing).
        let errorModel = WorkspaceModel(dataEngine: engine, recoveryStore: recoveryStore)
        _ = await errorModel.openProject(
            at: workingDirectory.appendingPathComponent("missing.dataprep"))
        await capture(WorkspaceRootView(model: errorModel), size: designSize, scheme: .light,
                      name: "19-open-error-1280x820-light.png")
        await capture(WorkspaceRootView(model: errorModel), size: designSize, scheme: .dark,
                      name: "20-open-error-1280x820-dark.png")

        // 21 — dirty state at the minimum window.
        await configureFilter(model, node: filter, value: "refunded")
        model.inspectorCollapsed = true
        await capture(WorkspaceRootView(model: model), size: minSize, scheme: .light,
                      name: "21-unsaved-1100x700-light.png")
        model.inspectorCollapsed = false

        // 22 — recovery banner at the minimum window.
        try recoveryStore.write(savedSnapshot, originalURL: projectURL)
        let bannerModel = WorkspaceModel(dataEngine: engine, recoveryStore: recoveryStore)
        bannerModel.checkForRecovery()
        bannerModel.inspectorCollapsed = true
        await capture(WorkspaceRootView(model: bannerModel), size: minSize, scheme: .light,
                      name: "22-recovery-1100x700-light.png")

        // 23 — missing source, dark; 24 — long session, dark.
        await capture(WorkspaceRootView(model: missingModel), size: designSize, scheme: .dark,
                      name: "23-source-missing-1280x820-dark.png")
        await capture(WorkspaceRootView(model: longModel), size: designSize, scheme: .dark,
                      name: "24-long-session-1280x820-dark.png")

        print("p4-snapshot: wrote \(written.count) images to \(outputDirectory.path)")
        for name in written { print("  • \(name)") }
    }

    private func configureFilter(_ model: WorkspaceModel, node: NodeID, value: String) async {
        model.selectNode(node)
        model.updateDraft { draft in
            draft.column = "status"
            draft.filterOperator = .equals
            draft.value = value
        }
        model.applyDraft()
    }

    private var designSize: CGSize { DesignTokens.Control.designWindow }
    private var minSize: CGSize { DesignTokens.Control.minWindow }

    private func capture<V: View>(_ content: V, size: CGSize, scheme: ColorScheme,
                                  name: String, settleMilliseconds: UInt64 = 150) async {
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
            FileHandle.standardError.write(Data("p4-snapshot: cannot allocate \(name)\n".utf8))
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
            print("p4-snapshot: \(name) \(representation.pixelsWide)x\(representation.pixelsHigh)")
        } catch {
            FileHandle.standardError.write(Data("p4-snapshot: write failed \(name): \(error)\n".utf8))
        }
        window.close()
    }

    private enum SnapshotError: Error {
        case noNode
        case saveFailed
    }
}
