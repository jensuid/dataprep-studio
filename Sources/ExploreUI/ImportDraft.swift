// DataPrep Studio — Explore (P2): import sheet state machine (S1/S1a/S2).
//
// One sheet, live draft. A preview import creates a *draft* handle which is
// pinned while the sheet is open and removed after a successful full load or on
// cancel (D3/D5). The final full import always uses the recorded effective
// settings without `previewRowLimit`.

import Foundation
import SwiftUI
import Domain
import DataEngine

public struct FileInfo: Equatable {
    public let url: URL
    public let sizeBytes: Int
    public let modified: Date?

    public var name: String { url.lastPathComponent }
}

@MainActor
public final class ImportDraft: ObservableObject, Identifiable {
    public let id = UUID()
    public let engine: DataEngine

    // Edited settings (source of truth while the sheet is open).
    @Published public var config: CSVImportConfig
    @Published public var usesCustomDelimiter = false
    @Published public private(set) var fileURL: URL?
    @Published public private(set) var fileInfo: FileInfo?
    @Published public private(set) var preflight: ImportPreflight?
    @Published public private(set) var issues: [FieldIssue] = []
    @Published public private(set) var fileError: String?
    @Published public private(set) var banner: StatusMessage?
    @Published public private(set) var isPreflighting = false
    @Published public private(set) var isPreviewRunning = false
    @Published public private(set) var isFullRunning = false
    @Published public private(set) var previewResult: ImportResult?
    @Published public private(set) var previewIsStale = false
    @Published public private(set) var didHandOff = false

    public let previewRowLimit: Int
    public var onPreviewAnnounce: ((String) -> Void)?

    private var draftHandle: ResultHandle?
    private var previewTask: Task<Void, Never>?
    private var preflightTask: Task<Void, Never>?
    private var previewToken = 0

    public init(
        engine: DataEngine,
        initialURL: URL? = nil,
        initialConfig: CSVImportConfig? = nil,
        defaultPreviewLimit: Int = DesignTokens.Preview.previewRowLimit
    ) {
        self.engine = engine
        self.previewRowLimit = defaultPreviewLimit
        self.config = initialConfig ?? CSVImportConfig()
        self.usesCustomDelimiter = DelimiterChoice.matching(self.config.delimiter) == .other
        self.fileURL = initialURL
        if initialURL != nil {
            self.config.previewRowLimit = nil
            // A prefilled (re-import) URL keeps its recorded settings; only the
            // format tag is aligned with the extension (no field reset — the
            // config already matches this file).
            self.config.format = Self.detectedFormat(for: initialURL!)
        }
        validate()
    }

    // MARK: - Derived

    /// File format of the current draft. JSON is detected from the file
    /// extension (addendum P5-J1: format follows the file, no manual picker).
    public var fileFormat: ImportFileFormat {
        config.format
    }

    public var isJSONFormat: Bool { config.format == .json }

    /// Sheet title follows the file extension (FROZEN `ImportSheetView.title`).
    public var sheetTitle: String {
        switch config.format {
        case .json: return JSONCopy.importTitle
        case .tsv: return "Import TSV"
        case .csv: return "Import CSV"
        }
    }

    public var delimiterChoice: DelimiterChoice {
        get { DelimiterChoice.matching(config.delimiter) }
    }

    public func setDelimiterChoice(_ choice: DelimiterChoice) {
        if choice == .other {
            usesCustomDelimiter = true
            return
        }
        usesCustomDelimiter = false
        guard config.delimiter != choice.character else { return }
        config.delimiter = choice.character
        configChanged()
    }

    public func setCustomDelimiter(_ value: String) {
        usesCustomDelimiter = true
        guard value != config.delimiter else { return }
        config.delimiter = value
        configChanged()
    }

    public var dateChoice: DateFormatChoice {
        get {
            guard let format = config.dateFormats.first else { return .none }
            return DateFormatChoice(rawValue: format) ?? .none
        }
    }

    public func setDateChoice(_ choice: DateFormatChoice) {
        let formats = choice.format.map { [$0] } ?? []
        guard config.dateFormats != formats else { return }
        config.dateFormats = formats
        configChanged()
    }

    public var escapeChoice: EscapeChoice {
        get { EscapeChoice.matching(config.escapeCharacter) }
    }

    public func setEscapeChoice(_ choice: EscapeChoice) {
        guard config.escapeCharacter != choice.character else { return }
        config.escapeCharacter = choice.character
        configChanged()
    }

    public var nullTokensText: String {
        get { config.missingValueTokens.joined(separator: ", ") }
    }

    public func setNullTokens(_ text: String) {
        let tokens = text
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard config.missingValueTokens != tokens else { return }
        config.missingValueTokens = tokens
        configChanged()
    }

    public var previewRows: PreviewPage? {
        previewResult?.previewPages.first
    }

    public var canPreview: Bool {
        fileURL != nil && issues.isEmpty && !isPreviewRunning && !isFullRunning
    }

    public var canLoadFull: Bool {
        fileURL != nil && issues.isEmpty && !isPreviewRunning && !isFullRunning
    }

    /// Header chip: the word "partial" is only used when the engine report says
    /// the preview was actually truncated (D4; never invent numbers/copy).
    public var previewCountsLine: String? {
        guard let report = previewResult?.report else { return nil }
        let counts = "\(Formatters.count(report.rowsImported)) loaded / \(Formatters.count(report.rowsRead)) read"
        return report.isPartial ? "partial · \(counts)" : "preview · \(counts)"
    }

    public var previewIsPartial: Bool {
        previewResult?.report.isPartial ?? false
    }

    public var scopeTitle: String {
        "Preview first \(Formatters.count(previewRowLimit)) rows"
    }

    public func fieldError(_ field: ImportField) -> String? {
        issues.first { $0.field == field }?.message
    }

    public var conversionWarnings: [ColumnConversionReport] {
        previewResult?.report.conversions.filter { $0.failed > 0 } ?? []
    }

    // MARK: - JSON report warnings (addendum JI7, DEC-BRIEF-24)

    /// Per-column JSON warnings derived from the real `ImportReport` issues
    /// (`json.nestedValue` / `json.numberOutOfRange` / `json.mixedTypes`).
    /// Numbers in chips are counts the report actually carries: distinct
    /// columns for nested/mixed, and — DEC-BRIEF-25 (ratified 2026-12-05) —
    /// the engine's `affectedValues` count (over loaded rows) for
    /// out-of-range integers.
    public struct JSONReportWarnings: Equatable {
        public let nestedColumns: [String]
        public let outOfRangeColumns: [String]
        /// column → count of affected values (from `affectedValues`).
        public let outOfRangeValues: [String: Int]
        public let mixedColumns: [String]

        public var isEmpty: Bool {
            nestedColumns.isEmpty && outOfRangeColumns.isEmpty && mixedColumns.isEmpty
        }
    }

    /// nil when there is no preview result; empty when the JSON import is clean.
    public var jsonReportWarnings: JSONReportWarnings? {
        guard let report = previewResult?.report else { return nil }
        func columns(_ kind: ImportIssue.Kind) -> [String] {
            var seen: [String] = []
            for issue in report.issues where issue.kind == kind {
                if let column = issue.column, !seen.contains(column) { seen.append(column) }
            }
            return seen
        }
        var outOfRangeValues: [String: Int] = [:]
        for issue in report.issues where issue.kind == .numberOutOfRange {
            if let column = issue.column, let count = issue.affectedValues {
                outOfRangeValues[column] = count
            }
        }
        return JSONReportWarnings(
            nestedColumns: columns(.nestedValue),
            outOfRangeColumns: columns(.numberOutOfRange),
            outOfRangeValues: outOfRangeValues,
            mixedColumns: columns(.mixedTypes)
        )
    }

    /// Report chip for out-of-range values: numbered when every affected
    /// column carries a count (DEC-BRIEF-25 Opsi A), the no-number copy as
    /// fallback otherwise.
    public var jsonOutOfRangeChip: String? {
        guard let warnings = jsonReportWarnings, !warnings.outOfRangeColumns.isEmpty else { return nil }
        let counts = warnings.outOfRangeColumns.compactMap { warnings.outOfRangeValues[$0] }
        guard counts.count == warnings.outOfRangeColumns.count else {
            return JSONCopy.outOfRangeChipFallback
        }
        return JSONCopy.outOfRangeChip(values: counts.reduce(0, +))
    }

    /// Second-line note under a column name in the Column types table
    /// (json-copy.md §2.7). Warning notes say what happens to the values.
    public func jsonColumnNote(column: String, type: ColumnType) -> (text: String, isWarning: Bool) {
        if let warnings = jsonReportWarnings {
            if warnings.nestedColumns.contains(column) { return (JSONCopy.nestedNote, true) }
            if warnings.outOfRangeColumns.contains(column) {
                if let count = warnings.outOfRangeValues[column] {
                    return (JSONCopy.outOfRangeNote(values: count), true)
                }
                return (JSONCopy.outOfRangeNoteFallback, true)
            }
            if warnings.mixedColumns.contains(column) { return (JSONCopy.mixedNote, true) }
        }
        if type == .date || type == .datetime { return (JSONCopy.isoNote, false) }
        return (JSONCopy.cleanNote, false)
    }

    // MARK: - File selection

    public func chooseFile(_ url: URL) {
        applyFormatDetection(for: url)
        fileURL = url
        fileError = nil
        banner = nil
        previewResult = nil
        previewIsStale = false
        config.previewRowLimit = nil
        loadFileInfo(url)
        validate()
        refreshPreflight()
        if config.format == .json {
            announce(JSONCopy.announceJSONFileSelected)
        } else {
            announce("File selected: \(url.lastPathComponent)")
        }
    }

    /// Addendum P5-J1: the import format follows the file extension — `.json`
    /// imports as JSON, `.tsv` as TSV, everything else as CSV. Switching format
    /// resets the CSV-only fields to engine defaults so the recorded config
    /// never carries meaningful CSV values for a JSON source (state-inventory
    /// JI-02 note); shared fields (encoding, dates, malformed, overrides) are
    /// kept.
    private func applyFormatDetection(for url: URL) {
        let detected = Self.detectedFormat(for: url)
        guard detected != config.format else { return }
        let wasJSON = config.format == .json
        config.format = detected
        if detected == .json && !wasJSON {
            let defaults = CSVImportConfig()
            config.delimiter = defaults.delimiter
            config.hasHeader = defaults.hasHeader
            config.quoteCharacter = defaults.quoteCharacter
            config.escapeCharacter = defaults.escapeCharacter
            config.decimalSeparator = defaults.decimalSeparator
            config.thousandsSeparator = defaults.thousandsSeparator
            config.missingValueTokens = defaults.missingValueTokens
            config.emptyStringPolicy = defaults.emptyStringPolicy
            usesCustomDelimiter = false
        }
    }

    private static func detectedFormat(for url: URL) -> ImportFileFormat {
        switch url.pathExtension.lowercased() {
        case "json": return .json
        case "tsv": return .tsv
        default: return .csv
        }
    }

    /// Called from `.task` when the sheet opens with a prefilled (re-import) URL.
    public func prepareIfNeeded() {
        guard let url = fileURL, fileInfo == nil else { return }
        loadFileInfo(url)
        validate()
        refreshPreflight()
    }

    private func loadFileInfo(_ url: URL) {
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            let size = (attributes[.size] as? NSNumber)?.intValue ?? 0
            let modified = attributes[.modificationDate] as? Date
            fileInfo = FileInfo(url: url, sizeBytes: size, modified: modified)
            if size == 0 {
                fileError = "This file is empty."
            }
        } catch {
            fileInfo = nil
            fileError = "File not found or not readable: \(Formatters.displayPath(url.path))"
        }
    }

    // MARK: - Config changes

    public func configChanged() {
        validate()
        if previewResult != nil { previewIsStale = true }
        schedulePreflightRefresh()
    }

    private func validate() {
        issues = ConfigValidation.validate(config)
    }

    private func schedulePreflightRefresh() {
        guard fileURL != nil else { return }
        preflightTask?.cancel()
        preflightTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
            await self?.refreshPreflight()
        }
    }

    public func refreshPreflight() {
        guard let url = fileURL else { return }
        isPreflighting = true
        let config = config
        preflightTask?.cancel()
        preflightTask = Task { [weak self] in
            guard let self else { return }
            do {
                let result = try await self.engine.preflightImport(url: url, config: config)
                guard !Task.isCancelled else { return }
                self.preflight = result
                self.isPreflighting = false
            } catch {
                guard !Task.isCancelled else { return }
                self.preflight = nil
                self.isPreflighting = false
                if let importError = error as? ImportError {
                    self.fileError = ErrorCopy.importError(importError).detail
                }
            }
        }
    }

    // MARK: - Preview import

    public func runPreview(update: Bool = false) {
        guard let url = fileURL, issues.isEmpty, !isPreviewRunning, !isFullRunning else { return }
        var effective = config
        effective.previewRowLimit = previewRowLimit
        previewTask?.cancel()
        previewToken += 1
        let token = previewToken
        isPreviewRunning = true
        banner = nil
        fileError = nil

        previewTask = Task { [weak self] in
            guard let self else { return }
            do {
                let (handle, result) = try await self.engine.importSource(url: url, config: effective)
                guard !Task.isCancelled, token == self.previewToken else {
                    await self.engine.removeDataset(handle: handle)
                    return
                }
                do {
                    try await self.engine.pin(handle: handle)
                } catch {
                    await self.engine.removeDataset(handle: handle)
                    self.isPreviewRunning = false
                    self.present(error: error)
                    return
                }
                if let old = self.draftHandle {
                    await self.engine.unpin(handle: old)
                    await self.engine.removeDataset(handle: old)
                }
                self.draftHandle = handle
                self.previewResult = result
                self.previewIsStale = false
                self.isPreviewRunning = false
                self.onPreviewAnnounce?("Preview parsed: \(Formatters.count(result.report.rowsImported)) rows loaded of \(Formatters.count(result.report.rowsRead)) read, \(Formatters.count(result.report.rowsSkipped)) skipped.")
            } catch is CancellationError {
                self.isPreviewRunning = false
            } catch {
                self.isPreviewRunning = false
                self.present(error: error)
            }
        }
    }

    /// Await a preview import and apply it (snapshot/test support; same contract
    /// as `runPreview` but synchronous with respect to the caller).
    public func capturePreviewForSnapshot() async {
        guard let url = fileURL, issues.isEmpty else { return }
        var effective = config
        effective.previewRowLimit = previewRowLimit
        do {
            let (handle, result) = try await engine.importSource(url: url, config: effective)
            try await engine.pin(handle: handle)
            if let old = draftHandle {
                await engine.unpin(handle: old)
                await engine.removeDataset(handle: old)
            }
            draftHandle = handle
            previewResult = result
            previewIsStale = false
        } catch {
            present(error: error)
        }
    }

    public func cancelPreviewRun() {
        previewTask?.cancel()
        previewToken += 1
        isPreviewRunning = false
    }

    // MARK: - Full import

    /// Import every row with the recorded effective settings (no preview limit).
    /// On success the caller adopts the handle; the draft is cleaned up after.
    public func loadFull() async throws -> (handle: ResultHandle, result: ImportResult, url: URL) {
        guard let url = fileURL else {
            throw ImportError.fileNotFound("No file selected")
        }
        guard issues.isEmpty else {
            throw ImportError.invalidConfiguration(issues.first?.message ?? "Invalid configuration")
        }
        var effective = config
        effective.previewRowLimit = nil
        isFullRunning = true
        defer { isFullRunning = false }
        let (handle, result) = try await engine.importSource(url: url, config: effective)
        if Task.isCancelled {
            await engine.removeDataset(handle: handle)
            throw CancellationError()
        }
        return (handle, result, url)
    }

    // MARK: - Type overrides

    public func setTypeOverride(column: String, type: ColumnType?) {
        guard config.columnTypeOverrides[column] != type else { return }
        if let type {
            config.columnTypeOverrides[column] = type
        } else {
            config.columnTypeOverrides.removeValue(forKey: column)
        }
        configChanged()
    }

    // MARK: - Lifecycle / errors

    /// Sheet closed without loading: remove the draft handle, no project change.
    public func cancelAndCleanup() {
        previewTask?.cancel()
        preflightTask?.cancel()
        previewToken += 1
        guard !didHandOff, let handle = draftHandle else { return }
        draftHandle = nil
        Task { [engine] in
            await engine.unpin(handle: handle)
            await engine.removeDataset(handle: handle)
        }
    }

    /// Full load succeeded and the handle was adopted: drop the preview draft.
    public func finishAndCleanup() {
        didHandOff = true
        previewTask?.cancel()
        preflightTask?.cancel()
        previewToken += 1
        guard let handle = draftHandle else { return }
        draftHandle = nil
        Task { [engine] in
            await engine.unpin(handle: handle)
            await engine.removeDataset(handle: handle)
        }
    }

    public func present(error: Error) {
        if let importError = error as? ImportError {
            let presentation = ErrorCopy.importError(importError)
            banner = StatusMessage(kind: .error, title: presentation.title, detail: presentation.detail)
            fileError = presentation.field == .file ? presentation.detail : fileError
        } else if let engineError = error as? EngineError {
            let presentation = ErrorCopy.engineError(engineError)
            banner = StatusMessage(kind: .error, title: presentation.title, detail: presentation.detail)
        } else if error is CancellationError {
            banner = nil
            return
        } else {
            banner = StatusMessage(kind: .error, title: "Import failed", detail: error.localizedDescription)
        }
        if let banner {
            AccessibilityAnnouncer.announce("Import error. \(banner.title). \(banner.detail ?? "")")
        }
    }

    public func dismissBanner() {
        banner = nil
    }

    /// Test/evidence hook: inject a preview result without running the engine
    /// (mirrors `setBeforeNodeHookForTesting` in WorkspaceModel). Never used
    /// by the app flow.
    public func setPreviewResultForTesting(_ result: ImportResult?) {
        previewResult = result
        previewIsStale = false
    }

    private func announce(_ text: String) {
        AccessibilityAnnouncer.announce(text)
    }
}
