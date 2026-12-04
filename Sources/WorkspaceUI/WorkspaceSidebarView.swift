// DataPrep Studio — Workspace (P3): left sidebar (Data Sources + Flow Outline).
//
// The Flow Outline is the keyboard- and VoiceOver-complete alternative to the
// canvas (spec §3.8): every canvas action (select, configure, rename, duplicate,
// disable, delete, run from here, connect) exists here as a menu action.

import SwiftUI
import Domain
import ExploreUI

public struct WorkspaceSidebarView: View {
    @ObservedObject var model: WorkspaceModel
    @Environment(\.palette) private var palette

    public var onAddData: () -> Void

    @State private var renameNode: FlowNode?
    @State private var renameText = ""
    @FocusState private var focusedNode: NodeID?
    @FocusState private var challengeEntryFocused: Bool

    public init(model: WorkspaceModel, onAddData: @escaping () -> Void) {
        self.model = model
        self.onAddData = onAddData
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Sidebar")
                .accessibilityIdentifier(WX.sidebar)
            sourcesSection
            DividerLine()
            outlineSection
        }
        .frame(width: DesignTokens.Control.sidebarWidth)
        .background(palette.surface)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Data sources and flow outline")
        .onChange(of: model.selection) { selection in
            focusedNode = selection
        }
        .onChange(of: model.challengeFocusRequest) { _ in
            challengeEntryFocused = true
        }
        .alert("Rename step", isPresented: Binding(
            get: { renameNode != nil },
            set: { if !$0 { renameNode = nil } }
        )) {
            TextField("Step title", text: $renameText)
            Button("Rename") {
                if let node = renameNode, !renameText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    model.renameNode(node.id, to: renameText)
                }
                renameNode = nil
            }
            Button("Cancel", role: .cancel) { renameNode = nil }
        } message: {
            Text("The title is shown on the canvas and in this outline.")
        }
    }

    // MARK: - Sources

    private var sourcesSection: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s1) {
            HStack(spacing: DesignTokens.Space.s2) {
                Text("Data Sources")
                    .font(DesignTokens.font(.section))
                    .foregroundColor(palette.textPrimary)
                Text("\(model.sources.count)")
                    .font(DesignTokens.font(.mono))
                    .foregroundColor(palette.textSecondary)
                Spacer()
                Button(action: onAddData) {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: DesignTokens.Control.minHitTarget, height: DesignTokens.Control.minHitTarget)
                }
                .buttonStyle(.plain)
                .help("Add Data")
                .accessibilityLabel("Add Data")
            }
            .padding(.horizontal, DesignTokens.Space.s2)
            .padding(.top, DesignTokens.Space.s3)

            if model.sources.isEmpty {
                Text("No data sources yet.")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .padding(.horizontal, DesignTokens.Space.s2)
                    .padding(.bottom, DesignTokens.Space.s2)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 1) {
                        ForEach(model.sources) { source in
                            sourceRow(source)
                        }
                    }
                    .padding(.horizontal, DesignTokens.Space.s1)
                }
                .frame(maxHeight: 180)
            }
        }
    }

    private func sourceRow(_ source: WorkspaceSource) -> some View {
        let isSelected = model.selection == source.nodeID
        let status = model.statuses[source.nodeID] ?? .succeeded
        return Button {
            model.selectSource(source)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(statusColor(status))
                        .frame(width: 8, height: 8)
                    Text(source.name)
                        .font(DesignTokens.font(.body))
                        .foregroundColor(palette.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Text("\(source.rowCount.formatted()) × \(source.columnCount)"
                     + (source.isPartial ? " · partial preview" : "")
                     + (source.report?.isPartial == true ? " · not full" : ""))
                    .font(DesignTokens.font(.mono))
                    .foregroundColor(palette.textSecondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.control)
                    .fill(isSelected ? palette.accentMuted : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusRing(palette, isActive: isSelected)
        .accessibilityLabel("\(source.name), \(statusLabel(status)), \(source.rowCount) rows, \(source.columnCount) columns")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: - Outline

    private var challengeEntryValue: String {
        if !model.challenge.isOpen && model.challenge.activeChallenge == nil {
            return "closed"
        }
        guard let active = model.challenge.activeChallenge else {
            return model.challenge.isOpen ? "open" : "closed"
        }
        switch model.challenge.checkState {
        case .passed: return "challenge in progress: \(active.title), passed"
        case .notYet: return "challenge in progress: \(active.title), not yet"
        default: return "challenge in progress: \(active.title)"
        }
    }

    private var challengeDotColor: Color {
        switch model.challenge.checkState {
        case .passed: return palette.success
        case .notYet, .cancelled: return palette.warning
        default: return palette.accent
        }
    }

    private var outlineSection: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s1) {
            HStack(spacing: DesignTokens.Space.s2) {
                Text("Flow Outline")
                    .font(DesignTokens.font(.section))
                    .foregroundColor(palette.textPrimary)
                Text("\(model.graph.nodes.count)")
                    .font(DesignTokens.font(.mono))
                    .foregroundColor(palette.textSecondary)
                Spacer()
                // P5-A1 entry: a 24×24 flag in the Flow Outline header (the
                // toolbar stays unchanged). A small status dot shows an active
                // challenge when the panel is closed.
                Button {
                    model.toggleChallengePanel()
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "flag.checkered")
                            .font(.system(size: 11, weight: .semibold))
                            .frame(width: DesignTokens.Control.minHitTarget,
                                   height: DesignTokens.Control.minHitTarget)
                        if model.challenge.hasActiveChallenge {
                            Circle()
                                .fill(challengeDotColor)
                                .frame(width: 5, height: 5)
                                .offset(x: -3, y: 4)
                        }
                    }
                }
                .buttonStyle(.plain)
                .help("Practise on a curated dataset (⌘⇧G)")
                .accessibilityIdentifier(WX.challengeEntry)
                .accessibilityLabel("Guided challenges")
                .accessibilityValue(challengeEntryValue)
                .focused($challengeEntryFocused)
                Button {
                    model.requestFit()
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 10, weight: .semibold))
                        .frame(width: DesignTokens.Control.minHitTarget, height: DesignTokens.Control.minHitTarget)
                }
                .buttonStyle(.plain)
                .help("Fit canvas to the flow")
                .accessibilityLabel("Fit canvas")
            }
            .padding(.horizontal, DesignTokens.Space.s2)
            .padding(.top, DesignTokens.Space.s2)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(model.outlineNodes) { node in
                        outlineRow(node)
                    }
                }
                .padding(.horizontal, DesignTokens.Space.s1)
            }

            if model.hasNodes {
                Text("Every canvas action is available here: rename, duplicate, disable, delete, run from here, connect to…")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, DesignTokens.Space.s2)
                    .padding(.vertical, DesignTokens.Space.s2)
            }
        }
    }

    private func outlineRow(_ node: FlowNode) -> some View {
        let style = NodeStyles.style(for: node.kind)
        let status = model.statuses[node.id] ?? (node.isEnabled ? .idle : .disabled)
        let depth = CGFloat(model.outlineDepth(of: node.id))
        let isSelected = model.selection == node.id
        return Button {
            model.selectNode(node.id)
        } label: {
            HStack(spacing: 6) {
                Color.clear.frame(width: depth * 10, height: 1)
                Image(systemName: style.symbol)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(style.color(palette))
                    .frame(width: 14)
                Text(node.title)
                    .font(DesignTokens.font(.body))
                    .foregroundColor(palette.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 2)
                if status != .idle {
                    HStack(spacing: 3) {
                        Image(systemName: NodeStatusStyles.style(for: status).symbol)
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundColor(palette.color(NodeStatusStyles.style(for: status).textColor))
                        Text(NodeStatusStyles.style(for: status).label)
                            .font(.system(size: 11))
                            .foregroundColor(palette.color(NodeStatusStyles.style(for: status).textColor))
                            .lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, 6)
            .frame(height: 26)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.control)
                    .fill(isSelected ? palette.accentMuted : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focused($focusedNode, equals: node.id)
        .onMoveCommand { direction in
            switch direction {
            case .up: _ = model.moveSelection(up: true)
            case .down: _ = model.moveSelection(up: false)
            default: break
            }
        }
        .focusRing(palette, isActive: isSelected || focusedNode == node.id)
        .contextMenu { contextMenu(for: node) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(outlineLabel(node, status: status, style: style))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(WX.outlineRow(node.id))
    }

    private func outlineLabel(_ node: FlowNode, status: NodeExecutionStatus, style: NodeStyle) -> String {
        var label = "\(node.title), \(style.label), \(NodeStatusStyles.style(for: status).label)"
        if !node.isEnabled { label += ", disabled, bypassed" }
        let inputs = model.orderedInputs(of: node.id)
        if inputs.isEmpty {
            label += node.kind == .input ? ", source" : ", no input"
        } else {
            let titles = inputs.compactMap { model.graph.node($0)?.title }
            label += ", inputs: \(titles.joined(separator: ", "))"
        }
        return label
    }

    @ViewBuilder
    private func contextMenu(for node: FlowNode) -> some View {
        Button("Configure") { model.selectNode(node.id) }
        if node.kind != .input {
            Button("Run from here") { model.runFrom(node.id) }
        }
        Button("Rename…") {
            renameText = node.title
            renameNode = node
        }
        if node.kind != .input {
            Button("Duplicate") { model.duplicateNode(node.id) }
        }
        Button(node.isEnabled ? "Disable (bypass)" : "Enable") {
            model.toggleEnabled(node.id)
        }
        Menu("Connect to…") {
            let targets = model.outlineNodes.filter { target in
                target.id != node.id
                    && target.kind.mayHaveIncomingConnections
                    && !model.graph.edges.contains { $0.source == node.id && $0.target == target.id }
            }
            if targets.isEmpty {
                Text("No available target")
            } else {
                ForEach(targets) { target in
                    Button(target.title) {
                        _ = model.connect(source: node.id, target: target.id)
                    }
                }
            }
        }
        if node.kind != .input {
            Divider()
            Button("Delete", role: .destructive) { model.deleteNode(node.id) }
        }
    }

    // MARK: - Helpers

    private func statusColor(_ status: NodeExecutionStatus) -> Color {
        let style = NodeStatusStyles.style(for: status)
        return style.color.map { palette.color($0) } ?? palette.textTertiary
    }

    private func statusLabel(_ status: NodeExecutionStatus) -> String {
        NodeStatusStyles.style(for: status).label
    }
}
