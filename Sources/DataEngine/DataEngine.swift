// DataPrep Studio — Data Engine (P2): adapter/actor boundary.
// Owns DataFrame instances behind result handles (AD-1, spec §5.3).
// DataFrames are execution data, never UI state. Not assumed Sendable.

import Foundation
import Darwin
import TabularData
import Domain

/// Actor-isolated engine that owns DataFrame instances behind result handles.
/// All access goes through async methods; no @Published DataFrames.
///
/// P2 scope: import, schema/override, profiling, preview, export, handle
/// lifecycle + budget-based memory policy.
public actor DataEngine {

    // MARK: - Storage

    /// Resident dataset: typed frame + untouched source values + metadata.
    private struct Dataset {
        var frame: DataFrame
        var sourceFrame: DataFrame?
        var schema: [ColumnSpec]
        var columnOrder: [String]
        var generation: Int
        var sourceConfig: CSVImportConfig?
        var sourceURL: URL?
        var sourceFingerprint: SourceFingerprint?
        var createdAt: Date
        var status: NodeExecutionStatus
        var diagnostics: [RuntimeDiagnostic]
        var profileCache: [ProfileCacheKey: ProfileResult]
        var transformOverrides: [String: ColumnTransform]
        var estimatedBytes: Int
        var lastAccessTick: Int
    }

    /// Metadata retained after eviction so the result can be recomputed from
    /// its source file + import configuration (spec §5.6).
    private struct EvictedDataset {
        var schema: [ColumnSpec]
        var columnOrder: [String]
        var rowCount: Int
        var columnCount: Int
        var generation: Int
        var sourceConfig: CSVImportConfig
        var sourceURL: URL
        var sourceFingerprint: SourceFingerprint?
        var createdAt: Date
        var diagnostics: [RuntimeDiagnostic]
        var transformOverrides: [String: ColumnTransform]
        var estimatedBytes: Int
    }

    /// Cache key for profile results (spec §4.3: cache by dataset version and
    /// profile configuration).
    private struct ProfileCacheKey: Hashable {
        let generation: Int
        let mode: ProfileMode
        let configuration: ProfilingConfiguration
    }

    /// Explicit override applied to an imported column, recorded so an evicted
    /// dataset can be recomputed faithfully (gate B-04).
    private struct ColumnTransform: Equatable {
        let type: ColumnType
        let policy: InvalidValuePolicy
    }

    /// Cheap source fingerprint used to reject a reload after the file changed
    /// (gate N-06/M-05).
    private struct SourceFingerprint: Equatable {
        let sizeBytes: Int
        let modifiedAt: Date?
    }

    private var datasets: [UUID: Dataset] = [:]
    private var evictedDatasets: [UUID: EvictedDataset] = [:]
    private var pinnedIDs: Set<UUID> = []
    private var accessTick = 0
    /// Every source file imported in this session, canonicalized. Export must
    /// never overwrite any of them, even when the exported handle is a derived
    /// pipeline dataset whose own `sourceURL` is nil (gate P3 G1C-01).
    private var protectedSourcePaths: Set<String> = []
    /// Original URL list, used for hardlink / case-variant identity checks.
    private var protectedSourceURLs: [URL] = []

    private let csvImport = CSVImport()
    private let jsonImport = JSONImport()
    private let profiler = DataProfiler()
    private let previewGenerator = PreviewPageGenerator()
    private let exporter = CSVExport()
    private let jsonExporter = JSONExport()

    /// Policy budget, not a measured RAM ceiling (spec §5.6). `0` disables
    /// automatic budget eviction. Callers/UI may configure it explicitly.
    /// **Default 1 GiB — DEC-BRIEF-27, ratified by the owner 2026-12-05.** The
    /// benchmark measured a 1M×12 CSV import at ~850 MiB resident (engine
    /// estimate 458 MiB) and a 1M JSON import at ~1.81 GiB; at the old 256 MB
    /// default the first unpinned derived result evicted the working dataset
    /// (`docs/phase-6/data-engine-benchmarks.md` §4.1/§4.5).
    private let memoryBudgetBytes: Int
    /// Upper bound for one preview page (spec §3.5: bounded rows).
    private let maxPreviewRows: Int

    public init(memoryBudgetBytes: Int = 1024 * 1024 * 1024, maxPreviewRows: Int = 500) {
        self.memoryBudgetBytes = max(0, memoryBudgetBytes)
        self.maxPreviewRows = max(1, maxPreviewRows)
    }

    // MARK: - Import

    /// Import a CSV/TSV file and store it as a result handle.
    /// Returns schema, quick profiles, preview, bounded import report, and the
    /// effective replayable settings (spec §4.2).
    public func importCSV(
        url: URL,
        config: CSVImportConfig
    ) async throws -> (handle: ResultHandle, result: ImportResult) {
        guard config.format != .json else {
            throw ImportError.invalidConfiguration(
                "use importJSON for a .json source (format .json)"
            )
        }
        let imported = try csvImport.importCSV(url: url, config: config)
        return try storeImported(imported, config: config, url: url)
    }

    /// Import a JSON array-of-objects file (DEC-BRIEF-22, TASK-P5-008).
    /// The recorded settings always carry `format == .json`, so reload,
    /// eviction replay and project persistence use the JSON contract.
    public func importJSON(
        url: URL,
        config: CSVImportConfig
    ) async throws -> (handle: ResultHandle, result: ImportResult) {
        var effective = config
        effective.format = .json
        let imported = try jsonImport.importJSON(url: url, config: effective)
        return try storeImported(imported, config: effective, url: url)
    }

    /// Import a source using its recorded format. Callers that replay persisted
    /// settings (project open, source reload) should use this entry point so a
    /// `.json` source never goes through the CSV tokenizer.
    public func importSource(
        url: URL,
        config: CSVImportConfig
    ) async throws -> (handle: ResultHandle, result: ImportResult) {
        switch config.format {
        case .json:
            return try await importJSON(url: url, config: config)
        case .csv, .tsv:
            return try await importCSV(url: url, config: config)
        }
    }

    /// Stores a parsed dataset and builds the shared import result. Kept
    /// format-agnostic so CSV/TSV and JSON share one lifecycle contract.
    private func storeImported(
        _ imported: ImportedDataset,
        config: CSVImportConfig,
        url: URL
    ) throws -> (handle: ResultHandle, result: ImportResult) {
        protectedSourcePaths.insert(SourcePathSafety.canonical(url).path)
        if !protectedSourceURLs.contains(where: { SourcePathSafety.sameFile($0, url) }) {
            protectedSourceURLs.append(url)
        }
        let columnOrder = imported.schema.map(\.name)

        // Quick profile immediately after load (spec §4.3), cached by version.
        let quick = try profiler.profile(
            frame: imported.frame,
            schema: imported.schema,
            mode: .quick
        )
        let diagnostics = Self.runtimeDiagnostics(
            from: imported.report,
            format: config.format
        )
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

        accessTick += 1
        let handle = ResultHandle()
        var initialTransforms: [String: ColumnTransform] = [:]
        for (column, type) in config.columnTypeOverrides {
            initialTransforms[column] = ColumnTransform(type: type, policy: config.invalidValuePolicy)
        }
        let dataset = Dataset(
            frame: imported.frame,
            sourceFrame: imported.sourceFrame,
            schema: imported.schema,
            columnOrder: columnOrder,
            generation: 0,
            sourceConfig: config,
            sourceURL: url,
            sourceFingerprint: Self.sourceFingerprint(for: url),
            createdAt: Date(),
            status: diagnostics.isEmpty ? .succeeded : .succeededWithWarnings,
            diagnostics: diagnostics,
            profileCache: [profileKey: cachedProfile],
            transformOverrides: initialTransforms,
            estimatedBytes: MemoryEstimator.estimateBytes(
                frame: imported.frame,
                sourceFrame: imported.sourceFrame
            ),
            lastAccessTick: accessTick
        )
        datasets[handle.id] = dataset
        evictIfNeeded(protecting: handle.id)

        let previewLimit = min(100, maxPreviewRows, imported.frame.rows.count)
        let previewRowIDs = Array(0..<previewLimit)
        let previewCells = previewGenerator.renderCells(
            frame: imported.frame,
            schema: imported.schema,
            columns: columnOrder,
            rowIndices: previewRowIDs,
            sourceFrame: imported.sourceFrame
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
                limit: previewLimit,
                totalRows: imported.frame.rows.count,
                columns: columnOrder,
                columnTypes: columnOrder.map { name in
                    imported.schema.first { $0.name == name }?.type ?? .string
                },
                rowIDs: previewRowIDs,
                cells: previewCells
            )],
            generation: 0,
            settings: config,
            report: imported.report
        )

        return (handle, result)
    }

    /// Advisory memory preflight for a would-be full import (spec §4.2).
    /// The engine does not block the import on this signal; callers decide
    /// whether to preview first or load fully.
    public func preflightImport(url: URL, config: CSVImportConfig) throws -> ImportPreflight {
        let sniff: ImportSniff
        switch config.format {
        case .json:
            sniff = try jsonImport.sniff(url: url, config: config)
        case .csv, .tsv:
            sniff = try csvImport.sniff(url: url, config: config)
        }
        let records = max(1, sniff.sampleRecordCount)
        let averageRowBytes = max(1, sniff.sampleBytes / records)
        let estimatedRows = max(1, sniff.fileSizeBytes / averageRowBytes)
        let estimatedColumnCount = max(1, sniff.columnCount)
        // Typed values ~16 bytes/value plus the preserved source text, with a
        // measured 8× file-size floor (1M CSV/JSON measured 8.0×/9.3×, 100k CSV
        // 9.6×). The floor makes a degenerate sniff (no complete record in the
        // prefix) conservative instead of 8.3× under (DEC-BRIEF-27 R4).
        let typedBytes = estimatedRows * estimatedColumnCount * 16 + sniff.fileSizeBytes
        let estimatedResidentBytes = max(typedBytes, sniff.fileSizeBytes * 8)

        // DEC-BRIEF-27 R6: the budget is an eviction policy, so the answer to
        // "will this file fit?" is the transient peak vs available memory.
        let peakFactor = config.format == .json
            ? DataEngine.jsonPeakFactor
            : DataEngine.csvPeakFactor
        let estimatedPeakBytes = Int(
            (Double(estimatedResidentBytes) * peakFactor).rounded(.up)
        )
        let availableMemory = DataEngine.availableMemoryBytes()
        let fitsMemory = availableMemory == 0 || estimatedPeakBytes <= availableMemory

        let current = residentBytes()
        let fits = memoryBudgetBytes == 0 || current + estimatedResidentBytes <= memoryBudgetBytes
        let recommendation: ImportPreflightRecommendation =
            (fits && fitsMemory) ? .proceed : .previewFirst

        let note: String
        if fits && fitsMemory {
            note = "Estimated \(estimatedResidentBytes) bytes resident (peak ~\(estimatedPeakBytes) bytes) "
                + "fits the configured budget"
                + (availableMemory > 0 ? " and available memory (\(availableMemory) bytes)." : ".")
        } else {
            var reasons: [String] = []
            if !fits {
                reasons.append(
                    "exceeds the remaining budget (\(max(0, memoryBudgetBytes - current)) bytes)"
                )
            }
            if !fitsMemory {
                reasons.append(
                    "its peak (~\(estimatedPeakBytes) bytes) exceeds available memory (\(availableMemory) bytes)"
                )
            }
            note = "Estimated \(estimatedResidentBytes) bytes resident "
                + reasons.joined(separator: " and ")
                + ". Import a bounded preview or raise the memory budget before loading the full file."
        }

        return ImportPreflight(
            fileSizeBytes: sniff.fileSizeBytes,
            estimatedRows: estimatedRows,
            estimatedColumnCount: estimatedColumnCount,
            estimatedResidentBytes: estimatedResidentBytes,
            budgetBytes: memoryBudgetBytes,
            currentResidentBytes: current,
            fitsBudget: fits,
            estimatedPeakBytes: estimatedPeakBytes,
            availableMemoryBytes: availableMemory,
            fitsAvailableMemory: fitsMemory,
            recommendation: recommendation,
            note: note
        )
    }

    // MARK: - Preflight policy constants

    /// Measured peak/resident ratios (TASK-P6-001-BENCH §4.1): CSV 2.76–3.15×,
    /// JSON 1.25×; rounded up for the advisory.
    static let csvPeakFactor = 3.2
    static let jsonPeakFactor = 1.3

    /// Bytes the system can hand to this process without swapping (free +
    /// inactive + speculative + purgeable pages), or 0 when the kernel cannot
    /// answer (treated as "unknown", never as "plenty"). Advisory only: another
    /// process can consume the same pages before the import allocates.
    static func availableMemoryBytes() -> Int {
        var stats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size
        )
        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        let pages = Int(stats.free_count)
            + Int(stats.inactive_count)
            + Int(stats.speculative_count)
            + Int(stats.purgeable_count)
        return max(0, pages * Int(vm_page_size))
    }

    // MARK: - Store (for P3 pipeline output)

    /// Store an already-loaded DataFrame and return a handle.
    /// Pipeline datasets have no source file, so they are never auto-evicted.
    public func storeDataset(
        frame: DataFrame,
        schema: [ColumnSpec],
        columnOrder: [String]? = nil
    ) -> ResultHandle {
        accessTick += 1
        let handle = ResultHandle()
        let order = columnOrder ?? schema.map(\.name)
        datasets[handle.id] = Dataset(
            frame: frame,
            sourceFrame: nil,
            schema: schema,
            columnOrder: order,
            generation: 0,
            sourceConfig: nil,
            sourceURL: nil,
            sourceFingerprint: nil,
            createdAt: Date(),
            status: .succeeded,
            diagnostics: [],
            profileCache: [:],
            transformOverrides: [:],
            estimatedBytes: MemoryEstimator.estimateBytes(frame: frame),
            lastAccessTick: accessTick
        )
        evictIfNeeded(protecting: handle.id)
        return handle
    }

    // MARK: - Query

    /// Get the DataFrame for a handle. Internal use by execution engine (P3).
    public func dataset(handle: ResultHandle) throws -> (frame: DataFrame, schema: [ColumnSpec], columnOrder: [String], generation: Int) {
        bumpAccess(handle)
        guard let ds = datasets[handle.id] else {
            throw unavailable(handle)
        }
        return (ds.frame, ds.schema, ds.columnOrder, ds.generation)
    }

    /// Schema is metadata and stays available after eviction.
    public func schema(for handle: ResultHandle) throws -> [ColumnSpec] {
        if let ds = datasets[handle.id] { return ds.schema }
        if let evicted = evictedDatasets[handle.id] { return evicted.schema }
        throw unavailable(handle)
    }

    /// Column order is metadata and stays available after eviction.
    public func columnOrder(for handle: ResultHandle) throws -> [String] {
        if let ds = datasets[handle.id] { return ds.columnOrder }
        if let evicted = evictedDatasets[handle.id] { return evicted.columnOrder }
        throw unavailable(handle)
    }

    /// Row count is metadata and stays available after eviction.
    public func rowCount(for handle: ResultHandle) throws -> Int {
        if let ds = datasets[handle.id] { return ds.frame.rows.count }
        if let evicted = evictedDatasets[handle.id] { return evicted.rowCount }
        throw unavailable(handle)
    }

    /// Column count is metadata and stays available after eviction.
    public func columnCount(for handle: ResultHandle) throws -> Int {
        if let ds = datasets[handle.id] { return ds.frame.columns.count }
        if let evicted = evictedDatasets[handle.id] { return evicted.columnCount }
        throw unavailable(handle)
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
        bumpAccess(handle)
        guard var ds = datasets[handle.id] else {
            throw unavailable(handle)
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
    /// Works for resident and evicted handles.
    public func runtimeMetadata(for handle: ResultHandle) throws -> DatasetRuntimeMetadata {
        if let ds = datasets[handle.id] {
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
                cache: cache,
                isResident: true,
                isPinned: pinnedIDs.contains(handle.id),
                estimatedFootprintBytes: ds.estimatedBytes,
                sourceDisplayName: ds.sourceURL?.lastPathComponent
            )
        }

        if let evicted = evictedDatasets[handle.id] {
            return DatasetRuntimeMetadata(
                handle: handle,
                status: .stale,
                result: ResultMetadata(
                    rowCount: evicted.rowCount,
                    columnCount: evicted.columnCount,
                    generation: evicted.generation,
                    createdAt: evicted.createdAt
                ),
                diagnostics: evicted.diagnostics,
                cache: CacheMetadata(
                    cachedProfileModes: [],
                    cachedProfileGeneration: nil,
                    cachedDatasetCount: datasets.count
                ),
                isResident: false,
                isPinned: false,
                estimatedFootprintBytes: evicted.estimatedBytes,
                sourceDisplayName: evicted.sourceURL.lastPathComponent
            )
        }

        throw EngineError.datasetNotFound(handle.id)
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
        bumpAccess(handle)
        guard let ds = datasets[handle.id] else {
            throw unavailable(handle)
        }
        // The dataset's recorded column order is the default projection;
        // schema order may differ after an explicit preview/dataset reorder.
        var effectiveQuery = query
        if effectiveQuery.projection == nil {
            effectiveQuery.projection = PreviewProjection(ds.columnOrder)
        }
        let evaluator = PreviewQueryEvaluator(config: ds.sourceConfig ?? CSVImportConfig())
        let evaluated = try evaluator.evaluate(
            frame: ds.frame,
            schema: ds.schema,
            query: effectiveQuery,
            maxRows: maxPreviewRows
        )
        let cells = previewGenerator.renderCells(
            frame: ds.frame,
            schema: ds.schema,
            columns: evaluated.columns,
            rowIndices: evaluated.rowIndices,
            sourceFrame: ds.sourceFrame
        )
        let typeByColumn = Dictionary(ds.schema.map { ($0.name, $0.type) },
                                      uniquingKeysWith: { first, _ in first })
        return PreviewPage(
            offset: query.offset,
            limit: min(query.limit, maxPreviewRows),
            totalRows: evaluated.totalRows,
            columns: evaluated.columns,
            columnTypes: evaluated.columns.map { typeByColumn[$0] ?? .string },
            rowIDs: evaluated.rowIndices,
            cells: cells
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
        bumpAccess(handle)
        guard var ds = datasets[handle.id] else {
            throw unavailable(handle)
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
            let profiles = try profiler.profile(
                frame: ds.frame,
                schema: [ds.schema[colIndex]],
                mode: .quick,
                configuration: ProfilingConfiguration()
            ).profiles
            guard let profile = profiles.first else {
                throw EngineError.invalidOperation("Profile unavailable for column '\(columnName)'")
            }
            return (ds.schema, profile, report)
        }

        let outcome = try converter.convert(
            rawValues,
            to: newType,
            column: columnName,
            policy: policy
        )

        // Build the candidate frame/profile first; commit only if profiling
        // succeeds. A cancellation therefore leaves the dataset untouched
        // (gate N-04: no partial mutation before CancellationError).
        var frame = ds.frame
        frame.removeColumn(columnName)
        Self.append(outcome.values, named: columnName, to: &frame)

        var schema = ds.schema
        schema[colIndex].type = outcome.report.appliedType

        let profiles = try profiler.profile(
            frame: frame,
            schema: [schema[colIndex]],
            mode: .quick,
            configuration: ProfilingConfiguration()
        ).profiles
        guard let profile = profiles.first else {
            throw EngineError.invalidOperation("Profile unavailable for column '\(columnName)'")
        }

        ds.frame = frame
        ds.schema = schema
        ds.generation += 1
        ds.sourceConfig?.columnTypeOverrides[columnName] = newType
        ds.transformOverrides[columnName] = ColumnTransform(type: newType, policy: policy)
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
        ds.estimatedBytes = MemoryEstimator.estimateBytes(frame: ds.frame, sourceFrame: ds.sourceFrame)
        datasets[handle.id] = ds
        return (ds.schema, profile, outcome.report)
    }

    /// Effective import settings recorded for a handle (replayable).
    /// Available for evicted handles because settings are metadata.
    public func importConfig(for handle: ResultHandle) throws -> CSVImportConfig {
        if let ds = datasets[handle.id], let config = ds.sourceConfig { return config }
        if let evicted = evictedDatasets[handle.id] { return evicted.sourceConfig }
        if datasets[handle.id] != nil {
            throw EngineError.invalidOperation("Dataset was not created by a file import")
        }
        throw unavailable(handle)
    }

    // MARK: - Column reorder / drop

    /// Reorder columns in the stored dataset.
    public func reorderColumns(handle: ResultHandle, from: Int, to: Int) throws -> [String] {
        bumpAccess(handle)
        guard var ds = datasets[handle.id] else {
            throw unavailable(handle)
        }
        guard from >= 0, from < ds.columnOrder.count, to >= 0, to < ds.columnOrder.count else {
            throw EngineError.invalidOperation("Column index out of range")
        }
        let name = ds.columnOrder.remove(at: from)
        ds.columnOrder.insert(name, at: to)
        if let schemaIndex = ds.schema.firstIndex(where: { $0.name == name }) {
            let spec = ds.schema.remove(at: schemaIndex)
            ds.schema.insert(spec, at: min(to, ds.schema.count))
        }
        ds.generation += 1
        ds.profileCache.removeAll()
        datasets[handle.id] = ds
        return ds.columnOrder
    }

    /// Drops a column from both the typed frame and the preserved source frame.
    public func dropColumn(handle: ResultHandle, columnName: String) throws -> [ColumnSpec] {
        bumpAccess(handle)
        guard var ds = datasets[handle.id] else {
            throw unavailable(handle)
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
        ds.estimatedBytes = MemoryEstimator.estimateBytes(frame: ds.frame, sourceFrame: ds.sourceFrame)
        datasets[handle.id] = ds
        return ds.schema
    }

    // MARK: - Export

    /// Export a stored dataset to a NEW CSV artifact.
    ///
    /// - Refuses to write over the dataset's original source file, ever.
    /// - Refuses to overwrite an existing destination unless the settings
    ///   explicitly use `.overwrite` (spec §4.8 confirmation contract).
    @discardableResult
    public func exportCSV(
        handle: ResultHandle,
        to url: URL,
        settings: CSVExportSettings
    ) throws -> ExportArtifact {
        let ds = try exportDataset(
            handle: handle,
            to: url,
            overwritePolicy: settings.overwritePolicy
        )
        let fileManager = FileManager.default

        let config = ds.sourceConfig ?? CSVImportConfig()
        let protected = protectedSourceURLs + (ds.sourceURL.map { [$0] } ?? [])
        var effectiveSettings = settings
        if effectiveSettings.delimiter == nil {
            effectiveSettings.delimiter = config.delimiter
        }
        if effectiveSettings.encoding == nil {
            effectiveSettings.encoding = config.encoding
        }
        if effectiveSettings.quoteCharacter == nil {
            effectiveSettings.quoteCharacter = config.quoteCharacter
        }
        if effectiveSettings.dateFormats.isEmpty {
            effectiveSettings.dateFormats = config.dateFormats
            effectiveSettings.localeIdentifier = config.localeIdentifier
        }
        if effectiveSettings.decimalSeparator == nil {
            effectiveSettings.decimalSeparator = config.decimalSeparator
        }
        if effectiveSettings.thousandsSeparator == nil {
            effectiveSettings.thousandsSeparator = config.thousandsSeparator
        }

        let missingTokens = config.missingValueTokens
        let requestedNull = settings.nullRepresentation
        if !requestedNull.isEmpty {
            guard missingTokens.contains(where: {
                !$0.isEmpty && $0.caseInsensitiveCompare(requestedNull) == .orderedSame
            }) else {
                throw EngineError.invalidOperation(
                    "nullRepresentation must match one of the recorded missingValueTokens"
                )
            }
            effectiveSettings.nullRepresentation = requestedNull
        } else if config.emptyStringPolicy == .missing {
            effectiveSettings.nullRepresentation = ""
        } else {
            guard let token = missingTokens.first(where: { !$0.isEmpty }) else {
                throw EngineError.invalidOperation(
                    "emptyStringPolicy .emptyString requires a non-empty missing token for export nulls"
                )
            }
            effectiveSettings.nullRepresentation = token
        }

        // Reject settings that cannot round-trip with a valid import config
        // (delimiter/quote/newline collisions, gate N-21/N-22) before the
        // exporter creates a temp file.
        try CSVExport.validate(effectiveSettings)

        try exporter.export(
            frame: ds.frame,
            schema: ds.schema,
            columnOrder: ds.columnOrder,
            to: url,
            settings: effectiveSettings,
            missingValueTokens: missingTokens,
            protectedURLs: protected
        )

        let attributes = try? fileManager.attributesOfItem(atPath: url.path)
        let byteCount = (attributes?[.size] as? NSNumber)?.intValue ?? 0
        return ExportArtifact(
            destination: url.path,
            rowCount: ds.frame.rows.count,
            columnCount: ds.columnOrder.count,
            byteCount: byteCount
        )
    }

    /// Export a stored dataset as a JSON array of objects (DEC-BRIEF-22).
    /// Values keep their native JSON kinds; dates are ISO-8601 strings; the
    /// document follows the dataset's column order.
    public func exportJSON(
        handle: ResultHandle,
        to url: URL,
        settings: JSONExportSettings
    ) throws -> ExportArtifact {
        let ds = try exportDataset(
            handle: handle,
            to: url,
            overwritePolicy: settings.overwritePolicy
        )
        let protected = protectedSourceURLs + (ds.sourceURL.map { [$0] } ?? [])
        try jsonExporter.export(
            frame: ds.frame,
            schema: ds.schema,
            columnOrder: ds.columnOrder,
            to: url,
            settings: settings,
            protectedURLs: protected
        )

        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        let byteCount = (attributes?[.size] as? NSNumber)?.intValue ?? 0
        return ExportArtifact(
            destination: url.path,
            rowCount: ds.frame.rows.count,
            columnCount: ds.columnOrder.count,
            byteCount: byteCount
        )
    }

    /// Shared export destination contract for CSV and JSON: source files,
    /// directories, and existing destinations are rejected before any writer
    /// creates a temp file (spec §4.8; gate P3 G1C-01, UI-C02).
    private func exportDataset(
        handle: ResultHandle,
        to url: URL,
        overwritePolicy: ExportOverwritePolicy
    ) throws -> Dataset {
        bumpAccess(handle)
        guard let ds = datasets[handle.id] else {
            throw unavailable(handle)
        }

        let destination = SourcePathSafety.canonical(url)
        if protectedSourceURLs.contains(where: { SourcePathSafety.sameFile($0, url) })
            || protectedSourcePaths.contains(where: {
                $0.caseInsensitiveCompare(destination.path) == .orderedSame
            }) {
            throw EngineError.exportWouldOverwriteSource(url.path)
        }
        if let source = ds.sourceURL, SourcePathSafety.sameFile(source, url) {
            throw EngineError.exportWouldOverwriteSource(url.path)
        }

        let fileManager = FileManager.default
        var destinationIsDirectory: ObjCBool = false
        if fileManager.fileExists(atPath: url.path, isDirectory: &destinationIsDirectory),
           destinationIsDirectory.boolValue {
            throw EngineError.invalidOperation("Export destination is a directory: \(url.path)")
        }
        if fileManager.fileExists(atPath: url.path), overwritePolicy == .failIfExists {
            throw EngineError.exportDestinationExists(url.path)
        }
        return ds
    }

    // MARK: - Lifecycle

    /// Pin a resident result. This is the engine's "currently in use" contract
    /// (spec §5.6, DEC-BRIEF-9): the UI must pin the active dataset for the
    /// duration of use; automatic budget eviction never removes a pinned result.
    public func pin(handle: ResultHandle) throws {
        guard datasets[handle.id] != nil else {
            throw unavailable(handle)
        }
        pinnedIDs.insert(handle.id)
    }

    /// Release a pin. Safe to call for any handle. Re-applies the memory
    /// budget immediately, since the released dataset may now be evictable.
    public func unpin(handle: ResultHandle) {
        pinnedIDs.remove(handle.id)
        evictIfNeeded(protecting: nil)
    }

    /// Explicitly evict a resident dataset to its metadata tombstone.
    /// Pinned results and datasets without a source file cannot be evicted.
    public func evict(handle: ResultHandle) throws {
        guard let ds = datasets[handle.id] else {
            if evictedDatasets[handle.id] != nil { return }
            throw EngineError.datasetNotFound(handle.id)
        }
        guard !pinnedIDs.contains(handle.id) else {
            throw EngineError.datasetPinned(handle.id)
        }
        guard ds.sourceURL != nil, ds.sourceConfig != nil else {
            throw EngineError.datasetNotRecomputable(handle.id)
        }
        evictToTombstone(id: handle.id, dataset: ds)
    }

    /// Recompute an evicted result from its source file + recorded settings,
    /// or return metadata when the handle is already resident.
    @discardableResult
    public func reload(handle: ResultHandle) async throws -> DatasetRuntimeMetadata {
        if datasets[handle.id] != nil {
            bumpAccess(handle)
            return try runtimeMetadata(for: handle)
        }
        guard let tombstone = evictedDatasets[handle.id] else {
            throw EngineError.datasetNotFound(handle.id)
        }

        guard FileManager.default.fileExists(atPath: tombstone.sourceURL.path) else {
            throw EngineError.sourceMissingOnReload(tombstone.sourceURL.path)
        }
        guard let currentFingerprint = Self.sourceFingerprint(for: tombstone.sourceURL),
              currentFingerprint == tombstone.sourceFingerprint else {
            throw EngineError.sourceChangedOnReload(tombstone.sourceURL.path)
        }

        // Replay-safe import config: import-time overrides are replayed as
        // recorded transforms, so the importer must not reject them again
        // (gate N-05).
        var replayConfig = tombstone.sourceConfig
        replayConfig.columnTypeOverrides = [:]
        replayConfig.invalidValuePolicy = .convertToNull
        let imported: ImportedDataset
        switch replayConfig.format {
        case .json:
            imported = try jsonImport.importJSON(url: tombstone.sourceURL, config: replayConfig)
        case .csv, .tsv:
            imported = try csvImport.importCSV(url: tombstone.sourceURL, config: replayConfig)
        }
        let restored = try applyTransforms(imported: imported, tombstone: tombstone)
        let quick = try profiler.profile(
            frame: restored.frame,
            schema: restored.schema,
            mode: .quick
        )
        accessTick += 1
        let profileKey = ProfileCacheKey(
            generation: tombstone.generation,
            mode: .quick,
            configuration: ProfilingConfiguration()
        )
        let dataset = Dataset(
            frame: restored.frame,
            sourceFrame: restored.sourceFrame,
            schema: restored.schema,
            columnOrder: restored.columnOrder,
            generation: tombstone.generation,
            sourceConfig: tombstone.sourceConfig,
            sourceURL: tombstone.sourceURL,
            sourceFingerprint: tombstone.sourceFingerprint,
            createdAt: tombstone.createdAt,
            status: tombstone.diagnostics.isEmpty ? .succeeded : .succeededWithWarnings,
            diagnostics: tombstone.diagnostics,
            profileCache: [profileKey: ProfileResult(
                profiles: quick.profiles,
                basis: quick.basis,
                generation: tombstone.generation,
                fromCache: false
            )],
            transformOverrides: tombstone.transformOverrides,
            estimatedBytes: MemoryEstimator.estimateBytes(
                frame: restored.frame,
                sourceFrame: restored.sourceFrame
            ),
            lastAccessTick: accessTick
        )
        datasets[handle.id] = dataset
        evictedDatasets.removeValue(forKey: handle.id)
        evictIfNeeded(protecting: handle.id)
        return try runtimeMetadata(for: handle)
    }

    /// Memory-policy snapshot: budget, residents, evictions and pin pressure.
    public func memoryStatus() -> MemoryStatus {
        let resident = residentBytes()
        return MemoryStatus(
            budgetBytes: memoryBudgetBytes,
            residentBytes: resident,
            residentDatasetCount: datasets.count,
            evictedDatasetCount: evictedDatasets.count,
            pinnedDatasetCount: pinnedIDs.filter { datasets[$0] != nil }.count,
            isOverBudget: memoryBudgetBytes > 0 && resident > memoryBudgetBytes
        )
    }

    /// Remove a dataset (resident or evicted) and its metadata.
    public func removeDataset(handle: ResultHandle) {
        datasets.removeValue(forKey: handle.id)
        evictedDatasets.removeValue(forKey: handle.id)
        pinnedIDs.remove(handle.id)
    }

    /// Number of resident datasets.
    public var handleCount: Int { datasets.count }

    /// All resident handles (for diagnostics).
    public func allDatasetIDs() -> [UUID] {
        Array(datasets.keys)
    }

    // MARK: - Private helpers

    private static func runtimeDiagnostics(
        from report: ImportReport,
        format: ImportFileFormat
    ) -> [RuntimeDiagnostic] {
        report.issues.prefix(100).map { issue in
            // JSON diagnostics carry an explicit `json.` namespace so the
            // learning layer can key on stable codes (DEC-BRIEF-22:
            // `json.nestedValue`; mixed/overflow codes are documented in
            // docs/phase-5/p5-008-json.md).
            let code = format == .json
                ? "json.\(issue.kind.rawValue)"
                : issue.kind.rawValue
            return RuntimeDiagnostic(
                severity: .warning,
                code: code,
                message: issue.message,
                column: issue.column
            )
        }
    }

    private func unavailable(_ handle: ResultHandle) -> EngineError {
        evictedDatasets[handle.id] != nil
            ? EngineError.datasetEvicted(handle.id)
            : EngineError.datasetNotFound(handle.id)
    }

    private func bumpAccess(_ handle: ResultHandle) {
        accessTick += 1
        datasets[handle.id]?.lastAccessTick = accessTick
    }

    private func residentBytes() -> Int {
        datasets.values.reduce(0) { $0 + $1.estimatedBytes }
    }

    /// Budget + LRU eviction. Pinned, in-use and non-recomputable datasets are
    /// never eviction candidates; the dataset just created is protected.
    private func evictIfNeeded(protecting protected: UUID?) {
        guard memoryBudgetBytes > 0 else { return }
        while residentBytes() > memoryBudgetBytes {
            let candidates = datasets
                .filter { id, dataset in
                    id != protected
                        && !pinnedIDs.contains(id)
                        && dataset.sourceURL != nil
                        && dataset.sourceConfig != nil
                }
                .sorted { $0.value.lastAccessTick < $1.value.lastAccessTick }
            guard let victim = candidates.first else { break }
            evictToTombstone(id: victim.key, dataset: victim.value)
        }
    }

    private func evictToTombstone(id: UUID, dataset: Dataset) {
        guard let sourceURL = dataset.sourceURL, let config = dataset.sourceConfig else { return }
        evictedDatasets[id] = EvictedDataset(
            schema: dataset.schema,
            columnOrder: dataset.columnOrder,
            rowCount: dataset.frame.rows.count,
            columnCount: dataset.frame.columns.count,
            generation: dataset.generation,
            sourceConfig: config,
            sourceURL: sourceURL,
            sourceFingerprint: dataset.sourceFingerprint,
            createdAt: dataset.createdAt,
            diagnostics: dataset.diagnostics,
            transformOverrides: dataset.transformOverrides,
            estimatedBytes: dataset.estimatedBytes
        )
        datasets.removeValue(forKey: id)
        pinnedIDs.remove(id)
    }

    /// Rebuilds the post-transform dataset shape after a reload: explicit
    /// overrides are replayed from preserved source values, then dropped
    /// columns are removed and the recorded column order/schema is restored.
    private func applyTransforms(
        imported: ImportedDataset,
        tombstone: EvictedDataset
    ) throws -> (frame: DataFrame, sourceFrame: DataFrame, schema: [ColumnSpec], columnOrder: [String]) {
        var frame = imported.frame
        var sourceFrame = imported.sourceFrame
        var schema = imported.schema
        let converter = ColumnConverter(config: tombstone.sourceConfig)

        for (column, transform) in tombstone.transformOverrides.sorted(by: { $0.key < $1.key }) {
            guard sourceFrame.containsColumn(column) else { continue }
            let rawValues = Self.stringValues(from: sourceFrame, column: column)
            let outcome = try converter.convert(
                rawValues,
                to: transform.type,
                column: column,
                policy: transform.policy
            )
            frame.removeColumn(column)
            Self.append(outcome.values, named: column, to: &frame)
            if let index = schema.firstIndex(where: { $0.name == column }) {
                schema[index].type = outcome.report.appliedType
            }
        }

        let keptNames = Set(tombstone.schema.map(\.name))
        for column in frame.columns.map(\.name) where !keptNames.contains(column) {
            frame.removeColumn(column)
            if sourceFrame.containsColumn(column) {
                sourceFrame.removeColumn(column)
            }
        }

        // Use the reviewed dataset's recorded schema/order, but keep only
        // columns that still exist after the replay.
        let surviving = Set(frame.columns.map(\.name))
        let columnOrder = tombstone.columnOrder.filter { surviving.contains($0) }
        let finalSchema = tombstone.schema.filter { surviving.contains($0.name) }
        return (frame, sourceFrame, finalSchema, columnOrder)
    }

    private static func sourceFingerprint(for url: URL) -> SourceFingerprint? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path) else {
            return nil
        }
        let size = (attributes[.size] as? NSNumber)?.intValue ?? 0
        return SourceFingerprint(
            sizeBytes: size,
            modifiedAt: attributes[.modificationDate] as? Date
        )
    }

    private static func canonicalURL(_ url: URL) -> URL {
        url.standardizedFileURL.resolvingSymlinksInPath()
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
    case datasetEvicted(UUID)
    case datasetPinned(UUID)
    case datasetNotRecomputable(UUID)
    case exportDestinationExists(String)
    case exportWouldOverwriteSource(String)
    case sourceChangedOnReload(String)
    case sourceMissingOnReload(String)

    public var errorDescription: String? {
        switch self {
        case .datasetNotFound(let id): return "Dataset not found: \(id)"
        case .columnNotFound(let name): return "Column not found: \(name)"
        case .invalidOperation(let msg): return "Invalid operation: \(msg)"
        case .datasetEvicted(let id): return "Dataset is evicted (metadata only): \(id). Reload it before use."
        case .datasetPinned(let id): return "Dataset is pinned and cannot be evicted: \(id)"
        case .datasetNotRecomputable(let id): return "Dataset has no source file and cannot be recomputed: \(id)"
        case .exportDestinationExists(let path): return "Export destination already exists: \(path)"
        case .exportWouldOverwriteSource(let path): return "Export would overwrite the original source file: \(path)"
        case .sourceChangedOnReload(let path): return "Source file changed since import; reload rejected: \(path)"
        case .sourceMissingOnReload(let path): return "Source file is missing; reload rejected: \(path)"
        }
    }
}
