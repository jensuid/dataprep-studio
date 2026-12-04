// DataPrep Studio — Workspace (P3): 4-region shell.
//
// Toolbar / sidebar / canvas / inspector, following the FROZEN Design
// Foundation and the P3 design spike (docs/design/workspace/). Import and
// export reuse the P2 sheets; the canvas is the default centre region (§3.1).

import SwiftUI
import AppKit
import Domain
import DataEngine
import Execution
import Learning
import ExploreUI

public struct WorkspaceRootView: View {
    @ObservedObject var model: WorkspaceModel
    @Environment(\.colorScheme) private var colorScheme

    @State private var importDraft: ImportDraft?
    @State private var exportDraft: ExportDraft?
    @State private var addStepAnchor: NodeID?

    public init(model: WorkspaceModel) {
        self.model = model
    }

    private var palette: Palette { Palette(scheme: colorScheme) }

    public var body: some View {
        VStack(spacing: 0) {
            regionMarker(WX.root, label: "Workspace")
            toolbar
            projectBanners
            DividerLine()
            HStack(spacing: 0) {
                if !model.sidebarCollapsed {
                    WorkspaceSidebarView(model: model, onAddData: { openImport() })
                    VerticalDivider()
                }
                FlowCanvasView(model: model, onAddData: { openImport() })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if !model.inspectorCollapsed {
                    VerticalDivider()
                    WorkspaceInspectorView(model: model)
                }
            }
            // P5-A1: the Guided Challenges tray is a bottom in-flow region, not
            // an overlay; it is absent (0 pt) until the user opens it.
            if model.challenge.isOpen {
                ChallengeTrayView(model: model)
            }
        }
        .frame(
            minWidth: DesignTokens.Control.minWindow.width,
            minHeight: DesignTokens.Control.minWindow.height
        )
        .background(palette.background)
        .environment(\.palette, palette)
        .preferredColorScheme(model.appearanceOverride)
        .sheet(item: $importDraft) { draft in
            ImportSheetView(
                draft: draft,
                onFinished: { handle, result, url in
                    await model.addInput(result: result, name: draft.fileURL?.lastPathComponent ?? "dataset.csv", url: url)
                    draft.finishAndCleanup()
                },
                onClose: {
                    draft.cancelAndCleanup()
                    importDraft = nil
                }
            )
        }
        .sheet(item: $exportDraft) { draft in
            ExportSheetView(draft: draft, onClose: { exportDraft = nil })
        }
        // P5 learning: the Learn-more reference is a sheet (never an inspector
        // tab). Esc/Close clears the item and focus returns to the source
        // button in the concept card.
        .sheet(item: $model.learnMoreCard) { card in
            LearningLearnMoreSheet(card: card, onClose: { model.closeLearnMore() })
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(rootLabel)
    }

    private var rootLabel: String {
        if !model.hasNodes { return "Workspace, empty flow" }
        let stale = model.staleCount
        return "Workspace, \(model.graph.nodes.count) steps\(stale > 0 ? ", \(stale) need running" : "")"
    }

    // MARK: - Toolbar

    private var toolbar: some View {
        HStack(spacing: DesignTokens.Space.s2) {
            regionMarker(WX.toolbar, label: "Toolbar")
            VStack(alignment: .leading, spacing: 1) {
                Text("Flow — \(model.projectDisplayName)")
                    .font(DesignTokens.font(.title))
                    .foregroundColor(palette.textPrimary)
                    .lineLimit(1)
                    .accessibilityIdentifier(WX.projectTitle)
                Text(model.saveStatusText)
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(model.autosaveError == nil
                                     ? palette.textSecondary : palette.warningText)
                    .lineLimit(1)
                    .accessibilityLabel("Save status, \(model.saveStatusText)")
                    .accessibilityIdentifier(WX.saveStatus)
            }
            Spacer(minLength: DesignTokens.Space.s2)

            projectMenu

            Button {
                openImport()
            } label: {
                HStack(spacing: DesignTokens.Space.s1) {
                    Image(systemName: "plus").font(.system(size: 10, weight: .bold))
                    Text("Add Data")
                }
            }
            .buttonStyle(DSButtonStyle(kind: .primary, height: DesignTokens.Control.sheetActionHeight))
            .disabled(model.runPhase == .running)
            .help(model.runPhase == .running
                  ? "Wait for the run to finish or Cancel it before adding data"
                  : "Import a CSV or TSV file (⌘I)")
            .keyboardShortcut("i", modifiers: .command)
            .accessibilityIdentifier(WX.addData)

            addStepMenu
            runButton
            exportButton
            learnerModeButton

            Rectangle().fill(palette.border).frame(width: 1, height: 22)

            iconAction(
                systemName: "arrow.uturn.backward",
                help: "Undo the last flow change (⌘Z)",
                id: WX.undo,
                enabled: model.canUndo
            ) { model.undo() }
            iconAction(
                systemName: "arrow.uturn.forward",
                help: "Redo the last undone change (⇧⌘Z)",
                id: WX.redo,
                enabled: model.canRedo
            ) { model.redo() }

            Rectangle().fill(palette.border).frame(width: 1, height: 22)

            IconButton(
                systemName: model.sidebarCollapsed ? "sidebar.right" : "sidebar.left",
                help: model.sidebarCollapsed ? "Show data sources" : "Collapse sidebar"
            ) {
                model.sidebarCollapsed.toggle()
            }

            Menu {
                Button("System") { model.appearanceOverride = nil }
                Button("Light") { model.appearanceOverride = .light }
                Button("Dark") { model.appearanceOverride = .dark }
            } label: {
                Image(systemName: "circle.lefthalf.filled")
                    .font(.system(size: 12))
                    .frame(width: DesignTokens.Control.minHitTarget, height: DesignTokens.Control.minHitTarget)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: DesignTokens.Control.minHitTarget)
            .help("Appearance")

            IconButton(
                systemName: "rectangle.righthalf.inset.filled",
                help: model.inspectorCollapsed ? "Show inspector" : "Collapse inspector"
            ) {
                model.inspectorCollapsed.toggle()
            }
        }
        .padding(.horizontal, DesignTokens.Space.s3)
        .frame(height: DesignTokens.Control.toolbarHeight)
        .background(palette.surface)
        .overlay(Rectangle().frame(height: 1).foregroundColor(palette.border), alignment: .bottom)
    }

    private func regionMarker(_ identifier: String, label: String) -> some View {
        Color.clear
            .frame(width: 1, height: 1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityIdentifier(identifier)
    }

    private var projectMenu: some View {
        Menu {
            Button("New Project") { newProject() }
                .keyboardShortcut("n", modifiers: .command)
            Button("Open…") { openProject() }
                .keyboardShortcut("o", modifiers: .command)
            Divider()
            Button("Save") { saveProject() }
                .keyboardShortcut("s", modifiers: .command)
                .disabled(!model.isDirty && model.projectURL != nil)
            Button("Save As…") { saveProjectAs() }
                .keyboardShortcut("s", modifiers: [.command, .shift])
        } label: {
            HStack(spacing: DesignTokens.Space.s1) {
                Image(systemName: "folder").font(.system(size: 11, weight: .semibold))
                Text("Project")
            }
            .font(DesignTokens.font(.body))
            .foregroundColor(palette.textPrimary)
            .padding(.horizontal, DesignTokens.Space.s2)
            .frame(height: max(DesignTokens.Control.sheetActionHeight, DesignTokens.Control.minHitTarget))
            .background(RoundedRectangle(cornerRadius: DesignTokens.Radius.control).fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: DesignTokens.Radius.control).strokeBorder(palette.border))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .help("New, open, and save projects (⌘S saves; ⌘O opens)")
        .accessibilityLabel("Project actions")
        .accessibilityIdentifier(WX.projectMenu)
    }

    private func iconAction(
        systemName: String,
        help: String,
        id: String,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: DesignTokens.Control.minHitTarget,
                       height: DesignTokens.Control.minHitTarget)
        }
        .buttonStyle(DSButtonStyle(kind: .quiet, height: DesignTokens.Control.minHitTarget))
        .disabled(!enabled)
        .help(help)
        .accessibilityLabel(help)
        .accessibilityIdentifier(id)
    }

    @ViewBuilder
    private var projectBanners: some View {
        if let record = model.pendingRecovery {
            InlineBanner(
                kind: .warning,
                title: "Recover unsaved project?",
                detail: "\(record.metadata.projectName) · autosaved \(record.metadata.savedAt.formatted(date: .abbreviated, time: .shortened))"
            ) {
                HStack(spacing: DesignTokens.Space.s1) {
                    regionMarker(WX.recoveryBanner, label: "Recovery banner")
                    Button("Discard") { model.discardPendingRecovery() }
                        .buttonStyle(DSButtonStyle(kind: .quiet, height: DesignTokens.Control.height))
                        .accessibilityIdentifier(WX.discardRecoveryAction)
                    Button("Recover") {
                        Task { await model.recoverPendingProject() }
                    }
                    .buttonStyle(DSButtonStyle(kind: .primary, height: DesignTokens.Control.height))
                    .accessibilityIdentifier(WX.recoverAction)
                }
            }
            .padding(.horizontal, DesignTokens.Space.s3)
            .padding(.top, DesignTokens.Space.s2)
            .accessibilityIdentifier(WX.recoveryBanner)
        }
        if let problem = model.firstSourceProblem {
            InlineBanner(
                kind: problem.state == .missing ? .error : .warning,
                title: sourceProblemTitle(problem.name, state: problem.state),
                detail: model.sourceProblemCount > 1
                    ? "Plus \(model.sourceProblemCount - 1) other source issue(s). Opening imported the current file where possible."
                    : "The project still opens; results may differ from the last saved run."
            ) {
                HStack(spacing: DesignTokens.Space.s1) {
                    if problem.state == .missing {
                        Button("Locate…") { locateSource(problem.nodeID) }
                            .buttonStyle(DSButtonStyle(kind: .secondary, height: DesignTokens.Control.height))
                    } else {
                        Button("Reload") {
                            Task { await model.reloadSource(problem.nodeID) }
                        }
                        .buttonStyle(DSButtonStyle(kind: .secondary, height: DesignTokens.Control.height))
                    }
                }
            }
            .padding(.horizontal, DesignTokens.Space.s3)
            .padding(.top, DesignTokens.Space.s2)
            .accessibilityIdentifier(WX.sourceBanner)
        }
        if let error = model.autosaveError {
            InlineBanner(kind: .error, title: "Autosave failed.", detail: error)
                .padding(.horizontal, DesignTokens.Space.s3)
                .padding(.top, DesignTokens.Space.s2)
                .accessibilityIdentifier(WX.autosaveBanner)
        }
    }

    private func sourceProblemTitle(_ name: String, state: SourceLoadState) -> String {
        switch state {
        case .missing: return "\(name) is missing."
        case .changed: return "\(name) changed on disk."
        case .failed(let message): return "\(name) could not be loaded — \(message)"
        case .loading, .loaded: return ""
        }
    }

    private var addStepMenu: some View {
        Menu {
            ForEach(NodeStyles.addStepGroups, id: \.title) { group in
                Section(group.title) {
                    ForEach(group.kinds, id: \.self) { kind in
                        Button {
                            if model.addStep(kind: kind) == nil {
                                // No anchor: the canvas empty state explains it.
                                model.statusMessage = StatusMessage(
                                    kind: .info,
                                    title: "Select a step first.",
                                    detail: "Add Step attaches to the selected node (or the last step)."
                                )
                            }
                        } label: {
                            Label(NodeStyles.style(for: kind).label, systemImage: NodeStyles.style(for: kind).symbol)
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: DesignTokens.Space.s1) {
                Image(systemName: "plus.square.on.square").font(.system(size: 10, weight: .semibold))
                Text("Add Step")
            }
            .font(DesignTokens.font(.body))
            .foregroundColor(model.hasNodes ? palette.textPrimary : palette.textTertiary)
            .padding(.horizontal, DesignTokens.Space.s2)
            .frame(height: max(DesignTokens.Control.sheetActionHeight, DesignTokens.Control.minHitTarget))
            .background(RoundedRectangle(cornerRadius: DesignTokens.Radius.control).fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: DesignTokens.Radius.control).strokeBorder(palette.border))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .frame(minWidth: 92)
        .disabled(!model.hasNodes)
        .help("Add a preparation step after the selected node (⌘⇧A)")
        .keyboardShortcut("a", modifiers: [.command, .shift])
        .accessibilityIdentifier(WX.addStep)
    }

    private var runButton: some View {
        Group {
            if model.runPhase == .running {
                Button {
                    model.cancelRun()
                } label: {
                    HStack(spacing: DesignTokens.Space.s1) {
                        Image(systemName: "stop.fill").font(.system(size: 9))
                        Text("Cancel")
                    }
                }
                .buttonStyle(DSButtonStyle(kind: .destructive, height: DesignTokens.Control.sheetActionHeight))
                .disabled(model.isCancelling)
                .keyboardShortcut(".", modifiers: .command)
                .accessibilityIdentifier(WX.cancel)
            } else {
                Button {
                    model.run()
                } label: {
                    HStack(spacing: DesignTokens.Space.s1) {
                        Image(systemName: "play.fill").font(.system(size: 9))
                        Text(model.stale.isEmpty ? "Run" : "Run \(model.stale.count)")
                    }
                }
                .buttonStyle(DSButtonStyle(kind: .secondary, height: DesignTokens.Control.sheetActionHeight))
                .disabled(!model.hasNodes || model.graph.nodes.values.allSatisfy { $0.kind == .input })
                .help("Run stale steps and their downstream nodes (⌘R)")
                .keyboardShortcut("r", modifiers: .command)
                .accessibilityIdentifier(WX.run)
            }
        }
    }

    /// Learner Mode toggle (P5-D4/D6). Icon-only so the FROZEN 1100×700
    /// toolbar keeps its fit; the accessible name/value carry the state and the
    /// tooltip explains both directions. Default OFF (Q6).
    private var learnerModeButton: some View {
        Button {
            model.toggleLearnerMode()
        } label: {
            Image(systemName: model.learning.isLearnerModeEnabled
                  ? "graduationcap.fill" : "graduationcap")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(model.learning.isLearnerModeEnabled
                                 ? palette.accentText : palette.textSecondary)
                .frame(width: DesignTokens.Control.minHitTarget,
                       height: DesignTokens.Control.minHitTarget)
                .background(
                    RoundedRectangle(cornerRadius: DesignTokens.Radius.control,
                                     style: .continuous)
                        .fill(model.learning.isLearnerModeEnabled
                              ? palette.accentMuted : Color.clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(model.learning.isLearnerModeEnabled
              ? "Hide learning aids (reopen with Learn)"
              : "Show concept cards and quality hints")
        .accessibilityLabel("Learner Mode")
        .accessibilityValue(model.learnerModeAccessibilityValue)
        .accessibilityAddTraits(model.learning.isLearnerModeEnabled ? .isSelected : [])
        .accessibilityIdentifier(WX.learnerMode)
        .keyboardShortcut("l", modifiers: [.command, .shift])
    }

    private var exportButton: some View {
        Button {
            openExport()
        } label: {
            HStack(spacing: DesignTokens.Space.s1) {
                Image(systemName: "square.and.arrow.up").font(.system(size: 10, weight: .semibold))
                Text("Export")
            }
        }
        .buttonStyle(DSButtonStyle(kind: .secondary, height: DesignTokens.Control.sheetActionHeight))
        .disabled(exportTarget == nil)
        .help(exportTarget == nil
              ? "Run a step or select a source before exporting"
              : "Export the selected step's result to a new CSV file (⌘E)")
        .keyboardShortcut("e", modifiers: .command)
        .accessibilityIdentifier(WX.export)
    }

    private var exportTarget: NodeID? {
        if let selection = model.selection, model.results[selection] != nil || model.bindings[selection] != nil {
            return selection
        }
        if let output = model.graph.nodes.values.first(where: { $0.kind == .output }), model.results[output.id] != nil {
            return output.id
        }
        return nil
    }

    // MARK: - Actions

    private func newProject() {
        guard model.confirmDiscardUnsavedChanges() else { return }
        model.newProject()
    }

    private func openProject() {
        guard model.confirmDiscardUnsavedChanges() else { return }
        guard let url = WorkspaceModel.chooseOpenURL() else { return }
        Task { await model.openProject(at: url) }
    }

    private func saveProject() {
        if model.projectURL == nil {
            saveProjectAs()
        } else {
            Task { await model.saveProject() }
        }
    }

    private func saveProjectAs() {
        guard let url = WorkspaceModel.chooseSaveURL(defaultName: model.projectDisplayName) else { return }
        Task {
            await model.saveProject(to: url,
                                    name: url.deletingPathExtension().lastPathComponent)
        }
    }

    private func locateSource(_ nodeID: NodeID) {
        guard let url = WorkspaceModel.chooseDataSourceURL() else { return }
        Task { await model.relinkSource(nodeID, to: url) }
    }

    private func openImport() {
        guard model.runPhase != .running else {
            model.statusMessage = StatusMessage(
                kind: .warning,
                title: "A run is in progress.",
                detail: "Wait for it to finish or press Cancel before adding data."
            )
            return
        }
        importDraft = ImportDraft(engine: model.dataEngine)
    }

    private func openExport() {
        guard let target = exportTarget else { return }
        Task {
            guard let context = await model.exportContext(for: target) else { return }
            exportDraft = ExportDraft(context: context, engine: model.dataEngine)
        }
    }
}

// MARK: - Vertical divider

public struct VerticalDivider: View {
    @Environment(\.palette) private var palette
    public init() {}
    public var body: some View {
        Rectangle()
            .fill(palette.border)
            .frame(width: 1)
            .accessibilityHidden(true)
    }
}
