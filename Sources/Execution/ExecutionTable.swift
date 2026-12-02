// DataPrep Studio — Execution (P3): TASK-P3-001.
// Internal typed table + deterministic parsing helpers.
//
// Why a private typed table instead of manipulating DataFrame directly:
// TabularData columns are erased when read, but the executor needs stable
// typed equality, NULL-vs-empty semantics, and a single rebuild path. Every
// public result exposes only handles + value metadata (spec §5.3).
//
// Parsing rules intentionally mirror DataEngine.ColumnConverter where it is
// reachable from another module: `.` decimal, sign/digits integers,
// true/false/yes/no booleans, ISO8601 or yyyy-MM-dd dates in UTC.

import Foundation
import TabularData
import Domain
import DataEngine

// MARK: - Typed value

/// One typed cell. `nil` stays at the array level so NULL and empty string are
/// always distinct.
enum TypedValue: Hashable {
    case string(String)
    case integer(Int)
    case decimal(Double)
    case boolean(Bool)
    case date(Date)

    var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    var numericValue: Double? {
        switch self {
        case .integer(let value): return Double(value)
        case .decimal(let value): return value
        default: return nil
        }
    }

    var booleanValue: Bool? {
        if case .boolean(let value) = self { return value }
        return nil
    }

    var dateValue: Date? {
        if case .date(let value) = self { return value }
        return nil
    }

    var isEmptyString: Bool {
        if case .string(let value) = self { return value.isEmpty }
        return false
    }
}

// MARK: - Table

struct ExecutionColumn {
    let spec: ColumnSpec
    var values: [TypedValue?]

    var name: String { spec.name }

    init(name: String, type: ColumnType, values: [TypedValue?], originalName: String? = nil) {
        self.spec = ColumnSpec(
            name: name,
            type: type,
            originalName: originalName ?? name,
            nullable: true
        )
        self.values = values
    }

    init(spec: ColumnSpec, values: [TypedValue?]) {
        self.spec = spec
        self.values = values
    }
}

/// Immutable-by-convention working table owned by the execution actor.
struct ExecutionTable {
    var columns: [ExecutionColumn]
    var rowCount: Int

    var schema: [ColumnSpec] { columns.map(\.spec) }
    var columnOrder: [String] { columns.map(\.name) }
    var columnCount: Int { columns.count }

    init(columns: [ExecutionColumn], rowCount: Int) {
        self.columns = columns
        self.rowCount = rowCount
    }

    static func make(columns: [ExecutionColumn]) -> ExecutionTable {
        ExecutionTable(columns: columns, rowCount: columns.first?.values.count ?? 0)
    }

    /// Loads a frame plus its metadata. Column order defines the projection;
    /// schema entries supply the type used for typed reads.
    static func load(
        frame: DataFrame,
        schema: [ColumnSpec],
        columnOrder: [String]
    ) throws -> ExecutionTable {
        let order = columnOrder.isEmpty ? schema.map(\.name) : columnOrder

        var specsByName: [String: ColumnSpec] = [:]
        for spec in schema where specsByName[spec.name] == nil {
            specsByName[spec.name] = spec
        }

        var columns: [ExecutionColumn] = []
        var seen: [String] = []
        for name in order {
            guard !seen.contains(name) else {
                throw ExecutionError.invalidConfiguration("Duplicate column '\(name)' in dataset column order.")
            }
            seen.append(name)

            guard let spec = specsByName[name] else {
                throw ExecutionError.invalidConfiguration(
                    "Dataset schema has no entry for column '\(name)'."
                )
            }
            guard frame.containsColumn(name) else {
                throw ExecutionError.invalidConfiguration(
                    "Dataset frame has no column '\(name)'."
                )
            }

            let anyColumn = frame[name]
            var values: [TypedValue?] = []
            values.reserveCapacity(frame.rows.count)
            for index in 0..<frame.rows.count {
                values.append(Self.typedValue(anyColumn[index], as: spec.type))
            }
            columns.append(ExecutionColumn(spec: spec, values: values))
        }
        return ExecutionTable(columns: columns, rowCount: frame.rows.count)
    }

    /// Rebuilds a TabularData frame with the recorded column order.
    func makeFrame() -> DataFrame {
        var frame = DataFrame()
        for column in columns {
            switch column.spec.type {
            case .string:
                frame.append(column: Column<String>(name: column.name, contents: Self.stringContents(column.values)))
            case .integer:
                frame.append(column: Column<Int>(name: column.name, contents: Self.integerContents(column.values)))
            case .decimal:
                frame.append(column: Column<Double>(name: column.name, contents: Self.decimalContents(column.values)))
            case .boolean:
                frame.append(column: Column<Bool>(name: column.name, contents: Self.booleanContents(column.values)))
            case .date, .datetime:
                frame.append(column: Column<Date>(name: column.name, contents: Self.dateContents(column.values)))
            }
        }
        return frame
    }

    func columnIndex(named name: String) -> Int? {
        columns.firstIndex { $0.name == name }
    }

    /// Subsets rows (indices must be valid and already in the desired order).
    func selecting(rows indices: [Int]) -> ExecutionTable {
        let projected = columns.map { column in
            ExecutionColumn(spec: column.spec, values: indices.map { column.values[$0] })
        }
        return ExecutionTable(columns: projected, rowCount: indices.count)
    }

    func replacingColumn(at index: Int, with column: ExecutionColumn) -> ExecutionTable {
        var copy = self
        copy.columns[index] = column
        return copy
    }

    // MARK: Typed reads / writes

    private static func typedValue(_ raw: Any?, as type: ColumnType) -> TypedValue? {
        guard let raw else { return nil }
        switch type {
        case .string:
            return (raw as? String).map(TypedValue.string)
        case .integer:
            return (raw as? Int).map(TypedValue.integer)
        case .decimal:
            return (raw as? Double).map(TypedValue.decimal)
        case .boolean:
            return (raw as? Bool).map(TypedValue.boolean)
        case .date, .datetime:
            return (raw as? Date).map(TypedValue.date)
        }
    }

    private static func stringContents(_ values: [TypedValue?]) -> [String?] {
        values.map { value in
            guard let value, case .string(let text) = value else { return nil }
            return text
        }
    }

    private static func integerContents(_ values: [TypedValue?]) -> [Int?] {
        values.map { value in
            guard let value, case .integer(let number) = value else { return nil }
            return number
        }
    }

    private static func decimalContents(_ values: [TypedValue?]) -> [Double?] {
        values.map { value in
            guard let value, case .decimal(let number) = value else { return nil }
            return number
        }
    }

    private static func booleanContents(_ values: [TypedValue?]) -> [Bool?] {
        values.map { value in
            guard let value, case .boolean(let flag) = value else { return nil }
            return flag
        }
    }

    private static func dateContents(_ values: [TypedValue?]) -> [Date?] {
        values.map { value in
            guard let value, case .date(let date) = value else { return nil }
            return date
        }
    }
}

// MARK: - Deterministic value parsing / rendering

enum ExecutionValueCodec {
    static let posixLocale = Locale(identifier: "en_US_POSIX")
    static let utc = TimeZone(secondsFromGMT: 0)

    /// Renders a typed value to the string form used as the starting point for
    /// type conversion.
    static func render(_ value: TypedValue) -> String {
        switch value {
        case .string(let text): return text
        case .integer(let number): return String(number)
        case .decimal(let number): return renderDecimal(number)
        case .boolean(let flag): return flag ? "true" : "false"
        case .date(let date): return renderDate(date)
        }
    }

    static func renderDate(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = utc
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    static func renderDecimal(_ value: Double) -> String {
        let shortest = String(value)
        guard shortest.contains("e") || shortest.contains("E") else { return shortest }
        // Plain decimal fallback for exponent notation so the strict parser
        // below can read the rendering back (deterministic locale-independent).
        let formatter = NumberFormatter()
        formatter.locale = posixLocale
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.decimalSeparator = "."
        formatter.maximumFractionDigits = 340
        formatter.minimumFractionDigits = 0
        if let text = formatter.string(from: NSNumber(value: value)) {
            return text.replacingOccurrences(of: ",", with: "")
        }
        return shortest
    }

    /// Parses a string as `type`. Returns nil on invalid input.
    /// - `dateFormat`: optional extra DateFormatter pattern (UTC, POSIX).
    static func parse(_ raw: String, as type: ColumnType, dateFormat: String? = nil) -> TypedValue? {
        switch type {
        case .string:
            return .string(raw)
        case .integer:
            return parseInteger(raw).map(TypedValue.integer)
        case .decimal:
            return parseDecimal(raw).map(TypedValue.decimal)
        case .boolean:
            return parseBoolean(raw).map(TypedValue.boolean)
        case .date, .datetime:
            return DateParser(additionalFormat: dateFormat).parse(raw).map(TypedValue.date)
        }
    }

    static func parseInteger(_ raw: String) -> Int? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        var sign = ""
        if let first = text.first, first == "+" || first == "-" {
            sign = String(first)
            text.removeFirst()
        }
        guard !text.isEmpty,
              text.allSatisfy({ $0.isASCII && $0.isNumber })
        else { return nil }
        return Int((sign == "-" ? "-" : "") + text)
    }

    static func parseDecimal(_ raw: String) -> Double? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        var sign = ""
        if let first = text.first, first == "+" || first == "-" {
            sign = String(first)
            text.removeFirst()
        }
        guard !text.isEmpty else { return nil }

        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2 else { return nil }
        let integerPart = parts[0]
        let fractionPart: Substring? = parts.count == 2 ? parts[1] : nil

        guard integerPart.isEmpty || integerPart.allSatisfy({ $0.isASCII && $0.isNumber }) else {
            return nil
        }
        if let fractionPart {
            guard !fractionPart.isEmpty,
                  fractionPart.allSatisfy({ $0.isASCII && $0.isNumber })
            else { return nil }
        }
        guard !integerPart.isEmpty || fractionPart != nil else { return nil }

        let integerText = integerPart.isEmpty ? "0" : String(integerPart)
        let normalized = sign + integerText + (fractionPart.map { "." + String($0) } ?? "")
        guard let value = Double(normalized), value.isFinite else { return nil }
        return value
    }

    static func parseBoolean(_ raw: String) -> Bool? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "true", "yes": return true
        case "false", "no": return false
        default: return nil
        }
    }
}

/// Date parsing in UTC. Tries the caller-supplied pattern first, then ISO8601
/// (with and without fractional seconds), then `yyyy-MM-dd` (UTC midnight).
struct DateParser {
    private let additionalFormatters: [DateFormatter]
    private let iso: ISO8601DateFormatter
    private let isoFractional: ISO8601DateFormatter
    private let plainDate: DateFormatter

    init(additionalFormat: String?) {
        var formatters: [DateFormatter] = []
        if let additionalFormat, !additionalFormat.isEmpty {
            formatters.append(Self.makeFormatter(format: additionalFormat))
        }
        self.additionalFormatters = formatters

        let iso = ISO8601DateFormatter()
        iso.timeZone = ExecutionValueCodec.utc
        iso.formatOptions = [.withInternetDateTime]
        self.iso = iso

        let fractional = ISO8601DateFormatter()
        fractional.timeZone = ExecutionValueCodec.utc
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        self.isoFractional = fractional

        self.plainDate = Self.makeFormatter(format: "yyyy-MM-dd")
    }

    func parse(_ raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        for formatter in additionalFormatters {
            if let date = formatter.date(from: trimmed) { return date }
        }
        if let date = iso.date(from: trimmed) { return date }
        if let date = isoFractional.date(from: trimmed) { return date }
        return plainDate.date(from: trimmed)
    }

    private static func makeFormatter(format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = ExecutionValueCodec.posixLocale
        formatter.timeZone = ExecutionValueCodec.utc
        formatter.dateFormat = format
        formatter.isLenient = false
        return formatter
    }
}

// MARK: - Constants

/// Framework-independent literals used by more than one executor file.
enum ExecutionConstants {
    /// Suffix appended repeatedly until a right-side join column name is free.
    static let rightColumnSuffix = "_right"
    /// Base name of the union provenance column.
    static let provenanceBaseName = "_source"
    /// Prefix of provenance values: `input_1`, `input_2`, ...
    static let provenanceValuePrefix = "input_"
}
