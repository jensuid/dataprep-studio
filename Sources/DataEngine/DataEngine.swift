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

    /// Stored dataset: typed frame + untouched source values + metadata.
    /// `sourceFrame` preserves original field text so explicit type overrides
    /// always convert from source values, never from an earlier conversion
    /// (spec §4.2: preserve original source values until explicit conversion).
    private struct Dataset {
        var frame: DataFrame
        var sourceFrame: DataFrame?
        var schema: [ColumnSpec]
        var columnOrder: [String]
        var generation: Int
        var sourceConfig: CSVImportConfig?
        var createdAt: Date
        var status: NodeExecutionStatus
        var diagnostics: [RuntimeDiagnostic]
        var profileCache: [ProfileCacheKey: ProfileResult]
    }

    /// Cache key for profile results (spec §4.3: cache by dataset version and
    /// profile configuration).
    private struct ProfileCacheKey: Hashable {
        let generation: Int
        let mode: ProfileMode
        let configuration: ProfilingConfiguration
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
    /// Upper bound for one preview page (spec §3.5: bounded rows). This is a
    /// presentation bound, not a sampling threshold; callers may lower it.
    private let maxPreviewRows: Int

    public init(maxCachedDatasets: Int = 8, maxPreviewRows: Int = 500) {
        self.maxCachedDatasets = max(1, maxCachedDatasets)
        self.maxPreviewRows = max(1, maxPreviewRows)
    }

    // MARK: - Import

    /// Import a CSV/TSV file and store it as a result handle.
    /// Returns schema, profiles, preview, the bounded import report, and the
    /// effective replayable settings (spec §4.2).
    public func importCSV(
        url: URL,
        config: CSVImportConfig
    ) async throws -> (handle: ResultHandle, result: ImportResult) {
        let imported = try csvImport.importCSV(url: url, config: config)
        let columnOrder = imported.schema.map(\.name)

        // Quick profile immediately after load (spec §4.3), cached by version.
        let quick = try profiler.profile(
            frame: imported.frame,
            schema: imported.schema,
            mode: .quick
        )
        let diagnostics = Self.runtimeDiagnostics(from: imported.report)
        let profileKey = ProfileCacheKey(
            generation: 0,
            mode: .quick,
            configuration: ProfilingConfiguration()
        )
        let cachedProfile = ProfileResult(
            profiles: quick.profiles,
            basis: quick.basis,
            generation: 0,
            fromCache: false
        )

        let handle = ResultHandle()
        let dataset = Dataset(
            frame: imported.frame,
            sourceFrame: imported.sourceFrame,
            schema: imported.schema,
            columnOrder: columnOrder,
            generation: 0,
            sourceConfig: config,
            createdAt: Date(),
            status: diagnostics.isEmpty ? .succeeded : .succeededWithWarnings,
            diagnostics: diagnostics,
            profileCache: [profileKey: cachedProfile]
        )
        datasets[handle.id] = dataset
        insertionOrder.append(handle.id)
        evictIfNeeded()

        let previewRowIDs = Array(0..<min(100, imported.frame.rows.count))
        let previewRows = previewGenerator.render(
            frame: imported.frame, schema: imported.schema, columns: columnOrder, rowIndices: previewRowIDs
        )

        let result = ImportResult(
            handle: handle,
            rowCount: imported.frame.rows.count,
            columnCount: imported.frame.columns.count,
            schema: imported.schema,
            columnProfiles: quick.profiles,
            profileBasis: quick.basis,
            previewPages: [PreviewPage(
                offset: 0,
                limit: 100,
                totalRows: imported.frame.rows.count,
                columns: columnOrder,
                rowIDs: previewRowIDs,
                rows: previewRows
            )],
            generation: 0,
            settings: config,
            report: imported.report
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
            sourceFrame: nil,
            schema: schema,
            columnOrder: order,
            generation: 0,
            sourceConfig: nil,
            createdAt: Date(),
            status: .succeeded,
            diagnostics: [],
            profileCache: [:]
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

    /// Quick profiles for a stored dataset (convenience over `profileResult`).
    public func profile(handle: ResultHandle) throws -> [ColumnProfile] {
        try profileResult(handle: handle).profiles
    }

    /// Compute (or return cached) profiles with an explicit quick/full mode.
    ///
    /// Results are cached by dataset generation + mode + configuration.
    /// Cancellation is honoured between columns; progress is reported per column.
    public func profileResult(
        handle: ResultHandle,
        request: ProfileRequest = ProfileRequest(),
        progress: (@Sendable (ProfileProgress) -> Void)? = nil
    ) throws -> ProfileResult {
        guard var ds = datasets[handle.id] else {
            throw EngineError.datasetNotFound(handle.id)
        }
        let key = ProfileCacheKey(
            generation: ds.generation,
            mode: request.mode,
            configuration: request.configuration
        )
        if let cached = ds.profileCache[key] {
            return ProfileResult(
                profiles: cached.profiles,
                basis: cached.basis,
                generation: cached.generation,
                fromCache: true
            )
        }

        let output = try profiler.profile(
            frame: ds.frame,
            schema: ds.schema,
            mode: request.mode,
            configuration: request.configuration,
            progress: progress
        )
        let result = ProfileResult(
            profiles: output.profiles,
            basis: output.basis,
            generation: ds.generation,
            fromCache: false
        )
        // Keep only entries for the current generation.
        ds.profileCache = ds.profileCache.filter { $0.key.generation == ds.generation }
        ds.profileCache[key] = result
        datasets[handle.id] = ds
        return result
    }

    /// UI-facing runtime snapshot (metadata only, never a DataFrame).
    public func runtimeMetadata(for handle: ResultHandle) throws -> DatasetRuntimeMetadata {
        guard let ds = datasets[handle.id] else {
            throw EngineError.datasetNotFound(handle.id)
        }
        let currentModes = Set(
            ds.profileCache.keys
                .filter { $0.generation == ds.generation }
                .map(\.mode)
        ).sorted { $0.rawValue < $1.rawValue }
        let cache = CacheMetadata(
            cachedProfileModes: currentModes,
            cachedProfileGeneration: currentModes.isEmpty ? nil : ds.generation,
            cachedDatasetCount: datasets.count
        )
        return DatasetRuntimeMetadata(
            handle: handle,
            status: ds.status,
            result: ResultMetadata(
                rowCount: ds.frame.rows.count,
                columnCount: ds.frame.columns.count,
                generation: ds.generation,
                createdAt: ds.createdAt
            ),
            diagnostics: ds.diagnostics,
            cache: cache
        )
    }

    // MARK: - Preview

    /// Generate a plain preview page for a stored dataset.
    public func preview(
        handle: ResultHandle,
        offset: Int,
        limit: Int
    ) throws -> PreviewPage {
        try preview(handle: handle, query: PreviewQuery(offset: offset, limit: limit))
    }

    /// Generate a bounded preview page with projection, filters, search and
    /// preview-only sorting. Never mutates the stored frame or its row order
    /// (spec §3.5). Order: filter → search → stable sort → offset/limit.
    public func preview(
        handle: ResultHandle,
        query: PreviewQuery
    ) throws -> PreviewPage {
        guard let ds = datasets[handle.id] else {
            throw EngineError.datasetNotFound(handle.id)
        }
        let evaluator = PreviewQueryEvaluator(config: ds.sourceConfig ?? CSVImportConfig())
        let evaluated = try evaluator.evaluate(
            frame: ds.frame,
            schema: ds.schema,
            query: query,
            maxRows: maxPreviewRows
        )
        let rows = previewGenerator.render(
            frame: ds.frame,
            schema: ds.schema,
            columns: evaluated.columns,
            rowIndices: evaluated.rowIndices
        )
        return PreviewPage(
            offset: query.offset,
            limit: min(query.limit, maxPreviewRows),
            totalRows: evaluated.totalRows,
            columns: evaluated.columns,
            rowIDs: evaluated.rowIndices,
            rows: rows
        )
    }

    // MARK: - Schema override

    /// Override the inferred type for a column and re-coerce values.
    ///
    /// Conversion always starts from the preserved source values, so changing
    /// a type and changing it back never destroys original formatting such as
    /// leading zeros. Failures are counted and returned per the invalid-value
    /// policy; they are never silent (spec §4.4).
    public func schemaOverride(
        handle: ResultHandle,
        columnName: String,
        newType: ColumnType,
        policy: InvalidValuePolicy = .convertToNull
    ) throws -> (schema: [ColumnSpec], profile: ColumnProfile, conversion: ColumnConversionReport) {
        guard var ds = datasets[handle.id] else {
            throw EngineError.datasetNotFound(handle.id)
        }
        guard let colIndex = ds.schema.firstIndex(where: { $0.name == columnName }) else {
            throw EngineError.columnNotFound(columnName)
        }

        let config = ds.sourceConfig ?? CSVImportConfig()
        let converter = ColumnConverter(config: config)

        // Prefer preserved source text; fall back to stringifying the current
        // frame for datasets created by a pipeline (no source file).
        let rawValues: [String?]
        if let sourceFrame = ds.sourceFrame, sourceFrame.containsColumn(columnName) {
            rawValues = Self.stringValues(from: sourceFrame, column: columnName)
        } else {
            rawValues = Self.stringValues(from: ds.frame, column: columnName)
        }

        let oldType = ds.schema[colIndex].type
        if oldType == newType {
            let attempted = rawValues.compactMap { $0 }.count
            let report = ColumnConversionReport(
                column: columnName,
                requestedType: newType,
                appliedType: newType,
                attempted: attempted,
                succeeded: attempted,
                failed: 0,
                failedExamples: [],
                policy: policy
            )
            let profile = profiler.profile(frame: ds.frame, schema: [ds.schema[colIndex]]).first!
            return (ds.schema, profile, report)
        }

        let outcome = try converter.convert(
            rawValues,
            to: newType,
            column: columnName,
            policy: policy
        )

        var frame = ds.frame
        frame.removeColumn(columnName)
        Self.append(outcome.values, named: columnName, to: &frame)
        ds.frame = frame
        ds.schema[colIndex].type = outcome.report.appliedType
        ds.generation += 1
        ds.sourceConfig?.columnTypeOverrides[columnName] = newType
        ds.profileCache.removeAll()
        if outcome.report.failed > 0 {
            ds.diagnostics.append(RuntimeDiagnostic(
                severity: .warning,
                code: "type_conversion_failed",
                message: "\(outcome.report.failed) value(s) failed conversion to \(newType.rawValue)",
                column: columnName
            ))
        }
        ds.status = ds.diagnostics.isEmpty ? .succeeded : .succeededWithWarnings
        datasets[handle.id] = ds

        let profile = profiler.profile(frame: ds.frame, schema: [ds.schema[colIndex]]).first!
        return (ds.schema, profile, outcome.report)
    }

    /// Effective import settings recorded for a handle (replayable).
    public func importConfig(for handle: ResultHandle) throws -> CSVImportConfig {
        guard let ds = datasets[handle.id] else {
            throw EngineError.datasetNotFound(handle.id)
        }
        guard let config = ds.sourceConfig else {
            throw EngineError.invalidOperation("Dataset was not created by a file import")
        }
        return config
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
        ds.profileCache.removeAll()
        datasets[handle.id] = ds
        return ds.columnOrder
    }

    /// Drops a column from both the typed frame and the preserved source frame.
    public func dropColumn(handle: ResultHandle, columnName: String) throws -> [ColumnSpec] {
        guard var ds = datasets[handle.id] else {
            throw EngineError.datasetNotFound(handle.id)
        }
        guard ds.columnOrder.contains(columnName) else {
            throw EngineError.columnNotFound(columnName)
        }
        ds.frame.removeColumn(columnName)
        if let sourceFrame = ds.sourceFrame, sourceFrame.containsColumn(columnName) {
            ds.sourceFrame?.removeColumn(columnName)
        }
        ds.columnOrder.removeAll { $0 == columnName }
        ds.schema.removeAll { $0.name == columnName }
        ds.generation += 1
        ds.profileCache.removeAll()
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

    private static func runtimeDiagnostics(from report: ImportReport) -> [RuntimeDiagnostic] {
        report.issues.prefix(100).map { issue in
            RuntimeDiagnostic(
                severity: .warning,
                code: issue.kind.rawValue,
                message: issue.message,
                column: issue.column
            )
        }
    }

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

    /// Reads a column as text; used only when a dataset has no preserved
    /// source frame (pipeline output). Imported datasets always use sourceFrame.
    private static func stringValues(from frame: DataFrame, column: String) -> [String?] {
        let columnValues = frame[column]
        let iso = ISO8601DateFormatter()
        return (0..<frame.rows.count).map { index in
            guard let value = columnValues[index] else { return nil }
            if let string = value as? String { return string }
            if let date = value as? Date { return iso.string(from: date) }
            return String(describing: value)
        }
    }

    private static func append(_ values: ConvertedColumn, named name: String, to frame: inout DataFrame) {
        switch values {
        case .string(let contents):
            frame.append(column: Column<String>(name: name, contents: contents))
        case .integer(let contents):
            frame.append(column: Column<Int>(name: name, contents: contents))
        case .decimal(let contents):
            frame.append(column: Column<Double>(name: name, contents: contents))
        case .boolean(let contents):
            frame.append(column: Column<Bool>(name: name, contents: contents))
        case .date(let contents):
            frame.append(column: Column<Date>(name: name, contents: contents))
        }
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
