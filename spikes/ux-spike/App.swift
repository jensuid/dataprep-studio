// DataPrep Studio — Phase 0 / Task 4: Workspace UX Spike
// Feasibility prototype ONLY — no polish. Validates: SwiftUI Canvas edge layer,
// interactive node views, pan/zoom, selection, inspector, data preview table.

import SwiftUI

@main
struct UXSpikeApp: App {
    var body: some Scene {
        WindowGroup {
            WorkspaceView()
                .frame(minWidth: 1100, minHeight: 700)
        }
    }
}
