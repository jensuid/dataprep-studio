// DataPrep Studio — Data Engine (P2): preview query contract (spec §3.5, §4.3).
// Preview filtering/sorting/searching is a view-only operation: it never
// mutates the stored frame or its row order. Row identity is the stable
// source row index carried in PreviewPage.rowIDs.

import Foundation
import TabularData
import Domain

/// Column projection for a preview page. Order is preserved.
public struct PreviewProjection: Codable, Equatable, Sendable {
    public var columnNames: [String]

    public init(_ columnNames: [String]) {
        self.columnNames = columnNames
    }
}

/// One preview-only filter condition. Conditions are AND-combined.
///
/// Null semantics (documented contract):
/// - `equals`/`notEquals`/ordering operators never match null values.
/// - Use `isNull` / `isNotNull` to test null explicitly.
/// - `contains`/`startsWith`/`endsWith`/`isEmpty`/`isNotEmpty` require a string column.
public struct PreviewFilter: Codable, Equatable, Sendable {
    public var column: String
    public var op: FilterOperator
    /// Comparison value; ignored by isNull/isNotNull/isEmpty/isNotEmpty.
    public var value: String?

    public init(column: String, op: FilterOperator, value: String? = nil) {
        self.column = column
        self.op = op
        self.value = value
    }
}

/// Preview-only sort direction.
public enum PreviewSortDirection: String, Codable, Sendable {
    case ascending
    case descending
}

/// Preview-only sort. Ties keep source order (stable), so sorting never
/// changes the stored dataset order (spec §3.5).
public struct PreviewSort: Codable, Equatable, Sendable {
    public var column: String
    public var direction: PreviewSortDirection

    public init(column: String, direction: PreviewSortDirection = .ascending) {
        self.column = column
        self.direction = direction
    }
}

/// Case-insensitive substring search over projected columns (or an explicit
/// subset). Applied after filters, before sorting.
public struct PreviewSearch: Codable, Equatable, Sendable {
    public var query: String
    /// Columns to search; nil means the projected columns.
    public var columnNames: [String]?

    public init(query: String, columnNames: [String]? = nil) {
        self.query = query
        self.columnNames = columnNames
    }
}

/// Complete preview request. Deterministic order of operations:
/// filter → search → stable sort → offset/limit.
public struct PreviewQuery: Codable, Equatable, Sendable {
    public var projection: PreviewProjection?
    public var filters: [PreviewFilter]
    public var search: PreviewSearch?
    public var sort: PreviewSort?
    public var offset: Int
    public var limit: Int

    public init(
        projection: PreviewProjection? = nil,
        filters: [PreviewFilter] = [],
        search: PreviewSearch? = nil,
        sort: PreviewSort? = nil,
        offset: Int = 0,
        limit: Int = 100
    ) {
        self.projection = projection
        self.filters = filters
        self.search = search
        self.sort = sort
        self.offset = offset
        self.limit = limit
    }
}

/// Typed preview value used for filtering/sorting without string round-trips.
enum PreviewValue {
    case integer(Int)
    case decimal(Double)
    case boolean(Bool)
    case date(Date)
    case string(String)
}

/// Evaluates a PreviewQuery against a frame and returns stable source row
/// indices plus the projected columns. Never mutates the input frame.
struct PreviewQueryEvaluator {
    let config: CSVImportConfig

    func evaluate(
        frame: DataFrame,
        schema: [ColumnSpec],
        query: PreviewQuery,
        maxRows: Int
    ) throws -> (rowIndices: [Int], columns: [String], totalRows: Int) {
        guard query.offset >= 0 else {
            throw EngineError.invalidOperation("Preview offset must be >= 0")
        }
        guard query.limit > 0 else {
            throw EngineError.invalidOperation("Preview limit must be > 0")
        }

        let schemaByName = Dictionary(schema.map { ($0.name, $0) }, uniquingKeysWith: { _, last in last })
        let columns = try resolveProjection(query.projection, schema: schema, frame: frame)
        let rowCount = frame.rows.count

        var indices = Array(0..<rowCount)

        for filter in query.filters {
            guard let spec = schemaByName[filter.column], frame.containsColumn(filter.column) else {
                throw EngineError.columnNotFound(filter.column)
            }
            try validate(filter: filter, spec: spec)
            indices = indices.filter { rowIndex in
                matches(filter: filter, frame: frame, spec: spec, rowIndex: rowIndex)
            }
        }

        if let search = query.search, !search.query.isEmpty {
            let searchColumns = try resolveSearchColumns(search, projected: columns, schema: schema, frame: frame)
            let needle = search.query.lowercased()
            indices = indices.filter { rowIndex in
                searchColumns.contains { column in
                    guard let value = stringValue(frame: frame, column: column, rowIndex: rowIndex, schemaByName: schemaByName) else {
                        return false
                    }
                    return value.lowercased().contains(needle)
                }
            }
        }

        if let sort = query.sort {
            guard let spec = schemaByName[sort.column], frame.containsColumn(sort.column) else {
                throw EngineError.columnNotFound(sort.column)
            }
            indices = stableSort(indices, frame: frame, spec: spec, sort: sort)
        }

        let totalRows = indices.count
        let safeLimit = min(query.limit, maxRows)
        guard query.offset < totalRows else {
            return ([], columns, totalRows)
        }
        let end = min(query.offset + safeLimit, totalRows)
        return (Array(indices[query.offset..<end]), columns, totalRows)
    }

    // MARK: - Projection

    private func resolveProjection(
        _ projection: PreviewProjection?,
        schema: [ColumnSpec],
        frame: DataFrame
    ) throws -> [String] {
        let names = projection?.columnNames ?? schema.map(\.name)
        guard !names.isEmpty else {
            throw EngineError.invalidOperation("Preview projection must contain at least one column")
        }
        var seen = Set<String>()
        for name in names {
            guard frame.containsColumn(name) else {
                throw EngineError.columnNotFound(name)
            }
            guard seen.insert(name).inserted else {
                throw EngineError.invalidOperation("Duplicate preview column '\(name)'")
            }
        }
        return names
    }

    private func resolveSearchColumns(
        _ search: PreviewSearch,
        projected: [String],
        schema: [ColumnSpec],
        frame: DataFrame
    ) throws -> [String] {
        let names = search.columnNames ?? projected
        for name in names {
            guard frame.containsColumn(name) else {
                throw EngineError.columnNotFound(name)
            }
        }
        return names
    }

    // MARK: - Filtering

    private func validate(filter: PreviewFilter, spec: ColumnSpec) throws {
        switch filter.op {
        case .contains, .startsWith, .endsWith, .isEmpty, .isNotEmpty:
            guard spec.type == .string else {
                throw EngineError.invalidOperation(
                    "Operator '\(filter.op.rawValue)' requires a string column"
                )
            }
        case .greaterThan, .greaterThanOrEqual, .lessThan, .lessThanOrEqual:
            guard spec.type == .integer || spec.type == .decimal || spec.type == .date || spec.type == .datetime else {
                throw EngineError.invalidOperation(
                    "Operator '\(filter.op.rawValue)' requires a numeric or date column"
                )
            }
        case .equals, .notEquals, .isNull, .isNotNull:
            break
        }

        switch filter.op {
        case .equals, .notEquals, .contains, .startsWith, .endsWith,
             .greaterThan, .greaterThanOrEqual, .lessThan, .lessThanOrEqual:
            guard filter.value != nil else {
                throw EngineError.invalidOperation(
                    "Operator '\(filter.op.rawValue)' requires a value"
                )
            }
        case .isNull, .isNotNull, .isEmpty, .isNotEmpty:
            break
        }
    }

    private func matches(
        filter: PreviewFilter,
        frame: DataFrame,
        spec: ColumnSpec,
        rowIndex: Int
    ) -> Bool {
        let value = typedValue(frame: frame, column: spec.name, type: spec.type, rowIndex: rowIndex)

        switch filter.op {
        case .isNull:
            return value == nil
        case .isNotNull:
            return value != nil
        case .isEmpty:
            if case .string(let text)? = value { return text.isEmpty }
            return false
        case .isNotEmpty:
            if case .string(let text)? = value { return !text.isEmpty }
            return false
        case .equals, .notEquals, .contains, .startsWith, .endsWith,
             .greaterThan, .greaterThanOrEqual, .lessThan, .lessThanOrEqual:
            guard let value else { return false }
            return matchesValue(filter: filter, value: value)
        }
    }

    private func matchesValue(filter: PreviewFilter, value: PreviewValue) -> Bool {
        let needle = filter.value ?? ""
        switch filter.op {
        case .equals, .notEquals:
            let equal: Bool
            switch value {
            case .string(let text):
                equal = text == needle
            case .boolean(let flag):
                equal = parseBoolean(needle) == flag
            case .integer, .decimal, .date:
                equal = compare(value: value, needle: needle).map { $0 == 0 } ?? false
            }
            return filter.op == .equals ? equal : !equal

        case .contains, .startsWith, .endsWith:
            guard case .string(let text) = value else { return false }
            let haystack = text.lowercased()
            let needleLower = needle.lowercased()
            switch filter.op {
            case .contains: return haystack.contains(needleLower)
            case .startsWith: return haystack.hasPrefix(needleLower)
            default: return haystack.hasSuffix(needleLower)
            }

        case .greaterThan, .greaterThanOrEqual, .lessThan, .lessThanOrEqual:
            guard let comparison = compare(value: value, needle: needle) else { return false }
            switch filter.op {
            case .greaterThan: return comparison > 0
            case .greaterThanOrEqual: return comparison >= 0
            case .lessThan: return comparison < 0
            default: return comparison <= 0
            }

        default:
            return false
        }
    }

    // MARK: - Sorting

    /// Stable sort: rows keep their original relative order on ties.
    private func stableSort(
        _ indices: [Int],
        frame: DataFrame,
        spec: ColumnSpec,
        sort: PreviewSort
    ) -> [Int] {
        let decorated = indices.map { index in
            (index: index, value: typedValue(frame: frame, column: spec.name, type: spec.type, rowIndex: index))
        }
        let sorted = decorated.sorted { lhs, rhs in
            // Nulls always sort last, independent of direction.
            switch (lhs.value, rhs.value) {
            case (nil, nil):
                return lhs.index < rhs.index
            case (nil, _):
                return false
            case (_, nil):
                return true
            case let (left?, right?):
                let comparison = compareValues(left, right)
                if comparison == 0 {
                    return lhs.index < rhs.index
                }
                return sort.direction == .ascending ? comparison < 0 : comparison > 0
            }
        }
        return sorted.map(\.index)
    }

    private func compareValues(_ lhs: PreviewValue, _ rhs: PreviewValue) -> Int {
        switch (lhs, rhs) {
        case let (.integer(a), .integer(b)):
            return a == b ? 0 : (a < b ? -1 : 1)
        case let (.decimal(a), .decimal(b)):
            return a == b ? 0 : (a < b ? -1 : 1)
        case let (.boolean(a), .boolean(b)):
            if a == b { return 0 }
            return a ? 1 : -1
        case let (.date(a), .date(b)):
            return a == b ? 0 : (a < b ? -1 : 1)
        case let (.string(a), .string(b)):
            let result = a.lowercased().compare(b.lowercased())
            if result != .orderedSame { return result == .orderedAscending ? -1 : 1 }
            return a == b ? 0 : (a < b ? -1 : 1)
        default:
            return 0
        }
    }

    // MARK: - Values

    private func typedValue(
        frame: DataFrame,
        column: String,
        type: ColumnType,
        rowIndex: Int
    ) -> PreviewValue? {
        guard frame.containsColumn(column) else { return nil }
        let anyColumn = frame[column]
        switch type {
        case .integer:
            if anyColumn.wrappedElementType == Int.self,
               let value = frame[column, Int.self][rowIndex] { return .integer(value) }
        case .decimal:
            if anyColumn.wrappedElementType == Double.self,
               let value = frame[column, Double.self][rowIndex] { return .decimal(value) }
        case .boolean:
            if anyColumn.wrappedElementType == Bool.self,
               let value = frame[column, Bool.self][rowIndex] { return .boolean(value) }
        case .date, .datetime:
            if anyColumn.wrappedElementType == Date.self,
               let value = frame[column, Date.self][rowIndex] { return .date(value) }
        case .string:
            if anyColumn.wrappedElementType == String.self,
               let value = frame[column, String.self][rowIndex] { return .string(value) }
        }
        return nil
    }

    private func stringValue(
        frame: DataFrame,
        column: String,
        rowIndex: Int,
        schemaByName: [String: ColumnSpec]
    ) -> String? {
        guard let spec = schemaByName[column] else { return nil }
        switch typedValue(frame: frame, column: column, type: spec.type, rowIndex: rowIndex) {
        case .string(let text): return text
        case .integer(let number): return String(number)
        case .decimal(let number): return String(number)
        case .boolean(let flag): return flag ? "true" : "false"
        case .date(let date): return ISO8601DateFormatter().string(from: date)
        case nil: return nil
        }
    }

    // MARK: - Comparison values

    private func compare(value: PreviewValue, needle: String) -> Int? {
        switch value {
        case .integer(let number):
            guard let other = ColumnParsing.parseInteger(
                needle,
                decimalSeparator: config.decimalSeparator,
                thousandsSeparator: config.thousandsSeparator
            ) else { return nil }
            return number == other ? 0 : (number < other ? -1 : 1)
        case .decimal(let number):
            guard let other = ColumnParsing.parseDecimal(
                needle,
                decimalSeparator: config.decimalSeparator,
                thousandsSeparator: config.thousandsSeparator
            ) else { return nil }
            return number == other ? 0 : (number < other ? -1 : 1)
        case .date(let date):
            guard let other = parseDate(needle) else { return nil }
            return date == other ? 0 : (date < other ? -1 : 1)
        case .boolean, .string:
            return nil
        }
    }

    private func parseBoolean(_ text: String) -> Bool? {
        ColumnParsing.parseBoolean(text)
    }

    private func parseDate(_ text: String) -> Date? {
        let formatters = ColumnParsing.makeDateFormatters(
            formats: config.dateFormats,
            locale: Locale(identifier: config.localeIdentifier ?? "en_US_POSIX")
        )
        if !formatters.isEmpty {
            return ColumnParsing.parseDate(text, formatters: formatters)
        }
        let iso = ISO8601DateFormatter()
        iso.timeZone = TimeZone(secondsFromGMT: 0)
        if let date = iso.date(from: text) { return date }
        let plain = DateFormatter()
        plain.locale = Locale(identifier: "en_US_POSIX")
        plain.dateFormat = "yyyy-MM-dd"
        plain.timeZone = TimeZone(secondsFromGMT: 0)
        return plain.date(from: text)
    }
}
