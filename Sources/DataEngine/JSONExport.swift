// DataPrep Studio — Data Engine (P5-008): JSON export.
//
// Contract (owner DEC-BRIEF-22, TASK-P5-008):
// - output is a top-level **array of objects** in dataset column order;
// - `null` → JSON null, an empty string stays `""`, booleans are native,
//   integers/decimals are JSON numbers, dates/datetimes are ISO-8601 strings;
// - a non-finite decimal cannot be represented as a JSON number, so export
//   fails cleanly instead of emitting invalid JSON;
// - writes atomically (temp file + exclusive rename) and never overwrites a
//   source file or an existing destination unless explicitly confirmed;
// - UTF-8 is the only encoding (RFC 8259).
//
// JSON Lines and streaming huge arrays are explicit non-goals (DEC-BRIEF-22).

import Foundation
import TabularData
import Domain

/// Settings for JSON export. The format has no delimiter/header knobs; the
/// only policy that matters is overwrite confirmation (spec §4.8).
public struct JSONExportSettings: Equatable, Sendable {
    public var overwritePolicy: ExportOverwritePolicy

    public init(overwritePolicy: ExportOverwritePolicy = .failIfExists) {
        self.overwritePolicy = overwritePolicy
    }
}

/// Exports a DataFrame to a JSON array-of-objects document.
public struct JSONExport: Sendable {

    public init() {}

    public func export(
        frame: DataFrame,
        schema: [ColumnSpec],
        columnOrder: [String],
        to url: URL,
        settings: JSONExportSettings,
        protectedURLs: [URL] = [],
        beforeCommit: (() throws -> Void)? = nil
    ) throws {
        // Direct writer contract mirrors CSVExport: directory/source/overwrite
        // protection applies even when the caller bypasses DataEngine.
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

        let schemaByName = Dictionary(
            schema.map { ($0.name, $0) },
            uniquingKeysWith: { _, last in last }
        )
        let dateFormatter = ISO8601DateFormatter()
        dateFormatter.timeZone = TimeZone(secondsFromGMT: 0)
        dateFormatter.formatOptions = [.withFullDate]

        let dateTimeFormatter = ISO8601DateFormatter()
        dateTimeFormatter.timeZone = TimeZone(secondsFromGMT: 0)
        dateTimeFormatter.formatOptions = [.withInternetDateTime]

        var output = ""
        output.reserveCapacity(frame.rows.count * columnOrder.count * 16)
        output += "[\n"

        let rowCount = frame.rows.count
        for rowIndex in 0..<rowCount {
            var fields: [String] = []
            fields.reserveCapacity(columnOrder.count)
            for columnName in columnOrder {
                let literal = try jsonLiteral(
                    frame: frame,
                    columnName: columnName,
                    rowIndex: rowIndex,
                    spec: schemaByName[columnName],
                    dateFormatter: dateFormatter,
                    dateTimeFormatter: dateTimeFormatter
                )
                fields.append(Self.escapeJSONString(columnName) + ":" + literal)
            }
            output += "  {" + fields.joined(separator: ",") + "}"
            output += rowIndex == rowCount - 1 ? "\n" : ",\n"
        }
        output += "]\n"

        guard let data = output.data(using: .utf8) else {
            throw EngineError.invalidOperation("JSON export could not be encoded as UTF-8")
        }

        // Atomic write: temp file + rename, with a final source-safety re-check.
        let tempURL = url.deletingLastPathComponent()
            .appendingPathComponent(".\(url.lastPathComponent).tmp-\(UUID().uuidString)")
        try data.write(to: tempURL)
        defer { try? manager.removeItem(at: tempURL) }
        if SourcePathSafety.isProtected(url, by: protectedURLs) {
            throw EngineError.exportWouldOverwriteSource(url.path)
        }
        try beforeCommit?()
        if settings.overwritePolicy == .failIfExists {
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

    // MARK: - Values

    private func jsonLiteral(
        frame: DataFrame,
        columnName: String,
        rowIndex: Int,
        spec: ColumnSpec?,
        dateFormatter: ISO8601DateFormatter,
        dateTimeFormatter: ISO8601DateFormatter
    ) throws -> String {
        guard frame.containsColumn(columnName) else { return "null" }
        switch spec?.type {
        case .integer:
            if let column = typedColumn(frame, columnName, Int.self) {
                return column[rowIndex].map(String.init) ?? "null"
            }
        case .decimal:
            if let column = typedColumn(frame, columnName, Double.self) {
                guard let value = column[rowIndex] else { return "null" }
                guard value.isFinite else {
                    throw EngineError.invalidOperation(
                        "Column '\(columnName)' contains a non-finite decimal that JSON cannot represent"
                    )
                }
                return String(value)
            }
        case .boolean:
            if let column = typedColumn(frame, columnName, Bool.self) {
                guard let value = column[rowIndex] else { return "null" }
                return value ? "true" : "false"
            }
        case .date:
            if let column = typedColumn(frame, columnName, Date.self) {
                guard let value = column[rowIndex] else { return "null" }
                return Self.escapeJSONString(dateFormatter.string(from: value))
            }
        case .datetime:
            if let column = typedColumn(frame, columnName, Date.self) {
                guard let value = column[rowIndex] else { return "null" }
                return Self.escapeJSONString(dateTimeFormatter.string(from: value))
            }
        case .string, .none:
            if let column = typedColumn(frame, columnName, String.self) {
                guard let value = column[rowIndex] else { return "null" }
                return Self.escapeJSONString(value)
            }
        }

        // Fallback for a schema/type mismatch: encode the stored value natively.
        let cell = frame[columnName][rowIndex]
        switch cell {
        case nil:
            return "null"
        case let value as String:
            return Self.escapeJSONString(value)
        case let value as Int:
            return String(value)
        case let value as Double:
            guard value.isFinite else {
                throw EngineError.invalidOperation(
                    "Column '\(columnName)' contains a non-finite decimal that JSON cannot represent"
                )
            }
            return String(value)
        case let value as Bool:
            return value ? "true" : "false"
        case let value as Date:
            return Self.escapeJSONString(dateTimeFormatter.string(from: value))
        default:
            return Self.escapeJSONString(String(describing: cell))
        }
    }

    private func typedColumn<T>(_ frame: DataFrame, _ name: String, _ type: T.Type) -> Column<T>? {
        guard frame.containsColumn(name) else { return nil }
        let anyColumn = frame[name]
        guard anyColumn.wrappedElementType == T.self else { return nil }
        return frame[name, T.self]
    }

    // MARK: - String escaping

    /// RFC 8259 string escaping. Slashes stay unescaped (valid JSON) and control
    /// characters become short escapes or `\u00XX`.
    static func escapeJSONString(_ text: String) -> String {
        var output = "\""
        output.reserveCapacity(text.count + 2)
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\\":
                output += "\\\\"
            case "\"":
                output += "\\\""
            case "\n":
                output += "\\n"
            case "\r":
                output += "\\r"
            case "\t":
                output += "\\t"
            case "\u{08}":
                output += "\\b"
            case "\u{0C}":
                output += "\\f"
            default:
                if scalar.value < 0x20 {
                    output += String(format: "\\u%04x", scalar.value)
                } else {
                    output.unicodeScalars.append(scalar)
                }
            }
        }
        output += "\""
        return output
    }
}
