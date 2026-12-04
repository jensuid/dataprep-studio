// DataPrep Studio — Explore (P2): export sheet state machine (S5/S5a/S6).
//
// Source safety: the engine refuses to write the dataset's original source
// file, and the UI also disables the action when it can see the same path.
// Overwriting an existing destination is a two-step confirmation; the engine
// is never called with `.overwrite` before the user confirms. There is no
// "Export anyway" (D6 is conditional/future: the P2 engine emits only
// `.warning`, so that state is deliberately not implemented).

import Foundation
import SwiftUI
import AppKit
import Domain
import DataEngine

/// Export format chosen in the sheet's Format section (addendum P5-J7).
/// CSV stays the FROZEN default; JSON has no options (DEC-BRIEF-22 semantics
/// are fixed and shown as copy, not controls).
public enum ExportFormat: String, CaseIterable, Sendable {
    case csv
    case json
}

@MainActor
public final class ExportDraft: ObservableObject, Identifiable {
    public let id = UUID()
    public let engine: DataEngine
    public let context: ExportContext

    // Destination
    @Published public var destinationPath: String
    // Format
    @Published public var format: ExportFormat = .csv
    @Published public var delimiter: String
    @Published public var includeHeader: Bool
    @Published public var encodingOverride: EncodingChoice?
    @Published public var nullRepresentation: String
    @Published public var decimalSeparator: Character
    @Published public var thousandsSeparator: Character?

    // Run state
    @Published public private(set) var isExporting = false
    @Published public private(set) var awaitingOverwrite = false
    @Published public private(set) var artifact: ExportArtifact?
    @Published public private(set) var errorMessage: StatusMessage?
    @Published public private(set) var validationMessage: String?
    @Published public private(set) var sourceBlocked = false

    public init(context: ExportContext, engine: DataEngine) {
        self.context = context
        self.engine = engine
        let config = context.config ?? CSVImportConfig()
        self.delimiter = config.delimiter
        self.includeHeader = true
        self.encodingOverride = nil
        self.nullRepresentation = ""
        self.decimalSeparator = config.decimalSeparator
        self.thousandsSeparator = config.thousandsSeparator
        let base = (context.name as NSString).deletingPathExtension
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
        self.destinationPath = folder.appendingPathComponent("\(base.isEmpty ? "export" : base)_clean.csv").path
        validate()
    }

    public var destinationURL: URL { URL(fileURLWithPath: destinationPath) }

    // MARK: - Format (addendum P5-J7/JE3)

    /// Default destination for a format: `<base>_clean.<ext>` in the same
    /// folder as the initial default (documents directory).
    public func defaultDestinationPath(_ target: ExportFormat) -> String {
        let base = (context.name as NSString).deletingPathExtension
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
        let extension_ = target == .json ? "json" : "csv"
        return folder.appendingPathComponent("\(base.isEmpty ? "export" : base)_clean.\(extension_)").path
    }

    /// True while the destination is still one of the untouched format
    /// defaults; only then may a format switch change the extension (JE3:
    /// a path the user typed is never rewritten silently).
    public var destinationIsUntouchedDefault: Bool {
        destinationPath == defaultDestinationPath(.csv) || destinationPath == defaultDestinationPath(.json)
    }

    public func setFormat(_ newFormat: ExportFormat) {
        guard newFormat != format else { return }
        format = newFormat
        if destinationIsUntouchedDefault {
            destinationPath = defaultDestinationPath(newFormat)
        }
        artifact = nil
        errorMessage = nil
        awaitingOverwrite = false
        validate()
        if newFormat == .json {
            AccessibilityAnnouncer.announce(JSONCopy.announceJSONFormatSelected)
        } else {
            AccessibilityAnnouncer.announce(JSONCopy.announceCSVFormatSelected)
        }
    }

    // MARK: - Effective values (inheritance shown, never claimed as fixed)

    public var config: CSVImportConfig { context.config ?? CSVImportConfig() }

    public var effectiveEncoding: EncodingChoice {
        encodingOverride ?? EncodingChoice.matching(config.encoding)
    }

    public var effectiveQuote: Character { config.quoteCharacter }

    public var effectiveDateLabel: String {
        if let format = config.dateFormats.first { return format }
        return "ISO8601 (no import date format)"
    }

    public var nullAutomaticLabel: String {
        if config.emptyStringPolicy == .missing {
            return "Automatic — null is written as an empty unquoted field"
        }
        if let token = config.missingValueTokens.first(where: { !$0.isEmpty }) {
            return "Automatic — recorded null token “\(token)”"
        }
        return "Automatic — recorded null policy"
    }

    public var nullOptions: [(value: String, label: String)] {
        var options: [(String, String)] = [("", nullAutomaticLabel)]
        for token in config.missingValueTokens where !token.isEmpty {
            options.append((token, token))
        }
        return options
    }

    public var effectiveNullLabel: String {
        nullRepresentation.isEmpty ? nullAutomaticLabel : "“\(nullRepresentation)” (recorded token)"
    }

    public var sourcePathDisplay: String {
        if let url = context.sourceURL { return Formatters.displayPath(url.path) }
        if !context.originSourceNames.isEmpty {
            return "Pipeline result from " + context.originSourceNames.joined(separator: ", ")
        }
        if context.protectedSourceURLs.count == 1, let url = context.protectedSourceURLs.first {
            return Formatters.displayPath(url.path)
        }
        if context.protectedSourceURLs.count > 1 {
            return "\(context.protectedSourceURLs.count) source files (protected)"
        }
        return "Unknown source (recorded at import)"
    }

    public var destinationMatchesSource: Bool {
        var protected = context.protectedSourceURLs
        if let source = context.sourceURL { protected.append(source) }
        return SourcePathSafety.isProtected(destinationURL, by: protected)
    }

    /// A folder is not a file: treating it as an "existing file" would lead to
    /// `replaceItemAt` deleting the folder (gate round 2 B-01). Never export to
    /// a directory.
    public var destinationIsDirectory: Bool {
        var isDirectory: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: destinationPath, isDirectory: &isDirectory)
        return exists && isDirectory.boolValue
    }

    public var existingFileInfo: (size: Int, modified: Date?)? {
        guard !destinationIsDirectory else { return nil }
        let manager = FileManager.default
        guard manager.fileExists(atPath: destinationPath) else { return nil }
        guard let attributes = try? manager.attributesOfItem(atPath: destinationPath) else { return nil }
        return ((attributes[.size] as? NSNumber)?.intValue ?? 0, attributes[.modificationDate] as? Date)
    }

    public var settings: CSVExportSettings {
        CSVExportSettings(
            delimiter: delimiter,
            includeHeader: includeHeader,
            encoding: encodingOverride?.encoding,
            quoteCharacter: nil,
            nullRepresentation: nullRepresentation,
            overwritePolicy: .failIfExists,
            dateFormats: [],
            localeIdentifier: nil,
            decimalSeparator: decimalSeparator,
            thousandsSeparator: thousandsSeparator
        )
    }

    /// JSON export has no options (DEC-BRIEF-22): UTF-8, ISO-8601 dates,
    /// native kinds; only the shared overwrite policy applies.
    public var jsonSettings: JSONExportSettings {
        JSONExportSettings(overwritePolicy: .failIfExists)
    }

    public var warningLine: String? {
        DiagnosticsSummary(diagnostics: context.diagnostics, report: context.report).exportWarningLine
    }

    public var qualityNote: String? {
        guard let profile = context.selectedProfile,
              let basis = context.profileBasis,
              profile.missingPercent > 0 else { return nil }
        let percent = Formatters.percentValue(profile.missingPercent)
        let basisText = basis.isSampled
            ? "quick profile, sampled \(Formatters.basisCounts(basis.rowsScanned, basis.rowsTotal))"
            : "exact profile, \(Formatters.count(basis.rowsScanned)) rows"
        return "\(percent) of \(profile.columnName) is null (\(basisText) — not a diagnostic)."
    }

    public var destinationFileName: String { Formatters.fileName(destinationPath) }

    /// The dataset itself is a partial preview import: exporting is allowed but
    /// must never look like a complete dataset (contract gate M-05 / flow.md).
    public var isPartial: Bool { context.isPartial }

    public var partialWarning: String? {
        guard isPartial else { return nil }
        return "Partial dataset: \(Formatters.count(context.rowCount)) loaded / \(Formatters.count(context.rowsRead)) read. Only imported rows are exported."
    }

    public var canExport: Bool {
        !isExporting && !destinationMatchesSource && !destinationIsDirectory
            && validationMessage == nil && !destinationPath.isEmpty
    }

    // MARK: - Validation

    public func validate() {
        if destinationMatchesSource {
            sourceBlocked = true
            validationMessage = "You can’t overwrite the original source file."
            return
        }
        sourceBlocked = false
        if destinationPath.isEmpty {
            validationMessage = "Choose a destination file."
            return
        }
        if destinationIsDirectory {
            validationMessage = "Destination is a folder — choose a file name, not a folder."
            return
        }
        // JSON has no delimiter/quote/decimal options (P5-J7): the CSV
        // collision rules do not apply, so they are not evaluated.
        guard format == .csv else {
            validationMessage = nil
            return
        }
        validationMessage = ConfigValidation.validateExport(
            delimiter: delimiter,
            quote: effectiveQuote,
            decimal: decimalSeparator,
            thousands: thousandsSeparator
        )
    }

    public func setDestination(_ url: URL) {
        destinationPath = url.path
        artifact = nil
        errorMessage = nil
        awaitingOverwrite = false
        validate()
    }

    // MARK: - Run

    public func export(overwrite: Bool = false) async {
        validate()
        guard validationMessage == nil else { return }
        if destinationMatchesSource { sourceBlocked = true; return }
        guard !destinationIsDirectory else { return }
        isExporting = true
        errorMessage = nil
        defer { isExporting = false }

        var effective = settings
        effective.overwritePolicy = overwrite ? .overwrite : .failIfExists
        do {
            let artifact: ExportArtifact
            switch format {
            case .csv:
                artifact = try await engine.exportCSV(
                    handle: context.handle,
                    to: destinationURL,
                    settings: effective
                )
            case .json:
                var jsonSettings = jsonSettings
                jsonSettings.overwritePolicy = overwrite ? .overwrite : .failIfExists
                artifact = try await engine.exportJSON(
                    handle: context.handle,
                    to: destinationURL,
                    settings: jsonSettings
                )
            }
            self.artifact = artifact
            awaitingOverwrite = false
            AccessibilityAnnouncer.announce("Export complete. \(Formatters.count(artifact.rowCount)) rows written.")
        } catch let error as EngineError {
            switch error {
            case .exportDestinationExists:
                awaitingOverwrite = true
            case .exportWouldOverwriteSource:
                sourceBlocked = true
                validationMessage = "You can’t overwrite the original source file."
            case .datasetEvicted, .datasetNotFound:
                errorMessage = StatusMessage(
                    kind: .error,
                    title: "This dataset is not in memory",
                    detail: "Reload it from its source before exporting."
                )
            case .invalidOperation(let message):
                if format == .json, message.contains("non-finite decimal") {
                    // JE-08: non-finite decimals stop the export with the
                    // FROZEN error copy; no file is written.
                    errorMessage = StatusMessage(
                        kind: .error,
                        title: JSONCopy.exportNonFiniteTitle,
                        detail: JSONCopy.exportNonFiniteDetail
                    )
                } else {
                    validationMessage = message
                }
            default:
                errorMessage = StatusMessage(kind: .error, title: "Export failed", detail: ErrorCopy.engineError(error).detail)
            }
        } catch {
            errorMessage = StatusMessage(
                kind: .error,
                title: "Could not write the export file",
                detail: "\(error.localizedDescription) No artifact was created; the source is unchanged."
            )
        }
    }

    public func confirmReplace() async {
        await export(overwrite: true)
    }

    public func dismissOverwrite() {
        awaitingOverwrite = false
    }

    public func resetForAnotherExport() {
        artifact = nil
        awaitingOverwrite = false
        errorMessage = nil
        let base = (context.name as NSString).deletingPathExtension
        let folder = destinationURL.deletingLastPathComponent()
        let extension_ = format == .json ? "json" : "csv"
        var index = 2
        var candidate = folder.appendingPathComponent("\(base)_clean_\(index).\(extension_)")
        while FileManager.default.fileExists(atPath: candidate.path) && index < 99 {
            index += 1
            candidate = folder.appendingPathComponent("\(base)_clean_\(index).\(extension_)")
        }
        destinationPath = candidate.path
        validate()
    }

    public func revealInFinder() {
        guard let artifact else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: artifact.destination)])
    }

    public func dismissError() {
        errorMessage = nil
    }

    /// Evidence-only (JE-08): render the non-finite JSON export error state.
    /// The state is unreachable through import — the engine rejects non-finite
    /// values at conversion (`ColumnConverter` requires `isFinite`) — so the
    /// FROZEN banner copy is injected for visual evidence only, never in the
    /// app flow.
    public func presentNonFiniteErrorForEvidence() {
        errorMessage = StatusMessage(
            kind: .error,
            title: JSONCopy.exportNonFiniteTitle,
            detail: JSONCopy.exportNonFiniteDetail
        )
    }

    private func canonical(_ url: URL) -> String {
        url.resolvingSymlinksInPath().standardizedFileURL.path
    }
}
