// DataPrep Studio — Execution (P5): TASK-P5-006 validator snapshot.
//
// The guided-challenge validator compares the *output table* of a completed
// step, never the graph, node order or click history. ExecutionTable is
// internal, so this small public value type is the only supported way to read
// every row without leaking DataFrame/TabularData into UI code.

import Foundation
import Domain

/// One typed cell of a completed result.
///
/// `null` is separate from `.string("")` so challenge checks can prove that
/// missing values stayed NULL instead of being filled with empty strings.
public enum ResultCell: Sendable, Equatable, Hashable {
    case string(String)
    case integer(Int)
    case decimal(Double)
    case boolean(Bool)
    case date(Date)
    case null

    public var isNull: Bool {
        if case .null = self { return true }
        return false
    }

    /// Canonical display form used by challenge checks (`""` stays an empty
    /// string, NULL is excluded by callers that need non-null values).
    public var displayString: String {
        switch self {
        case .string(let text): return text
        case .integer(let number): return String(number)
        case .decimal(let number): return Self.decimalText(number)
        case .boolean(let flag): return flag ? "true" : "false"
        case .date(let date): return Self.dateFormatter.string(from: date)
        case .null: return ""
        }
    }

    public var type: ColumnType? {
        switch self {
        case .string: return .string
        case .integer: return .integer
        case .decimal: return .decimal
        case .boolean: return .boolean
        case .date: return .date
        case .null: return nil
        }
    }

    private static func decimalText(_ value: Double) -> String {
        guard value.isFinite else { return "\(value)" }
        let text = String(value)
        if !text.contains("e") && !text.contains("E") { return text }
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.decimalSeparator = "."
        formatter.maximumFractionDigits = 340
        formatter.minimumFractionDigits = 0
        return formatter.string(from: NSNumber(value: value)) ?? text
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}

/// Every row of a completed step's result, with the exact column specs the
/// challenge validator reads. Read-only by construction.
public struct ResultSnapshot: Sendable, Equatable {
    public let columns: [ColumnSpec]
    public let rows: [[ResultCell]]

    public init(columns: [ColumnSpec], rows: [[ResultCell]]) {
        self.columns = columns
        self.rows = rows
    }

    public var rowCount: Int { rows.count }
    public var columnCount: Int { columns.count }
    public var columnNames: [String] { columns.map(\.name) }

    public func columnIndex(named name: String) -> Int? {
        columns.firstIndex { $0.name == name }
    }

    /// Values of one column in row order (nil column => empty).
    public func values(inColumn name: String) -> [ResultCell] {
        guard let index = columnIndex(named: name) else { return [] }
        return rows.map { $0[index] }
    }
}
