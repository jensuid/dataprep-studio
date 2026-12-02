// DataPrep Studio — app entry point (TASK-P2-005).
//
// `swift run DataPrepApp` opens the Explore workspace. `--snapshots` runs the
// offscreen UI-evidence capture and exits (see SnapshotRunner).

import SwiftUI
import AppKit
import ExploreUI

@main
enum DataPrepAppMain {
    static func main() {
        if CommandLine.arguments.contains("--snapshots") {
            SnapshotRunner.run()
        } else {
            DataPrepStudioApp.main()
        }
    }
}

struct DataPrepStudioApp: App {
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
