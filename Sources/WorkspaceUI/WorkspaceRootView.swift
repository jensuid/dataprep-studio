// DataPrep Studio — Workspace (P3): 4-region shell.
//
// Toolbar / sidebar / canvas / inspector, following the FROZEN Design
// Foundation and the P3 design spike (docs/design/workspace/). Import and
// export reuse the P2 sheets; the canvas is the default centre region (§3.1).

import SwiftUI
import Domain
import DataEngine
import Execution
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
            toolbar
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
        .accessibilityIdentifier(WX.root)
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
            HStack(spacing: DesignTokens.Space.s2) {
                Text("Flow — \(projectName)")
                    .font(DesignTokens.font(.title))
                    .foregroundColor(palette.textPrimary)
                    .lineLimit(1)
                Text("Session only · not saved")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: DesignTokens.Space.s3)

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
                  : "Import a CSV or TSV file (⌘O)")
            .keyboardShortcut("o", modifiers: .command)
            .accessibilityIdentifier(WX.addData)

            addStepMenu
            runButton
            exportButton

            Rectangle().fill(palette.border).frame(width: 1, height: 22)

            Button("Undo") {}
                .buttonStyle(DSButtonStyle(kind: .quiet))
                .disabled(true)
                .help("Undo arrives in P4")
            Button("Redo") {}
                .buttonStyle(DSButtonStyle(kind: .quiet))
                .disabled(true)
                .help("Redo arrives in P4")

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
        .accessibilityIdentifier(WX.toolbar)
    }

    private var projectName: String {
        model.sources.first?.name ?? "Untitled"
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
