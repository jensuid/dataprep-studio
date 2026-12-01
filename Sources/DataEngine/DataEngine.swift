// DataPrep Studio — Data Engine (P2): adapter/actor boundary.
// Owns DataFrame instances behind result handles (AD-1, spec §5.3).
// DataFrames are execution data, never UI state. Not assumed Sendable.

import Foundation
import TabularData
import Domain

/// Actor-isolated engine that owns DataFrame instances behind result handles.
/// All access goes through async methods; no @Published DataFrames.
///
/// P2 scope: import, schema/override, profiling, preview, export.
/// P3 adds: operation application, materialization, cache eviction by memory pressure.
public actor DataEngine {

    // MARK: - Storage

    /// Stored dataset: DataFrame + metadata.
    private struct Dataset {
        var frame: DataFrame
        var schema: [ColumnSpec]
        var columnOrder: [String]
        var generation: Int
        var sourceConfig: CSVImportConfig?
    }

    private var datasets: [UUID: Dataset] = [:]
    private var insertionOrder: [UUID] = []
    private let csvImport = CSVImport()
    private let profiler = DataProfiler()
    private let previewGenerator = PreviewPageGenerator()
    private let exporter = CSVExport()

    /// Maximum number of cached datasets.
    /// P2 baseline; P3 execution engine will add LRU/pressure-based eviction.
    private let maxCachedDatasets: Int

    public init(maxCachedDatasets: Int = 8) {
        self.maxCachedDatasets = max(1, maxCachedDatasets)
    }

    // MARK: - Import

    /// Import a CSV/TSV file and store it as a result handle.
    /// Returns schema, profiles, and preview pages for immediate UI display.
    public func importCSV(
        url: URL,
        config: CSVImportConfig
    ) async throws -> (handle: ResultHandle, result: ImportResult) {
        let (frame, schema) = try csvImport.importCSV(url: url, config: config)
        let columnOrder = schema.map(\.name)

        let handle = ResultHandle()
        let dataset = Dataset(
            frame: frame,
            schema: schema,
            columnOrder: columnOrder,
            generation: 0,
            sourceConfig: config
        )
        datasets[handle.id] = dataset
        insertionOrder.append(handle.id)
        evictIfNeeded()

        let profiles = profiler.profile(frame: frame, schema: schema)
        let preview = previewGenerator.generatePage(
            frame: frame, schema: schema, columnOrder: columnOrder, offset: 0, limit: 100
        )

        let result = ImportResult(
            handle: handle,
            rowCount: frame.rows.count,
            columnCount: frame.columns.count,
            schema: schema,
            columnProfiles: profiles,
            previewPages: [PreviewPage(offset: 0, limit: 100, rows: preview)],
            generation: 0
        )

        return (handle, result)
    }

    // MARK: - Store (for P3 pipeline output)

    /// Store an already-loaded DataFrame and return a handle.
    public func storeDataset(
        frame: DataFrame,
        schema: [ColumnSpec],
        columnOrder: [String]? = nil
    ) -> ResultHandle {
        let handle = ResultHandle()
        let order = columnOrder ?? schema.map(\.name)
        datasets[handle.id] = Dataset(
            frame: frame,
            schema: schema,
            columnOrder: order,
            generation: 0,
            sourceConfig: nil
        )
        insertionOrder.append(handle.id)
        evictIfNeeded()
        return handle
    }

    // MARK: - Query

    /// Get the DataFrame for a handle. Internal use by execution engine (P3).
    public func dataset(handle: ResultHandle) throws -> (frame: DataFrame, schema: [ColumnSpec], columnOrder: [String], generation: Int) {
        guard let ds = datasets[handle.id] else {
            throw EngineError.datasetNotFound(handle.id)
        }
        return (ds.frame, ds.schema, ds.columnOrder, ds.generation)
    }

    /// Get schema for a handle.
    public func schema(for handle: ResultHandle) throws -> [ColumnSpec] {
        guard let ds = datasets[handle.id] else {
            throw EngineError.datasetNotFound(handle.id)
        }
        return ds.schema
    }

    /// Get column order for a handle.
    public func columnOrder(for handle: ResultHandle) throws -> [String] {
        guard let ds = datasets[handle.id] else {
            throw EngineError.datasetNotFound(handle.id)
        }
        return ds.columnOrder
    }

    /// Get row count for a handle.
    public func rowCount(for handle: ResultHandle) throws -> Int {
        guard let ds = datasets[handle.id] else {
            throw EngineError.datasetNotFound(handle.id)
        }
        return ds.frame.rows.count
    }

    /// Get column count for a handle.
    public func columnCount(for handle: ResultHandle) throws -> Int {
        guard let ds = datasets[handle.id] else {
            throw EngineError.datasetNotFound(handle.id)
        }
        return ds.frame.columns.count
    }

    // MARK: - Profile

    /// Compute column profiles for a stored dataset.
    public func profile(handle: ResultHandle) throws -> [ColumnProfile] {
        guard let ds = datasets[handle.id] else {
            throw EngineError.datasetNotFound(handle.id)
        }
        return profiler.profile(frame: ds.frame, schema: ds.schema)
    }

    // MARK: - Preview

    /// Generate a preview page for a stored dataset.
    public func preview(
        handle: ResultHandle,
        offset: Int,
        limit: Int
    ) throws -> PreviewPage {
        guard let ds = datasets[handle.id] else {
            throw EngineError.datasetNotFound(handle.id)
        }
        let rows = previewGenerator.generatePage(
            frame: ds.frame, schema: ds.schema, columnOrder: ds.columnOrder,
            offset: offset, limit: limit
        )
        return PreviewPage(offset: offset, limit: limit, rows: rows)
    }

    // MARK: - Schema override

    /// Override the inferred type for a column and re-coerce values.
    /// Returns updated schema and re-profiled column.
    public func schemaOverride(
        handle: ResultHandle,
        columnName: String,
        newType: ColumnType
    ) throws -> (schema: [ColumnSpec], profile: ColumnProfile) {
        guard var ds = datasets[handle.id] else {
            throw EngineError.datasetNotFound(handle.id)
        }
        guard let colIndex = ds.schema.firstIndex(where: { $0.name == columnName }) else {
            throw EngineError.columnNotFound(columnName)
        }

        let oldType = ds.schema[colIndex].type
        guard oldType != newType else {
            let profile = profiler.profile(frame: ds.frame, schema: [ds.schema[colIndex]]).first!
            return (ds.schema, profile)
        }

        // Re-coerce: convert column values to the new type
        ds.frame = try coerceColumn(ds.frame, columnName: columnName, to: newType)
        ds.schema[colIndex].type = newType
        ds.generation += 1
        datasets[handle.id] = ds

        let profile = profiler.profile(frame: ds.frame, schema: [ds.schema[colIndex]]).first!
        return (ds.schema, profile)
    }

    // MARK: - Column reorder / drop

    /// Reorder columns in the stored dataset.
    public func reorderColumns(handle: ResultHandle, from: Int, to: Int) throws -> [String] {
        guard var ds = datasets[handle.id] else {
            throw EngineError.datasetNotFound(handle.id)
        }
        guard from >= 0, from < ds.columnOrder.count, to >= 0, to < ds.columnOrder.count else {
            throw EngineError.invalidOperation("Column index out of range")
        }
        let name = ds.columnOrder.remove(at: from)
        ds.columnOrder.insert(name, at: to)
        ds.generation += 1
        datasets[handle.id] = ds
        return ds.columnOrder
    }

    /// Drop a column from the stored dataset.
    public func dropColumn(handle: ResultHandle, columnName: String) throws -> [ColumnSpec] {
        guard var ds = datasets[handle.id] else {
            throw EngineError.datasetNotFound(handle.id)
        }
        guard ds.columnOrder.contains(columnName) else {
            throw EngineError.columnNotFound(columnName)
        }
        ds.frame.removeColumn(columnName)
        ds.columnOrder.removeAll { $0 == columnName }
        ds.schema.removeAll { $0.name == columnName }
        ds.generation += 1
        datasets[handle.id] = ds
        return ds.schema
    }

    // MARK: - Export

    /// Export a stored dataset to CSV.
    public func exportCSV(
        handle: ResultHandle,
        to url: URL,
        settings: CSVExportSettings
    ) throws {
        guard let ds = datasets[handle.id] else {
            throw EngineError.datasetNotFound(handle.id)
        }
        try exporter.export(
            frame: ds.frame,
            schema: ds.schema,
            columnOrder: ds.columnOrder,
            to: url,
            settings: settings
        )
    }

    // MARK: - Lifecycle

    /// Remove a dataset from the engine cache.
    public func removeDataset(handle: ResultHandle) {
        datasets.removeValue(forKey: handle.id)
        insertionOrder.removeAll { $0 == handle.id }
    }

    /// Number of datasets currently cached.
    public var handleCount: Int { datasets.count }

    /// All cached handles (for diagnostics).
    public func allDatasetIDs() -> [UUID] {
        Array(datasets.keys)
    }

    // MARK: - Private helpers

    private func evictIfNeeded() {
        while datasets.count > maxCachedDatasets {
            // Simple FIFO eviction: remove the oldest (first inserted) entry.
            // P3 will replace with LRU/memory-pressure policy.
            if let firstID = insertionOrder.first, let _ = datasets[firstID] {
                datasets.removeValue(forKey: firstID)
                insertionOrder.removeFirst()
            }
        }
    }

    private func coerceColumn(_ frame: DataFrame, columnName: String, to newType: ColumnType) throws -> DataFrame {
        var frame = frame
        guard frame.containsColumn(columnName) else {
            throw EngineError.columnNotFound(columnName)
        }

        let rowCount = frame.rows.count
        switch newType {
        case .string:
            var values: [String?] = []
            values.reserveCapacity(rowCount)
            let anyCol = frame[columnName]
            for i in 0..<rowCount {
                if let v = anyCol[i] { values.append(String(describing: v)) }
                else { values.append(nil) }
            }
            frame.removeColumn(columnName)
            frame.append(column: Column<String>(name: columnName, contents: values))

        case .integer:
            let values = try coerceToInt(frame: frame, columnName: columnName)
            frame.removeColumn(columnName)
            frame.append(column: Column<Int>(name: columnName, contents: values))

        case .decimal:
            let values = try coerceToDouble(frame: frame, columnName: columnName)
            frame.removeColumn(columnName)
            frame.append(column: Column<Double>(name: columnName, contents: values))

        case .boolean:
            let values = try coerceToBool(frame: frame, columnName: columnName)
            frame.removeColumn(columnName)
            frame.append(column: Column<Bool>(name: columnName, contents: values))

        case .date, .datetime:
            let values = try coerceToDate(frame: frame, columnName: columnName)
            frame.removeColumn(columnName)
            frame.append(column: Column<Date>(name: columnName, contents: values))
        }

        return frame
    }

    private func coerceToInt(frame: DataFrame, columnName: String) throws -> [Int?] {
        let rowCount = frame.rows.count
        let anyCol = frame[columnName]
        var result: [Int?] = []
        result.reserveCapacity(rowCount)
        for i in 0..<rowCount {
            guard let v = anyCol[i] else { result.append(nil); continue }
            if let n = v as? Int { result.append(n) }
            else if let n = v as? Double { result.append(Int(n)) }
            else if let s = v as? String, let n = Int(s.trimmingCharacters(in: .whitespaces)) { result.append(n) }
            else { result.append(nil) }
        }
        return result
    }

    private func coerceToDouble(frame: DataFrame, columnName: String) throws -> [Double?] {
        let rowCount = frame.rows.count
        let anyCol = frame[columnName]
        var result: [Double?] = []
        result.reserveCapacity(rowCount)
        for i in 0..<rowCount {
            guard let v = anyCol[i] else { result.append(nil); continue }
            if let n = v as? Double { result.append(n) }
            else if let n = v as? Int { result.append(Double(n)) }
            else if let s = v as? String, let n = Double(s.trimmingCharacters(in: .whitespaces)) { result.append(n) }
            else { result.append(nil) }
        }
        return result
    }

    private func coerceToBool(frame: DataFrame, columnName: String) throws -> [Bool?] {
        let rowCount = frame.rows.count
        let anyCol = frame[columnName]
        var result: [Bool?] = []
        result.reserveCapacity(rowCount)
        for i in 0..<rowCount {
            guard let v = anyCol[i] else { result.append(nil); continue }
            if let b = v as? Bool { result.append(b) }
            else if let s = v as? String {
                let lower = s.trimmingCharacters(in: .whitespaces).lowercased()
                if ["true", "1", "yes"].contains(lower) { result.append(true) }
                else if ["false", "0", "no"].contains(lower) { result.append(false) }
                else { result.append(nil) }
            } else { result.append(nil) }
        }
        return result
    }

    private func coerceToDate(frame: DataFrame, columnName: String) throws -> [Date?] {
        let rowCount = frame.rows.count
        let anyCol = frame[columnName]
        let iso = ISO8601DateFormatter()
        let fallback = DateFormatter()
        fallback.dateFormat = "yyyy-MM-dd"
        fallback.locale = Locale(identifier: "en_US_POSIX")
        var result: [Date?] = []
        result.reserveCapacity(rowCount)
        for i in 0..<rowCount {
            guard let v = anyCol[i] else { result.append(nil); continue }
            if let d = v as? Date { result.append(d) }
            else if let s = v as? String {
                let trimmed = s.trimmingCharacters(in: .whitespaces)
                if let d = iso.date(from: trimmed) { result.append(d) }
                else if let d = fallback.date(from: trimmed) { result.append(d) }
                else { result.append(nil) }
            } else { result.append(nil) }
        }
        return result
    }
}

// MARK: - Errors

public enum EngineError: Error, LocalizedError, Sendable {
    case datasetNotFound(UUID)
    case columnNotFound(String)
    case invalidOperation(String)

    public var errorDescription: String? {
        switch self {
        case .datasetNotFound(let id): return "Dataset not found: \(id)"
        case .columnNotFound(let name): return "Column not found: \(name)"
        case .invalidOperation(let msg): return "Invalid operation: \(msg)"
        }
    }
}
