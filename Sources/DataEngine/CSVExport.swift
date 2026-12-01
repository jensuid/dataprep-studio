// DataPrep Studio — Data Engine (P2): CSV export.
// Custom CSV writer for performance and control (AD-1: built-in TabularData
// export is slow at scale). Writes atomically via temp-file + rename.

import Foundation
import TabularData
import Domain

/// Exports a DataFrame to CSV with deterministic settings.
/// Uses atomic write (temp file + rename) for safety.
public struct CSVExport: Sendable {

    public init() {}

    /// Export a DataFrame to a CSV file.
    /// - Parameters:
    ///   - frame: The DataFrame to export.
    ///   - schema: Column specs for type-aware formatting.
    ///   - columnOrder: Column names in export order.
    ///   - url: Destination file URL.
    ///   - settings: CSV export settings.
    public func export(
        frame: DataFrame,
        schema: [ColumnSpec],
        columnOrder: [String],
        to url: URL,
        settings: CSVExportSettings
    ) throws {
        guard settings.delimiter.count == 1, let delimiter = settings.delimiter.first else {
            throw EngineError.invalidOperation("Export delimiter must be exactly one character")
        }
        let schemaByName = Dictionary(schema.map { ($0.name, $0) }, uniquingKeysWith: { _, last in last })

        var output = ""
        output.reserveCapacity(frame.rows.count * columnOrder.count * 8)

        // Header
        if settings.includeHeader {
            let header = columnOrder.map { escapeCSVField($0, delimiter: delimiter) }.joined(separator: String(delimiter))
            output += header
            output += "\n"
        }

        // Rows
        let rowCount = frame.rows.count
        for rowIndex in 0..<rowCount {
            var fields: [String] = []
            fields.reserveCapacity(columnOrder.count)
            for colName in columnOrder {
                let spec = schemaByName[colName]
                let value = stringValue(frame: frame, columnName: colName, rowIndex: rowIndex, spec: spec)
                    ?? settings.nullRepresentation
                fields.append(escapeCSVField(value, delimiter: delimiter))
            }
            output += fields.joined(separator: String(delimiter))
            output += "\n"
        }

        // Atomic write: temp file + rename
        let tempURL = url.deletingLastPathComponent()
            .appendingPathComponent(".\(url.lastPathComponent).tmp-\(UUID().uuidString)")
        try output.write(to: tempURL, atomically: false, encoding: settings.encoding)
        let fm = FileManager.default
        if fm.fileExists(atPath: url.path) {
            _ = try fm.replaceItemAt(url, withItemAt: tempURL)
        } else {
            try fm.moveItem(at: tempURL, to: url)
        }
    }

    // MARK: - Value formatting

    /// Returns nil for null values so the caller can apply nullRepresentation.
    private func stringValue(
        frame: DataFrame,
        columnName: String,
        rowIndex: Int,
        spec: ColumnSpec?
    ) -> String? {
        guard frame.containsColumn(columnName) else { return nil }
        let colType = spec?.type
        switch colType {
        case .integer:
            if let col = typedColumn(frame, columnName, Int.self), let v = col[rowIndex] { return String(v) }
        case .decimal:
            if let col = typedColumn(frame, columnName, Double.self), let v = col[rowIndex] { return formatDouble(v) }
        case .boolean:
            if let col = typedColumn(frame, columnName, Bool.self), let v = col[rowIndex] { return v ? "true" : "false" }
        case .date, .datetime:
            if let col = typedColumn(frame, columnName, Date.self), let v = col[rowIndex] {
                return ISO8601DateFormatter().string(from: v)
            }
        case .string, .none:
            if let col = typedColumn(frame, columnName, String.self), let v = col[rowIndex] { return v }
        }

        let anyCol = frame[columnName]
        return anyCol[rowIndex].map { String(describing: $0) }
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

    // MARK: - CSV escaping

    private func escapeCSVField(_ field: String, delimiter: Character) -> String {
        let needsQuoting = field.contains(delimiter)
            || field.contains("\"")
            || field.contains("\n")
            || field.contains("\r")
        if needsQuoting {
            let escaped = field.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(escaped)\""
        }
        return field
    }
}
