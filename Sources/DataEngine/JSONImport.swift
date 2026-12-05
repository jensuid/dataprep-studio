// DataPrep Studio — Data Engine (P5-008): JSON import.
//
// Contract (owner DEC-BRIEF-22, TASK-P5-008):
// - top-level value MUST be an array of objects (`[{...}, {...}]`); a top-level
//   object or JSON Lines document is rejected with a clean error;
// - a nested object/array is stored as a compact JSON string in a string column
//   and reported with the `json.nestedValue` warning (no flattening, no
//   relational modeling);
// - explicit JSON value kinds drive inference: integers → `.integer`, decimals
//   (and mixed integer/decimal columns) → `.decimal`, booleans → `.boolean`,
//   strings → `.string` (ISO-8601 date/datetime when every value parses);
//   incompatible kinds fall back to strings and report `json.mixedTypes`;
// - `null` is a null cell and `""` stays an empty string — they never collapse;
// - malformed array elements (non-objects) follow the shared fail/skip/
//   quarantine policy and are counted, never silently dropped;
// - an integer outside Int64 is kept as its exact digit string and reported
//   with `json.numberOutOfRange` (never silently wrapped/rounded).
//
// Source values are preserved as text in `sourceFrame` so a later type
// conversion (schema override or replay) never loses formatting.

import Foundation
import CoreFoundation
import TabularData
import Domain

public struct JSONImport: Sendable {

    public init() {}

    // MARK: - Value model

    private enum JSONKind: Hashable {
        case null
        case string
        case integer
        case decimal
        case boolean
        case nested
        /// Integer that does not fit the engine's `Int` column.
        case largeInteger
    }

    private struct Cell {
        let text: String?
        let kind: JSONKind
    }

    /// Category used to decide whether a column is homogeneous. Integers and
    /// decimals are one numeric category (widened to decimal, no warning).
    private enum KindCategory: Int {
        case number = 0
        case string = 1
        case boolean = 2
        case nested = 3
        case largeInteger = 4
    }

    private static func category(_ kind: JSONKind) -> KindCategory? {
        switch kind {
        case .null: return nil
        case .integer, .decimal: return .number
        case .string: return .string
        case .boolean: return .boolean
        case .nested: return .nested
        case .largeInteger: return .largeInteger
        }
    }

    // MARK: - Import

    public func importJSON(url: URL, config: CSVImportConfig) throws -> ImportedDataset {
        try Self.validate(config)

        guard FileManager.default.fileExists(atPath: url.path) else {
            throw ImportError.fileNotFound(url.path)
        }
        guard FileManager.default.isReadableFile(atPath: url.path) else {
            throw ImportError.fileNotReadable(url.path)
        }

        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw ImportError.fileNotReadable(url.path)
        }
        guard !data.isEmpty else { throw ImportError.emptyFile }

        // JSON is UTF-8/16/32 per RFC 8259. Honour the recorded encoding, but
        // strip a UTF-8 BOM (JSONSerialization also tolerates it; being explicit
        // keeps the reported offets obvious).
        var bytes = data
        if bytes.count >= 3, bytes[bytes.startIndex] == 0xEF,
           bytes[bytes.startIndex + 1] == 0xBB, bytes[bytes.startIndex + 2] == 0xBF {
            bytes = bytes.dropFirst(3)
        }
        guard let text = String(data: bytes, encoding: config.encoding) else {
            throw ImportError.unsupportedEncoding(config.encoding)
        }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ImportError.emptyFile
        }

        let root: Any
        do {
            root = try JSONSerialization.jsonObject(
                with: Data(text.utf8),
                options: [.fragmentsAllowed]
            )
        } catch {
            throw ImportError.invalidJSON(reason: (error as NSError).localizedDescription)
        }
        guard let elements = root as? [Any] else {
            throw ImportError.jsonTopLevelNotArray
        }
        guard !elements.isEmpty else { throw ImportError.emptyFile }

        // Column discovery: the union of keys across every object, in source
        // order (the scanner preserves file order so JSON export → import keeps
        // the dataset's column order). Keys the scanner cannot see (e.g. a
        // duplicate key) are appended in deterministic alphabetical order.
        var columns: [String] = []
        var rawKeys: [String] = []
        var nameByKey: [String: String] = [:]
        var usedNames = Set<String>()
        let scannedOrder = JSONKeyOrder.topLevelKeyOrder(in: text)

        for (index, element) in elements.enumerated() {
            guard let object = element as? [String: Any] else { continue }
            var keys: [String] = []
            if let scannedOrder, index < scannedOrder.count {
                keys.append(contentsOf: scannedOrder[index])
            }
            let orderedKeys = Set(keys)
            keys.append(contentsOf: object.keys.sorted().filter { !orderedKeys.contains($0) })

            for key in keys where nameByKey[key] == nil {
                let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
                let base = trimmed.isEmpty ? "column\(columns.count + 1)" : trimmed
                var candidate = base
                var suffix = 2
                while usedNames.contains(candidate) {
                    candidate = "\(base)_\(suffix)"
                    suffix += 1
                }
                usedNames.insert(candidate)
                nameByKey[key] = candidate
                columns.append(candidate)
                rawKeys.append(key)
            }
        }
        guard !columns.isEmpty else {
            // Rows exist but expose no keys (`[{}, {}]`): there is no schema to
            // materialize, so this is an empty import rather than a 0-column
            // dataset (which TabularData cannot represent faithfully).
            throw ImportError.emptyFile
        }

        var issueCollector = IssueCollector()
        var sourceRows: [[String?]] = []
        var conversions: [ColumnConversionReport] = []
        var firstRowByKind: [[JSONKind: Int]] = Array(
            repeating: [:],
            count: columns.count
        )
        // DEC-BRIEF-25 (ratified): count out-of-range integers over **loaded**
        // rows. Rows above the preview limit are omitted before this point,
        // so the counter never sees them.
        var outOfRangeValueCounts = Array(repeating: 0, count: columns.count)
        var rowsRead = 0
        var rowsSkipped = 0
        var rowsQuarantined = 0
        var rowsOmitted = 0
        let previewLimit = config.previewRowLimit

        for (index, element) in elements.enumerated() {
            guard let object = element as? [String: Any] else {
                rowsRead += 1
                let rawText = Self.compactJSON(element)
                let issue = ImportIssue(
                    kind: .malformedRow,
                    line: index + 1,
                    message: "JSON array element \(index + 1) is not an object",
                    rawLine: rawText
                )
                switch config.malformedRowPolicy {
                case .fail:
                    throw ImportError.jsonRowNotObject(index: index + 1)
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
            for columnIndex in columns.indices {
                let key = rawKeys[columnIndex]
                let cell = Self.cell(from: object[key])
                if cell.kind != .null {
                    if firstRowByKind[columnIndex][cell.kind] == nil {
                        firstRowByKind[columnIndex][cell.kind] = index + 1
                    }
                    if cell.kind == .largeInteger {
                        outOfRangeValueCounts[columnIndex] += 1
                    }
                }
                row.append(cell.text)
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

        // Infer per-column types from the explicit JSON kinds (never by
        // re-parsing strings as numbers: `"00123"` is a JSON string, not 123).
        var columnTypes: [ColumnType] = []
        columnTypes.reserveCapacity(columns.count)
        for columnIndex in columns.indices {
            let kinds = Set(firstRowByKind[columnIndex].keys)
            let name = columns[columnIndex]

            if kinds.contains(.nested) {
                let line = firstRowByKind[columnIndex][.nested] ?? 0
                issueCollector.add(ImportIssue(
                    kind: .nestedValue,
                    line: line,
                    column: name,
                    message: "Nested JSON object/array stored as a compact JSON string"
                ))
            }
            if kinds.contains(.largeInteger) {
                let line = firstRowByKind[columnIndex][.largeInteger] ?? 0
                issueCollector.add(ImportIssue(
                    kind: .numberOutOfRange,
                    line: line,
                    column: name,
                    message: "Integer value does not fit Int64; kept as its exact digit string",
                    affectedValues: max(outOfRangeValueCounts[columnIndex], 1)
                ))
            }

            let nonNested = kinds.subtracting([.nested])
            let categories = Set(nonNested.compactMap { Self.category($0) })
            if categories.count > 1 {
                let line = nonNested
                    .compactMap { firstRowByKind[columnIndex][$0] }
                    .min() ?? 0
                issueCollector.add(ImportIssue(
                    kind: .mixedTypes,
                    line: line,
                    column: name,
                    message: "Column contains mixed JSON types; values are stored as strings"
                ))
            }

            columnTypes.append(Self.inferType(
                kinds: kinds,
                sourceRows: sourceRows,
                columnIndex: columnIndex,
                config: config
            ))
        }

        // Apply configured overrides through the shared converter so JSON and
        // CSV share one conversion contract (spec §4.4, §4.2).
        let converter = ColumnConverter(config: config)
        var convertedColumns: [ConvertedColumn] = []
        convertedColumns.reserveCapacity(columns.count)
        for columnIndex in columns.indices {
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
        for columnIndex in columns.indices {
            sourceFrame.append(column: Column<String>(
                name: columns[columnIndex],
                contents: sourceRows.map { $0[columnIndex] }
            ))
        }

        var frame = DataFrame()
        for columnIndex in columns.indices {
            CSVImport.append(
                convertedColumns[columnIndex],
                named: columns[columnIndex],
                to: &frame
            )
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

    /// Advisory preflight. Files up to 1 MB are parsed for exact-ish counts;
    /// larger files fall back to a documented file-size heuristic (this is an
    /// estimate, never a RAM guarantee — same contract as the CSV sniff).
    /// Advisory preflight scan (DEC-BRIEF-27 R4 → TASK-P6-004).
    ///
    /// Files up to 1 MiB are parsed exactly (as before). Larger files used to
    /// fall back to a constant 1 column / 128 B row, which measured 8.3× below
    /// the real footprint on the 1M fixture. Now a real prefix of complete
    /// objects is scanned: the first object gives the column count and the
    /// complete records give the average row length (separators included), so
    /// `estimatedRows = fileSize / avgRowBytes` is accurate.
    public func sniff(url: URL, config: CSVImportConfig) throws -> ImportSniff {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw ImportError.fileNotFound(url.path)
        }
        guard FileManager.default.isReadableFile(atPath: url.path) else {
            throw ImportError.fileNotReadable(url.path)
        }
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let fileSize = (attributes[.size] as? NSNumber)?.intValue ?? 0
        guard fileSize > 0 else { throw ImportError.emptyFile }

        if fileSize <= 1_048_576 {
            let imported = try importJSON(url: url, config: config)
            return ImportSniff(
                fileSizeBytes: fileSize,
                columnCount: max(1, imported.schema.count),
                sampleBytes: fileSize,
                sampleRecordCount: max(1, imported.report.rowsImported)
            )
        }

        let prefixLimit = 4 * 1024 * 1024
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var data = try handle.read(upToCount: prefixLimit) ?? Data()

        var decoded = String(data: data, encoding: config.encoding)
        var trimmed = 0
        while decoded == nil, trimmed < 8, !data.isEmpty {
            data.removeLast()
            trimmed += 1
            decoded = String(data: data, encoding: config.encoding)
        }
        guard let text = decoded else {
            throw ImportError.unsupportedEncoding(config.encoding)
        }

        let scan = Self.scanCompleteObjects(in: text)
        if let firstObject = scan.firstObject,
           let columns = Self.objectKeyCount(firstObject),
           scan.completeRecords > 0 {
            return ImportSniff(
                fileSizeBytes: fileSize,
                columnCount: max(1, columns),
                sampleBytes: max(1, scan.consumedBytes),
                sampleRecordCount: scan.completeRecords
            )
        }

        // Degenerate file (e.g. one object larger than the prefix): keep a
        // conservative fixed assumption. The 8× file-size floor in
        // `preflightImport` still prevents the old under-estimate.
        return ImportSniff(
            fileSizeBytes: fileSize,
            columnCount: 1,
            sampleBytes: max(1, data.count),
            sampleRecordCount: 1
        )
    }

    // MARK: - Prefix scan (preflight only)

    /// Complete objects found in a prefix: the first object's text (for its key
    /// count), how many objects completed, and the bytes they span (from the
    /// first `{` to the last `}`, separators included).
    struct ObjectScan: Sendable {
        let firstObject: String?
        let completeRecords: Int
        let consumedBytes: Int
    }

    static func scanCompleteObjects(in text: String) -> ObjectScan {
        let bytes = Array(text.utf8)
        var index = 0
        func skipWhitespace() {
            while index < bytes.count, isWhitespace(bytes[index]) { index += 1 }
        }
        skipWhitespace()
        guard index < bytes.count, bytes[index] == UInt8(ascii: "[") else {
            return ObjectScan(firstObject: nil, completeRecords: 0, consumedBytes: 0)
        }
        index += 1

        var firstObject: String?
        var records = 0
        var firstStart: Int?
        var lastEnd: Int?

        while true {
            skipWhitespace()
            guard index < bytes.count else { break }
            if bytes[index] == UInt8(ascii: "]") { break }
            if bytes[index] == UInt8(ascii: ",") {
                index += 1
                skipWhitespace()
            }
            guard index < bytes.count, bytes[index] == UInt8(ascii: "{") else { break }
            let start = index
            guard let end = matchingBrace(in: bytes, from: index) else { break }
            if firstStart == nil { firstStart = start }
            lastEnd = end
            records += 1
            if firstObject == nil {
                firstObject = String(decoding: bytes[start...end], as: UTF8.self)
            }
            index = end + 1
        }

        guard records > 0, let start = firstStart, let end = lastEnd else {
            return ObjectScan(firstObject: nil, completeRecords: 0, consumedBytes: 0)
        }
        return ObjectScan(
            firstObject: firstObject,
            completeRecords: records,
            consumedBytes: max(1, end - start + 1)
        )
    }

    /// Index of the `}` matching the `{` at `start`, accounting for JSON
    /// strings and escapes; nil when the prefix ends inside the object.
    private static func matchingBrace(in bytes: [UInt8], from start: Int) -> Int? {
        var depth = 0
        var inString = false
        var escaped = false
        var index = start
        while index < bytes.count {
            let byte = bytes[index]
            if inString {
                if escaped {
                    escaped = false
                } else if byte == UInt8(ascii: "\\") {
                    escaped = true
                } else if byte == UInt8(ascii: "\"") {
                    inString = false
                }
            } else if byte == UInt8(ascii: "\"") {
                inString = true
            } else if byte == UInt8(ascii: "{") {
                depth += 1
            } else if byte == UInt8(ascii: "}") {
                depth -= 1
                if depth == 0 { return index }
            }
            index += 1
        }
        return nil
    }

    private static func isWhitespace(_ byte: UInt8) -> Bool {
        byte == 0x20 || byte == 0x0A || byte == 0x0D || byte == 0x09
    }

    private static func objectKeyCount(_ text: String) -> Int? {
        guard let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        return object.count
    }

    // MARK: - Configuration

    private static func validate(_ config: CSVImportConfig) throws {
        if let limit = config.previewRowLimit, limit <= 0 {
            throw ImportError.invalidConfiguration("previewRowLimit must be positive")
        }
        for format in config.dateFormats where format.isEmpty {
            throw ImportError.invalidConfiguration("date formats cannot be empty strings")
        }
    }

    private static func policyDescription(_ policy: InvalidValuePolicy) -> String {
        switch policy {
        case .convertToNull: return "converted to null"
        case .keepOriginal: return "kept as original string"
        case .rejectOperation: return "rejected"
        }
    }

    // MARK: - Inference

    private static func inferType(
        kinds: Set<JSONKind>,
        sourceRows: [[String?]],
        columnIndex: Int,
        config: CSVImportConfig
    ) -> ColumnType {
        guard !kinds.isEmpty else { return .string }
        // An out-of-range integer forces the string representation so its
        // digits are never rounded.
        if kinds.contains(.largeInteger) { return .string }
        if kinds == [.integer] { return .integer }
        if kinds.isSubset(of: [.integer, .decimal]) { return .decimal }
        if kinds == [.boolean] { return .boolean }
        if kinds == [.string] {
            let texts = sourceRows.compactMap { $0[columnIndex] }
            return inferDateType(texts, config: config) ?? .string
        }
        return .string
    }

    /// ISO-8601 (or recorded date formats) only when every value parses.
    /// Inference stays exactly as strict as `ColumnConverter`, so a column is
    /// never inferred as a date that conversion would then fail to parse.
    private static func inferDateType(
        _ values: [String],
        config: CSVImportConfig
    ) -> ColumnType? {
        guard !values.isEmpty else { return nil }
        let trimmed = values.map { $0.trimmingCharacters(in: .whitespaces) }

        if !config.dateFormats.isEmpty {
            let locale = Locale(identifier: config.localeIdentifier ?? "en_US_POSIX")
            let formatters = ColumnParsing.makeDateFormatters(
                formats: config.dateFormats,
                locale: locale
            )
            for formatter in formatters
            where trimmed.allSatisfy({ formatter.date(from: $0) != nil }) {
                return ColumnParsing.isDateTimeFormat(formatter.dateFormat)
                    ? .datetime : .date
            }
            return nil
        }

        let plain = DateFormatter()
        plain.locale = Locale(identifier: "en_US_POSIX")
        plain.dateFormat = "yyyy-MM-dd"
        plain.isLenient = false
        plain.timeZone = TimeZone(secondsFromGMT: 0)
        if trimmed.allSatisfy({ plain.date(from: $0) != nil }) {
            return .date
        }

        let iso = ISO8601DateFormatter()
        iso.timeZone = TimeZone(secondsFromGMT: 0)
        iso.formatOptions = [.withInternetDateTime]
        if trimmed.allSatisfy({ iso.date(from: $0) != nil }) {
            return .datetime
        }
        return nil
    }

    // MARK: - Cells

    /// Converts one JSON value into its preserved source text + kind.
    /// `nil` (absent key) and `NSNull` are both null cells.
    private static func cell(from value: Any?) -> Cell {
        guard let value, !(value is NSNull) else {
            return Cell(text: nil, kind: .null)
        }
        if let string = value as? String {
            return Cell(text: string, kind: .string)
        }
        if let number = value as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() {
                return Cell(text: number.boolValue ? "true" : "false", kind: .boolean)
            }
            if CFNumberIsFloatType(number) {
                return Cell(
                    text: ColumnParsing.canonicalDecimalText(number.doubleValue),
                    kind: .decimal
                )
            }
            let objcType = String(cString: number.objCType)
            if objcType == "Q", number.uint64Value > UInt64(Int64.max) {
                return Cell(text: String(number.uint64Value), kind: .largeInteger)
            }
            return Cell(text: String(number.int64Value), kind: .integer)
        }
        if value is [String: Any] || value is [Any] {
            return Cell(text: compactJSON(value), kind: .nested)
        }
        return Cell(text: String(describing: value), kind: .string)
    }

    /// Deterministic compact JSON text (sorted keys, unescaped slashes).
    private static func compactJSON(_ value: Any) -> String {
        let options: JSONSerialization.WritingOptions = [
            .sortedKeys,
            .withoutEscapingSlashes,
            .fragmentsAllowed
        ]
        if JSONSerialization.isValidJSONObject(value),
           let data = try? JSONSerialization.data(withJSONObject: value, options: options),
           let text = String(data: data, encoding: .utf8) {
            return text
        }
        return String(describing: value)
    }
}
