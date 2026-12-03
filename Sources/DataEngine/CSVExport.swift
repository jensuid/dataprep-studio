// DataPrep Studio — Data Engine (P2): CSV export.
// Custom CSV writer for performance and control (AD-1: built-in TabularData
// export is slow at scale). Writes atomically via temp-file + rename.
//
// Round-trip contract (gate M-03/M-04/N-21/N-22):
// - null is written as an unquoted nullRepresentation token;
// - empty strings and string values matching a null token are quoted so they
//   re-import as literals;
// - decimals keep a decimal point (`8.0`, never `8`);
// - dates use the recorded import format when available, else ISO8601;
// - a default export inherits the recorded import delimiter, encoding and quote
//   character; the effective quote is used for quoting and doubled-quote
//   escaping (never a hardcoded `"`);
// - numeric separators that cannot round-trip (newline/delimiter/quote) are
//   rejected before any output or temp file is created.

import Foundation
import TabularData
import Domain

/// Exports a DataFrame to CSV with deterministic settings.
/// Uses atomic write (temp file + rename) for safety.
public struct CSVExport: Sendable {

    public init() {}

    /// Export a DataFrame to a CSV file.
    public func export(
        frame: DataFrame,
        schema: [ColumnSpec],
        columnOrder: [String],
        to url: URL,
        settings: CSVExportSettings,
        missingValueTokens: [String] = [],
        protectedURLs: [URL] = [],
        beforeCommit: (() throws -> Void)? = nil
    ) throws {
        try Self.validate(settings)

        // Direct writer contract (gate UI-C02): a caller that reaches CSVExport
        // without DataEngine still gets directory/source/overwrite protection.
        if SourcePathSafety.isProtected(url, by: protectedURLs) {
            throw EngineError.exportWouldOverwriteSource(url.path)
        }
        let manager = FileManager.default
        var isDirectory: ObjCBool = false
        if manager.fileExists(atPath: url.path, isDirectory: &isDirectory),
           isDirectory.boolValue {
            throw EngineError.invalidOperation("Export destination is a directory: \(url.path)")
        }
        if manager.fileExists(atPath: url.path),
           settings.overwritePolicy == .failIfExists {
            throw EngineError.exportDestinationExists(url.path)
        }
        let delimiterText = settings.delimiter ?? ","
        guard let delimiter = delimiterText.first else {
            throw EngineError.invalidOperation("Export delimiter must be exactly one character")
        }
        let quote = settings.quoteCharacter ?? "\""
        let encoding = settings.encoding ?? .utf8

        let schemaByName = Dictionary(schema.map { ($0.name, $0) }, uniquingKeysWith: { _, last in last })
        let locale = Locale(identifier: settings.localeIdentifier ?? "en_US_POSIX")
        let dateFormatters = ColumnParsing.makeDateFormatters(
            formats: settings.dateFormats,
            locale: locale
        )
        let effectiveSettings = settings

        var output = ""
        output.reserveCapacity(frame.rows.count * columnOrder.count * 8)

        if settings.includeHeader {
            let header = columnOrder
                .map { escapeCSVField($0, delimiter: delimiter, quote: quote, forceQuote: false) }
                .joined(separator: String(delimiter))
            output += header
            output += "\n"
        }

        let rowCount = frame.rows.count
        for rowIndex in 0..<rowCount {
            var fields: [String] = []
            fields.reserveCapacity(columnOrder.count)
            for columnName in columnOrder {
                let spec = schemaByName[columnName]
                if let value = stringValue(
                    frame: frame,
                    columnName: columnName,
                    rowIndex: rowIndex,
                    spec: spec,
                    dateFormatters: dateFormatters,
                    settings: effectiveSettings
                ) {
                    var forceQuote = false
                    if spec?.type == .string {
                        forceQuote = value.isEmpty || missingValueTokens.contains {
                            !$0.isEmpty && value.caseInsensitiveCompare($0) == .orderedSame
                        }
                    }
                    fields.append(escapeCSVField(
                        value,
                        delimiter: delimiter,
                        quote: quote,
                        forceQuote: forceQuote
                    ))
                } else {
                    fields.append(escapeCSVField(
                        settings.nullRepresentation,
                        delimiter: delimiter,
                        quote: quote,
                        forceQuote: false
                    ))
                }
            }
            output += fields.joined(separator: String(delimiter))
            output += "\n"
        }

        guard let data = output.data(using: encoding, allowLossyConversion: false) else {
            throw EngineError.invalidOperation(
                "Export content is not representable in encoding \(encoding.rawValue)"
            )
        }

        // Atomic write: temp file + rename. Re-check immediately before the
        // rename so a destination that appeared meanwhile is handled.
        let tempURL = url.deletingLastPathComponent()
            .appendingPathComponent(".\(url.lastPathComponent).tmp-\(UUID().uuidString)")
        try data.write(to: tempURL)
        defer { try? manager.removeItem(at: tempURL) }
        if SourcePathSafety.isProtected(url, by: protectedURLs) {
            throw EngineError.exportWouldOverwriteSource(url.path)
        }
        // Test seam: simulate a destination appearing between the preflight and
        // the atomic commit (executes the RENAME_EXCL branch below).
        try beforeCommit?()
        if settings.overwritePolicy == .failIfExists {
            // Atomic exclusive rename: O_EXCL equivalent, never clobbers a file
            // that appeared between the preflight and the write.
            guard renamex_np(tempURL.path, url.path, UInt32(RENAME_EXCL)) == 0 else {
                let code = errno
                if code == EEXIST {
                    throw EngineError.exportDestinationExists(url.path)
                }
                throw EngineError.invalidOperation(
                    "Could not write export destination (errno \(code)): \(url.path)"
                )
            }
        } else {
            guard rename(tempURL.path, url.path) == 0 else {
                throw EngineError.invalidOperation(
                    "Could not replace export destination (errno \(errno)): \(url.path)"
                )
            }
        }
    }

    /// Validates resolved export settings before any bytes are written.
    ///
    /// Shared with `DataEngine.exportCSV` (which resolves inheritance first) so
    /// the actor and the direct writer enforce one contract. Numeric separators
    /// that cannot be re-imported with a valid config are rejected here (gate
    /// N-21): a newline, the delimiter, or the quote character would either
    /// break field framing or force quoting into a numeric value.
    static func validate(_ settings: CSVExportSettings) throws {
        let delimiterText = settings.delimiter ?? ","
        guard delimiterText.count == 1, let delimiter = delimiterText.first else {
            throw EngineError.invalidOperation("Export delimiter must be exactly one character")
        }
        guard !delimiter.isNewline else {
            throw EngineError.invalidOperation("Export delimiter cannot be a newline")
        }
        let quote = settings.quoteCharacter ?? "\""
        guard !quote.isNewline else {
            throw EngineError.invalidOperation("Export quote character cannot be a newline")
        }
        guard quote != delimiter else {
            throw EngineError.invalidOperation(
                "Export quote character must differ from the delimiter"
            )
        }

        let decimal = settings.decimalSeparator ?? "."
        if let thousands = settings.thousandsSeparator, thousands == decimal {
            throw EngineError.invalidOperation(
                "Export decimalSeparator and thousandsSeparator must differ"
            )
        }
        for (name, separator) in [
            ("decimalSeparator", Optional(decimal)),
            ("thousandsSeparator", settings.thousandsSeparator)
        ] {
            guard let separator else { continue }
            guard !separator.isNewline else {
                throw EngineError.invalidOperation(
                    "Export \(name) cannot be a newline"
                )
            }
            guard separator != delimiter else {
                throw EngineError.invalidOperation(
                    "Export \(name) must differ from the delimiter"
                )
            }
            guard separator != quote else {
                throw EngineError.invalidOperation(
                    "Export \(name) must differ from the quote character"
                )
            }
        }

        // The null token is written unquoted, so it must stay a single field
        // that needs no quoting under the effective quote character (N-01/N-02).
        guard !settings.nullRepresentation.contains(delimiter),
              !settings.nullRepresentation.contains(quote),
              !settings.nullRepresentation.contains(where: { $0.isNewline }) else {
            throw EngineError.invalidOperation(
                "nullRepresentation must be a single field that needs no quoting"
            )
        }
    }

    // MARK: - Value formatting

    private func stringValue(
        frame: DataFrame,
        columnName: String,
        rowIndex: Int,
        spec: ColumnSpec?,
        dateFormatters: [DateFormatter],
        settings: CSVExportSettings
    ) -> String? {
        guard frame.containsColumn(columnName) else { return nil }
        switch spec?.type {
        case .integer:
            if let col = typedColumn(frame, columnName, Int.self), let value = col[rowIndex] {
                return formatInteger(value, settings: settings)
            }
        case .decimal:
            if let col = typedColumn(frame, columnName, Double.self), let value = col[rowIndex] {
                return formatDecimal(value, settings: settings)
            }
        case .boolean:
            if let col = typedColumn(frame, columnName, Bool.self), let value = col[rowIndex] {
                return value ? "true" : "false"
            }
        case .date, .datetime:
            if let col = typedColumn(frame, columnName, Date.self), let value = col[rowIndex] {
                return formattedDate(value, type: spec!.type, formatters: dateFormatters)
            }
        case .string, .none:
            if let col = typedColumn(frame, columnName, String.self), let value = col[rowIndex] {
                return value
            }
        }

        let anyCol = frame[columnName]
        return anyCol[rowIndex].map { String(describing: $0) }
    }

    private func formattedDate(_ date: Date, type: ColumnType, formatters: [DateFormatter]) -> String {
        let wantsTime = type == .datetime
        if let formatter = formatters.first(where: { ColumnParsing.isDateTimeFormat($0.dateFormat) == wantsTime }) {
            return formatter.string(from: date)
        }
        let iso = ISO8601DateFormatter()
        iso.timeZone = TimeZone(secondsFromGMT: 0)
        if !wantsTime {
            iso.formatOptions = [.withFullDate]
        }
        return iso.string(from: date)
    }

    private func typedColumn<T>(_ frame: DataFrame, _ name: String, _ type: T.Type) -> Column<T>? {
        guard frame.containsColumn(name) else { return nil }
        let anyCol = frame[name]
        guard anyCol.wrappedElementType == T.self else { return nil }
        return frame[name, T.self]
    }

    private func formatInteger(_ value: Int, settings: CSVExportSettings) -> String {
        let text = String(value)
        guard let separator = settings.thousandsSeparator, text.count > 3 else { return text }
        return groupThousands(text, separator: separator)
    }

    private func formatDecimal(_ value: Double, settings: CSVExportSettings) -> String {
        let decimalSeparator = settings.decimalSeparator ?? "."
        var text = String(value)
        if text.lowercased().contains("e") {
            text = expandExponent(text)
        }
        // A `.decimal` column must round-trip as decimal: never write `8`.
        if !text.contains(".") { text += ".0" }

        let parts = text.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        var integerPart = String(parts[0])
        let fractionPart = parts.count > 1 ? String(parts[1]) : ""
        if let separator = settings.thousandsSeparator, integerPart.count > 3 {
            integerPart = groupThousands(integerPart, separator: separator)
        }
        let separator = decimalSeparator == "." ? "." : String(decimalSeparator)
        return integerPart + separator + fractionPart
    }

    /// Expands Swift's scientific notation into fixed-point without losing the
    /// shortest-round-trip digits (gate N-12): `1e-05` -> `0.00001`,
    /// `1.5e+03` -> `1500`.
    private func expandExponent(_ text: String) -> String {
        let lower = text.lowercased()
        guard let marker = lower.firstIndex(of: "e") else { return text }
        let mantissa = String(text[..<marker])
        let exponentText = String(text[lower.index(after: marker)...])
        guard let exponent = Int(exponentText) else { return text }

        var sign = ""
        var body = mantissa
        if body.hasPrefix("-") || body.hasPrefix("+") {
            sign = body.first == "-" ? "-" : ""
            body.removeFirst()
        }
        let parts = body.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        let integerDigits = String(parts[0])
        let fractionDigits = parts.count > 1 ? String(parts[1]) : ""
        let digits = integerDigits + fractionDigits
        guard !digits.isEmpty else { return text }

        let decimalPosition = integerDigits.count + exponent
        let expanded: String
        if decimalPosition <= 0 {
            expanded = "0." + String(repeating: "0", count: -decimalPosition) + digits
        } else if decimalPosition >= digits.count {
            expanded = digits + String(repeating: "0", count: decimalPosition - digits.count)
        } else {
            let split = digits.index(digits.startIndex, offsetBy: decimalPosition)
            expanded = String(digits[..<split]) + "." + String(digits[split...])
        }
        return sign + expanded
    }

    private func groupThousands(_ digits: String, separator: Character) -> String {
        var sign = ""
        var body = digits
        if body.hasPrefix("-") || body.hasPrefix("+") {
            sign = String(body.first!)
            body.removeFirst()
        }
        guard body.allSatisfy({ $0.isNumber }) else { return digits }
        var grouped = ""
        var count = 0
        for character in body.reversed() {
            if count > 0, count % 3 == 0 { grouped.append(separator) }
            grouped.append(character)
            count += 1
        }
        return sign + String(grouped.reversed())
    }

    // MARK: - CSV escaping

    private func escapeCSVField(
        _ field: String,
        delimiter: Character,
        quote: Character,
        forceQuote: Bool
    ) -> String {
        let needsQuoting = forceQuote
            || field.contains(delimiter)
            || field.contains(quote)
            || field.contains(where: { $0.isNewline })
        if needsQuoting {
            let quoteText = String(quote)
            let escaped = field.replacingOccurrences(
                of: quoteText,
                with: quoteText + quoteText
            )
            return quoteText + escaped + quoteText
        }
        return field
    }
}
