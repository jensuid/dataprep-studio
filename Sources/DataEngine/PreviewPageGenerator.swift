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
        renderCells(
            frame: frame,
            schema: schema,
            columns: columns,
            rowIndices: rowIndices,
            sourceFrame: nil
        ).map { row in row.map(\.displayString) }
    }

    /// Render cells with explicit null/empty/invalid statuses.
    /// `sourceFrame` (when available) lets a typed-null whose original source
    /// text exists be reported as `.invalid` instead of `.null`.
    public func renderCells(
        frame: DataFrame,
        schema: [ColumnSpec],
        columns: [String],
        rowIndices: [Int],
        sourceFrame: DataFrame?
    ) -> [[PreviewCell]] {
        let schemaByName = Dictionary(schema.map { ($0.name, $0) }, uniquingKeysWith: { _, last in last })
        var rows: [[PreviewCell]] = []
        rows.reserveCapacity(rowIndices.count)
        for rowIndex in rowIndices {
            var row: [PreviewCell] = []
            row.reserveCapacity(columns.count)
            for columnName in columns {
                row.append(cellValue(
                    frame: frame,
                    columnName: columnName,
                    rowIndex: rowIndex,
                    spec: schemaByName[columnName],
                    sourceFrame: sourceFrame
                ))
            }
            rows.append(row)
        }
        return rows
    }

    // MARK: - Value extraction

    private func cellValue(
        frame: DataFrame,
        columnName: String,
        rowIndex: Int,
        spec: ColumnSpec?,
        sourceFrame: DataFrame?
    ) -> PreviewCell {
        guard frame.containsColumn(columnName) else { return .null }
        guard let value = rawValue(frame: frame, columnName: columnName, rowIndex: rowIndex, spec: spec) else {
            if let sourceFrame, sourceFrame.containsColumn(columnName) {
                let original = sourceFrame[columnName, String.self][rowIndex]
                if let original { return .invalid(original: original) }
            }
            return .null
        }

        let text = displayString(value: value, spec: spec)
        if spec?.type == .string, text.isEmpty {
            return .emptyString
        }
        return .value(text)
    }

    private func rawValue(
        frame: DataFrame,
        columnName: String,
        rowIndex: Int,
        spec: ColumnSpec?
    ) -> Any? {
        switch spec?.type {
        case .integer:
            if let col = typedColumn(frame, columnName, Int.self) { return col[rowIndex] }
        case .decimal:
            if let col = typedColumn(frame, columnName, Double.self) { return col[rowIndex] }
        case .boolean:
            if let col = typedColumn(frame, columnName, Bool.self) { return col[rowIndex] }
        case .date, .datetime:
            if let col = typedColumn(frame, columnName, Date.self) { return col[rowIndex] }
        case .string, .none:
            if let col = typedColumn(frame, columnName, String.self) { return col[rowIndex] }
        }
        let anyCol = frame[columnName]
        return anyCol[rowIndex]
    }

    private func displayString(value: Any, spec: ColumnSpec?) -> String {
        switch spec?.type {
        case .integer:
            if let number = value as? Int { return String(number) }
        case .decimal:
            if let number = value as? Double { return formatDouble(number) }
        case .boolean:
            if let flag = value as? Bool { return flag ? "true" : "false" }
        case .date, .datetime:
            if let date = value as? Date { return ISO8601DateFormatter().string(from: date) }
        case .string, .none:
            if let text = value as? String { return text }
        }
        return String(describing: value)
    }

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
