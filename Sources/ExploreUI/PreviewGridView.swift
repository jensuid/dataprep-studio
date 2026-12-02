// DataPrep Studio — Explore (P2): central preview grid.
//
// Bounded page from `PreviewPage`; null / empty / invalid are rendered from
// `cells`, never from `rows`/`displayString`. Sort/filter/search are preview
// only: the source frame order is never mutated and the view says so.

import SwiftUI
import Domain
import DataEngine

// MARK: - Column widths (measured against W4/W4b)

public enum GridMetrics {
    public static let selectionWidth: CGFloat = 26
    public static let rowIDWidth: CGFloat = 36
    public static let cellPadding: CGFloat = 12

    /// Column widths measured against W4/W4b: 7 selected columns fit at
    /// 1280 (718 px grid), 5 fully fit at 1100 (538 px grid).
    public static func width(for column: String, type: ColumnType) -> CGFloat {
        switch type {
        case .integer: return column.count > 10 ? 84 : 72
        case .decimal: return 80
        case .boolean: return 66
        case .date, .datetime: return 88
        case .string: return column == "note" ? 150 : (column.count > 9 ? 120 : 88)
        }
    }

    public static func totalWidth(columns: [String], types: [String: ColumnType]) -> CGFloat {
        selectionWidth + rowIDWidth + columns.reduce(0) { partial, column in
            partial + width(for: column, type: types[column] ?? .string) + cellPadding
        }
    }

    /// How many columns fit fully in `available` (used by the status bar copy).
    public static func fullyVisible(columns: [String], types: [String: ColumnType], available: CGFloat) -> Int {
        var accumulated = selectionWidth + rowIDWidth
        var count = 0
        for column in columns {
            let width = width(for: column, type: types[column] ?? .string) + cellPadding
            if accumulated + width <= available { count += 1 }
            accumulated += width
        }
        return count
    }
}

// MARK: - Grid

public struct PreviewGridView: View {
    @Environment(\.palette) private var palette
    @ObservedObject var model: ExploreModel

    @State private var hoveredRow: Int?
    @State private var showColumns = false
    @State private var showFilter = false
    @State private var filterColumn: String = ""
    @State private var filterOperator: FilterOperator = .equals
    @State private var filterValue: String = ""
    @State private var fittedColumns = 0
    @State private var detail: DetailTarget?
    @FocusState private var gridFocused: Bool

    public init(model: ExploreModel) {
        self.model = model
    }

    private var page: PreviewPage? { model.page }
    private var types: [String: ColumnType] { model.columnType }
    private var visibleNames: [String] { model.visibleColumnNames }

    public var body: some View {
        VStack(spacing: 0) {
            header
            DividerLine()
            toolbar
            if model.viewStripText != nil { viewStrip }
            if model.isPreviewLoading { loadingStrip }
            if let error = model.previewError {
                InlineBanner(kind: .error, title: "Preview failed", detail: error)
                    .padding(.horizontal, DesignTokens.Space.s3)
                    .padding(.vertical, DesignTokens.Space.s2)
            }
            content
            DividerLine()
            pager
            statusBar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.surface)
        .focusable()
        .focused($gridFocused)
        .onMoveCommand { direction in
            switch direction {
            case .left: model.moveFocus(horizontal: -1, vertical: 0)
            case .right: model.moveFocus(horizontal: 1, vertical: 0)
            case .up: model.moveFocus(horizontal: 0, vertical: -1)
            case .down: model.moveFocus(horizontal: 0, vertical: 1)
            default: break
            }
        }
        .keyMonitor(enabled: true) { event in
            guard gridFocused, let page else { return false }
            switch event.keyCode {
            case 49: // space
                if let row = model.focusedCell?.rowID ?? page.rowIDs.first {
                    model.toggleRow(row)
                }
                return true
            case 115: // home
                model.goToPage(0)
                return true
            case 119: // end
                model.goToPage(model.totalPages - 1)
                return true
            default:
                return false
            }
        }
        .onChange(of: model.gridFocusRequest) { _ in
            gridFocused = true
        }
        .onChange(of: page?.columns.first) { _ in
            if filterColumn.isEmpty { filterColumn = visibleNames.first ?? "" }
        }
        .sheet(item: $detail) { target in
            CellDetailView(model: model, target: target)
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: DesignTokens.Space.s2) {
                Text(model.activeSource?.name ?? "Dataset")
                    .font(DesignTokens.font(.title))
                    .foregroundColor(palette.textPrimary)
                    .lineLimit(1)
                if let source = model.activeSource {
                    if source.isPinned { StatusChip("pinned", kind: .accent, icon: "pin.fill") }
                    if source.isPartial { StatusChip("preview", kind: .warning, icon: "exclamationmark.triangle") }
                }
                if let basis = model.profileResult?.basis {
                    StatusChip(
                        basis.isSampled
                            ? "quick profile · ~ sampled"
                            : "profile · ✓ exact",
                        kind: basis.isSampled ? .neutral : .success,
                        icon: basis.isSampled ? nil : "checkmark"
                    )
                }
                Spacer(minLength: DesignTokens.Space.s2)
                Button {
                    model.inspectorCollapsed = false
                    if let column = model.focusedCell?.column ?? model.selectedProfileColumnName {
                        model.selectProfileColumn(column)
                    }
                } label: {
                    Text("Profile this column")
                }
                .buttonStyle(DSButtonStyle(kind: .secondary))
                .help("Show this column in the Profile inspector")
                .accessibilityIdentifier(EX.profileRunFull + "-COLUMN")
                Menu {
                    if let source = model.activeSource {
                        Button(source.isPinned ? "Unpin" : "Pin") {
                            Task { await model.togglePin(handle: source.handle) }
                        }
                        .disabled(true)
                        Button("Evict…") {
                            Task { await model.evict(handle: source.handle) }
                        }
                        .disabled(true)
                        Button("Re-import…") {
                            Task { await model.requestReimport(handle: source.handle) }
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .frame(width: DesignTokens.Control.minHitTarget, height: DesignTokens.Control.minHitTarget)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .frame(width: DesignTokens.Control.minHitTarget)
                .help("Dataset actions — Evict and Unpin are disabled for the active dataset")
            }
            .padding(.horizontal, DesignTokens.Space.s3)
            .padding(.top, DesignTokens.Space.s2)

            HStack(spacing: DesignTokens.Space.s1) {
                Text("\(Formatters.count(model.activeSource?.rowCount ?? 0)) rows × \(model.activeSource?.columnCount ?? 0) columns")
                    .monospacedDigit()
                Text("·").foregroundColor(palette.textTertiary)
                if model.isFiltered, let count = page?.totalRows {
                    Text("filtered view \(Formatters.count(count))")
                        .monospacedDigit()
                    Text("·").foregroundColor(palette.textTertiary)
                }
                if let page {
                    Text(Formatters.rowRange(offset: page.offset, shown: page.cells.count, total: page.totalRows))
                        .monospacedDigit()
                }
                Spacer(minLength: 0)
            }
            .font(DesignTokens.font(.caption))
            .foregroundColor(palette.textSecondary)
            .padding(.horizontal, DesignTokens.Space.s3)
            .padding(.bottom, DesignTokens.Space.s2)
        }
    }

    // MARK: Toolbar

    private var toolbar: some View {
        FlowLayout(spacing: 6, lineSpacing: 6) {
            HStack(spacing: 3) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 10))
                    .foregroundColor(palette.textSecondary)
                TextField("Search all columns", text: Binding(
                    get: { model.searchText },
                    set: { model.updateSearch($0) }
                ))
                .textFieldStyle(.plain)
                .font(DesignTokens.font(.body))
                .accessibilityIdentifier(EX.search)
                if !model.searchText.isEmpty {
                    Button { model.clearSearch() } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 10))
                            .frame(width: DesignTokens.Control.minHitTarget, height: DesignTokens.Control.minHitTarget)
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(palette.textSecondary)
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 6)
            .frame(height: DesignTokens.Control.height)
            .background(RoundedRectangle(cornerRadius: DesignTokens.Radius.control).fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: DesignTokens.Radius.control).strokeBorder(palette.border))
            .frame(width: 190)

            Button {
                showColumns.toggle()
            } label: {
                HStack(spacing: 4) {
                    Text("Columns")
                    Text("\(visibleNames.count) / \(model.schema.count)")
                        .font(DesignTokens.font(.mono))
                        .monospacedDigit()
                }
            }
            .buttonStyle(DSButtonStyle(kind: .secondary))
            .popover(isPresented: $showColumns, arrowEdge: .bottom) {
                columnsPopover
            }
            .accessibilityIdentifier(EX.columns)
            .accessibilityLabel("Columns, \(visibleNames.count) of \(model.schema.count) selected; \(fittedColumns) fully visible")

            ForEach(Array(model.filters.enumerated()), id: \.offset) { _, filter in
                HStack(spacing: 4) {
                    Text(filterLabel(filter))
                        .font(DesignTokens.font(.caption))
                        .monospacedDigit()
                    Button { model.removeFilter(filter) } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 8, weight: .bold))
                            .frame(width: DesignTokens.Control.minHitTarget, height: DesignTokens.Control.minHitTarget)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove filter \(filterLabel(filter))")
                }
                .foregroundColor(palette.accentText)
                .padding(.horizontal, 6)
                .frame(height: 18)
                .background(Capsule().fill(palette.accentMuted))
                .overlay(Capsule().strokeBorder(palette.accent.opacity(0.5)))
            }

            Button {
                if filterColumn.isEmpty { filterColumn = visibleNames.first ?? "" }
                showFilter.toggle()
            } label: {
                Text("+ Filter")
            }
            .buttonStyle(DSButtonStyle(kind: .secondary))
            .popover(isPresented: $showFilter, arrowEdge: .bottom) {
                filterPopover
            }
            .accessibilityIdentifier(EX.filter)
            .help("Add a preview-only filter")

            if let sortDescription = model.sortDescription {
                HStack(spacing: 4) {
                    Text("Sort: \(sortDescription)")
                    Button { model.setSort(nil) } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 8, weight: .bold))
                            .frame(width: DesignTokens.Control.minHitTarget, height: DesignTokens.Control.minHitTarget)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear sort")
                }
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.warningText)
                .padding(.horizontal, 6)
                .frame(height: 18)
                .background(Capsule().fill(palette.tint(DesignTokens.warning)))
                .overlay(Capsule().strokeBorder(palette.tintBorder(DesignTokens.warning, alpha: 0.45)))
                .accessibilityIdentifier(EX.sort)
            }

            Button("Clear view") { model.clearView() }
                .buttonStyle(DSButtonStyle(kind: .quiet))
                .disabled(!model.isFiltered && model.sort == nil)
                .accessibilityIdentifier(EX.clear)
        }
        .padding(.horizontal, DesignTokens.Space.s3)
        .padding(.vertical, DesignTokens.Space.s2)
    }

    private func filterLabel(_ filter: PreviewFilter) -> String {
        let symbol: String
        switch filter.op {
        case .equals: symbol = "="
        case .notEquals: symbol = "≠"
        case .greaterThan: symbol = ">"
        case .greaterThanOrEqual: symbol = "≥"
        case .lessThan: symbol = "<"
        case .lessThanOrEqual: symbol = "≤"
        default: symbol = filter.op.displayName
        }
        if let value = filter.value, !value.isEmpty {
            return "\(filter.column) \(symbol) \(value)"
        }
        return "\(filter.column) \(symbol)"
    }

    // MARK: View strip (preview-only)

    private var viewStrip: some View {
        HStack(spacing: DesignTokens.Space.s2) {
            Text("PREVIEW-ONLY")
                .font(DesignTokens.font(.caption))
                .fontWeight(.semibold)
                .foregroundColor(palette.warningText)
                .padding(.horizontal, 5)
                .frame(height: 16)
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .strokeBorder(palette.warningText, style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                )
            Text(model.viewStripText ?? "")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textPrimary)
                .lineLimit(2)
            Spacer(minLength: DesignTokens.Space.s2)
            Text("\(fittedColumns)/\(visibleNames.count) fit · scroll for the rest")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
        }
        .padding(.horizontal, DesignTokens.Space.s3)
        .padding(.vertical, 5)
        .background(palette.surfaceMuted)
        .overlay(Rectangle().frame(height: 1).foregroundColor(palette.border), alignment: .top)
    }

    private var loadingStrip: some View {
        HStack(spacing: DesignTokens.Space.s2) {
            ProgressView().controlSize(.small)
            Text("Loading preview…")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
            Spacer(minLength: 0)
            Button("Stop waiting") {
                model.cancelPreviewLoad()
            }
            .buttonStyle(DSButtonStyle(kind: .quiet))
        }
        .padding(.horizontal, DesignTokens.Space.s3)
        .padding(.vertical, 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Loading preview")
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if model.isPreviewLoading, model.page == nil {
            loadingState
        } else if let page, !page.columns.isEmpty, page.cells.isEmpty {
            noMatchState
        } else if let page, !page.columns.isEmpty {
            table(page)
        } else {
            emptyState
        }
    }

    private var loadingState: some View {
        VStack(spacing: DesignTokens.Space.s2) {
            ProgressView().controlSize(.small)
            Text("Loading preview…")
                .font(DesignTokens.font(.section))
                .foregroundColor(palette.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Loading preview")
    }

    private var emptyState: some View {
        VStack(spacing: DesignTokens.Space.s2) {
            Image(systemName: "tablecells")
                .font(.system(size: 20))
                .foregroundColor(palette.textSecondary)
            Text("No rows to preview")
                .font(DesignTokens.font(.section))
                .foregroundColor(palette.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier(EX.empty)
    }

    private var noMatchState: some View {
        VStack(spacing: DesignTokens.Space.s2) {
            Text("No rows match this view")
                .font(DesignTokens.font(.section))
                .foregroundColor(palette.textPrimary)
            if let text = model.viewStripText {
                Text(text)
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .multilineTextAlignment(.center)
            }
            Button("Clear filters and search") { model.clearView() }
                .buttonStyle(DSButtonStyle(kind: .secondary))
            Text("The dataset still has \(Formatters.count(model.activeSource?.rowCount ?? 0)) rows; only this view is empty.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
        }
        .padding(DesignTokens.Space.s4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .accessibilityIdentifier(EX.empty)
        .accessibilityElement(children: .contain)
    }

    private func table(_ page: PreviewPage) -> some View {
        GeometryReader { proxy in
            let tableWidth = max(GridMetrics.totalWidth(columns: page.columns, types: types), proxy.size.width)
            let bodyHeight = max(0, proxy.size.height - DesignTokens.Control.tableHeaderHeight)
            ScrollView(.horizontal) {
                VStack(alignment: .leading, spacing: 0) {
                    // Header stays visible; it shares the horizontal scroll with
                    // the rows so fixed column widths stay aligned.
                    tableHeader(page)
                    ScrollView(.vertical) {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(page.rowIDs.enumerated()), id: \.element) { index, rowID in
                                rowView(page: page, index: index, rowID: rowID)
                                Rectangle()
                                    .fill(palette.border)
                                    .frame(height: 1)
                            }
                        }
                    }
                    .frame(height: bodyHeight)
                }
                .frame(width: tableWidth, alignment: .leading)
            }
            .onAppear { updateFitted(page, width: proxy.size.width) }
            .onChange(of: page.columns) { _ in updateFitted(page, width: proxy.size.width) }
            .onChange(of: proxy.size.width) { width in updateFitted(page, width: width) }
        }
        .accessibilityIdentifier(EX.grid)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(
            A11y.gridLabel(
                name: model.activeSource?.name ?? "dataset",
                offset: page.offset,
                shown: page.cells.count,
                total: page.totalRows
            )
        )
        .onTapGesture { gridFocused = true }
    }

    private func updateFitted(_ page: PreviewPage, width: CGFloat) {
        let value = GridMetrics.fullyVisible(columns: page.columns, types: types, available: width)
        if value != fittedColumns { fittedColumns = value }
    }

    private func tableHeader(_ page: PreviewPage) -> some View {
        HStack(spacing: 0) {
            Button {
                model.toggleSelectAllOnPage()
            } label: {
                Image(systemName: allOnPageSelected(page) ? "checkmark.square.fill" : "square")
                    .font(.system(size: 11))
                    .foregroundColor(allOnPageSelected(page) ? palette.accent : palette.textSecondary)
                    .frame(width: GridMetrics.selectionWidth, height: DesignTokens.Control.tableHeaderHeight)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Select all rows on this page")
            .accessibilityIdentifier(EX.grid + "-SELECT-ALL")

            Text("#")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .frame(width: GridMetrics.rowIDWidth, alignment: .leading)
                .help("Stable row ID, not the physical CSV line")

            ForEach(page.columns, id: \.self) { column in
                Button {
                    model.toggleSort(column: column)
                } label: {
                    HStack(spacing: 3) {
                        Text(column)
                            .lineLimit(1)
                        if let sort = model.sort, sort.column == column {
                            Image(systemName: sort.direction == .ascending ? "chevron.up" : "chevron.down")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundColor(palette.warningText)
                        }
                        Spacer(minLength: 0)
                    }
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(model.selectedColumn == column ? palette.accentText : palette.textSecondary)
                    .padding(.horizontal, GridMetrics.cellPadding / 2)
                    .frame(
                        width: GridMetrics.width(for: column, type: types[column] ?? .string) + GridMetrics.cellPadding,
                        height: DesignTokens.Control.tableHeaderHeight,
                        alignment: types[column]?.isNumeric == true ? .trailing : .leading
                    )
                    .background(model.selectedColumn == column ? palette.accentMuted : Color.clear)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(EX.previewHeader(column))
                .accessibilityLabel(sortLabel(for: column))
            }
        }
        .background(palette.surfaceMuted)
        .overlay(Rectangle().frame(height: 1).foregroundColor(palette.border), alignment: .bottom)
    }

    private func sortLabel(for column: String) -> String {
        if let sort = model.sort, sort.column == column {
            return "Sort by \(column), \(sort.direction == .ascending ? "ascending" : "descending"), preview only"
        }
        return "Sort by \(column), preview only"
    }

    private func rowView(page: PreviewPage, index: Int, rowID: Int) -> some View {
        let selected = model.selectedRowIDs.contains(rowID)
        let hovered = hoveredRow == rowID
        return HStack(spacing: 0) {
            Button {
                model.toggleRow(rowID)
            } label: {
                Image(systemName: selected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 11))
                    .foregroundColor(selected ? palette.accent : palette.textSecondary)
                    .frame(width: GridMetrics.selectionWidth, height: DesignTokens.Control.tableRowHeight)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Select row \(Formatters.count(rowID + 1))")
            .accessibilityAddTraits(selected ? .isSelected : [])

            Text("\(rowID + 1)")
                .font(DesignTokens.font(.mono))
                .monospacedDigit()
                .foregroundColor(palette.textSecondary)
                .frame(width: GridMetrics.rowIDWidth, alignment: .leading)
                .help("Stable row ID, not the physical CSV line")

            ForEach(Array(page.columns.enumerated()), id: \.element) { columnIndex, column in
                let cell = page.cells[safe: index]?[safe: columnIndex] ?? .null
                let focus = CellFocus(rowID: rowID, column: column)
                CellStatusView(
                    cell: cell,
                    type: types[column] ?? .string,
                    showFocusRing: model.focusedCell == focus
                )
                .frame(
                    width: GridMetrics.width(for: column, type: types[column] ?? .string) + GridMetrics.cellPadding,
                    height: DesignTokens.Control.tableRowHeight
                )
                .padding(.horizontal, 0)
                .onTapGesture {
                    model.focusCell(focus)
                }
                .contextMenu {
                    Button("Cell detail…") {
                        detail = DetailTarget(focus: focus)
                    }
                }
                .accessibilityIdentifier(EX.previewCell(rowID: rowID, column: column))
                .accessibilityLabel(
                    A11y.cellLabel(rowID: rowID, column: column, cell: cell, type: types[column] ?? .string)
                )
            }
        }
        .frame(height: DesignTokens.Control.tableRowHeight)
        .background(selected ? palette.accentMuted : (hovered ? palette.accentMuted.opacity(0.6) : palette.surface))
        .overlay(alignment: .leading) {
            if selected {
                Rectangle().fill(palette.accent).frame(width: 2)
            }
        }
        .contentShape(Rectangle())
        .onHover { hovering in hoveredRow = hovering ? rowID : (hoveredRow == rowID ? nil : hoveredRow) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(EX.previewRow(rowID))
        .accessibilityLabel(
            "Row \(Formatters.count(rowID + 1))\(selected ? ", selected" : "")"
        )
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func allOnPageSelected(_ page: PreviewPage) -> Bool {
        !page.rowIDs.isEmpty && page.rowIDs.allSatisfy { model.selectedRowIDs.contains($0) }
    }

    // MARK: Pager & status bar

    private var pager: some View {
        HStack(spacing: DesignTokens.Space.s2) {
            Text(model.isPreviewLoading && page == nil
                 ? "Loading rows…"
                 : Formatters.rowRange(offset: model.offset, shown: page?.cells.count ?? 0, total: page?.totalRows ?? 0))
                .font(DesignTokens.font(.caption))
                .monospacedDigit()
                .foregroundColor(palette.textSecondary)
            Spacer(minLength: DesignTokens.Space.s2)
            HStack(spacing: 4) {
                Button { model.previousPage() } label: {
                    Image(systemName: "chevron.left").font(.system(size: 9, weight: .semibold))
                }
                .buttonStyle(DSButtonStyle(kind: .secondary, height: DesignTokens.Control.minHitTarget))
                .disabled(!model.canGoPrevious)
                .accessibilityLabel("Previous page")

                Text("\(model.currentPageIndex + 1)")
                    .font(DesignTokens.font(.mono))
                    .monospacedDigit()
                    .foregroundColor(palette.accentText)
                    .padding(.horizontal, 6)
                    .frame(height: 20)
                    .background(RoundedRectangle(cornerRadius: 3).fill(palette.accentMuted))
                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(palette.accent.opacity(0.6)))
                Text("of \(Formatters.count(model.totalPages))")
                    .font(DesignTokens.font(.mono))
                    .monospacedDigit()
                    .foregroundColor(palette.textSecondary)

                Button { model.nextPage() } label: {
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
                }
                .buttonStyle(DSButtonStyle(kind: .secondary, height: DesignTokens.Control.minHitTarget))
                .disabled(!model.canGoNext)
                .accessibilityLabel("Next page")
            }
            .accessibilityIdentifier(EX.page)
            .accessibilityLabel("Page \(model.currentPageIndex + 1) of \(Formatters.count(model.totalPages))")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: model.nextPage()
                case .decrement: model.previousPage()
                @unknown default: break
                }
            }

            FieldSurface(height: 20) {
                Text("\(model.previewPageSize) / page")
                    .font(DesignTokens.font(.mono))
                    .foregroundColor(palette.textSecondary)
            }
            .fixedSize()
        }
        .padding(.horizontal, DesignTokens.Space.s3)
        .padding(.vertical, 4)
        .background(palette.surface)
    }

    private var statusBar: some View {
        HStack(spacing: DesignTokens.Space.s1) {
            Text("\(visibleNames.count) of \(model.schema.count) selected · \(fittedColumns) fully visible")
            Text("·")
            if let first = model.selectedRowIDs.sorted().first {
                Text("\(model.selectedRowIDs.count) row\(model.selectedRowIDs.count == 1 ? "" : "s") selected · Row ID \(first + 1)")
            } else {
                Text("No row selected")
            }
            Spacer(minLength: DesignTokens.Space.s2)
            Text(model.sort != nil ? "Sort: preview-only" : "Source order")
                .foregroundColor(model.sort != nil ? palette.warningText : palette.textSecondary)
        }
        .font(DesignTokens.font(.caption))
        .monospacedDigit()
        .foregroundColor(palette.textSecondary)
        .padding(.horizontal, DesignTokens.Space.s3)
        .frame(height: 24)
        .background(palette.surfaceMuted)
        .accessibilityIdentifier(EX.statusBar)
        .accessibilityElement(children: .combine)
    }

    // MARK: Popovers

    private var columnsPopover: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            Text("Columns")
                .font(DesignTokens.font(.section))
            Text("Selection only changes the preview projection, never the schema.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            DividerLine()
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(model.schema, id: \.name) { spec in
                        Toggle(isOn: Binding(
                            get: { !model.hiddenColumns.contains(spec.name) },
                            set: { _ in model.toggleColumnVisibility(spec.name) }
                        )) {
                            HStack {
                                Text(spec.name).font(DesignTokens.font(.body))
                                Text(spec.type.displayName)
                                    .font(DesignTokens.font(.caption))
                                    .foregroundColor(palette.textSecondary)
                            }
                        }
                        .toggleStyle(.checkbox)
                    }
                }
            }
            .frame(maxHeight: 240)
            DividerLine()
            HStack {
                Text("\(visibleNames.count) of \(model.schema.count) selected")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                Spacer()
                Button("Show all") { model.hiddenColumns = []; model.loadPreview() }
                    .buttonStyle(DSButtonStyle(kind: .quiet))
            }
        }
        .padding(DesignTokens.Space.s3)
        .frame(width: 280)
    }

    private var filterPopover: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s2) {
            Text("Add filter")
                .font(DesignTokens.font(.section))
            Text("Filters apply to this preview only.")
                .font(DesignTokens.font(.caption))
                .foregroundColor(palette.textSecondary)
            FormRow(label: "Column") {
                Picker("", selection: $filterColumn) {
                    ForEach(visibleNames, id: \.self) { name in
                        Text(name).tag(name)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 220)
            }
            FormRow(label: "Operator") {
                Picker("", selection: $filterOperator) {
                    ForEach(FilterOperator.allCases, id: \.self) { op in
                        Text(op.displayName).tag(op)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 220)
            }
            if filterOperator.requiresValue {
                FormRow(label: "Value") {
                    FieldSurface {
                        TextField("Value", text: $filterValue)
                            .textFieldStyle(.plain)
                    }
                    .frame(width: 220)
                }
            }
            HStack {
                Spacer()
                Button("Cancel") { showFilter = false }
                    .buttonStyle(DSButtonStyle(kind: .quiet))
                Button("Add filter") {
                    let value = filterOperator.requiresValue ? filterValue : nil
                    model.addFilter(PreviewFilter(column: filterColumn, op: filterOperator, value: value))
                    showFilter = false
                    filterValue = ""
                }
                .buttonStyle(DSButtonStyle(kind: .primary))
                .disabled(filterColumn.isEmpty || (filterOperator.requiresValue && filterValue.isEmpty))
            }
        }
        .padding(DesignTokens.Space.s3)
        .frame(width: 280)
    }
}

// MARK: - Cell detail target / sheet

public struct DetailTarget: Identifiable {
    public let id = UUID()
    public let focus: CellFocus

    public init(focus: CellFocus) {
        self.focus = focus
    }
}

public struct CellDetailView: View {
    @Environment(\.palette) private var palette
    @ObservedObject var model: ExploreModel
    public let target: DetailTarget
    @Environment(\.dismiss) private var dismiss

    public init(model: ExploreModel, target: DetailTarget) {
        self.model = model
        self.target = target
    }

    private var cell: PreviewCell? {
        guard let page = model.page,
              let rowIndex = page.rowIDs.firstIndex(of: target.focus.rowID),
              let columnIndex = page.columns.firstIndex(of: target.focus.column),
              let row = page.cells[safe: rowIndex] else { return nil }
        return row[safe: columnIndex]
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: DesignTokens.Space.s3) {
            Text("Cell detail")
                .font(DesignTokens.font(.title))
            KeyValueRow("Row ID", "\(target.focus.rowID + 1)", mono: true)
            KeyValueRow("Column", target.focus.column, mono: true)
            KeyValueRow("Type", model.columnType[target.focus.column]?.displayName ?? "unknown")
            KeyValueRow("Row identity", "Stable row ID, not the physical CSV line", mono: false)
            DividerLine()
            if let cell {
                switch cell {
                case .value(let text):
                    KeyValueRow("Value", text, mono: true)
                case .emptyString:
                    KeyValueRow("Value", "empty string (\"\")", mono: true)
                case .null:
                    KeyValueRow("Value", "NULL — no value stored", mono: false)
                case .invalid(let original):
                    KeyValueRow("Value", "invalid — original “\(original.isEmpty ? "<invalid>" : original)”", mono: true)
                }
                Text("Filters and sort change this view only; they never change the dataset or its profile.")
                    .font(DesignTokens.font(.caption))
                    .foregroundColor(palette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("This cell is not on the current preview page.")
                    .font(DesignTokens.font(.body))
                    .foregroundColor(palette.textSecondary)
            }
            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(DSButtonStyle(kind: .primary))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(DesignTokens.Space.s4)
        .frame(width: 420)
    }
}

// MARK: - Safe subscript

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

// MARK: - Key monitor (Space / Home / End on macOS 13)

struct KeyMonitor: ViewModifier {
    let enabled: Bool
    let handler: (NSEvent) -> Bool
    @State private var monitor: Any?

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard monitor == nil, enabled else { return }
                monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { event in
                    // Never steal keys while a text field is being edited.
                    if NSApp.keyWindow?.firstResponder is NSTextView { return event }
                    return handler(event) ? nil : event
                }
            }
            .onDisappear {
                if let monitor { NSEvent.removeMonitor(monitor) }
                monitor = nil
            }
    }
}

extension View {
    func keyMonitor(enabled: Bool = true, handler: @escaping (NSEvent) -> Bool) -> some View {
        modifier(KeyMonitor(enabled: enabled, handler: handler))
    }
}
