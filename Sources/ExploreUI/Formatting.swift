// DataPrep Studio — Explore (P2): formatting, validation and presentation copy.
//
// Single source for numbers/paths/basis labels and for the field validation
// that mirrors the engine contract. Views never format ad-hoc.

import Foundation
import SwiftUI
import Domain
import DataEngine

// MARK: - Numbers, bytes, dates

public enum Formatters {

    private static let decimal: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "en_US")
        formatter.groupingSeparator = ","
        formatter.usesGroupingSeparator = true
        formatter.maximumFractionDigits = 0
        return formatter
    }()

    /// Integer count with grouping (`248,310`).
    public static func count(_ value: Int) -> String {
        decimal.string(from: NSNumber(value: value)) ?? String(value)
    }

    /// `1,234 / 5,678` basis string.
    public static func basisCounts(_ scanned: Int, _ total: Int) -> String {
        "\(count(scanned)) / \(count(total))"
    }

    public static func percent(_ fraction: Double, decimals: Int = 1) -> String {
        String(format: "%.\(decimals)f%%", fraction * 100)
    }

    public static func percentValue(_ fraction: Double, decimals: Int = 1) -> String {
        String(format: "%.\(decimals)f%%", fraction * 100)
    }

    /// File size with one decimal (`41.2 MB`). Human-readable, not an estimate.
    public static func bytes(_ value: Int) -> String {
        if value <= 0 { return "0 bytes" }
        if value < 1_000 { return "\(value) bytes" }
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useBytes, .useKB, .useMB, .useGB]
        formatter.includesUnit = true
        formatter.isAdaptive = false
        return formatter.string(fromByteCount: Int64(max(0, value)))
    }

    /// Memory estimate (`89.0 MB`); zero renders as `0 MB`, never "Zero KB".
    public static func memory(_ value: Int) -> String { value <= 0 ? "0 MB" : bytes(value) }

    public static func decimalNumber(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "en_US")
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    private static let isoDay: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static let isoDayTime: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter
    }()

    public static func day(_ date: Date) -> String { isoDay.string(from: date) }
    public static func dayTime(_ date: Date) -> String { isoDayTime.string(from: date) }

    public static func relativeModified(_ date: Date?) -> String {
        guard let date else { return "modified unknown" }
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "HH:mm"
            return "modified today \(formatter.string(from: date))"
        }
        return "modified \(isoDayTime.string(from: date))"
    }

    /// `~/Documents/file.csv` for display; never used for I/O comparisons.
    public static func displayPath(_ path: String) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        guard !home.isEmpty, path.hasPrefix(home) else { return path }
        return "~" + path.dropFirst(home.count)
    }

    public static func fileName(_ path: String) -> String {
        URL(fileURLWithPath: path).lastPathComponent
    }

    private static let iso8601 = ISO8601DateFormatter()

    /// Display-only normalisation of typed cells: the engine renders dates with
    /// a full ISO timestamp, while Explore shows a date column as `yyyy-MM-dd`
    /// (and datetime with minutes). Never applied to string columns.
    public static func cellText(_ text: String, type: ColumnType) -> String {
        switch type {
        case .date, .datetime:
            guard let date = iso8601.date(from: text) else { return text }
            return type == .date ? day(date) : dayTime(date)
        default:
            return text
        }
    }

    /// `Rows 1–100 of 178,942` (en dash as in the FROZEN copy deck).
    public static func rowRange(offset: Int, shown: Int, total: Int) -> String {
        guard shown > 0, total > 0 else { return "Rows 0 of \(count(total))" }
        let first = offset + 1
        let last = min(offset + shown, total)
        return "Rows \(count(first))–\(count(last)) of \(count(total))"
    }
}

// MARK: - Column types & import/export settings presentation

public extension ColumnType {
    var displayName: String {
        switch self {
        case .string: return "string"
        case .integer: return "integer"
        case .decimal: return "decimal"
        case .boolean: return "boolean"
        case .date: return "date"
        case .datetime: return "datetime"
        }
    }

    /// Numeric + date types are right aligned and rendered in `type/mono`.
    var prefersMonospacedDigits: Bool {
        switch self {
        case .integer, .decimal, .boolean, .date, .datetime: return true
        case .string: return false
        }
    }

    var isNumeric: Bool {
        switch self {
        case .integer, .decimal: return true
        default: return false
        }
    }
}

public enum EncodingChoice: String, CaseIterable, Identifiable {
    case utf8 = "UTF-8"
    case utf16 = "UTF-16"
    case latin1 = "ISO Latin-1"
    case windows1252 = "Windows-1252"
    case ascii = "ASCII"

    public var id: String { rawValue }

    public var encoding: String.Encoding {
        switch self {
        case .utf8: return .utf8
        case .utf16: return .utf16
        case .latin1: return .isoLatin1
        case .windows1252: return .windowsCP1252
        case .ascii: return .ascii
        }
    }

    public static func matching(_ encoding: String.Encoding) -> EncodingChoice {
        EncodingChoice.allCases.first(where: { $0.encoding == encoding }) ?? .utf8
    }
}

public enum DelimiterChoice: String, CaseIterable, Identifiable {
    case comma = "Comma"
    case semicolon = "Semicolon"
    case tab = "Tab"
    case pipe = "Pipe"
    case other = "Other"

    public var id: String { rawValue }

    public var character: String {
        switch self {
        case .comma: return ","
        case .semicolon: return ";"
        case .tab: return "\t"
        case .pipe: return "|"
        case .other: return " "
        }
    }

    public var shortLabel: String {
        switch self {
        case .comma: return ","
        case .semicolon: return ";"
        case .tab: return "Tab"
        case .pipe: return "|"
        case .other: return "Other"
        }
    }

    public static func matching(_ delimiter: String) -> DelimiterChoice {
        switch delimiter {
        case ",": return .comma
        case ";": return .semicolon
        case "\t": return .tab
        case "|": return .pipe
        default: return .other
        }
    }
}

public enum EscapeChoice: String, CaseIterable, Identifiable {
    case doubled = "Doubled quote (\"\")"
    case backslash = "Backslash (\\)"
    case none = "None"

    public var id: String { rawValue }

    public var character: Character? {
        switch self {
        case .doubled: return nil
        case .backslash: return "\\"
        case .none: return nil
        }
    }

    public static func matching(_ escape: Character?) -> EscapeChoice {
        if escape == "\\" { return .backslash }
        return .doubled
    }
}

public enum DateFormatChoice: String, CaseIterable, Identifiable {
    case iso = "yyyy-MM-dd"
    case us = "MM/dd/yyyy"
    case dotted = "dd.MM.yyyy"
    case dateTime = "yyyy-MM-dd HH:mm:ss"
    case none = "None (keep as string)"

    public var id: String { rawValue }

    public var format: String? {
        self == .none ? nil : rawValue
    }
}

/// Presentation of a recorded import config (read-only summary rows).
public struct ImportConfigSummary {
    public let config: CSVImportConfig

    public init(_ config: CSVImportConfig) {
        self.config = config
    }

    public var delimiterLabel: String {
        config.delimiter == "\t" ? "Tab" : config.delimiter
    }

    public var encodingLabel: String { EncodingChoice.matching(config.encoding).rawValue }

    public var quoteLabel: String { String(config.quoteCharacter) }

    public var escapeLabel: String {
        config.escapeCharacter.map { String($0) } ?? "doubled"
    }

    public var quoteEscapeLabel: String {
        "\(quoteLabel) / \(config.escapeCharacter == nil ? "doubled" : escapeLabel)"
    }

    public var decimalThousandsLabel: String {
        let thousands = config.thousandsSeparator.map(String.init) ?? "—"
        return "\(config.decimalSeparator) / \(thousands)"
    }

    public var dateLabel: String {
        config.dateFormats.first ?? "no date inference"
    }

    public var localeLabel: String {
        config.localeIdentifier ?? "en_US_POSIX"
    }

    public var emptyFieldLabel: String {
        config.emptyStringPolicy == .missing ? "null" : "empty string"
    }

    public var malformedLabel: String {
        config.malformedRowPolicy.rawValue
    }

    public var nullTokensLabel: String {
        config.missingValueTokens.isEmpty ? "none" : config.missingValueTokens.joined(separator: "  ")
    }

    public var headerLabel: String { config.hasHeader ? "yes" : "no" }
}

// MARK: - Field validation (mirrors engine contract, for inline feedback)

public enum ImportField: String, Hashable {
    case file, delimiter, encoding, quote, escape, decimal, thousands, dates, nullTokens, previewScope
}

public struct FieldIssue: Equatable, Identifiable {
    public let field: ImportField
    public let message: String
    public var id: ImportField { field }

    public init(field: ImportField, message: String) {
        self.field = field
        self.message = message
    }
}

public enum ConfigValidation {

    /// Mirrors `CSVImportConfig` validation in the engine so the sheet can show
    /// the error before running an import. The engine still validates.
    public static func validate(_ config: CSVImportConfig) -> [FieldIssue] {
        var issues: [FieldIssue] = []
        if config.delimiter.count != 1 {
            issues.append(FieldIssue(field: .delimiter, message: "Delimiter must be exactly one character."))
        }
        if config.delimiter.contains(where: { $0.isNewline }) {
            issues.append(FieldIssue(field: .delimiter, message: "Delimiter cannot be a newline."))
        }
        if config.quoteCharacter.isNewline {
            issues.append(FieldIssue(field: .quote, message: "Quote character cannot be a newline."))
        }
        if let delimiter = config.delimiter.first, config.decimalSeparator == delimiter {
            issues.append(FieldIssue(field: .decimal, message: "Decimal separator must differ from the delimiter."))
        }
        if config.decimalSeparator.isNewline {
            issues.append(FieldIssue(field: .decimal, message: "Decimal separator cannot be a newline."))
        }
        if let thousands = config.thousandsSeparator {
            if thousands == config.decimalSeparator {
                issues.append(FieldIssue(field: .thousands, message: "Thousands separator must differ from decimal separator."))
            }
            if let delimiter = config.delimiter.first, thousands == delimiter {
                issues.append(FieldIssue(field: .thousands, message: "Thousands separator must differ from the delimiter."))
            }
            if thousands.isNewline {
                issues.append(FieldIssue(field: .thousands, message: "Thousands separator cannot be a newline."))
            }
        }
        if let escape = config.escapeCharacter {
            if escape.isNewline {
                issues.append(FieldIssue(field: .escape, message: "Escape character cannot be a newline."))
            }
            if let delimiter = config.delimiter.first, escape == delimiter {
                issues.append(FieldIssue(field: .escape, message: "Escape character must differ from the delimiter."))
            }
        }
        if let limit = config.previewRowLimit, limit <= 0 {
            issues.append(FieldIssue(field: .previewScope, message: "Preview row limit must be positive."))
        }
        for format in config.dateFormats where format.isEmpty {
            issues.append(FieldIssue(field: .dates, message: "Date formats cannot be empty."))
        }
        if config.dateFormats.isEmpty == false {
            for format in config.dateFormats where !format.contains("y") && !format.contains("M") && !format.contains("d") {
                issues.append(FieldIssue(field: .dates, message: "Date format '\(format)' has no date fields."))
            }
        }
        return issues
    }

    /// Export-side validity for the numeric separators (engine validates too).
    public static func validateExport(
        delimiter: String,
        quote: Character,
        decimal: Character,
        thousands: Character?
    ) -> String? {
        if delimiter.count != 1 { return "Delimiter must be exactly one character." }
        guard let delimiterChar = delimiter.first else { return "Delimiter is required." }
        if delimiterChar.isNewline { return "Delimiter cannot be a newline." }
        if quote.isNewline { return "Quote character cannot be a newline." }
        if quote == delimiterChar { return "Quote character must differ from the delimiter." }
        if decimal.isNewline { return "Decimal separator cannot be a newline." }
        if decimal == delimiterChar { return "Decimal separator must differ from the delimiter." }
        if decimal == quote { return "Decimal separator must differ from the quote character." }
        if let thousands {
            if thousands == decimal { return "Thousands separator must differ from decimal separator." }
            if thousands == delimiterChar { return "Thousands separator must differ from the delimiter." }
            if thousands == quote { return "Thousands separator must differ from the quote character." }
            if thousands.isNewline { return "Thousands separator cannot be a newline." }
        }
        return nil
    }
}

// MARK: - Error presentation

public struct ErrorPresentation: Equatable {
    public let title: String
    public let detail: String
    public let field: ImportField?

    public init(title: String, detail: String, field: ImportField? = nil) {
        self.title = title
        self.detail = detail
        self.field = field
    }
}

public enum ErrorCopy {
    public static func importError(_ error: Error) -> ErrorPresentation {
        if let error = error as? ImportError {
            switch error {
            case .fileNotFound(let path):
                return ErrorPresentation(title: "File not found", detail: path, field: .file)
            case .fileNotReadable(let path):
                return ErrorPresentation(title: "File can’t be read", detail: "Check permissions for \(path).", field: .file)
            case .emptyFile:
                return ErrorPresentation(title: "This file is empty", detail: "It has no header or data rows.", field: .file)
            case .unsupportedEncoding(let encoding):
                return ErrorPresentation(title: "This file can’t be decoded", detail: "Try a different encoding than \(encoding).", field: .encoding)
            case .invalidConfiguration(let message):
                return ErrorPresentation(title: "Invalid import configuration", detail: message, field: .delimiter)
            case let .malformedRow(line, expected, actual):
                return ErrorPresentation(
                    title: "Import stopped at line \(Formatters.count(line))",
                    detail: "Expected \(expected) columns, found \(actual).",
                    field: nil
                )
            case .unterminatedQuote(let line):
                return ErrorPresentation(title: "Unterminated quote at line \(Formatters.count(line))", detail: "Fix the quote or change the quote character.", field: .quote)
            case let .conversionRejected(column, failed, examples):
                let sample = examples.joined(separator: ", ")
                return ErrorPresentation(
                    title: "\(Formatters.count(failed)) values in \(column) could not be converted",
                    detail: "Examples: \(sample).",
                    field: nil
                )
            case .noValidRows(let skipped, let quarantined):
                return ErrorPresentation(
                    title: "No usable rows",
                    detail: "\(Formatters.count(skipped)) skipped, \(Formatters.count(quarantined)) quarantined.",
                    field: nil
                )
            case .invalidJSON(let reason):
                return ErrorPresentation(
                    title: "This file isn’t valid JSON",
                    detail: reason,
                    field: .file
                )
            case .jsonTopLevelNotArray:
                return ErrorPresentation(
                    title: "JSON must be an array of objects",
                    detail: "A top-level object and JSON Lines are not supported.",
                    field: .file
                )
            case .jsonRowNotObject(let index):
                return ErrorPresentation(
                    title: "Unexpected value at array item \(Formatters.count(index))",
                    detail: "Every array item must be a JSON object.",
                    field: .file
                )
            }
        }
        if let error = error as? EngineError {
            return engineError(error)
        }
        if error is CancellationError {
            return ErrorPresentation(title: "Cancelled", detail: "No result was saved.")
        }
        return ErrorPresentation(title: "Import failed", detail: error.localizedDescription)
    }

    public static func engineError(_ error: EngineError) -> ErrorPresentation {
        switch error {
        case .datasetNotFound:
            return ErrorPresentation(title: "Dataset is no longer available", detail: "Import the file again to continue.")
        case .columnNotFound(let name):
            return ErrorPresentation(title: "Column not found", detail: name)
        case .invalidOperation(let message):
            return ErrorPresentation(title: "Operation rejected", detail: message)
        case .datasetEvicted:
            return ErrorPresentation(title: "Dataset was evicted", detail: "Reload it from the source file to continue.")
        case .datasetPinned:
            return ErrorPresentation(title: "Dataset is pinned", detail: "Pinned datasets are in use and can’t be evicted.")
        case .datasetNotRecomputable:
            return ErrorPresentation(title: "Dataset has no source file", detail: "It can’t be reloaded.")
        case .exportDestinationExists(let path):
            return ErrorPresentation(title: "Destination already exists", detail: Formatters.displayPath(path))
        case .exportWouldOverwriteSource(let path):
            return ErrorPresentation(title: "You can’t overwrite the original source file", detail: Formatters.displayPath(path))
        case .sourceChangedOnReload(let path):
            return ErrorPresentation(title: "Source file changed since import; reload was rejected", detail: Formatters.displayPath(path))
        case .sourceMissingOnReload(let path):
            return ErrorPresentation(title: "Source file is missing", detail: Formatters.displayPath(path))
        }
    }
}

// MARK: - Profile presentation (sampled never looks exact)

public struct ProfilePresentation {
    public let result: ProfileResult

    public init(_ result: ProfileResult) {
        self.result = result
    }

    public var basis: ProfileBasis { result.basis }

    /// `sampled 10,000 / 248,310` or `exact 248,310 / 248,310`.
    public var basisCounts: String {
        Formatters.basisCounts(result.basis.rowsScanned, result.basis.rowsTotal)
    }

    public var isSampled: Bool { result.basis.isSampled || result.profiles.contains { $0.statLabel.isSampled } }

    public var chipText: String {
        isSampled ? "sampled \(basisCounts)" : "exact \(basisCounts)"
    }

    public var headerTitle: String {
        if result.basis.mode == .quick && isSampled {
            return "Quick profile — sampled \(basisCounts) rows"
        }
        return isSampled
            ? "Profile — sampled \(basisCounts) rows"
            : "Full profile — exact \(basisCounts) rows"
    }

    public var quickHint: String {
        "Quick profile samples the full dataset; grid filters do not change profile values. Run full for exact statistics."
    }

    public var cacheNote: String {
        "cached · generation \(result.generation)"
    }

    public func statisticPrefix(_ statistic: ProfileStatistic) -> String {
        statistic.isExact ? "" : "~ "
    }

    public func statisticText(_ statistic: ProfileStatistic, type: ColumnType) -> String {
        guard let value = statistic.value else { return "—" }
        let prefix = statistic.isExact ? "" : "~ "
        switch value {
        case .integer(let int):
            return prefix + Formatters.count(int)
        case .decimal(let double):
            return prefix + Formatters.decimalNumber(double)
        case .date(let date):
            return prefix + Formatters.day(date)
        }
    }

    /// Missing count/percent always carries its basis (sample counts are not
    /// population totals — state-inventory §5.2).
    public func missingText(_ profile: ColumnProfile) -> String {
        let label = profile.statLabel
        let percent = Formatters.percentValue(profile.missingPercent)
        let text = "\(Formatters.count(profile.missingCount)) (\(percent))"
        if label.isSampled {
            return "\(text) of sample"
        }
        return text
    }

    public func distinctText(_ profile: ColumnProfile) -> String {
        let text = Formatters.count(profile.distinctCount)
        return profile.statLabel.isSampled ? "\(text) · sample" : text
    }

    /// Top values are only rendered when the engine produced them; a numeric
    /// column with high cardinality has `nil` (no fake histogram).
    public func topValues(_ profile: ColumnProfile) -> [(value: String, count: Int, fraction: Double)]? {
        guard let distribution = profile.topDistribution, !distribution.isEmpty else { return nil }
        let maximum = distribution.values.max() ?? 1
        return distribution
            .sorted { lhs, rhs in
                if lhs.value == rhs.value { return lhs.key < rhs.key }
                return lhs.value > rhs.value
            }
            .prefix(5)
            .map { pair in
                let fraction = Double(pair.value) / Double(maximum)
                return (pair.key, pair.value, fraction)
            }
    }
}

// MARK: - Diagnostics aggregation (codes, not item count)

public struct DiagnosticsSummary {
    public let diagnostics: [RuntimeDiagnostic]
    public let report: ImportReport?

    public init(diagnostics: [RuntimeDiagnostic], report: ImportReport?) {
        self.diagnostics = diagnostics
        self.report = report
    }

    /// Badge counts distinct diagnostic **codes** (prototype-hooks §6).
    public var codeCount: Int {
        Set(diagnostics.map(\.code)).count
    }

    public var warningCodeCount: Int {
        Set(diagnostics.filter { $0.severity == .warning }.map(\.code)).count
    }

    public var errorCodeCount: Int {
        Set(diagnostics.filter { $0.severity == .error }.map(\.code)).count
    }

    public var badgeText: String {
        guard codeCount > 0 else { return "0" }
        return "⚠ \(codeCount) \(codeCount == 1 ? "category" : "categories")"
    }

    public var summaryLine: String {
        guard codeCount > 0 else { return "No issues found" }
        let issues = report?.issues.count ?? 0
        let truncated = report?.issuesTruncated == true
        let retained = truncated ? "report retains up to 1,000" : "report retains all"
        return "\(Formatters.count(issues))\(truncated ? "+" : "") issues across \(codeCount) \(codeCount == 1 ? "code" : "codes"); runtime keeps the first \(diagnostics.count), \(retained)."
    }

    public struct Category: Identifiable, Equatable {
        public let code: String
        public let severity: DiagnosticSeverity
        public let message: String
        public let column: String?
        public let itemCount: Int
        public var id: String { code }
    }

    /// Grouped by code, preserving first-seen order. Counts come from the import
    /// report where the engine exposes exact counts (rows skipped/conversion
    /// failures); otherwise the retained issue count is shown.
    public var categories: [Category] {
        var order: [String] = []
        var grouped: [String: [RuntimeDiagnostic]] = [:]
        for diagnostic in diagnostics {
            if grouped[diagnostic.code] == nil { order.append(diagnostic.code) }
            grouped[diagnostic.code, default: []].append(diagnostic)
        }
        return order.compactMap { code in
            guard let items = grouped[code], let first = items.first else { return nil }
            let count = itemCount(for: code) ?? items.count
            return Category(
                code: code,
                severity: first.severity,
                message: first.message,
                column: first.column,
                itemCount: count
            )
        }
    }

    private func itemCount(for code: String) -> Int? {
        guard let report else { return nil }
        switch code {
        case ImportIssue.Kind.malformedRow.rawValue:
            return report.rowsSkipped + report.rowsQuarantined
        case ImportIssue.Kind.conversionFailed.rawValue:
            let failed = report.conversions.reduce(0) { $0 + $1.failed }
            return failed > 0 ? failed : nil
        default:
            let matching = report.issues.filter { $0.kind.rawValue == code }.count
            return matching > 0 ? matching : nil
        }
    }

    /// Export warning strip: categories with their exact-ish counts, only when
    /// there is something to warn about.
    public var exportWarningLine: String? {
        guard !categories.isEmpty else { return nil }
        let parts = categories.map { category -> String in
            let base = "\(category.code) \(Formatters.count(category.itemCount))"
            return category.code == ImportIssue.Kind.malformedRow.rawValue ? "\(base) rows skipped" : base
        }
        let categoriesText = "\(categories.count) unresolved warning \(categories.count == 1 ? "category" : "categories")"
        return "\(categoriesText): \(parts.joined(separator: " · "))."
    }
}

// MARK: - Accessibility copy (prototype-hooks §9)

public enum A11y {
    public static func sourceLabel(name: String, rows: Int, columns: Int, pinned: Bool, partial: Bool, evicted: Bool) -> String {
        var parts = ["\(name), \(Formatters.count(rows)) rows, \(columns) columns"]
        if pinned { parts.append("pinned") }
        if partial { parts.append("preview, partially loaded") }
        if evicted { parts.append("evicted, metadata only") }
        return parts.joined(separator: ", ")
    }

    public static func gridLabel(name: String, offset: Int, shown: Int, total: Int) -> String {
        guard shown > 0 else { return "Preview grid, no rows" }
        let first = offset + 1
        let last = min(offset + shown, total)
        return "Preview grid, \(name), rows \(Formatters.count(first)) to \(Formatters.count(last)) of \(Formatters.count(total))"
    }

    public static func cellValueLabel(_ cell: PreviewCell, column: String, type: ColumnType) -> String {
        switch cell {
        case .value(let text):
            return "\(text), \(type.displayName)"
        case .emptyString:
            return "empty string"
        case .null:
            return "null"
        case .invalid(let original):
            return "invalid, original \(original.isEmpty ? "<invalid>" : original)"
        }
    }

    public static func cellLabel(rowID: Int, column: String, cell: PreviewCell, type: ColumnType) -> String {
        "Row \(Formatters.count(rowID + 1)), \(column), \(cellValueLabel(cell, column: column, type: type))"
    }

    public static func exportPrimaryLabel(rows: Int, columns: Int) -> String {
        exportPrimaryLabel(format: .csv, rows: rows, columns: columns)
    }

    public static func exportPrimaryLabel(format: ExportFormat, rows: Int, columns: Int) -> String {
        "Export \(format == .json ? "JSON" : "CSV"), \(Formatters.count(rows)) rows, \(columns) columns"
    }

    public static func profileBasisLabel(basis: ProfileBasis) -> String {
        let mode = basis.mode == .quick ? "Quick profile" : "Full profile"
        let kind = basis.isSampled ? "sampled" : "exact"
        return "\(mode), \(kind), \(Formatters.count(basis.rowsScanned)) of \(Formatters.count(basis.rowsTotal)) rows"
    }

    public static func progressLabel(_ progress: ProfileProgress) -> String {
        let percent = Int((progress.fraction * 100).rounded())
        return "\(progress.completedColumns) of \(progress.totalColumns) columns, \(percent) percent"
    }
}

/// Copy deck for the JSON import/export chrome (TASK-P5-008-UI).
///
/// Every string is verbatim from the FROZEN addendum `docs/design/p5/addendum-json/
/// json-copy.md`; paraphrasing requires an owner review (FROZEN caveat). Engine
/// behaviour behind each string is documented in `docs/phase-5/p5-008-json.md`.
public enum JSONCopy {
    // MARK: Import sheet — JSON variant

    public static let importTitle = "Import JSON"
    public static let importFileChip = "JSON"
    public static let importSubtitleEmpty =
        "Choose a JSON file, confirm how it is decoded, then preview before loading the full dataset."
    public static let structureChip = "fixed by format"
    public static let structureTopLevel = "Top level: array of objects"
    public static let structureTopLevelHint = "A top-level object and JSON Lines are not supported."
    public static let structureNested =
        "Nested objects and arrays are kept as compact JSON text in a string column."
    public static let structureNestedHint =
        "Each column that contains nested values is counted once in the report."
    public static let structureKeyOrderBanner =
        "Key order follows the file. Duplicate keys keep the last value."
    public static let decodingChip = "shared"
    public static let encodingHint =
        "JSON files are commonly UTF-8. The recorded encoding is replayed on reload."
    public static let datesHint =
        "Dates are inferred only when every value in a column parses — ISO-8601, or a declared format. Numeric-looking strings such as 00123 stay text."
    public static let nullInfoBanner =
        "Null tokens and the empty-string policy do not apply to JSON. Only JSON null — or a missing key — is null; \"\" stays an empty string, and the text NA stays NA."
    public static let malformedJSONHint = "Applies to array items that are not objects."
    public static let emptySampleGuidance =
        "Set decoding and malformed policy, then preview. A preview builds a temporary dataset; nothing is added to the project until you load one."

    // Column types notes (per column; `→ text` says what happens to the values).
    // DEC-BRIEF-25 (ratified 2026-12-05, Opsi A): the out-of-range count comes
    // from the engine (`ImportIssue.affectedValues`, loaded rows); the no-number
    // strings remain the fallback when a count is unavailable.
    public static let nestedNote = "nested → JSON text"
    public static func outOfRangeNote(values: Int) -> String {
        "\(Formatters.count(values)) beyond 64-bit → text"
    }
    public static let outOfRangeNoteFallback = "beyond 64-bit → text"
    public static let mixedNote = "mixed kinds → text"
    public static let isoNote = "ISO-8601"
    public static let cleanNote = "—"

    // Report chips (counted from the real ImportReport; DEC-BRIEF-24).
    public static func nestedChip(columns: Int) -> String {
        columns == 1 ? "1 column with nested values" : "\(Formatters.count(columns)) columns with nested values"
    }
    public static func outOfRangeChip(values: Int) -> String {
        values == 1 ? "1 value beyond 64-bit kept as text" : "\(Formatters.count(values)) values beyond 64-bit kept as text"
    }
    public static let outOfRangeChipFallback = "values beyond 64-bit kept as text"
    public static func mixedChip(columns: Int) -> String {
        columns == 1 ? "1 column with mixed value kinds" : "\(Formatters.count(columns)) columns with mixed value kinds"
    }

    // MARK: Export sheet — JSON variant

    public static let exportFormatJSON = "JSON"
    public static let exportFormatCSV = "CSV"
    public static let exportFormatHintJSON =
        "JSON has no delimiter, quote, or header options. The file is written as UTF-8."
    public static let exportValuesChip = "fixed semantics"
    public static let exportValuesLine =
        "The file is a top-level array of objects, in dataset column order."
    public static let exportValuesSemantics =
        "Null → JSON null · \"\" → \"\" (quoted) · true/false → native · numbers → native · dates → ISO-8601"
    public static let exportValuesHint =
        "Cells that are null are written as JSON null. An empty string stays \"\". Values that cannot be JSON numbers — not-a-number, infinity — stop the export with an error instead of writing invalid JSON."
    public static let exportValuesHint2 =
        "Sub-second precision is not written: dates use ISO-8601, the same as the CSV ISO export."
    public static let exportPrimaryJSON = "Export JSON"
    public static let exportNonFiniteTitle = "This dataset cannot be written as JSON"
    public static let exportNonFiniteDetail =
        "A decimal column contains not-a-number or infinity. JSON has no representation for these values."

    // MARK: Announcements (json-copy.md §5, verbatim)

    public static let announceJSONFileSelected =
        "JSON file selected. Delimiter, quote, header, and null token options are not used for JSON."
    public static let announceJSONFormatSelected =
        "JSON format selected. Delimiter, encoding, quote, header, and null options are not used; the file is written as UTF-8."
    public static let announceCSVFormatSelected = "CSV format selected."
}
