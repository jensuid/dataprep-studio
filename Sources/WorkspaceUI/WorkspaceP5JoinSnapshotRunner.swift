// DataPrep Studio — P5 join-kind UI evidence runner (TASK-P5-007).
//
// Usage: swift run DataPrepApp --p5-join-snapshots [--output <dir>]
// Writes 1280×820 / 1100×700 light+dark captures of the real join inspector:
// Inner/Left baselines (unchanged), Right, Full, Right with an empty left
// input, and a staged dirty kind. Numbers come from the real C2 fixture
// (orders 400 × 12 + customers 180 × 8).

import Foundation
import SwiftUI
import AppKit
import Domain
import DataEngine
import Execution
import Persistence
import ExploreUI

public enum WorkspaceP5JoinSnapshotRunner {
    public static func run() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let delegate = WorkspaceP5JoinSnapshotDelegate()
        app.delegate = delegate
        app.run()
    }
}

private final class WorkspaceP5JoinSnapshotDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { @MainActor in
            do {
                try await WorkspaceP5JoinSnapshotJob().run()
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("p5 join snapshots failed: \(error)\n".utf8))
                exit(1)
            }
        }
    }
}

@MainActor
private final class WorkspaceP5JoinSnapshotJob {
    private let outputDirectory: URL
    private let workingDirectory: URL
    private var written: [String] = []

    init() {
        var output = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("docs/phase-5/ui-evidence/join", isDirectory: true)
        let arguments = CommandLine.arguments
        if let index = arguments.firstIndex(of: "--output"), index + 1 < arguments.count {
            output = URL(fileURLWithPath: arguments[index + 1])
        }
        self.outputDirectory = output
        self.workingDirectory = URL(fileURLWithPath: "/tmp/dataprep-p5-join-fixtures",
                                    isDirectory: true)
    }

    func run() async throws {
        try FileManager.default.createDirectory(at: outputDirectory,
                                                withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: workingDirectory)
        try FileManager.default.createDirectory(at: workingDirectory,
                                                withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workingDirectory) }

        print("p5-join-snapshot: output \(outputDirectory.path)")
        let model = try await makeJoinModel()
        activeModel = model
        guard let join = model.graph.nodes.values.first(where: { $0.kind == .join })?.id else {
            throw SnapshotError.noNode
        }
        model.selectNode(join)
        model.inspectorTab = .config

        // 01/02 — Inner baseline, exactly as FROZEN WF-04.
        try await applyAndRun(model, join: join, kind: .inner)
        print("p5-join-snapshot: inner \(model.results[join]?.rowCount ?? -1) rows")
        await capture(name: "01-inner-baseline-1280x820-light.png", scheme: .light)
        await capture(name: "02-inner-baseline-1100x700-light.png", scheme: .light, size: minSize)

        // 03 — Left baseline, unchanged.
        try await applyAndRun(model, join: join, kind: .left)
        print("p5-join-snapshot: left \(model.results[join]?.rowCount ?? -1) rows")
        await capture(name: "03-left-baseline-1280x820-light.png", scheme: .light)

        // 04/05 — Right: 180 (all right), 8 stats, NULL left columns.
        try await applyAndRun(model, join: join, kind: .right)
        print("p5-join-snapshot: right \(model.results[join]?.rowCount ?? -1) rows")
        await capture(name: "04-right-1280x820-light.png", scheme: .light)
        // Preview tab: 8 stats (`Matched left/right`) + right output label.
        model.inspectorTab = .preview
        await model.loadNodePreview(join)
        await capture(name: "05-right-preview-1280x820-light.png", scheme: .light)
        model.inspectorTab = .config
        await capture(name: "06-right-1100x700-dark.png", scheme: .dark, size: minSize)

        // 06/07 — Full: 427 (both sides).
        try await applyAndRun(model, join: join, kind: .full)
        print("p5-join-snapshot: full \(model.results[join]?.rowCount ?? -1) rows")
        await capture(name: "07-full-1280x820-light.png", scheme: .light)
        model.inspectorTab = .preview
        await model.loadNodePreview(join)
        await capture(name: "08-full-preview-1280x820-light.png", scheme: .light)
        model.inspectorTab = .config
        await capture(name: "09-full-1100x700-dark.png", scheme: .dark, size: minSize)

        // 08 — Staged dirty kind: no auto-run, node still shows the applied full
        // join result with the stale label.
        model.updateDraft { $0.joinKind = .right }
        await capture(name: "10-right-draft-dirty-1280x820-light.png", scheme: .light)
        model.revertDraft()

        // 09 — Right join with an empty left input.
        let emptyModel = try await makeEmptyLeftModel()
        if let emptyJoin = emptyModel.graph.nodes.values.first(where: { $0.kind == .join })?.id {
            emptyModel.selectNode(emptyJoin)
            try await applyAndRun(emptyModel, join: emptyJoin, kind: .right)
            print("p5-join-snapshot: right empty left \(emptyModel.results[emptyJoin]?.rowCount ?? -1) rows")
            await capture(model: emptyModel,
                          name: "11-right-empty-left-1100x700-light.png", scheme: .light,
                          size: minSize)
        }

        print("p5-join-snapshot: wrote \(written.count) images to \(outputDirectory.path)")
        for name in written { print("  • \(name)") }
    }

    // MARK: - Models

    private func makeJoinModel() async throws -> WorkspaceModel {
        let fixtures = try SnapshotFixture.writeAll(to: workingDirectory, orderRows: 400)
        let model = makeModel()
        let engine = model.dataEngine
        let orders = try await engine.importCSV(url: fixtures.orders,
                                                config: SnapshotFixture.ordersConfig)
        let customers = try await engine.importCSV(url: fixtures.customers,
                                                   config: SnapshotFixture.customersConfig)
        let ordersNode = try unwrap(await model.addInput(result: orders.result,
                                                        name: "orders_400.csv",
                                                        url: fixtures.orders))
        let customersNode = try unwrap(await model.addInput(result: customers.result,
                                                           name: "customers.csv",
                                                           url: fixtures.customers))
        model.selectNode(ordersNode)
        let join = try unwrap(model.addStep(kind: .join))
        _ = model.connect(source: customersNode, target: join)
        model.updateDraft { draft in
            draft.joinKeys = [JoinKeyPair(leftColumn: "customer_id",
                                          rightColumn: "customer_id")]
        }
        return model
    }

    private func makeEmptyLeftModel() async throws -> WorkspaceModel {
        let fixtures = try SnapshotFixture.writeAll(to: workingDirectory, orderRows: 400)
        let model = makeModel()
        let engine = model.dataEngine
        let orders = try await engine.importCSV(url: fixtures.orders,
                                                config: SnapshotFixture.ordersConfig)
        let customers = try await engine.importCSV(url: fixtures.customers,
                                                   config: SnapshotFixture.customersConfig)
        let ordersNode = try unwrap(await model.addInput(result: orders.result,
                                                        name: "orders_400.csv",
                                                        url: fixtures.orders))
        let customersNode = try unwrap(await model.addInput(result: customers.result,
                                                           name: "customers.csv",
                                                           url: fixtures.customers))
        // Produce a real 0-row left input without inventing an ImportResult:
        // filter the orders on a value that does not exist.
        model.selectNode(ordersNode)
        let filter = try unwrap(model.addStep(kind: .filter))
        model.updateDraft { draft in
            draft.column = "status"
            draft.filterOperator = .equals
            draft.value = "__no_such_status__"
        }
        model.applyDraft()
        model.selectNode(filter)
        let join = try unwrap(model.addStep(kind: .join))
        _ = model.connect(source: customersNode, target: join)
        model.updateDraft { draft in
            draft.joinKeys = [JoinKeyPair(leftColumn: "customer_id",
                                          rightColumn: "customer_id")]
        }
        return model
    }

    private func makeModel() -> WorkspaceModel {
        let engine = DataEngine(memoryBudgetBytes: 64 * 1024 * 1024, maxPreviewRows: 200)
        let recovery = RecoveryStore(directory: workingDirectory
            .appendingPathComponent("Recovery", isDirectory: true))
        return WorkspaceModel(dataEngine: engine, recoveryStore: recovery)
    }

    private func applyAndRun(_ model: WorkspaceModel, join: NodeID,
                             kind: JoinKind) async throws {
        model.selectNode(join)
        model.updateDraft { draft in
            draft.joinKind = kind
            draft.joinKeys = [JoinKeyPair(leftColumn: "customer_id",
                                          rightColumn: "customer_id")]
        }
        model.applyDraft()
        model.run()
        let deadline = Date().addingTimeInterval(120)
        while Date() < deadline, model.runPhase == .running {
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
    }

    private func unwrap<T>(_ value: T?) throws -> T {
        guard let value else { throw SnapshotError.noNode }
        return value
    }

    // MARK: - Capture

    private var designSize: CGSize { DesignTokens.Control.designWindow }
    private var minSize: CGSize { DesignTokens.Control.minWindow }

    private func capture(model: WorkspaceModel? = nil, name: String, scheme: ColorScheme,
                         size: CGSize? = nil) async {
        guard let current = model ?? activeModel else { return }
        await captureView(WorkspaceRootView(model: current), size: size ?? designSize,
                          scheme: scheme, name: name)
    }

    private var activeModel: WorkspaceModel?

    private func captureView<V: View>(_ content: V, size: CGSize, scheme: ColorScheme,
                                      name: String, settleMilliseconds: UInt64 = 250) async {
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
            window.close()
            return
        }
        host.cacheDisplay(in: host.bounds, to: representation)
        if let png = representation.representation(using: .png, properties: [:]) {
            try? png.write(to: outputDirectory.appendingPathComponent(name))
            written.append(name)
            print("p5-join-snapshot: \(name)")
        }
        window.close()
    }

    private enum SnapshotError: Error {
        case noNode
    }
}
