// DataPrep Studio — Explore (P2): 4-region shell + Explore workspace.
//
// Layout follows the FROZEN shell (toolbar 52, sidebar 240, inspector 320,
// token colours). P2 adapts the centre region to the bounded preview grid
// (design decision D1) — the canvas returns in P3.

import SwiftUI
import Domain
import DataEngine

public struct ExploreRootView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var model: ExploreModel

    @State private var importDraft: ImportDraft?
    @State private var exportDraft: ExportDraft?
    @State private var memoryDetails = false

    public init(model: ExploreModel) {
        self.model = model
    }

    private var palette: Palette { Palette(scheme: colorScheme) }

    public var body: some View {
        VStack(spacing: 0) {
            toolbar
            DividerLine()
            HStack(spacing: 0) {
                if !model.sidebarCollapsed {
                    SourceSidebarView(model: model, onImport: { openImport() })
                        .frame(width: DesignTokens.Control.sidebarWidth)
                    VerticalDivider()
                }
                center
                if model.hasData && !model.inspectorCollapsed {
                    VerticalDivider()
                    InspectorView(model: model, tab: $model.inspectorTab)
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
        .sheet(item: $importDraft, onDismiss: { model.requestGridFocus() }) { draft in
            ImportSheetView(
                draft: draft,
                onFinished: { handle, result, url in
                    try await model.adopt(handle: handle, result: result, url: url, name: draft.fileURL?.lastPathComponent)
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
        .onChange(of: model.reimportRequest?.id) { _ in
            guard let request = model.reimportRequest else { return }
            openImport(prefill: request)
            model.clearReimportRequest()
        }
        .accessibilityIdentifier(EX.root)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(rootLabel)
    }

    private var rootLabel: String {
        guard let source = model.activeSource else { return "Explore, no data sources" }
        return "Explore, \(source.name), \(Formatters.count(source.rowCount)) rows, \(source.columnCount) columns"
    }

    // MARK: - Toolbar

    private var toolbar: some View {
        HStack(spacing: DesignTokens.Space.s2) {
            HStack(spacing: DesignTokens.Space.s2) {
                Text("Explore")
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
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .bold))
                    Text("Add Data")
                }
            }
            .buttonStyle(DSButtonStyle(kind: .primary, height: DesignTokens.Control.sheetActionHeight))
            .accessibilityIdentifier(EX.toolbarAddData)
            .help("Import a CSV or TSV file (⌘O)")
            .keyboardShortcut("o", modifiers: .command)

            if model.hasData {
                Button("Export") { openExport() }
                    .buttonStyle(DSButtonStyle(kind: .secondary))
                    .disabled(!(model.phase == .resident && model.activeMetadata != nil))
                    .accessibilityIdentifier(EX.toolbarExport)
                    .help(model.phase == .resident ? "Export this dataset to a new CSV file" : "Load a resident dataset before exporting")
            }

            Rectangle().fill(palette.border).frame(width: 1, height: 22)

            IconButton(
                systemName: model.sidebarCollapsed ? "sidebar.right" : "sidebar.left",
                help: model.sidebarCollapsed ? "Show data sources" : "Collapse sidebar"
            ) {
                model.sidebarCollapsed.toggle()
            }
            .accessibilityIdentifier(EX.sidebarCollapse)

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
        .accessibilityIdentifier(EX.toolbar)
    }

    // MARK: - Center

    @ViewBuilder
    private var center: some View {
        ZStack {
            palette.surface
            if !model.hasData || model.phase == .empty {
                EmptyWorkspaceView(onImport: { openImport() })
            } else {
                VStack(spacing: 0) {
                    if let message = model.statusMessage { statusBanner(message) }
                    if let request = partialBanner { request }
                    if model.phase != .resident {
                        LifecycleStateView(model: model)
                    } else {
                        PreviewGridView(model: model)
                    }
                    if let memory = model.memory, memory.isOverBudget {
                        overBudgetBanner(memory)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func statusBanner(_ message: StatusMessage) -> some View {
        let kind: BannerKind
        switch message.kind {
        case .info: kind = .info
        case .warning: kind = .warning
        case .error: kind = .error
        }
        return InlineBanner(kind: kind, title: message.title, detail: message.detail) {
            Button {
                model.dismissStatus()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .frame(width: DesignTokens.Control.minHitTarget, height: DesignTokens.Control.minHitTarget)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss message")
        }
        .padding(.horizontal, DesignTokens.Space.s3)
        .padding(.top, DesignTokens.Space.s2)
    }

    private var partialBanner: AnyView? {
        guard model.phase == .resident,
              let source = model.activeSource,
              let report = source.report,
              report.isPartial else { return nil }
        var parts = [
            "Rows read \(Formatters.count(report.rowsRead))",
            "loaded \(Formatters.count(report.rowsImported))",
            "skipped \(Formatters.count(report.rowsSkipped))",
        ]
        if report.rowsQuarantined > 0 {
            parts.append("quarantined \(Formatters.count(report.rowsQuarantined))")
        }
        parts.append("not loaded \(Formatters.count(report.rowsOmitted)) (preview limit).")
        let detail = "\(Formatters.count(report.rowsImported)) + \(Formatters.count(report.rowsSkipped)) + \(Formatters.count(report.rowsQuarantined)) + \(Formatters.count(report.rowsOmitted)) = \(Formatters.count(report.rowsRead)) rows read."
        return AnyView(
            InlineBanner(kind: .warning, title: parts.joined(separator: " · "), detail: detail) {
                HStack(spacing: DesignTokens.Space.s2) {
                    if model.isUpgradingPartial {
                        ProgressView().controlSize(.small)
                    }
                    Button("Load full file") {
                        Task { await model.loadFullFileForActivePartial() }
                    }
                    .buttonStyle(DSButtonStyle(kind: .secondary))
                    .disabled(model.isUpgradingPartial)
                    .accessibilityIdentifier(EX.dsReload + "-FULL")
                    Button("View report") { model.inspectorTab = .diagnostics }
                        .buttonStyle(DSButtonStyle(kind: .quiet))
                }
            }
            .padding(.horizontal, DesignTokens.Space.s3)
            .padding(.top, DesignTokens.Space.s2)
            .accessibilityIdentifier(EX.dsBanner)
            .accessibilityAddTraits(.isStaticText)
        )
    }

    private func overBudgetBanner(_ memory: MemoryStatus) -> some View {
        InlineBanner(
            kind: .warning,
            title: "Memory estimate exceeds the budget: \(Formatters.memory(memory.residentBytes)) of \(Formatters.memory(memory.budgetBytes)).",
            detail: "This is an estimate, not measured RSS. Evict a dataset; there is no raise-budget setting in this build."
        ) {
            Menu {
                let evictable = model.sources.filter { $0.isResident && !$0.isPinned }
                if evictable.isEmpty {
                    Text("No evictable dataset (all resident datasets are pinned)")
                } else {
                    ForEach(evictable) { source in
                        Button("Evict \(source.name)") {
                            Task { await model.evict(handle: source.handle) }
                        }
                    }
                }
            } label: {
                Text("Evict dataset…")
            }
            .menuStyle(.borderlessButton)
            .frame(width: 120)
            .frame(minHeight: DesignTokens.Control.minHitTarget)
            .accessibilityIdentifier(EX.sourceEvict)
        }
        .padding(DesignTokens.Space.s3)
        .accessibilityIdentifier(EX.dsBanner)
    }

    // MARK: - Sheet opening

    private func openImport(prefill: ReimportRequest? = nil) {
        let draft = ImportDraft(
            engine: model.engine,
            initialURL: prefill?.url,
            initialConfig: prefill?.config,
            defaultPreviewLimit: model.previewRowLimit
        )
        draft.onPreviewAnnounce = { [weak model] text in model?.announce(text) }
        importDraft = draft
    }

    private func openExport() {
        Task {
            guard let context = await model.exportContext() else { return }
            exportDraft = ExportDraft(context: context, engine: model.engine)
        }
    }
}

// MARK: - Empty workspace (S0)

public struct EmptyWorkspaceView: View {
    @Environment(\.palette) private var palette
    public let onImport: () -> Void

    public init(onImport: @escaping () -> Void) {
        self.onImport = onImport
    }

    public var body: some View {
        VStack(spacing: DesignTokens.Space.s3) {
            ZStack {
                RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
                    .fill(palette.surfaceMuted)
                    .frame(width: 52, height: 52)
                Image(systemName: "tablecells")
                    .font(.system(size: 22, weight: .regular))
                    .foregroundColor(palette.textSecondary)
            }
            .accessibilityHidden(true)
            Text("No data sources yet")
                .font(DesignTokens.font(.title))
                .foregroundColor(palette.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text("Import a CSV or TSV file to explore its schema, preview rows, and profile columns.")
                .font(DesignTokens.font(.body))
                .foregroundColor(palette.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            Button {
                onImport()
            } label: {
                HStack(spacing: DesignTokens.Space.s1) {
                    Image(systemName: "plus").font(.system(size: 10, weight: .bold))
                    Text("Import CSV…")
                }
            }
            .buttonStyle(DSButtonStyle(kind: .primary, height: DesignTokens.Control.sheetActionHeight))
            .accessibilityIdentifier(EX.importChoose + "-EMPTY")
            .padding(.top, DesignTokens.Space.s1)
            Text("Your source file is never modified. Import settings are recorded with the dataset.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
        }
        .padding(DesignTokens.Space.s6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Sidebar

public struct SourceSidebarView: View {
    @Environment(\.palette) private var palette
    @ObservedObject var model: ExploreModel
    public let onImport: () -> Void

    public init(model: ExploreModel, onImport: @escaping () -> Void) {
        self.model = model
        self.onImport = onImport
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: DesignTokens.Space.s2) {
                Text("Data Sources")
                    .font(DesignTokens.font(.section))
                    .foregroundColor(palette.textPrimary)
                StatusChip("\(model.sources.count)", kind: .neutral, monospaced: true)
                Spacer(minLength: 0)
                IconButton(systemName: "plus", help: "Import CSV…") { onImport() }
            }
            .padding(.horizontal, DesignTokens.Space.s3)
            .frame(height: 34)
            .overlay(Rectangle().frame(height: 1).foregroundColor(palette.border), alignment: .bottom)

            if model.sources.isEmpty {
                VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
                    Text("Data sources will appear here.")
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                    Text("Import a CSV or TSV file to begin.")
                        .font(DesignTokens.font(.caption))
                        .foregroundColor(palette.textSecondary)
                }
                .padding(DesignTokens.Space.s3)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(model.sources) { source in
                            sourceRow(source)
                            Rectangle().fill(palette.border).frame(height: 1)
                        }
                    }
                }
                .accessibilityIdentifier(EX.sidebarList)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Data sources, \(model.sources.count) items")
            }

            Spacer(minLength: 0)
            memoryFooter
        }
        .background(palette.surface)
        .accessibilityIdentifier(EX.sidebar)
    }

    private func sourceRow(_ source: SourceItem) -> some View {
        let isActive = source.handle == model.activeHandle
        return Button {
            Task { await model.select(handle: source.handle) }
        } label: {
            HStack(alignment: .top, spacing: DesignTokens.Space.s2) {
                ZStack {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(palette.surfaceMuted)
                        .frame(width: 22, height: 22)
                    Image(systemName: source.isResident ? "tablecells" : "tablecells.badge.ellipsis")
                        .font(.system(size: 10))
                        .foregroundColor(palette.textSecondary)
                }
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(palette.border))
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 1) {
                    Text(source.name)
                        .font(DesignTokens.font(.body))
                        .foregroundColor(palette.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(metaLine(source))
                        .font(DesignTokens.font(.caption))
                        .monospacedDigit()
                        .foregroundColor(palette.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: DesignTokens.Space.s1)
                statusChip(source)
            }
            .padding(.horizontal, DesignTokens.Space.s3)
            .padding(.vertical, 6)
            .background(isActive ? palette.accentMuted : Color.clear)
            .overlay(alignment: .leading) {
                if isActive { Rectangle().fill(palette.accent).frame(width: 2) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // The active source is the only "current" item (`aria-current` contract).
        .accessibilityAddTraits(isActive ? [.isSelected] : [])
        .accessibilityIdentifier(EX.sourceRow(source.id))
        .accessibilityLabel(
            A11y.sourceLabel(
                name: source.name,
                rows: source.rowCount,
                columns: source.columnCount,
                pinned: source.isPinned,
                partial: source.isPartial,
                evicted: !source.isResident
            )
        )
        .contextMenu {
            Button(source.isPinned ? "Unpin" : "Pin") {
                Task { await model.togglePin(handle: source.handle) }
            }
            .disabled(isActive)
            Button("Evict…") {
                Task { await model.evict(handle: source.handle) }
            }
            .disabled(isActive || !source.isResident)
            Button("Reload") {
                Task { await model.startReload(handle: source.handle) }
            }
            .disabled(source.isResident)
            Button("Re-import…") {
                Task { await model.requestReimport(handle: source.handle) }
            }
            Divider()
            Button("Remove…") {
                Task { await model.remove(handle: source.handle) }
            }
            .disabled(isActive)
        }
        .help(isActive
              ? "Active dataset — pinned and cannot be evicted or unpinned"
              : (source.isResident ? "Resident dataset" : "Evicted, metadata only — reload to use"))
    }

    private func metaLine(_ source: SourceItem) -> String {
        if !source.isResident {
            return "\(Formatters.count(source.rowCount)) rows · metadata only"
        }
        if source.isPartial, let report = source.report {
            return "\(Formatters.count(report.rowsImported)) loaded / \(Formatters.count(report.rowsRead)) read · preview"
        }
        return "\(Formatters.count(source.rowCount)) rows · \(source.columnCount) cols · full import"
    }

    @ViewBuilder
    private func statusChip(_ source: SourceItem) -> some View {
        if !source.isResident {
            StatusChip("evicted", kind: .warning, icon: "arrow.clockwise")
        } else if source.isPinned {
            StatusChip("pinned", kind: .accent, icon: "pin.fill")
        } else if source.isPartial {
            StatusChip("partial", kind: .warning, icon: "exclamationmark.triangle")
        }
    }

    private var memoryFooter: some View {
        VStack(alignment: .leading, spacing: 3) {
            DividerLine()
            HStack(spacing: 3) {
                Text("Memory")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                Text(Formatters.memory(model.memory?.residentBytes ?? 0))
                    .font(DesignTokens.font(.mono))
                    .monospacedDigit()
                    .foregroundColor(palette.textPrimary)
                Text("of")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                Text(Formatters.memory(model.memory?.budgetBytes ?? 0))
                    .font(DesignTokens.font(.mono))
                    .monospacedDigit()
                    .foregroundColor(palette.textSecondary)
                Spacer(minLength: 0)
            }
            MiniMeter(fraction: model.memoryFraction, isOverBudget: model.memory?.isOverBudget == true)
            Text("\(model.pinnedCount) pinned · \(model.evictedCount) evicted · estimate, not RSS")
                .font(DesignTokens.font(.caption))
                .foregroundColor(model.memory?.isOverBudget == true ? palette.warningText : palette.textSecondary)
                .lineLimit(2)
        }
        .padding(DesignTokens.Space.s3)
        .background(palette.surface)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Memory estimate \(Formatters.memory(model.memory?.residentBytes ?? 0)) of \(Formatters.memory(model.memory?.budgetBytes ?? 0)), \(model.pinnedCount) pinned, \(model.evictedCount) evicted")
    }
}

// MARK: - Lifecycle state (evicted / source changed / missing / reloading)

public struct LifecycleStateView: View {
    @Environment(\.palette) private var palette
    @ObservedObject var model: ExploreModel

    public init(model: ExploreModel) {
        self.model = model
    }

    private var source: SourceItem? { model.activeSource }

    public var body: some View {
        VStack(spacing: 0) {
            banner
            metadataCard
            Spacer(minLength: 0)
            actions
            Spacer(minLength: 0)
        }
        .padding(DesignTokens.Space.s4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier(EX.dsBanner)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var banner: some View {
        switch model.phase {
        case .reloading:
            InlineBanner(
                kind: .info,
                title: "Reloading \(source?.name ?? "dataset") from source…",
                detail: "The recorded import configuration is replayed. Late results are discarded."
            ) {
                Button("Stop waiting") { model.cancelReload() }
                    .buttonStyle(DSButtonStyle(kind: .quiet))
            }
        case .sourceChanged(let path):
            InlineBanner(
                kind: .warning,
                title: "Source file changed since import; reload was rejected.",
                detail: "\(Formatters.displayPath(path)) — fingerprint is size + modification time."
            ) {
                Button("Re-import…") { reimport() }
                    .buttonStyle(DSButtonStyle(kind: .secondary))
                    .accessibilityIdentifier(EX.dsReimport)
            }
        case .sourceMissing(let path):
            InlineBanner(
                kind: .error,
                title: "Source file is missing.",
                detail: "\(Formatters.displayPath(path)) — relink is not available in this milestone; re-import with the same settings."
            ) {
                Button("Re-import…") { reimport() }
                    .buttonStyle(DSButtonStyle(kind: .secondary))
                    .accessibilityIdentifier(EX.dsReimport)
            }
        case .evicted:
            InlineBanner(
                kind: .warning,
                title: "\(source?.name ?? "Dataset") was evicted to free memory.",
                detail: "Metadata is kept; the rows are not resident. Reload from the source file to preview, profile, or export again."
            ) {
                Button("Reload") {
                    if let handle = model.activeHandle { model.startReload(handle: handle) }
                }
                .buttonStyle(DSButtonStyle(kind: .primary))
                .accessibilityIdentifier(EX.dsReload)
            }
        case .resident, .empty:
            EmptyView()
        }
    }

    private var metadataCard: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            HStack(spacing: DesignTokens.Space.s2) {
                Text(source?.name ?? "Dataset")
                    .font(DesignTokens.font(.title))
                    .foregroundColor(palette.textPrimary)
                StatusChip("metadata only", kind: .warning, icon: "arrow.clockwise")
                Spacer(minLength: 0)
            }
            KeyValueRow("Rows", Formatters.count(source?.rowCount ?? 0), mono: true)
            KeyValueRow("Columns", "\(source?.columnCount ?? 0)", mono: true)
            KeyValueRow("Generation", "\(source?.metadata.result.generation ?? 0)", mono: true)
            if let path = model.activeHandle.flatMap({ model.sourcePath(for: $0) }) {
                KeyValueRow("Source", Formatters.displayPath(path.path), mono: true)
            }
            if let config = model.activeConfig {
                DividerLine()
                Text("Recorded import settings")
                    .font(DesignTokens.font(.section))
                    .foregroundColor(palette.textPrimary)
                KeyValueRow("Delimiter / encoding", "\(ImportConfigSummary(config).delimiterLabel) / \(ImportConfigSummary(config).encodingLabel)", mono: true)
                KeyValueRow("Quote / escape", ImportConfigSummary(config).quoteEscapeLabel, mono: true)
                KeyValueRow("Null / empty field", "\(ImportConfigSummary(config).nullTokensLabel) / \(ImportConfigSummary(config).emptyFieldLabel)", mono: true)
            }
            Text("Eviction keeps metadata only. The source file is never modified.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
        }
        .padding(DesignTokens.Space.s3)
        .frame(maxWidth: 560, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
                .fill(palette.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.card, style: .continuous)
                .strokeBorder(palette.border)
        )
        .padding(.top, DesignTokens.Space.s3)
    }

    private var actions: some View {
        HStack(spacing: DesignTokens.Space.s2) {
            if model.phase == .evicted {
                Button("Reload from source") {
                    if let handle = model.activeHandle {
                        model.startReload(handle: handle)
                    }
                }
                .buttonStyle(DSButtonStyle(kind: .primary, height: DesignTokens.Control.sheetActionHeight))
            }
            Button("Re-import…") { reimport() }
                .buttonStyle(DSButtonStyle(kind: .secondary, height: DesignTokens.Control.sheetActionHeight))
            Button("Keep metadata") {
                model.showStatus(StatusMessage(kind: .info, title: "Metadata kept", detail: "Nothing was reloaded. Select another data source or re-import this file."))
            }
            .buttonStyle(DSButtonStyle(kind: .quiet, height: DesignTokens.Control.sheetActionHeight))
        }
    }

    private func reimport() {
        guard let handle = model.activeHandle else { return }
        Task { await model.requestReimport(handle: handle) }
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
            .frame(maxHeight: .infinity)
    }
}
