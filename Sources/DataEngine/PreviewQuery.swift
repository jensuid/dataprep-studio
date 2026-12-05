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
///
/// Performance contract (TASK-P6-006): the request constants (filter needles,
/// search text) are parsed once, and every column the request touches is
/// decoded into a typed array once, instead of re-reading the erased DataFrame
/// and re-parsing the same needle for every row. Sort keys are precomputed and
/// the comparator is total (ties by source index), so ordering is unchanged.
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

        // --- validate in the documented order (filters → search → sort) and
        // prepare each filter's constant exactly once.
        var preparedFilters: [PreparedFilter] = []
        preparedFilters.reserveCapacity(query.filters.count)
        for filter in query.filters {
            guard let spec = schemaByName[filter.column], frame.containsColumn(filter.column) else {
                throw EngineError.columnNotFound(filter.column)
            }
            try validate(filter: filter, spec: spec)
            preparedFilters.append(PreparedFilter(
                filter: filter,
                spec: spec,
                constant: prepare(filter: filter, spec: spec)
            ))
        }

        var searchColumns: [String] = []
        if let search = query.search, !search.query.isEmpty {
            searchColumns = try resolveSearchColumns(
                search, projected: columns, schema: schema, frame: frame
            )
        }

        var sortSpec: ColumnSpec?
        if let sort = query.sort {
            guard let spec = schemaByName[sort.column], frame.containsColumn(sort.column) else {
                throw EngineError.columnNotFound(sort.column)
            }
            sortSpec = spec
        }

        // --- decode every needed column once (typed arrays).
        var needed = Set(preparedFilters.map(\.filter.column))
        needed.formUnion(searchColumns)
        if let sort = query.sort { needed.insert(sort.column) }
        var valuesByColumn: [String: [PreviewValue?]] = [:]
        for column in needed {
            guard let spec = schemaByName[column] else { continue }
            valuesByColumn[column] = typedValues(
                frame: frame, column: column, type: spec.type
            )
        }

        // --- filter (AND) in a single row pass. Each filter's typed array is
        // captured once so the row loop does no dictionary lookups.
        let filterInputs = preparedFilters.map { prepared in
            (prepared: prepared, values: valuesByColumn[prepared.spec.name] ?? [])
        }
        var indices: [Int] = []
        indices.reserveCapacity(rowCount)
        for rowIndex in 0..<rowCount {
            var include = true
            for input in filterInputs {
                if !matches(prepared: input.prepared, value: input.values[rowIndex]) {
                    include = false
                    break
                }
            }
            if include { indices.append(rowIndex) }
        }

        // --- case-insensitive substring search over the projected columns.
        if let search = query.search, !search.query.isEmpty {
            let needle = search.query.lowercased()
            let iso = ISO8601DateFormatter()
            indices = indices.filter { rowIndex in
                searchColumns.contains { column in
                    guard let value = valuesByColumn[column]?[rowIndex] ?? nil,
                          let text = searchText(value, iso: iso) else { return false }
                    return text.lowercased().contains(needle)
                }
            }
        }

        // --- stable sort on precomputed keys (nulls last, ties by source index).
        if let sort = query.sort, let spec = sortSpec {
            indices = sortedIndices(
                indices,
                values: valuesByColumn[spec.name] ?? [],
                spec: spec,
                sort: sort
            )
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

    /// A request constant parsed once (never per row).
    private enum FilterConstant {
        case integer(Int)
        case decimal(Double)
        case date(Date)
        case boolean(Bool)
        case text(String)
        case lowercased(String)
        case invalid
    }

    private struct PreparedFilter {
        let filter: PreviewFilter
        let spec: ColumnSpec
        let constant: FilterConstant?
    }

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

    private func prepare(filter: PreviewFilter, spec: ColumnSpec) -> FilterConstant? {
        let needle = filter.value ?? ""
        switch filter.op {
        case .isNull, .isNotNull, .isEmpty, .isNotEmpty:
            return nil

        case .contains, .startsWith, .endsWith:
            return .lowercased(needle.lowercased())

        case .equals, .notEquals:
            switch spec.type {
            case .string:
                return .text(needle)
            case .boolean:
                return parseBoolean(needle).map(FilterConstant.boolean) ?? .invalid
            case .integer:
                return ColumnParsing.parseInteger(
                    needle,
                    decimalSeparator: config.decimalSeparator,
                    thousandsSeparator: config.thousandsSeparator
                ).map(FilterConstant.integer) ?? .invalid
            case .decimal:
                return ColumnParsing.parseDecimal(
                    needle,
                    decimalSeparator: config.decimalSeparator,
                    thousandsSeparator: config.thousandsSeparator
                ).map(FilterConstant.decimal) ?? .invalid
            case .date, .datetime:
                return parseDate(needle).map(FilterConstant.date) ?? .invalid
            }

        case .greaterThan, .greaterThanOrEqual, .lessThan, .lessThanOrEqual:
            switch spec.type {
            case .integer:
                return ColumnParsing.parseInteger(
                    needle,
                    decimalSeparator: config.decimalSeparator,
                    thousandsSeparator: config.thousandsSeparator
                ).map(FilterConstant.integer) ?? .invalid
            case .decimal:
                return ColumnParsing.parseDecimal(
                    needle,
                    decimalSeparator: config.decimalSeparator,
                    thousandsSeparator: config.thousandsSeparator
                ).map(FilterConstant.decimal) ?? .invalid
            case .date, .datetime:
                return parseDate(needle).map(FilterConstant.date) ?? .invalid
            case .boolean, .string:
                return .invalid
            }
        }
    }

    private func matches(prepared: PreparedFilter, value: PreviewValue?) -> Bool {
        let filter = prepared.filter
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
        case .equals, .notEquals:
            guard let value else { return false }
            let equal: Bool
            switch (value, prepared.constant) {
            case let (.string(text), .text(needle)):
                equal = text == needle
            case let (.boolean(flag), .boolean(expected)):
                equal = flag == expected
            case let (.integer(lhs), .integer(rhs)):
                equal = lhs == rhs
            case let (.decimal(lhs), .decimal(rhs)):
                equal = lhs == rhs
            case let (.date(lhs), .date(rhs)):
                equal = lhs == rhs
            default:
                equal = false
            }
            return filter.op == .equals ? equal : !equal

        case .contains, .startsWith, .endsWith:
            guard case .string(let text) = value,
                  case .lowercased(let needle)? = prepared.constant else { return false }
            let haystack = text.lowercased()
            switch filter.op {
            case .contains: return haystack.contains(needle)
            case .startsWith: return haystack.hasPrefix(needle)
            default: return haystack.hasSuffix(needle)
            }

        case .greaterThan, .greaterThanOrEqual, .lessThan, .lessThanOrEqual:
            guard let value, let comparison = compare(value: value, constant: prepared.constant) else {
                return false
            }
            switch filter.op {
            case .greaterThan: return comparison > 0
            case .greaterThanOrEqual: return comparison >= 0
            case .lessThan: return comparison < 0
            default: return comparison <= 0
            }
        }
    }

    private func compare(value: PreviewValue, constant: FilterConstant?) -> Int? {
        guard let constant else { return nil }
        switch (value, constant) {
        case let (.integer(lhs), .integer(rhs)):
            return lhs == rhs ? 0 : (lhs < rhs ? -1 : 1)
        case let (.decimal(lhs), .decimal(rhs)):
            return lhs == rhs ? 0 : (lhs < rhs ? -1 : 1)
        case let (.date(lhs), .date(rhs)):
            return lhs == rhs ? 0 : (lhs < rhs ? -1 : 1)
        default:
            return nil
        }
    }

    // MARK: - Sorting

    /// Stable sort with a total order: nulls always sort last (independent of
    /// direction) and ties keep source order. Keys are copied into a compact
    /// typed array first: `PreviewValue` carries a String payload, so comparing
    /// it per comparison would add ARC traffic to every numeric comparison
    /// (measured: 1M-row filter+sort 22 s before, 15 s with a plain enum cache,
    /// <2 s with compact keys).
    private func sortedIndices(
        _ indices: [Int],
        values: [PreviewValue?],
        spec: ColumnSpec,
        sort: PreviewSort
    ) -> [Int] {
        let ascending = sort.direction == .ascending
        switch spec.type {
        case .integer:
            let keys: [Int?] = values.map { value in
                if case .integer(let number)? = value { return number }
                return nil
            }
            return sortedByComparable(indices, keys: keys, ascending: ascending)

        case .decimal:
            let keys: [Double?] = values.map { value in
                if case .decimal(let number)? = value { return number }
                return nil
            }
            return sortedByComparable(indices, keys: keys, ascending: ascending)

        case .boolean:
            // Bool is not Comparable; 0/1 preserves false < true.
            let keys: [Int?] = values.map { value in
                if case .boolean(let flag)? = value { return flag ? 1 : 0 }
                return nil
            }
            return sortedByComparable(indices, keys: keys, ascending: ascending)

        case .date, .datetime:
            let keys: [Date?] = values.map { value in
                if case .date(let date)? = value { return date }
                return nil
            }
            return sortedByComparable(indices, keys: keys, ascending: ascending)

        case .string:
            let keys: [String?] = values.map { value in
                if case .string(let text)? = value { return text }
                return nil
            }
            let lowered: [String] = keys.map { $0?.lowercased() ?? "" }
            return indices.sorted { lhs, rhs in
                switch (keys[lhs], keys[rhs]) {
                case (nil, nil):
                    return lhs < rhs
                case (nil, _):
                    return false
                case (_, nil):
                    return true
                case let (left?, right?):
                    let comparison = compareStrings(left, right, lowered[lhs], lowered[rhs])
                    if comparison == 0 { return lhs < rhs }
                    return ascending ? comparison < 0 : comparison > 0
                }
            }
        }
    }

    /// Nulls last, direction-aware, ties by source index. `T` is a value type
    /// (`Int`, `Double`, `Date`), so comparisons do no reference counting.
    private func sortedByComparable<T: Comparable>(
        _ indices: [Int],
        keys: [T?],
        ascending: Bool
    ) -> [Int] {
        indices.sorted { lhs, rhs in
            switch (keys[lhs], keys[rhs]) {
            case (nil, nil):
                return lhs < rhs
            case (nil, _):
                return false
            case (_, nil):
                return true
            case let (left?, right?):
                if left == right { return lhs < rhs }
                return ascending ? left < right : right < left
            }
        }
    }

    /// Case-insensitive compare first, then the raw (case-sensitive) order as a
    /// tie-break — identical to the pre-optimisation contract.
    private func compareStrings(
        _ lhs: String,
        _ rhs: String,
        _ lhsLower: String,
        _ rhsLower: String
    ) -> Int {
        let result = lhsLower.compare(rhsLower)
        if result != .orderedSame { return result == .orderedAscending ? -1 : 1 }
        return lhs == rhs ? 0 : (lhs < rhs ? -1 : 1)
    }

    // MARK: - Values

    /// Decodes one column into typed preview values once (single pass).
    private func typedValues(
        frame: DataFrame,
        column: String,
        type: ColumnType
    ) -> [PreviewValue?] {
        guard frame.containsColumn(column) else { return [] }
        let rowCount = frame.rows.count
        var result: [PreviewValue?] = []
        result.reserveCapacity(rowCount)

        switch type {
        case .integer:
            guard frame[column].wrappedElementType == Int.self else {
                return Array(repeating: nil, count: rowCount)
            }
            let typed = frame[column, Int.self]
            for index in 0..<rowCount {
                result.append(typed[index].map(PreviewValue.integer))
            }
        case .decimal:
            guard frame[column].wrappedElementType == Double.self else {
                return Array(repeating: nil, count: rowCount)
            }
            let typed = frame[column, Double.self]
            for index in 0..<rowCount {
                result.append(typed[index].map(PreviewValue.decimal))
            }
        case .boolean:
            guard frame[column].wrappedElementType == Bool.self else {
                return Array(repeating: nil, count: rowCount)
            }
            let typed = frame[column, Bool.self]
            for index in 0..<rowCount {
                result.append(typed[index].map(PreviewValue.boolean))
            }
        case .date, .datetime:
            guard frame[column].wrappedElementType == Date.self else {
                return Array(repeating: nil, count: rowCount)
            }
            let typed = frame[column, Date.self]
            for index in 0..<rowCount {
                result.append(typed[index].map(PreviewValue.date))
            }
        case .string:
            guard frame[column].wrappedElementType == String.self else {
                return Array(repeating: nil, count: rowCount)
            }
            let typed = frame[column, String.self]
            for index in 0..<rowCount {
                result.append(typed[index].map(PreviewValue.string))
            }
        }
        return result
    }

    /// Display text used by search (same rendering as before).
    private func searchText(_ value: PreviewValue, iso: ISO8601DateFormatter) -> String? {
        switch value {
        case .string(let text): return text
        case .integer(let number): return String(number)
        case .decimal(let number): return String(number)
        case .boolean(let flag): return flag ? "true" : "false"
        case .date(let date): return iso.string(from: date)
        }
    }

    // MARK: - Comparison values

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
