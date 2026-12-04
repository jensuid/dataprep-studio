// DataPrep Studio — Explore (P2) view model.
//
// Owns UI state only. Every dataset byte lives behind `DataEngine` handles;
// this type never stores a DataFrame (spec §5.3/§5.4). The pin contract
// (DEC-BRIEF-9) is enforced here: the active dataset is always pinned, the old
// dataset is unpinned only after the new one is pinned, and Unpin is disabled
// for the active dataset.

import Foundation
import SwiftUI
import Domain
import DataEngine

// MARK: - Value types

public struct CellFocus: Equatable, Hashable {
    public let rowID: Int
    public let column: String

    public init(rowID: Int, column: String) {
        self.rowID = rowID
        self.column = column
    }
}

public enum DatasetPhase: Equatable {
    case empty
    case resident
    case evicted
    case reloading
    case sourceChanged(String)
    case sourceMissing(String)

    public var isResident: Bool { self == .resident }
}

public struct SourceItem: Identifiable, Equatable {
    public let handle: ResultHandle
    public var name: String
    public var metadata: DatasetRuntimeMetadata
    public var schema: [ColumnSpec]
    public var report: ImportReport?

    public var id: UUID { handle.id }
    public var rowCount: Int { metadata.result.rowCount }
    public var columnCount: Int { metadata.result.columnCount }
    public var isResident: Bool { metadata.isResident }
    public var isPinned: Bool { metadata.isPinned }
    public var isPartial: Bool { report?.isPartial ?? false }

    public init(
        handle: ResultHandle,
        name: String,
        metadata: DatasetRuntimeMetadata,
        schema: [ColumnSpec],
        report: ImportReport?
    ) {
        self.handle = handle
        self.name = name
        self.metadata = metadata
        self.schema = schema
        self.report = report
    }
}

public struct StatusMessage: Identifiable, Equatable {
    public enum Kind: Equatable { case info, warning, error }
    public let id = UUID()
    public let kind: Kind
    public let title: String
    public let detail: String?

    public init(kind: Kind, title: String, detail: String? = nil) {
        self.kind = kind
        self.title = title
        self.detail = detail
    }
}

public struct ReimportRequest: Identifiable {
    public let id = UUID()
    public let url: URL?
    public let config: CSVImportConfig?

    public init(url: URL?, config: CSVImportConfig?) {
        self.url = url
        self.config = config
    }
}

public enum ProfileNotice: Equatable {
    case cancelled
    case failed(String)
}

// MARK: - Model

@MainActor
public final class ExploreModel: ObservableObject {

    // Engine & contracts
    public let engine: DataEngine
    public var profilingConfiguration: ProfilingConfiguration
    public var previewPageSize = DesignTokens.Preview.pageSize
    public var previewRowLimit = DesignTokens.Preview.previewRowLimit
    /// Display name used for the next imported dataset (file name by default).
    public var nextDatasetName: String?

    // Datasets
    @Published public private(set) var sources: [SourceItem] = []
    @Published public private(set) var activeHandle: ResultHandle?
    @Published public private(set) var activeMetadata: DatasetRuntimeMetadata?
    @Published public private(set) var phase: DatasetPhase = .empty
    @Published public private(set) var schema: [ColumnSpec] = []
    @Published public private(set) var report: ImportReport?
    @Published public private(set) var diagnostics: [RuntimeDiagnostic] = []
    @Published public private(set) var memory: MemoryStatus?
    @Published public private(set) var isReloading = false

    // Preview
    @Published public private(set) var page: PreviewPage?
    @Published public private(set) var isPreviewLoading = false
    @Published public private(set) var previewError: String?
    @Published public var searchText: String = ""
    @Published public var filters: [PreviewFilter] = []
    @Published public var sort: PreviewSort?
    @Published public var hiddenColumns: Set<String> = []
    @Published public var selectedRowIDs: Set<Int> = []
    @Published public var focusedCell: CellFocus?
    @Published public private(set) var offset: Int = 0
    @Published public var selectedColumn: String?

    // Profile
    @Published public private(set) var profileResult: ProfileResult?
    @Published public private(set) var profileMode: ProfileMode = .quick
    @Published public private(set) var isProfileRunning = false
    @Published public private(set) var profileProgress: ProfileProgress?
    @Published public private(set) var profileNotice: ProfileNotice?

    // Messages / navigation
    @Published public var statusMessage: StatusMessage?
    @Published public private(set) var reimportRequest: ReimportRequest?
    @Published public private(set) var gridFocusRequest = 0
    @Published public var sidebarCollapsed = false
    @Published public var inspectorCollapsed = false
    @Published public var inspectorTab: InspectorTab = .profile
    @Published public var appearanceOverride: ColorScheme?
    @Published public private(set) var activeConfig: CSVImportConfig?
    @Published public private(set) var isUpgradingPartial = false

    // Tasks (cancel is cooperative; late results are discarded by token)
    private var previewTask: Task<Void, Never>?
    private var searchTask: Task<Void, Never>?
    private var profileTask: Task<Void, Never>?
    private var reloadTask: Task<Void, Never>?
    private var previewToken = 0

    public init(
        engine: DataEngine = DataEngine(),
        profilingConfiguration: ProfilingConfiguration = ProfilingConfiguration()
    ) {
        self.engine = engine
        self.profilingConfiguration = profilingConfiguration
    }

    // MARK: - Derived state

    public var activeSource: SourceItem? {
        guard let activeHandle else { return nil }
        return sources.first { $0.handle == activeHandle }
    }

    public var visibleColumnNames: [String] {
        schema.map(\.name).filter { !hiddenColumns.contains($0) }
    }

    public var columnType: [String: ColumnType] {
        Dictionary(schema.map { ($0.name, $0.type) }, uniquingKeysWith: { first, _ in first })
    }

    public var selectedProfile: ColumnProfile? {
        guard let selectedColumn, let profiles = profileResult?.profiles else { return nil }
        return profiles.first { $0.columnName == selectedColumn }
    }

    public var selectedProfileColumnName: String? {
        selectedColumn ?? schema.first?.name
    }

    public var diagnosticsSummary: DiagnosticsSummary {
        DiagnosticsSummary(diagnostics: diagnostics, report: report)
    }

    public var hasData: Bool { activeHandle != nil }

    /// W4/W4b select 8 of 12 columns initially; the rest stay available through
    /// the Columns popover. The rule is schema-size based, not fixture-specific.
    public static func defaultHiddenColumns(for schema: [ColumnSpec]) -> Set<String> {
        guard schema.count > 8 else { return [] }
        return Set(schema.dropFirst(8).map(\.name))
    }

    public var isFiltered: Bool {
        !filters.isEmpty || !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var sortDescription: String? {
        guard let sort else { return nil }
        return "\(sort.column) \(sort.direction == .ascending ? "↑" : "↓")"
    }

    public var viewStripText: String? {
        guard sort != nil || isFiltered else { return nil }
        var parts: [String] = []
        if !filters.isEmpty {
            let filterText = filters.map { filter -> String in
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
            parts.append(filterText.joined(separator: " and "))
        }
        if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            parts.append("search “\(searchText)”")
        }
        if let sort {
            parts.append("sorted by \(sort.column) \(sort.direction == .ascending ? "↑" : "↓")")
        }
        return parts.joined(separator: " · ") + " · source unchanged."
    }

    public var selectedRowCount: Int { selectedRowIDs.count }

    public var pinnedCount: Int { sources.filter { $0.isPinned }.count }
    public var evictedCount: Int { sources.filter { !$0.isResident }.count }
    public var memoryFraction: Double {
        guard let memory, memory.budgetBytes > 0 else { return 0 }
        return min(1, Double(memory.residentBytes) / Double(memory.budgetBytes))
    }

    public var currentPageIndex: Int {
        guard previewPageSize > 0 else { return 0 }
        return offset / previewPageSize
    }

    public var totalPages: Int {
        guard let page, previewPageSize > 0 else { return 1 }
        return max(1, Int(ceil(Double(page.totalRows) / Double(previewPageSize))))
    }

    public var canGoNext: Bool { offset + previewPageSize < (page?.totalRows ?? 0) }
    public var canGoPrevious: Bool { offset > 0 }

    // MARK: - Import (full)

    /// Full import → pin → adopt as the active dataset. Used by the import
    /// sheet's "Load full file" and by tests/snapshots.
    @discardableResult
    public func importFull(url: URL, config: CSVImportConfig, name: String? = nil) async throws -> ImportResult {
        // importSource dispatches by the recorded format, so a .json source
        // never goes through the CSV tokenizer (TASK-P5-008).
        let (handle, result) = try await engine.importSource(url: url, config: config)
        rememberSourcePath(url, for: handle)
        try await adopt(handle: handle, result: result, url: url, name: name)
        return result
    }

    /// Adopt an already imported handle as active (sheet handoff). Pins the new
    /// handle before unpinning the old one (prototype-hooks §3.1).
    public func adopt(
        handle: ResultHandle,
        result: ImportResult,
        url: URL?,
        name: String? = nil
    ) async throws {
        if let url { rememberSourcePath(url, for: handle) }
        try await engine.pin(handle: handle)
        let metadata = try await engine.runtimeMetadata(for: handle)
        let datasetName = name ?? nextDatasetName ?? url?.lastPathComponent ?? metadata.sourceDisplayName ?? "dataset.csv"

        if let old = activeHandle, old != handle {
            await engine.unpin(handle: old)
            await refreshSource(handle: old)
        }

        let item = SourceItem(
            handle: handle,
            name: datasetName,
            metadata: metadata,
            schema: result.schema,
            report: result.report
        )
        if let index = sources.firstIndex(where: { $0.handle == handle }) {
            sources[index] = item
        } else {
            sources.insert(item, at: 0)
        }

        activeHandle = handle
        activeMetadata = metadata
        phase = .resident
        schema = result.schema
        report = result.report
        diagnostics = metadata.diagnostics
        activeConfig = result.settings
        hiddenColumns = Self.defaultHiddenColumns(for: result.schema)
        profileResult = ProfileResult(
            profiles: result.columnProfiles,
            basis: result.profileBasis,
            generation: result.generation,
            fromCache: false
        )
        profileMode = .quick
        profileNotice = nil
        profileProgress = nil
        isProfileRunning = false
        selectedColumn = result.schema.first?.name
        focusedCell = nil
        selectedRowIDs = []
        offset = 0
        sort = nil
        filters = []
        searchText = ""
        previewError = nil
        page = nil
        previewToken += 1

        await refreshAllSources()
        refreshMemory()
        loadPreview()
        announce("\(displayName(for: handle)) loaded, \(Formatters.count(result.rowCount)) rows.")
    }

    // MARK: - Dataset switching / lifecycle

    public func select(handle: ResultHandle) async {
        guard handle != activeHandle else { return }
        guard sources.contains(where: { $0.handle == handle }) else { return }

        // Read fresh metadata first: automatic budget eviction may have changed
        // this dataset since the sidebar row was last refreshed (M-03).
        await refreshSource(handle: handle)
        guard let source = sources.first(where: { $0.handle == handle }) else { return }

        if activeHandle != nil { closeExportContext() }

        if source.isResident {
            do {
                try await engine.pin(handle: handle)
                let metadata = try await engine.runtimeMetadata(for: handle)
                if let old = activeHandle {
                    await engine.unpin(handle: old)
                    await refreshSource(handle: old)
                }
                activeHandle = handle
                activeMetadata = metadata
                phase = .resident
                schema = source.schema
                report = source.report
                diagnostics = metadata.diagnostics
                activeConfig = try? await engine.importConfig(for: handle)
                hiddenColumns = Self.defaultHiddenColumns(for: source.schema)
                // A new dataset always starts from a clean view (filters/sort
                // from the previous schema would throw columnNotFound — M-02).
                searchTask?.cancel()
                searchText = ""
                filters = []
                sort = nil
                offset = 0
                selectedRowIDs = []
                focusedCell = nil
                selectedColumn = source.schema.first?.name
                previewError = nil
                page = nil
                profileResult = nil
                profileMode = .quick
                profileNotice = nil
                profileProgress = nil
                isProfileRunning = false
                previewToken += 1
                await loadQuickProfile(for: handle, schema: source.schema)
                loadPreview()
                await refreshAllSources()
                refreshMemory()
            } catch {
                let presentation = ErrorCopy.engineError(error as? EngineError ?? .datasetNotFound(handle.id))
                statusMessage = StatusMessage(kind: .error, title: presentation.title, detail: presentation.detail)
            }
            return
        }

        // Evicted / metadata only: nothing can be pinned until reload succeeds.
        if let old = activeHandle {
            await engine.unpin(handle: old)
            await refreshSource(handle: old)
        }
        activeHandle = handle
        activeMetadata = source.metadata
        phase = .evicted
        schema = source.schema
        report = source.report
        diagnostics = source.metadata.diagnostics
        do { activeConfig = try await engine.importConfig(for: handle) } catch { activeConfig = nil }
        page = nil
        previewError = nil
        profileResult = nil
        profileMode = .quick
        profileNotice = nil
        profileProgress = nil
        isProfileRunning = false
        searchTask?.cancel()
        searchText = ""
        filters = []
        sort = nil
        hiddenColumns = Self.defaultHiddenColumns(for: source.schema)
        offset = 0
        selectedRowIDs = []
        focusedCell = nil
        await refreshAllSources()
        refreshMemory()
    }

    /// Explicit eviction. Never automatic from the UI; active/pinned datasets
    /// are rejected with the reason shown (state-inventory §2).
    public func evict(handle: ResultHandle) async {
        if handle == activeHandle {
            statusMessage = StatusMessage(
                kind: .warning,
                title: "This dataset is active",
                detail: "Switch to another dataset before evicting it. The active dataset stays pinned."
            )
            return
        }
        do {
            try await engine.evict(handle: handle)
            await refreshAllSources()
            refreshMemory()
            if activeHandle == handle { phase = .evicted }
            announce("\(displayName(for: handle)) evicted from memory. Reload from its source when needed.")
        } catch {
            let presentation = ErrorCopy.engineError(error as? EngineError ?? .datasetNotRecomputable(handle.id))
            statusMessage = StatusMessage(kind: .warning, title: presentation.title, detail: presentation.detail)
        }
    }

    /// Pin/unpin a non-active dataset. The active dataset must stay pinned.
    public func togglePin(handle: ResultHandle) async {
        if handle == activeHandle {
            statusMessage = StatusMessage(
                kind: .info,
                title: "This dataset is active",
                detail: "Unpin is disabled while a dataset is in use. Switch to another dataset first."
            )
            return
        }
        guard let source = sources.first(where: { $0.handle == handle }) else { return }
        do {
            if source.isPinned {
                await engine.unpin(handle: handle)
            } else {
                try await engine.pin(handle: handle)
            }
            await refreshAllSources()
            refreshMemory()
        } catch {
            let presentation = ErrorCopy.engineError(error as? EngineError ?? .datasetEvicted(handle.id))
            statusMessage = StatusMessage(kind: .warning, title: presentation.title, detail: presentation.detail)
        }
    }

    /// Start a cancellable reload (view-facing).
    public func startReload(handle: ResultHandle) {
        reloadTask?.cancel()
        reloadTask = Task { [weak self] in
            guard let self else { return }
            await self.reload(handle: handle)
        }
    }

    public func cancelReload() {
        reloadTask?.cancel()
        isReloading = false
        if phase == .reloading { phase = .evicted }
        if let handle = activeHandle { Task { await refreshSource(handle: handle) } }
    }

    /// Reload an evicted dataset from its source + recorded config.
    ///
    /// Reloading a **non-active** dataset must never disturb the active view:
    /// it refreshes that row's metadata (and may fail with source changed /
    /// missing) without switching datasets or discarding the active page (M-01).
    public func reload(handle: ResultHandle) async {
        guard !isReloading else { return }
        let wasActive = (handle == activeHandle)
        isReloading = true
        if wasActive { phase = .reloading }
        defer { isReloading = false }

        do {
            _ = try await engine.reload(handle: handle)
            // The user may have switched datasets while the reload was in
            // flight; never apply the old active-state branches to the new one.
            let isActive = (handle == activeHandle)
            guard !Task.isCancelled else {
                isReloading = false
                await refreshAllSources()
                if isActive { phase = .evicted }
                return
            }
            if isActive {
                try await engine.pin(handle: handle)
                await refreshSource(handle: handle)
                phase = .resident
                if let source = sources.first(where: { $0.handle == handle }) {
                    schema = source.schema
                    report = source.report
                    diagnostics = source.metadata.diagnostics
                    selectedColumn = source.schema.first?.name
                    await loadQuickProfile(for: handle, schema: source.schema)
                }
                offset = 0
                loadPreview()
            }
            await refreshAllSources()
            refreshMemory()
            announce("\(displayName(for: handle)) reloaded from source.")
        } catch let error as EngineError {
            let isActive = (handle == activeHandle)
            if isActive {
                switch error {
                case .sourceChangedOnReload(let path):
                    phase = .sourceChanged(path)
                case .sourceMissingOnReload(let path):
                    phase = .sourceMissing(path)
                default:
                    phase = .evicted
                    let presentation = ErrorCopy.engineError(error)
                    statusMessage = StatusMessage(kind: .error, title: presentation.title, detail: presentation.detail)
                }
                if let source = sources.first(where: { $0.handle == handle }) {
                    schema = source.schema
                    report = source.report
                }
                page = nil
                profileResult = nil
            } else {
                let presentation = ErrorCopy.engineError(error)
                statusMessage = StatusMessage(kind: .warning, title: "\(displayName(for: handle)): \(presentation.title)", detail: presentation.detail)
            }
            await refreshAllSources()
            refreshMemory()
        } catch is CancellationError {
            if handle == activeHandle { phase = .evicted }
            await refreshAllSources()
        } catch {
            let isActive = (handle == activeHandle)
            if isActive {
                phase = .evicted
                statusMessage = StatusMessage(kind: .error, title: "Reload failed", detail: error.localizedDescription)
            } else {
                statusMessage = StatusMessage(kind: .warning, title: "Reload failed", detail: "\(displayName(for: handle)): \(error.localizedDescription)")
            }
            await refreshAllSources()
        }
    }

    /// Config replay for Re-import (opens the sheet prefilled).
    public func requestReimport(handle: ResultHandle) async {
        guard sources.contains(where: { $0.handle == handle }) else { return }
        var config: CSVImportConfig?
        do {
            config = try await engine.importConfig(for: handle)
        } catch {
            config = nil
        }
        reimportRequest = ReimportRequest(url: sourcePath(for: handle), config: config)
    }

    public func clearReimportRequest() { reimportRequest = nil }

    /// Only valid while the dataset is resident in this session (the engine
    /// does not expose the path in metadata; the app records it at import).
    private var sourcePaths: [UUID: URL] = [:]

    public func rememberSourcePath(_ url: URL, for handle: ResultHandle) {
        sourcePaths[handle.id] = url
    }

    public func sourcePath(for handle: ResultHandle) -> URL? {
        sourcePaths[handle.id]
    }

    public func displayName(for handle: ResultHandle) -> String {
        sources.first { $0.handle == handle }?.name ?? "dataset"
    }

    public func remove(handle: ResultHandle) async {
        if handle == activeHandle {
            statusMessage = StatusMessage(
                kind: .warning,
                title: "This dataset is active",
                detail: "Switch to another dataset before removing it."
            )
            return
        }
        await engine.unpin(handle: handle)
        await engine.removeDataset(handle: handle)
        sources.removeAll { $0.handle == handle }
        refreshMemory()
    }

    /// Refresh every dataset's metadata. Automatic budget eviction can happen
    /// during import/unpin without the UI initiating it, so the sidebar must
    /// re-read all handles (contract gate M-03).
    private func refreshAllSources() async {
        if let activeHandle, let metadata = try? await engine.runtimeMetadata(for: activeHandle) {
            activeMetadata = metadata
            diagnostics = metadata.diagnostics
            if let index = sources.firstIndex(where: { $0.handle == activeHandle }) {
                sources[index].metadata = metadata
            }
        }
        let handles = sources.map(\.handle)
        for handle in handles where handle != activeHandle {
            guard let index = sources.firstIndex(where: { $0.handle == handle }) else { continue }
            if let metadata = try? await engine.runtimeMetadata(for: handle) {
                sources[index].metadata = metadata
            }
        }
    }

    private func refreshSource(handle: ResultHandle) async {
        guard let index = sources.firstIndex(where: { $0.handle == handle }) else { return }
        do {
            let metadata = try await engine.runtimeMetadata(for: handle)
            sources[index].metadata = metadata
            if handle == activeHandle {
                activeMetadata = metadata
                diagnostics = metadata.diagnostics
            }
        } catch {
            sources.removeAll { $0.handle == handle }
        }
    }

    public func refreshMemory() {
        Task { [weak self] in
            guard let self else { return }
            let status = await self.engine.memoryStatus()
            self.memory = status
        }
    }

    // MARK: - Preview

    /// Query built exactly as documented in prototype-hooks §4.1.
    public func makeQuery() -> PreviewQuery {
        var query = PreviewQuery()
        let visible = visibleColumnNames
        query.projection = visible.isEmpty ? nil : PreviewProjection(visible)
        query.filters = filters
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        query.search = trimmed.isEmpty ? nil : PreviewSearch(query: trimmed)
        query.sort = sort
        query.offset = offset
        query.limit = previewPageSize
        return query
    }

    public func loadPreview() {
        guard let handle = activeHandle, phase.isResident else { return }
        previewTask?.cancel()
        previewToken += 1
        let token = previewToken
        let query = makeQuery()
        isPreviewLoading = true
        previewError = nil

        previewTask = Task { [weak self] in
            guard let self else { return }
            do {
                let page = try await self.engine.preview(handle: handle, query: query)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard token == self.previewToken, self.activeHandle == handle else { return }
                    self.page = page
                    self.isPreviewLoading = false
                    self.selectedRowIDs = self.selectedRowIDs.filter { id in
                        page.rowIDs.contains(id)
                    }
                    if let focused = self.focusedCell, !page.rowIDs.contains(focused.rowID) {
                        self.focusedCell = nil
                    }
                }
            } catch let error as EngineError {
                await MainActor.run {
                    guard token == self.previewToken else { return }
                    self.isPreviewLoading = false
                    switch error {
                    case .datasetEvicted, .datasetNotFound:
                        self.phase = .evicted
                        self.page = nil
                    default:
                        self.previewError = ErrorCopy.engineError(error).detail
                    }
                }
            } catch is CancellationError {
                await MainActor.run {
                    guard token == self.previewToken else { return }
                    self.isPreviewLoading = false
                }
            } catch {
                await MainActor.run {
                    guard token == self.previewToken else { return }
                    self.isPreviewLoading = false
                    self.previewError = error.localizedDescription
                }
            }
        }
    }

    /// Debounced search (200–300 ms; D-F3, no per-keystroke query storm).
    public func updateSearch(_ text: String) {
        searchText = text
        offset = 0
        searchTask?.cancel()
        searchTask = Task { [weak self] in
            let nanoseconds = UInt64(DesignTokens.Preview.searchDebounceMilliseconds) * 1_000_000
            try? await Task.sleep(nanoseconds: nanoseconds)
            guard !Task.isCancelled else { return }
            await MainActor.run { self?.loadPreview() }
        }
    }

    public func clearSearch() {
        updateSearch("")
        loadPreview()
    }

    public func addFilter(_ filter: PreviewFilter) {
        filters.append(filter)
        offset = 0
        loadPreview()
    }

    public func removeFilter(_ filter: PreviewFilter) {
        filters.removeAll { $0 == filter }
        offset = 0
        loadPreview()
    }

    public func clearView() {
        searchTask?.cancel()
        searchText = ""
        filters = []
        sort = nil
        offset = 0
        // Column visibility is not part of the filter/sort view; keep it.
        loadPreview()
    }

    public func toggleSort(column: String) {
        if let current = sort, current.column == column {
            if current.direction == .ascending {
                sort = PreviewSort(column: column, direction: .descending)
            } else {
                sort = nil
            }
        } else {
            sort = PreviewSort(column: column, direction: .ascending)
        }
        offset = 0
        loadPreview()
    }

    public func setSort(_ sort: PreviewSort?) {
        self.sort = sort
        offset = 0
        loadPreview()
    }

    public func toggleColumnVisibility(_ column: String) {
        if hiddenColumns.contains(column) {
            hiddenColumns.remove(column)
        } else {
            guard visibleColumnNames.count > 1 else { return }
            hiddenColumns.insert(column)
        }
        loadPreview()
    }

    /// Cancel the in-flight preview query; late results are discarded by token
    /// (prototype-hooks §11 "Stop waiting").
    public func cancelPreviewLoad() {
        previewTask?.cancel()
        previewToken += 1
        isPreviewLoading = false
        // Do not leave the pager on a page that was never rendered.
        if let page { offset = page.offset }
    }

    public func toggleSelectAllOnPage() {
        guard let page else { return }
        let allSelected = !page.rowIDs.isEmpty && page.rowIDs.allSatisfy { selectedRowIDs.contains($0) }
        if allSelected {
            selectedRowIDs.subtract(page.rowIDs)
        } else {
            selectedRowIDs.formUnion(page.rowIDs)
        }
    }

    public func goToPage(_ index: Int) {
        let clamped = max(0, min(index, totalPages - 1))
        offset = clamped * previewPageSize
        loadPreview()
    }

    public func nextPage() { guard canGoNext else { return }; goToPage(currentPageIndex + 1) }
    public func previousPage() { guard canGoPrevious else { return }; goToPage(currentPageIndex - 1) }

    public func selectRow(_ rowID: Int, extend: Bool = false) {
        if extend {
            if selectedRowIDs.contains(rowID) { selectedRowIDs.remove(rowID) } else { selectedRowIDs.insert(rowID) }
        } else {
            selectedRowIDs = [rowID]
        }
    }

    public func toggleRow(_ rowID: Int) {
        if selectedRowIDs.contains(rowID) { selectedRowIDs.remove(rowID) } else { selectedRowIDs.insert(rowID) }
    }

    public func focusCell(_ focus: CellFocus) {
        focusedCell = focus
        selectedColumn = focus.column
    }

    public func moveFocus(horizontal: Int, vertical: Int) {
        guard let page, !page.rowIDs.isEmpty, !page.columns.isEmpty else { return }
        let current = focusedCell ?? CellFocus(rowID: page.rowIDs[0], column: page.columns[0])
        let rowIndex = page.rowIDs.firstIndex(of: current.rowID) ?? 0
        let columnIndex = page.columns.firstIndex(of: current.column) ?? 0
        let newRow = max(0, min(rowIndex + vertical, page.rowIDs.count - 1))
        let newColumn = max(0, min(columnIndex + horizontal, page.columns.count - 1))
        focusedCell = CellFocus(rowID: page.rowIDs[newRow], column: page.columns[newColumn])
        selectedColumn = page.columns[newColumn]
    }

    public func focusFirstCell() {
        guard let page, let firstRow = page.rowIDs.first, let firstColumn = page.columns.first else { return }
        focusedCell = CellFocus(rowID: firstRow, column: firstColumn)
    }

    // MARK: - Profile

    public func loadQuickProfile(for handle: ResultHandle, schema: [ColumnSpec]) async {
        do {
            let result = try await engine.profileResult(
                handle: handle,
                request: ProfileRequest(mode: .quick, configuration: profilingConfiguration)
            )
            guard handle == activeHandle else { return }
            profileResult = result
            profileMode = .quick
            if selectedColumn == nil { selectedColumn = schema.first?.name }
        } catch {
            // Quick profile is advisory; the panel shows "profile unavailable".
            if handle == activeHandle { profileResult = nil }
        }
    }

    /// Switch the inspector back to the cached quick profile (Full → Quick).
    public func showQuickProfile() {
        guard let handle = activeHandle else { return }
        Task { await loadQuickProfile(for: handle, schema: schema) }
    }

    public func refreshProfile() {
        if profileMode == .full {
            runFullProfile()
        } else {
            showQuickProfile()
        }
    }

    public func selectProfileColumn(_ name: String) {
        selectedColumn = name
        if let page {
            if let rowID = focusedCell?.rowID {
                focusedCell = CellFocus(rowID: rowID, column: name)
            } else if let first = page.rowIDs.first {
                focusedCell = CellFocus(rowID: first, column: name)
            }
        }
    }

    public func runFullProfile() {
        guard let handle = activeHandle, phase.isResident else { return }
        profileTask?.cancel()
        let previous = profileResult
        let configuration = profilingConfiguration
        let columnCount = schema.count
        isProfileRunning = true
        profileNotice = nil
        profileProgress = ProfileProgress(completedColumns: 0, totalColumns: columnCount, fraction: 0)

        profileTask = Task { [weak self] in
            guard let self else { return }
            do {
                let result = try await self.engine.profileResult(
                    handle: handle,
                    request: ProfileRequest(mode: .full, configuration: configuration),
                    progress: { progress in
                        Task { @MainActor [weak self] in
                            guard let self, self.isProfileRunning else { return }
                            self.profileProgress = progress
                        }
                    }
                )
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard self.activeHandle == handle else { return }
                    self.profileResult = result
                    self.profileMode = .full
                    self.isProfileRunning = false
                    self.profileProgress = nil
                    self.announce("Full profile complete, \(self.schema.count) columns scanned.")
                }
            } catch is CancellationError {
                await MainActor.run {
                    guard self.activeHandle == handle else { return }
                    self.isProfileRunning = false
                    self.profileProgress = nil
                    self.profileNotice = .cancelled
                    self.profileMode = previous?.basis.mode == .full ? .full : .quick
                    self.profileResult = previous
                    self.announce("Full profile cancelled. No partial result was saved.")
                }
            } catch {
                await MainActor.run {
                    guard self.activeHandle == handle else { return }
                    self.isProfileRunning = false
                    self.profileProgress = nil
                    self.profileNotice = .failed(error.localizedDescription)
                    self.profileResult = previous
                }
            }
        }
    }

    public func cancelFullProfile() {
        profileTask?.cancel()
    }

    public func dismissProfileNotice() {
        profileNotice = nil
    }

    /// Replace a preview (partial) dataset with a full import of the same file
    /// using the recorded config (D5: new handle; draft removed only after the
    /// full import succeeds).
    public func loadFullFileForActivePartial() async {
        guard !isUpgradingPartial,
              let oldHandle = activeHandle,
              let source = activeSource,
              source.isPartial,
              let url = sourcePath(for: oldHandle) else { return }
        isUpgradingPartial = true
        defer { isUpgradingPartial = false }
        do {
            var config = try await engine.importConfig(for: oldHandle)
            config.previewRowLimit = nil
            let (handle, result) = try await engine.importSource(url: url, config: config)
            rememberSourcePath(url, for: handle)
            try await adopt(handle: handle, result: result, url: url, name: source.name)
            await engine.unpin(handle: oldHandle)
            await engine.removeDataset(handle: oldHandle)
            sources.removeAll { $0.handle == oldHandle }
            await refreshAllSources()
            refreshMemory()
            announce("Full file loaded. \(Formatters.count(result.report.rowsImported)) rows imported.")
        } catch {
            let presentation = ErrorCopy.importError(error)
            statusMessage = StatusMessage(kind: .error, title: presentation.title, detail: presentation.detail)
        }
    }

    // MARK: - Export

    /// Effective recorded import config for the export sheet's inherited values.
    public func exportContext() async -> ExportContext? {
        guard let handle = activeHandle, let metadata = activeMetadata else { return nil }
        var config: CSVImportConfig?
        do { config = try await engine.importConfig(for: handle) } catch { config = nil }
        let sourceURL = sourcePath(for: handle)
        return ExportContext(
            handle: handle,
            name: displayName(for: handle),
            rowCount: metadata.result.rowCount,
            columnCount: metadata.result.columnCount,
            config: config,
            sourceURL: sourceURL,
            diagnostics: diagnostics,
            report: report,
            selectedProfile: selectedProfile,
            profileBasis: profileResult?.basis,
            isPartial: report?.isPartial ?? false,
            rowsRead: report?.rowsRead ?? metadata.result.rowCount
        )
    }

    private func closeExportContext() {
        // The export sheet owns its own draft; nothing to release here.
    }

    // MARK: - Announcements & messages

    public func announce(_ text: String) {
        AccessibilityAnnouncer.announce(text)
    }

    /// Sheet closed successfully → move focus back to the preview grid (A3).
    public func requestGridFocus() {
        gridFocusRequest += 1
    }

    public func showStatus(_ message: StatusMessage) {
        statusMessage = message
    }

    public func dismissStatus() {
        statusMessage = nil
    }

    // MARK: - Snapshot/test support

    /// Replace the in-memory dataset list (snapshots only; never used in app flow).
    public func replaceSourcesForSnapshot(_ items: [SourceItem], active: ResultHandle?, phase: DatasetPhase) {
        sources = items
        activeHandle = active
        self.phase = phase
        activeMetadata = items.first { $0.handle == active }?.metadata
        if let active, let item = items.first(where: { $0.handle == active }) {
            schema = item.schema
            report = item.report
            diagnostics = item.metadata.diagnostics
        }
    }

    public func setActiveMetadataForSnapshot(_ metadata: DatasetRuntimeMetadata) {
        activeMetadata = metadata
        diagnostics = metadata.diagnostics
        if let index = sources.firstIndex(where: { $0.handle == metadata.handle }) {
            sources[index].metadata = metadata
        }
    }

    public func setProfileForSnapshot(_ result: ProfileResult?, mode: ProfileMode) {
        profileResult = result
        profileMode = mode
    }

    public func setPageForSnapshot(_ page: PreviewPage?, selectedColumn: String?) {
        self.page = page
        self.selectedColumn = selectedColumn
    }

    public func setPhaseForSnapshot(_ phase: DatasetPhase) {
        self.phase = phase
    }

    public func setMemoryForSnapshot(_ memory: MemoryStatus) {
        self.memory = memory
    }

    public func setProfileRunningForSnapshot(progress: ProfileProgress?, running: Bool) {
        profileProgress = progress
        isProfileRunning = running
    }

    public func setProfileNoticeForSnapshot(_ notice: ProfileNotice?) {
        profileNotice = notice
    }

    public func setFiltersSortForSnapshot(
        filters: [PreviewFilter],
        sort: PreviewSort?,
        search: String? = nil,
        hidden: Set<String>? = nil
    ) {
        self.filters = filters
        self.sort = sort
        if let search { self.searchText = search }
        if let hidden { self.hiddenColumns = hidden }
        self.offset = 0
    }

    public func setSelectionForSnapshot(rowIDs: Set<Int>, focused: CellFocus?, column: String?) {
        selectedRowIDs = rowIDs
        focusedCell = focused
        selectedColumn = column
    }

    /// Await the preview query and apply it (snapshot/test support).
    public func capturePreviewNow() async {
        guard let handle = activeHandle, phase.isResident else { return }
        let query = makeQuery()
        previewToken += 1
        do {
            let page = try await engine.preview(handle: handle, query: query)
            self.page = page
            isPreviewLoading = false
            previewError = nil
        } catch {
            isPreviewLoading = false
        }
    }

    /// Await the quick profile with an explicit configuration (snapshot/test).
    public func captureQuickProfileNow(configuration: ProfilingConfiguration) async {
        guard let handle = activeHandle else { return }
        if let result = try? await engine.profileResult(
            handle: handle,
            request: ProfileRequest(mode: .quick, configuration: configuration)
        ) {
            profileResult = result
            profileMode = .quick
        }
    }

    public func captureFullProfileNow() async {
        guard let handle = activeHandle else { return }
        if let result = try? await engine.profileResult(
            handle: handle,
            request: ProfileRequest(mode: .full, configuration: profilingConfiguration)
        ) {
            profileResult = result
            profileMode = .full
        }
    }

    public func refreshMemoryNow() async {
        memory = await engine.memoryStatus()
    }
}

// MARK: - Export context

public struct ExportContext {
    public let handle: ResultHandle
    public let name: String
    public let rowCount: Int
    public let columnCount: Int
    public let config: CSVImportConfig?
    public let sourceURL: URL?
    public let diagnostics: [RuntimeDiagnostic]
    public let report: ImportReport?
    public let selectedProfile: ColumnProfile?
    public let profileBasis: ProfileBasis?
    /// Every source path this export must never overwrite. For a derived
    /// (pipeline) handle the handle itself has no source URL, but the origin
    /// files still must be protected (P3 gate G1C-01).
    public let protectedSourceURLs: [URL]
    /// Display names of every origin source (pipeline metadata, P4-010).
    public let originSourceNames: [String]
    /// True when the dataset itself is a partial preview import (P2 honesty).
    public let isPartial: Bool
    public let rowsRead: Int

    public init(
        handle: ResultHandle,
        name: String,
        rowCount: Int,
        columnCount: Int,
        config: CSVImportConfig?,
        sourceURL: URL?,
        diagnostics: [RuntimeDiagnostic],
        report: ImportReport?,
        selectedProfile: ColumnProfile?,
        profileBasis: ProfileBasis?,
        isPartial: Bool = false,
        rowsRead: Int = 0,
        protectedSourceURLs: [URL] = [],
        originSourceNames: [String] = []
    ) {
        self.handle = handle
        self.name = name
        self.rowCount = rowCount
        self.columnCount = columnCount
        self.config = config
        self.sourceURL = sourceURL
        self.diagnostics = diagnostics
        self.report = report
        self.selectedProfile = selectedProfile
        self.profileBasis = profileBasis
        self.isPartial = isPartial
        self.rowsRead = rowsRead
        self.originSourceNames = originSourceNames
        if protectedSourceURLs.isEmpty {
            self.protectedSourceURLs = sourceURL.map { [$0] } ?? []
        } else {
            self.protectedSourceURLs = protectedSourceURLs
        }
    }
}

// MARK: - Filter operator presentation

public extension FilterOperator {
    var displayName: String {
        switch self {
        case .equals: return "equals"
        case .notEquals: return "does not equal"
        case .contains: return "contains"
        case .startsWith: return "starts with"
        case .endsWith: return "ends with"
        case .greaterThan: return "greater than"
        case .greaterThanOrEqual: return "≥"
        case .lessThan: return "less than"
        case .lessThanOrEqual: return "≤"
        case .isNull: return "is NULL"
        case .isNotNull: return "is not NULL"
        case .isEmpty: return "is empty string"
        case .isNotEmpty: return "is not empty string"
        }
    }

    var requiresValue: Bool {
        switch self {
        case .isNull, .isNotNull, .isEmpty, .isNotEmpty: return false
        default: return true
        }
    }
}
