// DataPrep Studio — app entry point (TASK-P3-002).
//
// Default: Workspace (flow canvas). `--explore` opens the P2 Explore screen.
// `--snapshots` / `--workspace-snapshots` run the offscreen UI-evidence capture.

import SwiftUI
import AppKit
import ExploreUI
import WorkspaceUI

enum DataPrepAppMain {
    static func run() {
        if CommandLine.arguments.contains("--snapshots") {
            SnapshotRunner.run()
        } else if CommandLine.arguments.contains("--workspace-snapshots") {
            WorkspaceSnapshotRunner.run()
        } else if CommandLine.arguments.contains("--p4-snapshots") {
            WorkspaceP4SnapshotRunner.run()
        } else if CommandLine.arguments.contains("--p5-snapshots") {
            WorkspaceP5SnapshotRunner.run()
        } else if CommandLine.arguments.contains("--p5-join-snapshots") {
            WorkspaceP5JoinSnapshotRunner.run()
        } else if CommandLine.arguments.contains("--p5-challenge-snapshots") {
            WorkspaceP5ChallengeSnapshotRunner.run()
        } else if CommandLine.arguments.contains("--p5-learning-snapshots") {
            WorkspaceP5LearningSnapshotRunner.run()
        } else if CommandLine.arguments.contains("--json-snapshots") {
            JSONSheetsSnapshotRunner.run()
        } else if CommandLine.arguments.contains("--json-a11y-audit") {
            JSONSheetsAccessibilityAudit.run()
        } else if CommandLine.arguments.contains("--a11y-audit") {
            WorkspaceAccessibilityAudit.run()
        } else if CommandLine.arguments.contains("--self-check") {
            SelfCheck.run()
        } else if CommandLine.arguments.contains("--explore") {
            ExploreApp.main()
        } else {
            WorkspaceApp.main()
        }
    }
}

DataPrepAppMain.run()

struct WorkspaceApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = WorkspaceModel()

    var body: some Scene {
        WindowGroup("DataPrep Studio — Workspace") {
            WorkspaceRootView(model: model)
                .preferredColorScheme(model.appearanceOverride)
                .task { model.checkForRecovery() }
        }
        .defaultSize(width: DesignTokens.Control.designWindow.width, height: DesignTokens.Control.designWindow.height)
        .windowResizability(.contentMinSize)
        .commands { WorkspaceCommands(model: model) }
    }
}

/// macOS menu-bar commands for P4. Toolbar buttons remain the discoverable
/// path; these commands make the standard shortcuts work while focus is on the
/// canvas or an inspector control (spec §3.8 core actions by keyboard).
struct WorkspaceCommands: Commands {
    @ObservedObject var model: WorkspaceModel

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Project") {
                guard model.confirmDiscardUnsavedChanges() else { return }
                model.newProject()
            }
                .keyboardShortcut("n", modifiers: .command)
            Button("Open…") { openProject() }
                .keyboardShortcut("o", modifiers: .command)
        }
        CommandGroup(replacing: .saveItem) {
            Button("Save") { save() }
                .keyboardShortcut("s", modifiers: .command)
            Button("Save As…") { saveAs() }
                .keyboardShortcut("s", modifiers: [.command, .shift])
        }
        CommandMenu("Learn") {
            Button("Guided challenges…") { model.toggleChallengePanel() }
                .keyboardShortcut("g", modifiers: [.command, .shift])
        }
        CommandGroup(replacing: .undoRedo) {
            Button("Undo") { undo() }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(!model.canUndo && !isEditingText)
            Button("Redo") { redo() }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(!model.canRedo && !isEditingText)
        }
    }

    /// Standard text editing keeps its native undo while focus is in a text
    /// field; otherwise the command drives the graph history (G4-11).
    private var isEditingText: Bool {
        guard let responder = NSApp.keyWindow?.firstResponder else { return false }
        return responder is NSTextView
    }

    private func undo() {
        if isEditingText, NSApp.sendAction(Selector(("undo:")), to: nil, from: nil) {
            return
        }
        model.undo()
    }

    private func redo() {
        if isEditingText, NSApp.sendAction(Selector(("redo:")), to: nil, from: nil) {
            return
        }
        model.redo()
    }

    private func openProject() {
        guard model.confirmDiscardUnsavedChanges() else { return }
        guard let url = WorkspaceModel.chooseOpenURL() else { return }
        Task { await model.openProject(at: url) }
    }

    private func save() {
        if model.projectURL == nil {
            saveAs()
        } else {
            Task { await model.saveProject() }
        }
    }

    private func saveAs() {
        guard let url = WorkspaceModel.chooseSaveURL(defaultName: model.projectDisplayName) else { return }
        Task { await model.saveProject(to: url, name: url.deletingPathExtension().lastPathComponent) }
    }
}

struct ExploreApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = ExploreModel()

    var body: some Scene {
        WindowGroup("DataPrep Studio — Explore") {
            ExploreRootView(model: model)
                .preferredColorScheme(model.appearanceOverride)
        }
        .defaultSize(width: DesignTokens.Control.designWindow.width, height: DesignTokens.Control.designWindow.height)
        .windowResizability(.contentMinSize)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        WorkspaceModel.active?.applicationShouldTerminate() ?? .terminateNow
    }

    /// Best-effort flush for termination paths that bypass the alert (e.g.
    /// SIGTERM handling by the system). No-op after a clean save/discard.
    func applicationWillTerminate(_ notification: Notification) {
        WorkspaceModel.active?.flushAutosaveBeforeTermination()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
