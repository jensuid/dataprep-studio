// DataPrep Studio — Data Engine (P2): paginated preview page generation.
// Bounded rows for Explore view; never instantiate full dataset as SwiftUI rows.
//
// Spec §3.5: preview and profile tabs; bounded result sets.

import Foundation
import TabularData
import Domain

/// Generates bounded preview pages from a DataFrame.
/// Uses column-slice subscript for efficient access (O(pageSize) per page).
public struct PreviewPageGenerator: Sendable {

    public init() {}

    /// Generate a preview page for a contiguous range.
    /// - Returns: Array of rows, each row is an array of string values in column order.
    public func generatePage(
        frame: DataFrame,
        schema: [ColumnSpec],
        columnOrder: [String],
        offset: Int,
        limit: Int
    ) -> [[String]] {
        let rowCount = frame.rows.count
        guard offset < rowCount else { return [] }
        let safeLimit = min(limit, rowCount - offset)
        return render(
            frame: frame,
            schema: schema,
            columns: columnOrder,
            rowIndices: Array(offset..<(offset + safeLimit))
        )
    }

    /// Render an explicit, already-ordered set of source row indices.
    /// Used by the preview-query path (filter/sort/search applied beforehand).
    public func render(
        frame: DataFrame,
        schema: [ColumnSpec],
        columns: [String],
        rowIndices: [Int]
    ) -> [[String]] {
        let schemaByName = Dictionary(schema.map { ($0.name, $0) }, uniquingKeysWith: { _, last in last })
        var rows: [[String]] = []
        rows.reserveCapacity(rowIndices.count)
        for rowIndex in rowIndices {
            var row: [String] = []
            row.reserveCapacity(columns.count)
            for columnName in columns {
                row.append(stringValue(
                    frame: frame,
                    columnName: columnName,
                    rowIndex: rowIndex,
                    spec: schemaByName[columnName]
                ))
            }
            rows.append(row)
        }
        return rows
    }

    // MARK: - Value extraction

    private func stringValue(
        frame: DataFrame,
        columnName: String,
        rowIndex: Int,
        spec: ColumnSpec?
    ) -> String {
        guard frame.containsColumn(columnName) else { return "" }

        let colType = spec?.type
        switch colType {
        case .integer:
            if let col = typedColumn(frame, columnName, Int.self),
               let v = col[rowIndex] { return String(v) }
        case .decimal:
            if let col = typedColumn(frame, columnName, Double.self),
               let v = col[rowIndex] { return formatDouble(v) }
        case .boolean:
            if let col = typedColumn(frame, columnName, Bool.self),
               let v = col[rowIndex] { return v ? "true" : "false" }
        case .date, .datetime:
            if let col = typedColumn(frame, columnName, Date.self),
               let v = col[rowIndex] { return ISO8601DateFormatter().string(from: v) }
        case .string, .none:
            if let col = typedColumn(frame, columnName, String.self),
               let v = col[rowIndex] { return v }
        }

        // Fallback: AnyColumn string representation
        let anyCol = frame[columnName]
        return anyCol[rowIndex].map { String(describing: $0) } ?? ""
    }

    /// Safely access a typed column, returning nil if the column is missing or has wrong type.
    private func typedColumn<T>(_ frame: DataFrame, _ name: String, _ type: T.Type) -> Column<T>? {
        guard frame.containsColumn(name) else { return nil }
        let anyCol = frame[name]
        guard anyCol.wrappedElementType == T.self else { return nil }
        return frame[name, T.self]
    }

    private func formatDouble(_ v: Double) -> String {
        if v.rounded() == v && abs(v) < 1e15 { return String(Int(v)) }
        return String(v)
    }
}
