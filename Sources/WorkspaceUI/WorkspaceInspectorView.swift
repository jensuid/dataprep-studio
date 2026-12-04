// DataPrep Studio — Workspace (P3): inspector (Config / Preview / Diagnostics).
//
// Structure follows spec §3.4: title + purpose, required configuration,
// collapsed advanced settings, validation feedback, preview summary, and
// Preview / Apply / Revert. Validation is local; only Preview and Run call the
// execution engine, and Apply only commits + marks stale.

import SwiftUI
import Domain
import DataEngine
import Execution
import Learning
import ExploreUI

public struct WorkspaceInspectorView: View {
    @ObservedObject var model: WorkspaceModel
    @Environment(\.palette) private var palette
    @State private var renameNode: FlowNode?
    @State private var renameText = ""
    @FocusState private var learnButtonFocused: Bool

    public init(model: WorkspaceModel) {
        self.model = model
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .frame(width: 1, height: 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Inspector")
                .accessibilityIdentifier(WX.inspector)
            if let node = model.selectedNode {
                header(node)
                qualityHintSlot
                tabs
                DividerLine()
                ScrollView {
                    VStack(alignment: .leading, spacing: DesignTokens.Space.s3) {
                        switch model.inspectorTab {
                        case .config:
                            configPane(node)
                        case .preview:
                            previewPane(node)
                        case .diagnostics:
                            diagnosticsPane(node)
                        }
                    }
                    .padding(DesignTokens.Space.s3)
                }
                footer(node)
            } else {
                emptyState
            }
        }
        .frame(width: DesignTokens.Control.inspectorWidth)
        .background(palette.surface)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Inspector")
        .onChange(of: model.selection) { _ in
            if model.inspectorTab != .config, let selection = model.selection {
                Task { await model.loadNodePreview(selection) }
            }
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
            Text("The title is shown on the canvas and in the flow outline.")
        }
        .onChange(of: model.inspectorTab) { tab in
            guard tab != .config, let selection = model.selection else { return }
            Task { await model.loadNodePreview(selection) }
        }
    }

    // MARK: - Header / tabs

    private func header(_ node: FlowNode) -> some View {
        let style = NodeStyles.style(for: node.kind)
        let status = model.statuses[node.id] ?? .idle
        return VStack(alignment: .leading, spacing: DesignTokens.Space.s1) {
            HStack(alignment: .firstTextBaseline, spacing: DesignTokens.Space.s2) {
                Image(systemName: style.symbol)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(style.color(palette))
                Text(node.title)
                    .font(DesignTokens.font(.title))
                    .foregroundColor(palette.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
                learnButton(node)
                actionsMenu(node)
                Button {
                    model.inspectorCollapsed = true
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .frame(width: DesignTokens.Control.minHitTarget, height: DesignTokens.Control.minHitTarget)
                }
                .buttonStyle(.plain)
                .help("Collapse inspector")
                .accessibilityLabel("Collapse inspector")
            }
            HStack(spacing: DesignTokens.Space.s2) {
                Text("\(style.label) · \(NodeStatusStyles.style(for: status).label)")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                if !node.isEnabled {
                    Text("disabled · bypass")
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textTertiary)
                }
                if model.showsHintsChip {
                    Button {
                        model.reopenQualityHint()
                    } label: {
                        Text("Hints (1)")
                            .font(DesignTokens.font(.caption))
                            .foregroundColor(palette.textPrimary)
                            .padding(.horizontal, DesignTokens.Space.s2)
                            .frame(height: DesignTokens.Control.minHitTarget)
                            .background(
                                RoundedRectangle(cornerRadius: DesignTokens.Radius.pill,
                                                 style: .continuous)
                                    .fill(palette.accentMuted))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(WX.hintsChip)
                    .accessibilityLabel("Hints, 1 available")
                    .help("Show the dismissed quality hint again (does not turn on Learner Mode)")
                }
                Spacer()
                if model.stale.contains(node.id), status != .running, status != .queued {
                    Text("stale — run to update")
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.warningText)
                }
            }
            Text(style.purpose)
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, DesignTokens.Space.s3)
        .padding(.top, DesignTokens.Space.s3)
        .padding(.bottom, DesignTokens.Space.s2)
    }

    /// Header **Learn** action: always present, even when Learner Mode is off
    /// and even after a dismissal. It opens the card without changing the mode
    /// (FROZEN §P5 P5-D4) and exposes its expanded state as the AX value.
    private func learnButton(_ node: FlowNode) -> some View {
        let card = model.selectedConceptCard
        let title = card?.title ?? node.title
        return Button {
            model.learnAboutSelectedNode()
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "book")
                    .font(.system(size: 10, weight: .medium))
                Text("Learn")
                    .font(DesignTokens.font(.caption))
            }
            .foregroundColor(palette.textPrimary)
            .padding(.horizontal, DesignTokens.Space.s2)
            .frame(minWidth: DesignTokens.Control.minHitTarget,
                   minHeight: DesignTokens.Control.minHitTarget)
            .background(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.control, style: .continuous)
                    .fill(palette.surface))
            .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.control, style: .continuous)
                    .strokeBorder(palette.border))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focused($learnButtonFocused)
        .accessibilityIdentifier(WX.learn)
        .accessibilityLabel("Learn about \(title), opens concept card")
        .accessibilityValue(model.learningCardAccessibilityValue)
        .help("Open the concept card for this step")
        .onExitCommand {
            if model.isLearningCardVisible { model.dismissLearningCard() }
        }
    }

    /// Hint slot under the header (design flow §3/§4.2). It is in the header, so
    /// it stays visible across Config/Preview/Diagnostics and never moves the
    /// footer. Learner Mode off removes it entirely (ST-37).
    @ViewBuilder
    private var qualityHintSlot: some View {
        if let hint = model.selectedQualityHint, model.isQualityHintVisible {
            LearningQualityHintView(model: model, hint: hint)
                .padding(.horizontal, DesignTokens.Space.s3)
                .padding(.bottom, DesignTokens.Space.s2)
        }
    }

    /// Keyboard-complete entry point for node actions (W4/A1). The canvas and
    /// outline context menus remain pointer shortcuts; this Menu is reachable by
    /// Tab/Enter from the inspector header.
    private func actionsMenu(_ node: FlowNode) -> some View {
        Menu {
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
                        Button(target.title) { _ = model.connect(source: node.id, target: target.id) }
                    }
                }
            }
            Divider()
            Button("Delete", role: .destructive) { model.deleteNode(node.id) }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.system(size: 12))
                .frame(width: DesignTokens.Control.minHitTarget, height: DesignTokens.Control.minHitTarget)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .frame(width: DesignTokens.Control.minHitTarget)
        .help("Step actions")
        .accessibilityLabel("Step actions for \(node.title)")
    }

    private var tabs: some View {
        HStack(spacing: 2) {
            ForEach(InspectorTab.allCases) { tab in
                Button {
                    model.inspectorTab = tab
                } label: {
                    HStack(spacing: 4) {
                        Text(tab.rawValue)
                            .font(DesignTokens.font(.section))
                        if tab == .diagnostics, let count = diagnosticCount, count > 0 {
                            Text("\(count)")
                                .font(DesignTokens.font(.mono))
                                .foregroundColor(palette.textSecondary)
                        }
                    }
                    .foregroundColor(model.inspectorTab == tab ? palette.accentText : palette.textSecondary)
                    .padding(.horizontal, DesignTokens.Space.s2)
                    .frame(height: 30)
                    .overlay(alignment: .bottom) {
                        Rectangle()
                            .fill(model.inspectorTab == tab ? palette.accent : Color.clear)
                            .frame(height: 2)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(model.inspectorTab == tab ? .isSelected : [])
            }
            Spacer()
        }
        .padding(.horizontal, DesignTokens.Space.s2)
    }

    private var diagnosticCount: Int? {
        guard let selection = model.selection else { return nil }
        let resultCount = model.results[selection]?.diagnostics.count ?? 0
        let issueCount = model.issues.filter { $0.nodeID == selection }.count
        let total = resultCount + issueCount
        return total == 0 ? nil : total
    }

    // MARK: - Config

    @ViewBuilder
    private func configPane(_ node: FlowNode) -> some View {
        // P5 learning layer: in-flow concept card above the form (never a
        // modal/overlay). Visible only while Learner Mode is on or after the
        // header Learn action; Dismiss hides it for the session.
        if model.isLearningCardVisible, let card = model.selectedConceptCard {
            LearningConceptCardView(model: model, card: card,
                                    onExit: { learnButtonFocused = true })
        }
        if node.kind == .input {
            inputConfig(node)
        } else if node.kind == .output {
            outputConfig(node)
        } else {
            validationBanner
            OperationEditorView(model: model, node: node)
            if let preview = currentPreview(node) {
                summaryCard(preview, isDraft: preview.isDraft)
            }
        }
    }

    private var validationBanner: some View {
        let errors = model.draftValidationErrors
        if !errors.isEmpty {
            return AnyView(
                InlineBanner(kind: .error, title: "This step needs attention.", detail: errors.prefix(2).joined(separator: " "))
            )
        }
        if model.draftIsDirty {
            return AnyView(
                InlineBanner(kind: .warning, title: "Unapplied changes",
                             detail: "Preview them on the input, or Apply to update the flow. Nothing has run.")
            )
        }
        return AnyView(
            InlineBanner(kind: .success, title: "Ready",
                         detail: "Configuration matches the applied step. Preview changes without committing.")
        )
    }

    private func inputConfig(_ node: FlowNode) -> some View {
        let source = model.sources.first { $0.nodeID == node.id }
        return VStack(alignment: .leading, spacing: DesignTokens.Space.s3) {
            SectionHeading("Source")
            if model.sources.first(where: { $0.nodeID == node.id }) == nil,
               let state = model.sourceLoadStates[node.id] {
                switch state {
                case .missing:
                    InlineBanner(kind: .error, title: "Source file is missing.",
                                 detail: "Locate the source file to restore this input.")
                case .failed(let message):
                    InlineBanner(kind: .error, title: "Source could not be loaded.",
                                 detail: message)
                case .changed:
                    InlineBanner(kind: .warning, title: "Source changed on disk.",
                                 detail: "Reload it to refresh this input.")
                case .loading:
                    Text("Loading source…").font(DesignTokens.font(.body))
                        .foregroundColor(palette.textSecondary)
                case .loaded:
                    EmptyView()
                }
                Button("Locate…") {
                    guard let url = WorkspaceModel.chooseDataSourceURL() else { return }
                    Task { await model.relinkSource(node.id, to: url) }
                }
                .buttonStyle(DSButtonStyle(kind: .secondary))
            }
            if let source {
                KeyValueRow("File", source.name)
                KeyValueRow("Rows × columns", "\(source.rowCount.formatted()) × \(source.columnCount)", mono: true)
                if let config = source.config {
                    if config.format == .json {
                        KeyValueRow("Format", "JSON array of objects")
                    } else {
                        KeyValueRow("Delimiter", config.delimiter)
                        KeyValueRow("Header row", config.hasHeader ? "yes" : "no")
                    }
                }
                if let report = source.report {
                    KeyValueRow("Rows read", report.rowsRead.formatted(), mono: true)
                    KeyValueRow("Rows loaded", report.rowsImported.formatted(), mono: true)
                    if report.rowsSkipped > 0 { KeyValueRow("Rows skipped", report.rowsSkipped.formatted(), mono: true) }
                    if report.rowsQuarantined > 0 { KeyValueRow("Rows quarantined", report.rowsQuarantined.formatted(), mono: true) }
                }
            }
            Text("This step is a source. Connect steps after it from the canvas or the flow outline.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func outputConfig(_ node: FlowNode) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s3) {
            InlineBanner(kind: .info, title: "Final result",
                         detail: "Output passes its input through. Export uses the selected step or this output.")
            if let result = model.results[node.id] {
                KeyValueRow("Rows × columns", "\(result.rowCount.formatted()) × \(result.columnCount)", mono: true)
            } else {
                Text("Run the flow to materialise the final result.")
                    .font(DesignTokens.font(.body))
                    .foregroundColor(palette.textSecondary)
            }
        }
    }

    // MARK: - Preview

    private func previewPane(_ node: FlowNode) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s3) {
            if model.stale.contains(node.id), (model.statuses[node.id] ?? .idle) != .running,
               (model.statuses[node.id] ?? .idle) != .queued {
                InlineBanner(kind: .warning, title: "stale — run to update",
                             detail: "The configuration changed after the last run. Results below are from the previous run.")
            }
            if model.isPreviewing {
                HStack(spacing: DesignTokens.Space.s2) {
                    ProgressView().controlSize(.small)
                    Text("Running preview on the input…")
                        .font(DesignTokens.font(.body))
                        .foregroundColor(palette.textSecondary)
                }
            }
            if let error = model.previewError {
                InlineBanner(kind: .error, title: "Preview failed", detail: error)
            }
            if let preview = currentPreview(node) {
                summaryCard(preview, isDraft: preview.isDraft)
                PreviewTableView(
                    page: preview.page,
                    emptyMessage: "No rows match this step. The input is unchanged; edit the step to include rows."
                )
                if preview.isDraft {
                    Text("Preview runs this draft on the input only. It does not change the flow, and it does not run downstream steps.")
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                } else {
                    Text("Preview only · source unchanged. Bounded to 100 rows.")
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                }
            } else if node.kind != .input {
                emptyPreview
            } else if let source = model.sources.first(where: { $0.nodeID == node.id }) {
                InlineBanner(kind: .info, title: "Source dataset",
                             detail: "\(source.rowCount.formatted()) rows × \(source.columnCount) columns. Use Preview changes on a downstream step to inspect results.")
            }
        }
    }

    private var emptyPreview: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            Text("No result yet.")
                .font(DesignTokens.font(.section))
                .foregroundColor(palette.textPrimary)
            Text("Run the flow to see this step's output. You can also stage a configuration and press Preview changes.")
                .font(DesignTokens.font(.body))
                .foregroundColor(palette.textSecondary)
            Button("Run") { model.run() }
                .buttonStyle(DSButtonStyle(kind: .primary))
                .disabled(model.runPhase == .running)
        }
        .padding(.vertical, DesignTokens.Space.s3)
    }

    private func currentPreview(_ node: FlowNode) -> PreviewOutcome? {
        if let preview = model.previewOutcome, preview.nodeID == node.id { return preview }
        if let preview = model.nodePreview, preview.nodeID == node.id { return preview }
        return nil
    }

    private func summaryCard(_ preview: PreviewOutcome, isDraft: Bool) -> some View {
        let result = preview.result
        let summary = result.summary
        return VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            HStack(spacing: DesignTokens.Space.s3) {
                kpi("\(summary.inputRows.first ?? 0)", label: "input rows")
                Image(systemName: "arrow.right").font(.system(size: 9)).foregroundColor(palette.textSecondary)
                kpi("\(summary.outputRows)", label: "output rows")
                if let removed = summary.rowsRemoved, removed > 0 {
                    kpi("−\(removed)", label: "removed")
                }
                if let added = summary.rowsAdded, added > 0 {
                    kpi("+\(added)", label: "added")
                }
            }
            HStack(spacing: DesignTokens.Space.s3) {
                kpi("\(summary.inputColumns.first ?? 0) → \(summary.outputColumns)", label: "columns")
                if summary.conversionFailures > 0 {
                    Text("\(summary.conversionFailures) conversion failure(s)")
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.warningText)
                }
                if let duplicates = summary.duplicateRowsRemoved, duplicates > 0 {
                    Text("\(duplicates) duplicate row(s) removed")
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                }
                Spacer()
                Text(isDraft ? "draft" : (result.isCached ? "cached" : "run"))
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
            }
            if let join = result.joinDiagnostics {
                JoinDiagnosticsView(diagnostics: join, kind: result.joinKind ?? .inner)
            }
            if !result.diagnostics.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(result.diagnostics) { diagnostic in
                        HStack(alignment: .top, spacing: 6) {
                            Circle()
                                .fill(diagnostic.severity == .error ? palette.error
                                      : diagnostic.severity == .warning ? palette.warning : palette.accent)
                                .frame(width: 6, height: 6)
                                .padding(.top, 4)
                            Text(diagnostic.message)
                                .font(DesignTokens.font(.caption))
                                .foregroundColor(diagnostic.severity == .error ? palette.errorText
                                                 : diagnostic.severity == .warning ? palette.warningText
                                                 : palette.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.top, 2)
            }
            Text("Aggregate summary. Cell-level diff needs stable row lineage (not in this build).")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
        }
        .padding(DesignTokens.Space.s2)
        .background(RoundedRectangle(cornerRadius: DesignTokens.Radius.card).fill(palette.surfaceMuted))
        .overlay(RoundedRectangle(cornerRadius: DesignTokens.Radius.card).strokeBorder(palette.border))
    }

    private func kpi(_ value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(DesignTokens.font(.mono))
                .foregroundColor(palette.textPrimary)
            Text(label)
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
        }
    }

    // MARK: - Diagnostics

    private func diagnosticsPane(_ node: FlowNode) -> some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s3) {
            let issues = model.issues.filter { $0.nodeID == node.id }
            let diagnostics = model.results[node.id]?.diagnostics ?? []
            if issues.isEmpty && diagnostics.isEmpty {
                VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
                    Text("No issues for this node.")
                        .font(DesignTokens.font(.section))
                        .foregroundColor(palette.textPrimary)
                    Text("Validation and execution messages will appear here. Warnings are never hidden.")
                        .font(DesignTokens.font(.body))
                        .foregroundColor(palette.textSecondary)
                }
                .padding(.vertical, DesignTokens.Space.s3)
            }
            ForEach(issues) { issue in
                issueRow(issue)
            }
            ForEach(diagnostics) { diagnostic in
                ExecutionDiagnosticRow(diagnostic: diagnostic)
            }
            if let error = issues.first(where: { $0.severity == .error })?.message {
                Text(error)
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
            }
            unknownIssues
        }
    }

    @ViewBuilder
    private var unknownIssues: some View {
        let orphan = model.issues.filter { $0.nodeID == nil || model.graph.node($0.nodeID!) == nil }
        if !orphan.isEmpty {
            SectionHeading("Flow issues")
            ForEach(orphan) { issue in
                issueRow(issue)
            }
        }
    }

    private func issueRow(_ issue: GraphIssue) -> some View {
        HStack(alignment: .top, spacing: DesignTokens.Space.s2) {
            Image(systemName: issue.severity == .error ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 10))
                .foregroundColor(issue.severity == .error ? palette.error : palette.warning)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(issue.severity == .error ? "Error" : "Warning") · \(issue.code)")
                    .font(DesignTokens.font(.mono))
                    .foregroundColor(palette.textSecondary)
                Text(issue.message)
                    .font(DesignTokens.font(.body))
                    .foregroundColor(palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: - Footer

    private func footer(_ node: FlowNode) -> some View {
        Group {
            if node.kind == .input || node.kind == .output {
                EmptyView()
            } else {
                HStack(spacing: DesignTokens.Space.s1) {
                    Button("Revert") { model.revertDraft() }
                        .buttonStyle(DSButtonStyle(kind: .quiet, height: DesignTokens.Control.height))
                        .disabled(!model.draftIsDirty)
                    Spacer(minLength: 0)
                    Button("Preview changes") { model.previewChanges() }
                        .buttonStyle(DSButtonStyle(kind: .secondary, height: DesignTokens.Control.height))
                        .disabled(!model.canPreview)
                        .help("Run this draft on the input only; the flow is not changed")
                    Button {
                        model.applyDraft()
                    } label: {
                        Text("Apply")
                    }
                    .buttonStyle(DSButtonStyle(kind: .primary, height: DesignTokens.Control.height))
                    .disabled(!model.canApply)
                    .keyboardShortcut(.return, modifiers: .command)
                    Button {
                        model.applyDraft(runAfter: true)
                    } label: {
                        Image(systemName: "play.fill")
                            .font(.system(size: 9, weight: .bold))
                    }
                    .buttonStyle(DSButtonStyle(kind: .secondary, height: DesignTokens.Control.height))
                    .disabled(!model.canApply || model.runPhase == .running)
                    .help("Apply & Run")
                    .accessibilityLabel("Apply and run")
                }
                .padding(.horizontal, DesignTokens.Space.s3)
                .padding(.vertical, DesignTokens.Space.s2)
                .background(palette.surface)
                .overlay(alignment: .top) { Rectangle().fill(palette.border).frame(height: 1) }
            }
        }
    }

    // MARK: - Empty

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s3) {
            Text("Select a node to configure it.")
                .font(DesignTokens.font(.section))
                .foregroundColor(palette.textPrimary)
            Text("The flow outline on the left lists every step and offers the same actions with the keyboard.")
                .font(DesignTokens.font(.body))
                .foregroundColor(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
        .padding(DesignTokens.Space.s3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: - Preview table

public struct PreviewTableView: View {
    @Environment(\.palette) private var palette
    public let page: PreviewPage?
    public let emptyMessage: String

    public init(page: PreviewPage?, emptyMessage: String) {
        self.page = page
        self.emptyMessage = emptyMessage
    }

    public var body: some View {
        if let page, !page.cells.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                ScrollView(.horizontal) {
                    VStack(alignment: .leading, spacing: 0) {
                        header(page.columns)
                        ForEach(Array(page.cells.prefix(10).enumerated()), id: \.offset) { _, row in
                            HStack(spacing: 0) {
                                ForEach(Array(row.enumerated()), id: \.offset) { index, cell in
                                    cellView(cell, type: columnType(page, index: index))
                                        .frame(width: 92, alignment: .leading)
                                }
                            }
                            .frame(height: DesignTokens.Control.tableRowHeight)
                            .background(Rectangle().fill(palette.surface))
                            .overlay(alignment: .bottom) {
                                Rectangle().fill(palette.border.opacity(0.6)).frame(height: 1)
                            }
                        }
                    }
                }
                Text("Showing \(min(10, page.cells.count)) of \(page.totalRows.formatted()) rows · horizontal scroll for more columns")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
            }
            .overlay(RoundedRectangle(cornerRadius: DesignTokens.Radius.card).strokeBorder(palette.border))
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.card))
        } else {
            VStack(alignment: .leading, spacing: DesignTokens.Space.s1) {
                Text(emptyMessage)
                    .font(DesignTokens.font(.body))
                    .foregroundColor(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(DesignTokens.Space.s3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: DesignTokens.Radius.card).fill(palette.surfaceMuted))
        }
    }

    private func displayText(_ text: String, type: ColumnType) -> String {
        guard type == .decimal, let value = Double(text) else { return text }
        return Formatters.decimalNumber(value)
    }

    private func header(_ columns: [String]) -> some View {
        HStack(spacing: 0) {
            ForEach(columns, id: \.self) { column in
                Text(column)
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .lineLimit(1)
                    .frame(width: 92, alignment: .leading)
                    .padding(.horizontal, 4)
            }
        }
        .frame(height: DesignTokens.Control.tableHeaderHeight)
        .background(palette.surfaceMuted)
        .overlay(alignment: .bottom) { Rectangle().fill(palette.border).frame(height: 1) }
    }

    private func columnType(_ page: PreviewPage, index: Int) -> ColumnType {
        if page.columnTypes.indices.contains(index) { return page.columnTypes[index] }
        return .string
    }

    @ViewBuilder
    private func cellView(_ cell: PreviewCell, type: ColumnType) -> some View {
        switch cell {
        case .value(let text):
            Text(displayText(text, type: type))
                .font(DesignTokens.font(.mono))
                .foregroundColor(palette.textPrimary)
                .lineLimit(1)
                .padding(.horizontal, 4)
        case .emptyString:
            Text("\"\"")
                .font(DesignTokens.font(.mono))
                .foregroundColor(palette.textSecondary)
                .padding(.horizontal, 4)
        case .null:
            HStack(spacing: 3) {
                Image(systemName: "minus").font(.system(size: 8))
                Text("NULL").font(DesignTokens.font(.caption))
            }
            .foregroundColor(palette.textTertiary)
            .padding(.horizontal, 4)
        case .invalid(let original):
            Text("⚠ \(original.isEmpty ? "n/a" : original)")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.warningText)
                .lineLimit(1)
                .padding(.horizontal, 4)
        }
    }
}

// MARK: - Join diagnostics

public struct JoinDiagnosticsView: View {
    @Environment(\.palette) private var palette
    public let diagnostics: JoinDiagnostics
    public let kind: JoinKind

    public init(diagnostics: JoinDiagnostics, kind: JoinKind = .inner) {
        self.diagnostics = diagnostics
        self.kind = kind
    }

    private var isOuter: Bool { kind == .right || kind == .full }

    public var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionHeading("Join diagnostics")
            if isOuter {
                outerGrid
            } else {
                innerGrid
            }
            if isOuter {
                Text(kind == .right
                     ? "Output = matched pairs + unmatched right. Duplicate keys can make matched pairs exceed matched right rows."
                     : "Output = matched pairs + unmatched left + unmatched right. Duplicate keys can make matched pairs exceed matched left or right rows.")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if diagnostics.isManyToMany {
                InlineBanner(
                    kind: .warning,
                    title: "Many-to-many join",
                    detail: "Duplicate key groups exist on both sides. The output may exceed both inputs; this can be valid but may be unintended."
                )
                if isOuter {
                    Text("Applies to right and full joins too.")
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                }
            } else {
                Text("No many-to-many expansion: at most one side has duplicate key groups.")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
            }
            Text(isOuter
                 ? "NULL keys never match. A NULL key row is kept as unmatched on its side."
                 : "NULL keys never match. Rows with a NULL key count as unmatched on both sides.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(isOuter
                            ? (kind == .right ? "Right join diagnostics" : "Full outer join diagnostics")
                            : "Join diagnostics")
    }

    /// FROZEN inner/left grid: 7 rows, `Output rows` label. Do not change.
    private var innerGrid: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 2) {
            row("Left rows", diagnostics.leftRows.formatted())
            row("Right rows", diagnostics.rightRows.formatted())
            row("Matched left rows", diagnostics.matchedLeftRows.formatted())
            row("Unmatched left", diagnostics.unmatchedLeftRows.formatted())
            row("Unmatched right", diagnostics.unmatchedRightRows.formatted())
            row("Duplicate key groups (L / R)", "\(diagnostics.duplicateLeftKeys) / \(diagnostics.duplicateRightKeys)")
            row("Output rows", diagnostics.outputRows.formatted())
        }
    }

    /// P5-A5: right/full add `Matched right` and an output label that names
    /// the kept sides. `Matched right` is derived from the existing counter
    /// (Q-C12); no new engine field is introduced.
    private var outerGrid: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 2) {
            row("Left rows", diagnostics.leftRows.formatted())
            row("Right rows", diagnostics.rightRows.formatted())
            row("Matched left", diagnostics.matchedLeftRows.formatted())
            row("Matched right", (diagnostics.rightRows - diagnostics.unmatchedRightRows).formatted())
            row("Unmatched left", diagnostics.unmatchedLeftRows.formatted())
            row("Unmatched right", diagnostics.unmatchedRightRows.formatted())
            row("Duplicate key groups (L / R)", "\(diagnostics.duplicateLeftKeys) / \(diagnostics.duplicateRightKeys)")
            row(kind == .right ? "Output rows (all right)" : "Output rows (both sides)",
                diagnostics.outputRows.formatted())
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label)
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
            Text(value)
                .font(DesignTokens.font(.mono))
                .foregroundColor(palette.textPrimary)
        }
    }
}

// MARK: - Diagnostic row

public struct ExecutionDiagnosticRow: View {
    @Environment(\.palette) private var palette
    public let diagnostic: ExecutionDiagnostic

    public init(diagnostic: ExecutionDiagnostic) {
        self.diagnostic = diagnostic
    }

    public var body: some View {
        HStack(alignment: .top, spacing: DesignTokens.Space.s2) {
            Image(systemName: diagnostic.severity == .error ? "xmark.octagon.fill"
                  : diagnostic.severity == .warning ? "exclamationmark.triangle.fill" : "info.circle")
                .font(.system(size: 10))
                .foregroundColor(diagnostic.severity == .error ? palette.error
                                 : diagnostic.severity == .warning ? palette.warning : palette.accent)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(diagnostic.severity == .error ? "Error" : diagnostic.severity == .warning ? "Warning" : "Info") · \(diagnostic.code)")
                    .font(DesignTokens.font(.mono))
                    .foregroundColor(palette.textSecondary)
                Text(diagnostic.message)
                    .font(DesignTokens.font(.body))
                    .foregroundColor(palette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
    }
}
