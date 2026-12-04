// DataPrep Studio — Data Engine (P2): CSV/TSV import.
// Owns parsing (delimiter, quote, escape, multiline fields), malformed-row
// policy, full-row type inference, explicit overrides, and the bounded import
// report (spec §4.2). Original source values are kept in a string frame so a
// later type conversion never loses formatting.

import Foundation
import TabularData
import Domain

public enum ImportError: Error, LocalizedError, Equatable {
    case fileNotFound(String)
    case fileNotReadable(String)
    case emptyFile
    case unsupportedEncoding(String.Encoding)
    case invalidConfiguration(String)
    case malformedRow(line: Int, expectedColumns: Int, actualColumns: Int)
    case unterminatedQuote(line: Int)
    case conversionRejected(column: String, failed: Int, examples: [String])
    case noValidRows(skipped: Int, quarantined: Int)
    /// The JSON document could not be parsed at all.
    case invalidJSON(reason: String)
    /// The JSON root is not an array of objects (DEC-BRIEF-22).
    case jsonTopLevelNotArray
    /// A JSON array element is not an object.
    case jsonRowNotObject(index: Int)

    public var errorDescription: String? {
        switch self {
        case .fileNotFound(let path):
            return "File not found: \(path)"
        case .fileNotReadable(let path):
            return "File not readable: \(path)"
        case .emptyFile:
            return "Empty file or no data rows"
        case .unsupportedEncoding(let encoding):
            return "Unsupported encoding: \(encoding)"
        case .invalidConfiguration(let message):
            return "Invalid import configuration: \(message)"
        case let .malformedRow(line, expected, actual):
            return "Malformed row at line \(line): expected \(expected) columns, found \(actual)"
        case .unterminatedQuote(let line):
            return "Unterminated quoted field starting near line \(line)"
        case let .conversionRejected(column, failed, examples):
            let sample = examples.joined(separator: ", ")
            return "Type conversion for column '\(column)' rejected: \(failed) value(s) failed (examples: \(sample))"
        case let .noValidRows(skipped, quarantined):
            return "No valid data rows (skipped: \(skipped), quarantined: \(quarantined))"
        case .invalidJSON(let reason):
            return "Invalid JSON: \(reason)"
        case .jsonTopLevelNotArray:
            return "JSON root must be an array of objects (a top-level object or JSON Lines file is not supported)"
        case .jsonRowNotObject(let index):
            return "JSON array element \(index) is not an object"
        }
    }
}

/// Cheap preflight sniff: file size plus a bounded sample estimate.
public struct ImportSniff: Sendable {
    public let fileSizeBytes: Int
    public let columnCount: Int
    public let sampleBytes: Int
    public let sampleRecordCount: Int
}

/// Result of parsing + type inference. `sourceFrame` holds the original field
/// text (untrimmed, non-missing) so explicit overrides stay reproducible.
public struct ImportedDataset {
    public let frame: DataFrame
    public let sourceFrame: DataFrame
    public let schema: [ColumnSpec]
    public let report: ImportReport
}

/// One logical CSV record with enough provenance for diagnostics.
private struct RawRecord {
    let fields: [String]
    let quotedFields: [Bool]
    let startLine: Int
    let raw: String
    let unterminatedQuote: Bool
}

/// Cap on retained diagnostics so the report stays bounded. Shared with
/// `JSONImport` so both importers honour the same 1,000-issue cap.
struct IssueCollector {
    static let limit = 1_000

    private(set) var issues: [ImportIssue] = []
    private(set) var truncated = false

    mutating func add(_ issue: ImportIssue) {
        if issues.count < Self.limit {
            issues.append(issue)
        } else {
            truncated = true
        }
    }
}

public struct CSVImport: Sendable {

    public init() {}

    public func importCSV(
        url: URL,
        config: CSVImportConfig
    ) throws -> ImportedDataset {
        let delimiter = try Self.validate(config)

        guard FileManager.default.fileExists(atPath: url.path) else {
            throw ImportError.fileNotFound(url.path)
        }
        guard FileManager.default.isReadableFile(atPath: url.path) else {
            throw ImportError.fileNotReadable(url.path)
        }

        let text: String
        do {
            text = try String(contentsOf: url, encoding: config.encoding)
        } catch {
            throw ImportError.unsupportedEncoding(config.encoding)
        }

        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ImportError.emptyFile
        }

        // Swift treats "\r\n" as a single grapheme cluster; normalize line
        // endings so the tokenizer sees plain "\n" (line numbers stay 1:1).
        let normalizedText = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        let records = Self.tokenize(
            normalizedText,
            delimiter: delimiter,
            quote: config.quoteCharacter,
            escape: config.escapeCharacter
        )
        guard let headerRecord = records.first else { throw ImportError.emptyFile }

        guard !headerRecord.unterminatedQuote else {
            throw ImportError.unterminatedQuote(line: headerRecord.startLine)
        }

        let columns: [String]
        let dataRecords: [RawRecord]
        if config.hasHeader {
            columns = Self.columnNames(from: headerRecord.fields)
            dataRecords = Array(records.dropFirst())
        } else {
            columns = (0..<headerRecord.fields.count).map { "column\($0 + 1)" }
            dataRecords = records
        }
        guard !columns.isEmpty else { throw ImportError.emptyFile }

        var issueCollector = IssueCollector()
        var sourceRows: [[String?]] = []
        var conversions: [ColumnConversionReport] = []
        var rowsRead = 0
        var rowsSkipped = 0
        var rowsQuarantined = 0
        var rowsOmitted = 0

        let previewLimit = config.previewRowLimit

        for record in dataRecords {
            // Blank physical lines are never data when the schema has >1 column.
            // They are counted and reported instead of being silently dropped.
            if columns.count > 1,
               record.fields.count == 1,
               record.fields[0].trimmingCharacters(in: .whitespaces).isEmpty,
               record.raw.trimmingCharacters(in: .whitespaces).isEmpty {
                rowsRead += 1
                rowsSkipped += 1
                issueCollector.add(ImportIssue(
                    kind: .emptyRow,
                    line: record.startLine,
                    message: "Blank line skipped",
                    rawLine: record.raw
                ))
                continue
            }

            if record.unterminatedQuote {
                rowsRead += 1
                let issue = ImportIssue(
                    kind: .unterminatedQuote,
                    line: record.startLine,
                    message: "Unterminated quoted field",
                    rawLine: record.raw
                )
                switch config.malformedRowPolicy {
                case .fail:
                    throw ImportError.unterminatedQuote(line: record.startLine)
                case .skip:
                    rowsSkipped += 1
                    issueCollector.add(issue)
                case .quarantine:
                    rowsQuarantined += 1
                    issueCollector.add(issue)
                }
                continue
            }

            if record.fields.count != columns.count {
                rowsRead += 1
                let message = "Expected \(columns.count) columns, found \(record.fields.count)"
                let issue = ImportIssue(
                    kind: .malformedRow,
                    line: record.startLine,
                    message: message,
                    rawLine: record.raw
                )
                switch config.malformedRowPolicy {
                case .fail:
                    throw ImportError.malformedRow(
                        line: record.startLine,
                        expectedColumns: columns.count,
                        actualColumns: record.fields.count
                    )
                case .skip:
                    rowsSkipped += 1
                    issueCollector.add(issue)
                case .quarantine:
                    rowsQuarantined += 1
                    issueCollector.add(issue)
                }
                continue
            }

            rowsRead += 1
            if let previewLimit, sourceRows.count >= previewLimit {
                rowsOmitted += 1
                continue
            }

            var row: [String?] = []
            row.reserveCapacity(columns.count)
            for (fieldIndex, field) in record.fields.enumerated() {
                let trimmed = field.trimmingCharacters(in: .whitespaces)
                let wasQuoted = fieldIndex < record.quotedFields.count
                    ? record.quotedFields[fieldIndex]
                    : false
                if Self.isMissing(
                    trimmed,
                    tokens: config.missingValueTokens,
                    emptyStringPolicy: config.emptyStringPolicy,
                    wasQuoted: wasQuoted
                ) {
                    row.append(nil)
                } else {
                    // Keep the original field text; trimming happens per type.
                    row.append(field)
                }
            }
            sourceRows.append(row)
        }

        guard !sourceRows.isEmpty else {
            if rowsRead == 0 {
                throw ImportError.emptyFile
            }
            throw ImportError.noValidRows(
                skipped: rowsSkipped,
                quarantined: rowsQuarantined
            )
        }

        // Inference sees every imported row, not just the first value.
        let inference = TypeInference(config: config)
        var columnTypes: [ColumnType] = []
        columnTypes.reserveCapacity(columns.count)
        for columnIndex in 0..<columns.count {
            columnTypes.append(inference.infer(sourceRows.map { $0[columnIndex] }))
        }

        // Apply configured overrides through the shared converter.
        let converter = ColumnConverter(config: config)
        var convertedColumns: [ConvertedColumn] = []
        convertedColumns.reserveCapacity(columns.count)
        for columnIndex in 0..<columns.count {
            let name = columns[columnIndex]
            let requestedType = config.columnTypeOverrides[name] ?? columnTypes[columnIndex]
            let outcome = try converter.convert(
                sourceRows.map { $0[columnIndex] },
                to: requestedType,
                column: name
            )
            convertedColumns.append(outcome.values)
            columnTypes[columnIndex] = outcome.report.appliedType

            if outcome.report.failed > 0 {
                conversions.append(outcome.report)
                issueCollector.add(ImportIssue(
                    kind: .conversionFailed,
                    line: 0,
                    column: name,
                    message: "Converted \(outcome.report.succeeded) value(s), "
                        + "\(outcome.report.failed) failed and were "
                        + Self.policyDescription(outcome.report.policy)
                ))
            }
        }

        var sourceFrame = DataFrame()
        for columnIndex in 0..<columns.count {
            sourceFrame.append(column: Column<String>(
                name: columns[columnIndex],
                contents: sourceRows.map { $0[columnIndex] }
            ))
        }

        var frame = DataFrame()
        for columnIndex in 0..<columns.count {
            Self.append(convertedColumns[columnIndex], named: columns[columnIndex], to: &frame)
        }

        let schema: [ColumnSpec] = columns.enumerated().map { index, name in
            ColumnSpec(name: name, type: columnTypes[index], originalName: name, nullable: true)
        }

        let report = ImportReport(
            rowsRead: rowsRead,
            rowsImported: sourceRows.count,
            rowsSkipped: rowsSkipped,
            rowsQuarantined: rowsQuarantined,
            rowsOmitted: rowsOmitted,
            isPartial: rowsOmitted > 0,
            issues: issueCollector.issues,
            issuesTruncated: issueCollector.truncated,
            conversions: conversions
        )

        return ImportedDataset(
            frame: frame,
            sourceFrame: sourceFrame,
            schema: schema,
            report: report
        )
    }

    /// Read a bounded prefix to estimate rows/columns before a full load.
    /// The sample is advisory (a record may be cut at the boundary).
    public func sniff(url: URL, config: CSVImportConfig) throws -> ImportSniff {
        let delimiter = try Self.validate(config)

        guard FileManager.default.fileExists(atPath: url.path) else {
            throw ImportError.fileNotFound(url.path)
        }
        guard FileManager.default.isReadableFile(atPath: url.path) else {
            throw ImportError.fileNotReadable(url.path)
        }

        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let fileSize = (attributes[.size] as? NSNumber)?.intValue ?? 0
        guard fileSize > 0 else { throw ImportError.emptyFile }

        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var data = try handle.read(upToCount: 128 * 1024) ?? Data()

        var decoded = String(data: data, encoding: config.encoding)
        var trimmed = 0
        while decoded == nil, trimmed < 4, !data.isEmpty {
            data.removeLast()
            trimmed += 1
            decoded = String(data: data, encoding: config.encoding)
        }
        guard let sample = decoded else {
            throw ImportError.unsupportedEncoding(config.encoding)
        }

        let normalized = sample
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let records = Self.tokenize(
            normalized,
            delimiter: delimiter,
            quote: config.quoteCharacter,
            escape: config.escapeCharacter
        )
        guard let first = records.first else { throw ImportError.emptyFile }

        return ImportSniff(
            fileSizeBytes: fileSize,
            columnCount: max(1, first.fields.count),
            sampleBytes: data.count,
            sampleRecordCount: max(1, records.count)
        )
    }

    // MARK: - Configuration validation

    private static func validate(_ config: CSVImportConfig) throws -> Character {
        guard config.delimiter.count == 1, let delimiter = config.delimiter.first else {
            throw ImportError.invalidConfiguration("delimiter must be exactly one character")
        }
        guard !config.delimiter.contains(where: { $0.isNewline }) else {
            throw ImportError.invalidConfiguration("delimiter cannot be a newline")
        }
        guard !config.quoteCharacter.isNewline else {
            throw ImportError.invalidConfiguration("quote character cannot be a newline")
        }
        guard config.decimalSeparator != delimiter else {
            throw ImportError.invalidConfiguration("decimal separator must differ from delimiter")
        }
        guard !config.decimalSeparator.isNewline else {
            throw ImportError.invalidConfiguration("decimal separator cannot be a newline")
        }
        if let thousands = config.thousandsSeparator {
            guard thousands != config.decimalSeparator else {
                throw ImportError.invalidConfiguration("thousands separator must differ from decimal separator")
            }
            guard thousands != delimiter else {
                throw ImportError.invalidConfiguration("thousands separator must differ from delimiter")
            }
            guard !thousands.isNewline else {
                throw ImportError.invalidConfiguration("thousands separator cannot be a newline")
            }
        }
        if let escape = config.escapeCharacter {
            guard !escape.isNewline else {
                throw ImportError.invalidConfiguration("escape character cannot be a newline")
            }
        }
        if let limit = config.previewRowLimit, limit <= 0 {
            throw ImportError.invalidConfiguration("previewRowLimit must be positive")
        }
        for format in config.dateFormats where format.isEmpty {
            throw ImportError.invalidConfiguration("date formats cannot be empty strings")
        }
        return delimiter
    }

    // MARK: - Missing values

    private static func isMissing(
        _ trimmed: String,
        tokens: [String],
        emptyStringPolicy: EmptyStringPolicy,
        wasQuoted: Bool
    ) -> Bool {
        // A quoted field is literal: `""` is an empty string and `"NA"` is the
        // string NA, never null. This is what makes null/empty/token
        // round-trips possible (gate M-03).
        if wasQuoted { return false }
        if trimmed.isEmpty {
            return emptyStringPolicy == .missing
        }
        return tokens.contains {
            !$0.isEmpty && trimmed.caseInsensitiveCompare($0) == .orderedSame
        }
    }

    private static func policyDescription(_ policy: InvalidValuePolicy) -> String {
        switch policy {
        case .convertToNull: return "converted to null"
        case .keepOriginal: return "kept as original string"
        case .rejectOperation: return "rejected"
        }
    }

    // MARK: - Header names

    private static func columnNames(from fields: [String]) -> [String] {
        // Allocate against every name already produced: a literal header equal
        // to a previously generated suffix (e.g. "a,a,a_2") must not collide,
        // because TabularData traps on duplicate column names (gate B-01).
        var used = Set<String>()
        return fields.enumerated().map { index, raw in
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            let base = trimmed.isEmpty ? "column\(index + 1)" : trimmed
            guard used.contains(base) else {
                used.insert(base)
                return base
            }
            var suffix = 2
            var candidate = "\(base)_\(suffix)"
            while used.contains(candidate) {
                suffix += 1
                candidate = "\(base)_\(suffix)"
            }
            used.insert(candidate)
            return candidate
        }
    }

    // MARK: - Tokenizer

    private static func tokenize(
        _ text: String,
        delimiter: Character,
        quote: Character,
        escape: Character?
    ) -> [RawRecord] {
        var characters = Array(text)
        if characters.first == "\u{FEFF}" { characters.removeFirst() }

        let count = characters.count
        var records: [RawRecord] = []
        var fields: [String] = []
        var quotedFields: [Bool] = []
        var field = ""
        var fieldWasQuoted = false
        var inQuotes = false
        var line = 1
        var recordStartLine = 1
        var recordStartIndex = 0
        var index = 0

        func endField() {
            fields.append(field)
            quotedFields.append(fieldWasQuoted)
            field = ""
            fieldWasQuoted = false
        }

        func endRecord(at end: Int, unterminated: Bool) {
            endField()
            records.append(RawRecord(
                fields: fields,
                quotedFields: quotedFields,
                startLine: recordStartLine,
                raw: String(characters[recordStartIndex..<end]),
                unterminatedQuote: unterminated
            ))
            fields = []
            quotedFields = []
            field = ""
        }

        while index < count {
            let character = characters[index]

            if inQuotes {
                if let escape, escape != quote, character == escape {
                    if index + 1 < count {
                        field.append(characters[index + 1])
                        index += 2
                    } else {
                        field.append(character)
                        index += 1
                    }
                    continue
                }
                if character == quote {
                    if index + 1 < count, characters[index + 1] == quote {
                        field.append(quote)
                        index += 2
                    } else {
                        inQuotes = false
                        index += 1
                    }
                    continue
                }
                if character == "\n" {
                    field.append("\n")
                    line += 1
                    index += 1
                    continue
                }
                field.append(character)
                index += 1
                continue
            }

            if character == quote {
                if field.isEmpty {
                    inQuotes = true
                    fieldWasQuoted = true
                    index += 1
                } else {
                    field.append(character)
                    index += 1
                }
                continue
            }

            if character == delimiter {
                endField()
                index += 1
                continue
            }

            if character == "\n" {
                endRecord(at: index, unterminated: false)
                index += 1
                line += 1
                recordStartLine = line
                recordStartIndex = index
                continue
            }

            field.append(character)
            index += 1
        }

        if inQuotes {
            endRecord(at: count, unterminated: true)
        } else if !fields.isEmpty || !field.isEmpty {
            endRecord(at: count, unterminated: false)
        }

        return records
    }

    // MARK: - DataFrame building

    /// Appends a converted column to a frame. Shared with `JSONImport` so both
    /// importers produce identical storage types.
    static func append(_ values: ConvertedColumn, named name: String, to frame: inout DataFrame) {
        switch values {
        case .string(let contents):
            frame.append(column: Column<String>(name: name, contents: contents))
        case .integer(let contents):
            frame.append(column: Column<Int>(name: name, contents: contents))
        case .decimal(let contents):
            frame.append(column: Column<Double>(name: name, contents: contents))
        case .boolean(let contents):
            frame.append(column: Column<Bool>(name: name, contents: contents))
        case .date(let contents):
            frame.append(column: Column<Date>(name: name, contents: contents))
        }
    }
}
