// DataPrep Studio — Data Engine (P2): CSV/TSV import.
// Uses TabularData as the initial in-memory engine behind the adapter boundary
// (spec §6.1, AD-1). Settings are captured and saved with the project (spec §4.2).

import Foundation
import TabularData
import Domain

public enum ImportError: Error, LocalizedError {
    case fileNotFound(String)
    case fileNotReadable(String)
    case emptyFile
    case unsupportedEncoding(String.Encoding)
    case invalidColumnType(String)

    public var errorDescription: String? {
        switch self {
        case .fileNotFound(let path): return "File not found: \(path)"
        case .fileNotReadable(let path): return "File not readable: \(path)"
        case .emptyFile: return "Empty file"
        case .unsupportedEncoding(let enc): return "Unsupported encoding: \(enc)"
        case .invalidColumnType(let desc): return "Invalid column type: \(desc)"
        }
    }
}

private func isMissing(_ value: String?, tokens: [String]) -> Bool {
    guard let v = value else { return true }
    let trimmed = v.trimmingCharacters(in: .whitespaces)
    return tokens.contains { trimmed.caseInsensitiveCompare($0) == .orderedSame }
}

private func detectColumnType(_ value: String?) -> ColumnType {
    guard let v = value else { return .string }
    let trimmed = v.trimmingCharacters(in: .whitespaces)
    guard !trimmed.isEmpty else { return .string }

    if Int(trimmed) != nil { return .integer }
    if Double(trimmed) != nil { return .decimal }

    let lower = trimmed.lowercased()
    if ["true", "false", "yes", "no"].contains(lower) { return .boolean }

    return .string
}

private func parseDelimitedLine(_ line: String, delimiter: Character) -> [String] {
    // Simple CSV field parser handling quoted fields
    var fields: [String] = []
    var current = ""
    var inQuotes = false
    let chars = Array(line)
    var i = 0
    while i < chars.count {
        let c = chars[i]
        if c == "\"" {
            if inQuotes && i + 1 < chars.count && chars[i + 1] == "\"" {
                current.append("\"")
                i += 2
                continue
            }
            inQuotes.toggle()
            i += 1
            continue
        }
        if c == delimiter && !inQuotes {
            fields.append(current)
            current = ""
            i += 1
            continue
        }
        current.append(c)
        i += 1
    }
    fields.append(current)
    return fields
}

public struct CSVImport: Sendable {

    public init() {}

    public func importCSV(
        url: URL,
        config: CSVImportConfig
    ) throws -> (DataFrame, [ColumnSpec]) {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw ImportError.fileNotFound(url.path)
        }
        guard FileManager.default.isReadableFile(atPath: url.path) else {
            throw ImportError.fileNotReadable(url.path)
        }

        let raw: String
        do {
            raw = try String(contentsOf: url, encoding: config.encoding)
        } catch {
            throw ImportError.unsupportedEncoding(config.encoding)
        }

        let delimiter = config.delimiter.first ?? ","
        var lines = raw.components(separatedBy: .newlines)
        // drop trailing empty line
        if let last = lines.last, last.isEmpty { lines.removeLast() }
        guard !lines.isEmpty else { throw ImportError.emptyFile }

        let columns: [String]
        let dataLines: [String]
        if config.hasHeader {
            let headerLine = lines[0]
            columns = parseDelimitedLine(headerLine, delimiter: delimiter).map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            dataLines = Array(lines.dropFirst())
        } else {
            let firstFields = parseDelimitedLine(lines[0], delimiter: delimiter)
            columns = (0..<firstFields.count).map { "column\($0 + 1)" }
            dataLines = lines
        }

        guard !columns.isEmpty else { throw ImportError.emptyFile }

        // Parse rows as [[String?]] with missing-token handling
        var rows: [[String?]] = []
        rows.reserveCapacity(dataLines.count)
        for line in dataLines {
            if line.isEmpty { continue }
            let fields = parseDelimitedLine(line, delimiter: delimiter)
            var row: [String?] = []
            row.reserveCapacity(columns.count)
            for i in 0..<columns.count {
                let rawVal: String? = i < fields.count ? fields[i] : nil
                let trimmed = rawVal?.trimmingCharacters(in: .whitespacesAndNewlines)
                if isMissing(trimmed, tokens: config.missingValueTokens) {
                    row.append(nil)
                } else {
                    row.append(trimmed)
                }
            }
            rows.append(row)
        }

        guard !rows.isEmpty else { throw ImportError.emptyFile }

        // Infer types from first non-missing value in each column
        var columnTypes: [ColumnType] = []
        columnTypes.reserveCapacity(columns.count)
        for c in 0..<columns.count {
            var detected: ColumnType = .string
            for r in 0..<rows.count {
                if let v = rows[r][c] {
                    detected = detectColumnType(v)
                    break
                }
            }
            // If all missing, keep string
            columnTypes.append(detected)
        }

        // Build DataFrame
        var df = DataFrame()
        for c in 0..<columns.count {
            let name = columns[c]
            let type = columnTypes[c]
            let colValues: [String?] = rows.map { $0[c] }
            switch type {
            case .string:
                df.append(column: Column<String>(name: name, contents: colValues))
            case .integer:
                let vals: [Int?] = colValues.map { $0.flatMap { Int($0.trimmingCharacters(in: .whitespaces)) } }
                df.append(column: Column<Int>(name: name, contents: vals))
            case .decimal:
                let vals: [Double?] = colValues.map { $0.flatMap { Double($0.trimmingCharacters(in: .whitespaces)) } }
                df.append(column: Column<Double>(name: name, contents: vals))
            case .boolean:
                let vals: [Bool?] = colValues.map { $0.flatMap {
                    let l = $0.trimmingCharacters(in: .whitespaces).lowercased()
                    if ["true", "1", "yes"].contains(l) { return true }
                    if ["false", "0", "no"].contains(l) { return false }
                    return nil
                } }
                df.append(column: Column<Bool>(name: name, contents: vals))
            case .date, .datetime:
                // P2 baseline: keep as string; proper date parsing comes later
                df.append(column: Column<String>(name: name, contents: colValues))
            }
        }

        let specs: [ColumnSpec] = columns.enumerated().map { i, name in
            ColumnSpec(name: name, type: columnTypes[i], originalName: name, nullable: true)
        }

        return (df, specs)
    }
}
