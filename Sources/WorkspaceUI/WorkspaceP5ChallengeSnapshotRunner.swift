// DataPrep Studio — P5 guided-challenge UI evidence runner (TASK-P5-006).
//
// Usage: swift run DataPrepApp --p5-challenge-snapshots [--output <dir>]
// Writes 1280×820 + 1100×700 light/dark captures of the real tray: empty,
// ready, hints, checking, passed, not-yet, cancelled, collapsed, the reset
// confirmation copy and the C3 challenge with its new 12 × 14 fixture.
// Pass/fail come from the real validator over a real left/right join run.

import Foundation
import SwiftUI
import AppKit
import Domain
import DataEngine
import Execution
import Persistence
import ExploreUI
import Challenges

public enum WorkspaceP5ChallengeSnapshotRunner {
    public static func run() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let delegate = WorkspaceP5ChallengeSnapshotDelegate()
        app.delegate = delegate
        app.run()
    }
}

private final class WorkspaceP5ChallengeSnapshotDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { @MainActor in
            do {
                try await WorkspaceP5ChallengeSnapshotJob().run()
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("p5 challenge snapshots failed: \(error)\n".utf8))
                exit(1)
            }
        }
    }
}

@MainActor
private final class WorkspaceP5ChallengeSnapshotJob {
    private let outputDirectory: URL
    private let workingDirectory: URL
    private var written: [String] = []
    private var model: WorkspaceModel!

    init() {
        var output = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("docs/phase-5/ui-evidence/challenges", isDirectory: true)
        let arguments = CommandLine.arguments
        if let index = arguments.firstIndex(of: "--output"), index + 1 < arguments.count {
            output = URL(fileURLWithPath: arguments[index + 1])
        }
        self.outputDirectory = output
        self.workingDirectory = URL(fileURLWithPath: "/tmp/dataprep-p5-challenge-fixtures",
                                    isDirectory: true)
    }

    func run() async throws {
        try FileManager.default.createDirectory(at: outputDirectory,
                                                withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: workingDirectory)
        try FileManager.default.createDirectory(at: workingDirectory,
                                                withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workingDirectory) }

        print("p5-challenge-snapshot: output \(outputDirectory.path)")
        let engine = DataEngine(memoryBudgetBytes: 64 * 1024 * 1024, maxPreviewRows: 200)
        let recovery = RecoveryStore(directory: workingDirectory
            .appendingPathComponent("Recovery", isDirectory: true))
        model = WorkspaceModel(dataEngine: engine, recoveryStore: recovery)

        // 01/02/03 — empty picker (three challenges; C3 is no longer pending).
        model.openChallengePanel()
        await capture(name: "01-empty-1280x820-light.png", scheme: .light)
        await capture(name: "02-empty-1280x820-dark.png", scheme: .dark)
        await capture(name: "03-empty-1100x700-light.png", scheme: .light, size: minSize)

        // 09/09b — loading and load-error states (real session enum; the
        // async load itself is covered by ChallengeSliceTests).
        model.challenge.activeChallengeID = "orders-customers"
        model.challenge.loadState = .loading
        await capture(name: "09-loading-1280x820-light.png", scheme: .light)
        model.challenge.loadState = .failed("The fixture could not be read.")
        await capture(name: "09b-load-error-1280x820-light.png", scheme: .light)
        model.challenge.loadState = .idle
        model.challenge.activeChallengeID = nil

        // 04/05/06 — C2 ready (two inputs, nothing run/checked).
        await model.startChallenge("orders-customers")
        print("p5-challenge-snapshot: ready \(model.challenge.loadState)")
        await capture(name: "04-ready-c2-1280x820-light.png", scheme: .light)
        await capture(name: "05-ready-c2-1280x820-dark.png", scheme: .dark)
        await capture(name: "06-ready-c2-1100x700-light.png", scheme: .light, size: minSize)

        // 07 — progressive hints.
        model.showNextChallengeHint()
        model.showNextChallengeHint()
        await capture(name: "07-hints-1280x820-light.png", scheme: .light)
        model.showNextChallengeHint()
        await capture(name: "07b-all-hints-1280x820-light.png", scheme: .light)

        // Build and run the real left join.
        let join = try await makeLeftJoin()
        model.selectNode(join)
        model.run()
        await waitForRun()
        print("p5-challenge-snapshot: join \(model.results[join]?.rowCount ?? -1) rows")

        // 08 — checking. The transition is proved by ChallengeSliceTests; the
        // evidence frame renders the same real session state without racing a
        // sub-second validator task against the offscreen capture.
        model.challenge.checkState = .checking
        await capture(name: "08-checking-1280x820-light.png", scheme: .light,
                      settleMilliseconds: 100)
        model.challenge.checkState = .notChecked

        // 09 — a real check over the real 400-row left join.
        model.checkChallengeResult()
        await waitForCheck()
        print("p5-challenge-snapshot: check \(model.challenge.checkState) "
              + "passed=\(model.challenge.report?.passedCount ?? -1)")
        XCTAssertState(.passed)

        // 10/11/12 — passed with the check list.
        await capture(name: "10-passed-c2-1280x820-light.png", scheme: .light)
        await capture(name: "11-passed-c2-1280x820-dark.png", scheme: .dark)
        await capture(name: "12-passed-c2-1100x700-light.png", scheme: .light, size: minSize)

        // 13 — result changed after a pass: applying a new kind bumps the
        // epoch, so the last pass becomes "Check again" without a new check.
        model.updateDraft { $0.joinKind = .full }
        model.applyDraft()
        await capture(name: "13-result-changed-1280x820-light.png", scheme: .light)

        // 14/15 — not yet: apply Right and run (180 rows fails row count).
        model.updateDraft { $0.joinKind = .right }
        model.applyDraft()
        model.selectNode(join)
        model.run()
        await waitForRun()
        model.checkChallengeResult()
        await waitForCheck()
        print("p5-challenge-snapshot: not-yet \(model.challenge.checkState) "
              + "failed=\(model.challenge.report?.checks.filter { !$0.passed }.count ?? -1)")
        XCTAssertState(.notYet)
        await capture(name: "14-not-yet-c2-1280x820-light.png", scheme: .light)
        await capture(name: "15-not-yet-c2-1100x700-dark.png", scheme: .dark, size: minSize)

        // 15 — cancelled, previous result kept as `Previous result`.
        model.challenge.previousReport = model.challenge.report
        model.challenge.report = nil
        model.challenge.checkState = .cancelled
        await capture(name: "16-cancelled-c2-1280x820-light.png", scheme: .light)

        // 16 — collapsed header keeps state.
        model.toggleChallengeCollapsed()
        await capture(name: "17-collapsed-1280x820-light.png", scheme: .light)
        model.toggleChallengeCollapsed()

        // 17/18 — reset confirmation copy (native alert in the app; this
        // evidence view renders the exact title/message/buttons offscreen).
        await captureView(ChallengeResetConfirmationEvidence(model: model),
                          size: designSize, scheme: .light,
                          name: "18-reset-confirmation-1280x820-light.png")
        await captureView(ChallengeResetConfirmationEvidence(model: model),
                          size: minSize, scheme: .dark,
                          name: "19-reset-confirmation-1100x700-dark.png")

        // 19 — C3 is a real challenge now: 12 × 14 fixture, ready state.
        await model.startChallenge("monthly-expenses")
        print("p5-challenge-snapshot: c3 \(model.sources.first?.rowCount ?? -1) × "
              + "\(model.sources.first?.columnCount ?? -1)")
        await capture(name: "20-ready-c3-1280x820-light.png", scheme: .light)

        // 21/22 — start confirmation copy (native alert in the app) and C1
        // active with the repaired 20,000-row Phase 0 fixture.
        await captureView(ChallengeStartConfirmationEvidence(model: model),
                          size: designSize, scheme: .light,
                          name: "21-start-confirmation-1280x820-light.png")
        await model.startChallenge("retail-clean")
        print("p5-challenge-snapshot: c1 \(model.sources.first?.rowCount ?? -1) rows")
        await capture(name: "22-ready-c1-1280x820-light.png", scheme: .light)

        print("p5-challenge-snapshot: wrote \(written.count) images to \(outputDirectory.path)")
        for name in written { print("  • \(name)") }
    }

    // MARK: - Flow

    private func makeLeftJoin() async throws -> NodeID {
        guard let orders = model.sources.first(where: { $0.name == "orders_400.csv" })?.nodeID,
              let customers = model.sources.first(where: { $0.name == "customers.csv" })?.nodeID
        else { throw SnapshotError.noNode }
        model.selectNode(orders)
        guard let join = model.addStep(kind: .join) else { throw SnapshotError.noNode }
        _ = model.connect(source: customers, target: join)
        model.updateDraft { draft in
            draft.joinKind = .left
            draft.joinKeys = [JoinKeyPair(leftColumn: "customer_id",
                                          rightColumn: "customer_id")]
        }
        model.applyDraft()
        return join
    }

    private func waitForRun() async {
        let deadline = Date().addingTimeInterval(120)
        while Date() < deadline, model.runPhase == .running {
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
    }

    private func waitForCheck() async {
        let deadline = Date().addingTimeInterval(120)
        while Date() < deadline, model.challenge.checkState == .checking {
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
    }

    private func XCTAssertState(_ expected: ChallengeCheckState) {
        if model.challenge.checkState != expected {
            FileHandle.standardError.write(Data(
                "p5-challenge-snapshot: expected \(expected), got \(model.challenge.checkState)\n".utf8))
        }
    }

    // MARK: - Capture

    private var designSize: CGSize { DesignTokens.Control.designWindow }
    private var minSize: CGSize { DesignTokens.Control.minWindow }

    private func capture(name: String, scheme: ColorScheme, size: CGSize? = nil,
                         settleMilliseconds: UInt64 = 250) async {
        await captureView(WorkspaceRootView(model: model), size: size ?? designSize,
                          scheme: scheme, name: name,
                          settleMilliseconds: settleMilliseconds)
    }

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
            print("p5-challenge-snapshot: \(name)")
        }
        window.close()
    }

    private enum SnapshotError: Error {
        case noNode
    }
}

/// Offscreen evidence for the native `Replace the current flow?` alert (same
/// disclaimer as the reset replica: never product UI).
private struct ChallengeStartConfirmationEvidence: View {
    let model: WorkspaceModel
    @Environment(\.palette) private var palette

    var body: some View {
        ZStack {
            WorkspaceRootView(model: model)
            Color.black.opacity(0.18)
            VStack(alignment: .leading, spacing: DesignTokens.Space.s3) {
                Text("Replace the current flow?")
                    .font(DesignTokens.font(.title))
                    .foregroundColor(palette.textPrimary)
                Text("Starting “Clean the retail orders” loads its starting dataset and replaces the current flow. The previous flow stays in undo history.")
                    .font(DesignTokens.font(.body))
                    .foregroundColor(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Spacer()
                    Text("Cancel")
                        .font(DesignTokens.font(.body))
                        .foregroundColor(palette.textSecondary)
                        .padding(.horizontal, 12)
                        .frame(height: 28)
                    Text("Start challenge")
                        .font(DesignTokens.font(.body))
                        .foregroundColor(palette.accentText)
                        .padding(.horizontal, 12)
                        .frame(height: 28)
                        .background(RoundedRectangle(cornerRadius: DesignTokens.Radius.control)
                            .fill(palette.accentMuted))
                }
            }
            .padding(20)
            .frame(width: 440)
            .background(RoundedRectangle(cornerRadius: DesignTokens.Radius.panel)
                .fill(palette.surfaceElevated))
            .overlay(RoundedRectangle(cornerRadius: DesignTokens.Radius.panel)
                .strokeBorder(palette.border))
            .shadow(color: .black.opacity(0.25), radius: 18, y: 6)
        }
    }
}

/// Offscreen evidence for the native `Reset this challenge?` alert: the real
/// app uses `.alert` (which cannot be captured headlessly); this replica uses
/// the exact FROZEN copy and is never part of the product UI.
private struct ChallengeResetConfirmationEvidence: View {
    let model: WorkspaceModel
    @Environment(\.palette) private var palette

    var body: some View {
        ZStack {
            WorkspaceRootView(model: model)
            Color.black.opacity(0.18)
            VStack(alignment: .leading, spacing: DesignTokens.Space.s3) {
                Text("Reset this challenge?")
                    .font(DesignTokens.font(.title))
                    .foregroundColor(palette.textPrimary)
                Text("This restores the starting dataset and clears your hints and check result. Your current flow can be undone with ⌘Z.")
                    .font(DesignTokens.font(.body))
                    .foregroundColor(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Spacer()
                    Text("Cancel")
                        .font(DesignTokens.font(.body))
                        .foregroundColor(palette.textSecondary)
                        .padding(.horizontal, 12)
                        .frame(height: 28)
                    Text("Reset challenge")
                        .font(DesignTokens.font(.body))
                        .foregroundColor(palette.errorText)
                        .padding(.horizontal, 12)
                        .frame(height: 28)
                        .background(RoundedRectangle(cornerRadius: DesignTokens.Radius.control)
                            .fill(palette.tint(DesignTokens.error)))
                }
            }
            .padding(20)
            .frame(width: 420)
            .background(RoundedRectangle(cornerRadius: DesignTokens.Radius.panel)
                .fill(palette.surfaceElevated))
            .overlay(RoundedRectangle(cornerRadius: DesignTokens.Radius.panel)
                .strokeBorder(palette.border))
            .shadow(color: .black.opacity(0.25), radius: 18, y: 6)
        }
    }
}
