// DataPrep Studio — app entry point (TASK-P3-002).
//
// Default: Workspace (flow canvas). `--explore` opens the P2 Explore screen.
// `--snapshots` / `--workspace-snapshots` run the offscreen UI-evidence capture.

import SwiftUI
import AppKit
import ExploreUI
import WorkspaceUI

@main
enum DataPrepAppMain {
    static func main() {
        if CommandLine.arguments.contains("--snapshots") {
            SnapshotRunner.run()
        } else if CommandLine.arguments.contains("--workspace-snapshots") {
            WorkspaceSnapshotRunner.run()
        } else if CommandLine.arguments.contains("--explore") {
            ExploreApp.main()
        } else {
            WorkspaceApp.main()
        }
    }
}

struct WorkspaceApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = WorkspaceModel()

    var body: some Scene {
        WindowGroup("DataPrep Studio — Workspace") {
            WorkspaceRootView(model: model)
                .preferredColorScheme(model.appearanceOverride)
        }
        .defaultSize(width: DesignTokens.Control.designWindow.width, height: DesignTokens.Control.designWindow.height)
        .windowResizability(.contentMinSize)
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

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
