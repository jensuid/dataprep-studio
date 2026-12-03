// DataPrep Studio — P5 learning UI evidence runner (TASK-P5-004).
//
// Usage: swift run DataPrepApp --p5-learning-snapshots [--output <dir>]
// Writes 1280×820 and 1100×700 light/dark captures of the learning layer:
// Learner Mode off, concept card collapsed/expanded/dismissed, real quality
// hint warning, dismissed hint + "Hints (1)" chip, and the Learn-more sheet.
// Uses the real WorkspaceModel, DataEngine import, Execution engine and the real
// aggregate warning (`aggregate.nullGroupKeys`) from the orders.csv fixture.

import Foundation
import SwiftUI
import AppKit
import Domain
import DataEngine
import Execution
import Persistence
import ExploreUI
import Learning

public enum WorkspaceP5LearningSnapshotRunner {
    public static func run() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let delegate = WorkspaceP5LearningSnapshotDelegate()
        app.delegate = delegate
        app.run()
    }
}

private final class WorkspaceP5LearningSnapshotDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { @MainActor in
            do {
                try await WorkspaceP5LearningSnapshotJob().run()
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("p5-learning snapshots failed: \(error)\n".utf8))
                exit(1)
            }
        }
    }
}

@MainActor
private final class WorkspaceP5LearningSnapshotJob {
    private let outputDirectory: URL
    private let workingDirectory: URL
    private var written: [String] = []

    init() {
        var output = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("docs/phase-5/ui-evidence/learning", isDirectory: true)
        let arguments = CommandLine.arguments
        if let index = arguments.firstIndex(of: "--output"), index + 1 < arguments.count {
            output = URL(fileURLWithPath: arguments[index + 1])
        }
        self.outputDirectory = output
        self.workingDirectory = URL(fileURLWithPath: "/tmp/dataprep-p5-learning-fixtures",
                                    isDirectory: true)
    }

    func run() async throws {
        try FileManager.default.createDirectory(at: outputDirectory,
                                                withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: workingDirectory)
        try FileManager.default.createDirectory(at: workingDirectory,
                                                withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workingDirectory) }

        print("p5-learning-snapshot: output \(outputDirectory.path)")
        let fixtures = try SnapshotFixture.writeAll(to: workingDirectory, orderRows: 400)
        let engine = DataEngine(memoryBudgetBytes: 64 * 1024 * 1024, maxPreviewRows: 200)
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

        guard let filter = model.addStep(kind: .filter) else { throw SnapshotError.noNode }
        model.updateDraft { draft in
            draft.column = "status"
            draft.filterOperator = .equals
            draft.value = "paid"
        }
        model.applyDraft()

        guard let aggregate = model.addStep(kind: .aggregate) else { throw SnapshotError.noNode }
        model.updateDraft { draft in
            draft.groupBy = ["discount"]
            draft.measures = [AggregateMeasure(function: .countStar)]
        }
        model.applyDraft()
        model.run()
        await waitForRun(model)
        let warningCodes = model.results[aggregate]?.diagnostics.map(\.code) ?? []
        print("p5-learning-snapshot: aggregate \(model.results[aggregate]?.rowCount ?? -1) rows, "
              + "diagnostics \(warningCodes)")
        guard warningCodes.contains("aggregate.nullGroupKeys") else {
            throw SnapshotError.missingWarning(warningCodes)
        }
        let warningHint = model.selectedQualityHint

        model.selectNode(aggregate)
        model.inspectorTab = .config
        // 01/02/03 — default OFF: card and hint hidden, Learn and the toolbar
        // toggle still present. The graph above already has the real warning.
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light,
                      name: "01-learner-off-1280x820-light.png")
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .dark,
                      name: "02-learner-off-1280x820-dark.png")
        await capture(WorkspaceRootView(model: model), size: minSize, scheme: .light,
                      name: "03-learner-off-1100x700-light.png")

        // 04/05 — Learner Mode ON: collapsed card above Config + warning hint in
        // the header slot, both from real model state.
        model.setLearnerModeEnabled(true)
        model.selectNode(aggregate)
        print("p5-learning-snapshot: card collapsed=\(!model.isLearningCardExpanded) "
              + "hint=\(warningHint?.code ?? "none") basis=\(warningHint?.basisLabel ?? "-")")
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light,
                      name: "04-card-collapsed-hint-1280x820-light.png")
        await capture(WorkspaceRootView(model: model), size: minSize, scheme: .dark,
                      name: "05-card-collapsed-hint-1100x700-dark.png")

        // 06/07 — expanded card: what / why / before-after / caution / actions.
        model.toggleLearningCardExpansion()
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light,
                      name: "06-card-expanded-1280x820-light.png")
        await capture(WorkspaceRootView(model: model), size: minSize, scheme: .dark,
                      name: "07-card-expanded-1100x700-dark.png")

        // 08 — card dismissed for the session; Learn remains in the header and
        // the warning hint is still visible.
        model.dismissLearningCard()
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light,
                      name: "08-card-dismissed-1280x820-light.png")

        // 09/10 — warning hint row with evidence basis + actions.
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light,
                      name: "09-hint-warning-1280x820-light.png")
        await capture(WorkspaceRootView(model: model), size: minSize, scheme: .dark,
                      name: "10-hint-warning-1100x700-dark.png")

        // 11/12 — hint dismissed: row hidden, header chip `Hints (1)`; the node
        // badge and Diagnostics stay intact.
        model.dismissQualityHint()
        print("p5-learning-snapshot: chip=\(model.showsHintsChip) "
              + "hintVisible=\(model.isQualityHintVisible)")
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light,
                      name: "11-hint-dismissed-chip-1280x820-light.png")
        await capture(WorkspaceRootView(model: model), size: minSize, scheme: .dark,
                      name: "12-hint-dismissed-chip-1100x700-dark.png")

        // 13 — reopened hint (the chip action never turns Learner Mode on).
        model.reopenQualityHint()
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .dark,
                      name: "13-hint-reopened-1280x820-dark.png")

        // 14/15 — Learn more sheet (real `LearningLearnMoreSheet`, hosted over the
        // workspace with the same dimming the sheet presents). The sheet title,
        // reference and body come from ConceptCard.LearnMore.
        model.learnAboutSelectedNode()
        let aggregateCard = model.selectedConceptCard
        let sheetCard = try unwrap(aggregateCard)
        await capture(LearningSheetEvidenceView(model: model, card: sheetCard),
                      size: designSize, scheme: .light,
                      name: "14-learn-more-sheet-1280x820-light.png")
        await capture(LearningSheetEvidenceView(model: model, card: sheetCard),
                      size: minSize, scheme: .dark,
                      name: "15-learn-more-sheet-1100x700-dark.png")

        // 16/17 — generic fallback card (Filter) from the Learning catalog.
        model.setLearnerModeEnabled(true)
        model.selectNode(filter)
        print("p5-learning-snapshot: generic card \(model.selectedConceptCard?.id ?? "none") "
              + "fallback=\(model.selectedConceptCard?.isGenericFallback ?? false)")
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light,
                      name: "16-generic-card-1280x820-light.png")
        await capture(WorkspaceRootView(model: model), size: minSize, scheme: .dark,
                      name: "17-generic-card-1100x700-dark.png")

        // 18 — Unpivot-specific card on a real Unpivot node.
        guard let unpivot = model.addStep(kind: .unpivot) else { throw SnapshotError.noNode }
        model.selectNode(unpivot)
        await capture(WorkspaceRootView(model: model), size: designSize, scheme: .light,
                      name: "18-unpivot-card-1280x820-light.png")

        print("p5-learning-snapshot: wrote \(written.count) images to \(outputDirectory.path)")
        for name in written { print("  • \(name)") }
    }

    // MARK: - Waiting / capture

    private func waitForRun(_ model: WorkspaceModel, timeout: TimeInterval = 120) async {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if model.runPhase != .running { return }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        FileHandle.standardError.write(Data("p5-learning-snapshot: timed out waiting for run\n".utf8))
    }

    private func unwrap<T>(_ value: T?) throws -> T {
        guard let value else { throw SnapshotError.noNode }
        return value
    }

    private var designSize: CGSize { DesignTokens.Control.designWindow }
    private var minSize: CGSize { DesignTokens.Control.minWindow }

    private func capture<V: View>(_ content: V, size: CGSize, scheme: ColorScheme,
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
            FileHandle.standardError.write(Data("p5-learning-snapshot: cannot allocate \(name)\n".utf8))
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
            print("p5-learning-snapshot: \(name) \(representation.pixelsWide)x\(representation.pixelsHigh)")
        } catch {
            FileHandle.standardError.write(Data("p5-learning-snapshot: write failed \(name): \(error)\n".utf8))
        }
        window.close()
    }

    private enum SnapshotError: Error {
        case noNode
        case missingWarning([String])
    }
}

/// The real sheet content presented the way a macOS sheet appears: dimmed
/// workspace behind, sheet card on top. Used only for offscreen evidence.
private struct LearningSheetEvidenceView: View {
    let model: WorkspaceModel
    let card: ConceptCard
    @Environment(\.palette) private var palette

    var body: some View {
        ZStack {
            WorkspaceRootView(model: model)
            Color.black.opacity(0.18)
            LearningLearnMoreSheet(card: card, onClose: {})
                .background(palette.surface)
                .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.panel,
                                            style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: DesignTokens.Radius.panel, style: .continuous)
                        .strokeBorder(palette.border))
                .shadow(color: .black.opacity(0.28), radius: 22, x: 0, y: 8)
        }
    }
}
