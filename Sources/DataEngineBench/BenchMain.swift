// Sources/DataEngineBench/BenchMain.swift
// TASK-P6-001-BENCH — scenario dispatch for the data-engine benchmark
// harness (release build, one scenario per process so memory numbers stay
// independent). Public APIs only; no engine behavior change.
//
// Usage (see scripts/bench-engine.sh):
//   DataEngineBench gen <dir>
//   DataEngineBench env
//   DataEngineBench idle
//   DataEngineBench preflight <file> <csv|json>
//   DataEngineBench import <file> <csv|json> [expected-rows]
//   DataEngineBench preview-page <csv>
//   DataEngineBench preview-filter-sort <csv>
//   DataEngineBench profile <csv> quick|full
//   DataEngineBench profile-accuracy <csv> [sample-size]
//   DataEngineBench aggregate <csv> | unpivot <csv> | join <left.csv> <right.csv>
//   DataEngineBench export-csv <csv> <out.csv> | export-json <csv> <out.json>
//   DataEngineBench evict-reload <small.csv> <big.csv>
//   DataEngineBench budget-default <big.csv> <small.csv>

import Foundation
import TabularData
import Domain
import DataEngine
import Execution

@main
struct BenchMain {

    static func main() async {
        let args = Array(CommandLine.arguments.dropFirst())
        guard let mode = args.first else {
            printUsage()
            exit(2)
        }
        do {
            try await dispatch(mode: mode, args: Array(args.dropFirst()))
        } catch {
            print("ERROR \(mode): \(error)")
            exit(1)
        }
    }

    static func dispatch(mode: String, args: [String]) async throws {
        switch mode {
        case "gen":
            guard args.count == 1 else { throw usageError }
            printEnvironment(buildConfiguration: "release (via scripts/bench-engine.sh)")
            try BenchFixture.generateAll(directory: args[0])
        case "env":
            printEnvironment(buildConfiguration: "release (via scripts/bench-engine.sh)")
        case "idle":
            _ = DataEngine()
            print("CHECK idle_engine_created ok")
        case "preflight":
            guard args.count == 2 else { throw usageError }
            try await runPreflight(file: args[0], format: args[1])
        case "import":
            guard args.count >= 2 else { throw usageError }
            // args: <file> [csv|json] [expected-rows]
            let format = args.count > 1 ? args[1] : "csv"
            let expected = args.count > 2 ? Int(args[2]) : nil
            try await runImport(file: args[0], format: format, expectedRows: expected)
        case "preview-page":
            guard args.count == 1 else { throw usageError }
            try await runPreviewPage(file: args[0])
        case "preview-filter-sort":
            guard args.count == 1 else { throw usageError }
            try await runPreviewFilterSort(file: args[0])
        case "preview-memory":
            // Isolated evaluator benchmark (no import): same query shape as
            // preview-filter-sort on an in-memory frame.
            guard args.count >= 1 else { throw usageError }
            try await runPreviewInMemory(rows: Int(args[0]) ?? 1_000_000)
        case "profile":
            guard args.count == 2 else { throw usageError }
            try await runProfile(file: args[0], modeName: args[1])
        case "profile-accuracy":
            guard args.count >= 1 else { throw usageError }
            try await runProfileAccuracy(
                file: args[0],
                sampleSize: args.count > 1 ? (Int(args[1]) ?? 10_000) : 10_000
            )
        case "aggregate":
            guard args.count == 1 else { throw usageError }
            try await runAggregate(file: args[0])
        case "unpivot":
            guard args.count == 1 else { throw usageError }
            try await runUnpivot(file: args[0])
        case "join":
            guard args.count == 2 else { throw usageError }
            try await runJoin(left: args[0], right: args[1])
        case "export-csv":
            guard args.count == 2 else { throw usageError }
            try await runExport(file: args[0], destination: args[1], format: .csv)
        case "export-json":
            guard args.count == 2 else { throw usageError }
            try await runExport(file: args[0], destination: args[1], format: .json)
        case "evict-reload":
            guard args.count == 2 else { throw usageError }
            try await runEvictReload(small: args[0], big: args[1])
        case "budget-default":
            guard args.count == 2 else { throw usageError }
            try await runBudgetDefault(big: args[0], small: args[1])
        case "suite-csv":
            // args: <big.csv> <small.csv> <export-dir>
            guard args.count == 3 else { throw usageError }
            try await runSuiteCsv(big: args[0], small: args[1], exportDir: args[2])
        case "suite-100k":
            // args: <100k.csv> <export-dir>
            guard args.count == 2 else { throw usageError }
            try await runSuite100k(file: args[0], exportDir: args[1])
        default:
            printUsage()
            exit(2)
        }
    }

    static var usageError: NSError {
        NSError(domain: "bench", code: 2,
                userInfo: [NSLocalizedDescriptionKey: "wrong arguments"])
    }

    static func printUsage() {
        print("DataEngineBench — TASK-P6-001-BENCH release benchmark harness")
    }

    // MARK: - Shared helpers

    static func makeEngine(budgetBytes: Int? = nil) -> DataEngine {
        if let budgetBytes {
            return DataEngine(memoryBudgetBytes: budgetBytes)
        }
        // Current default budget (1 GiB since DEC-BRIEF-27). The published
        // 1M numbers were taken at the old 256 MB default; see
        // docs/phase-6/data-engine-benchmarks.md §10.
        return DataEngine()
    }

    static func csvConfig(format: ImportFileFormat = .csv) -> CSVImportConfig {
        var config = CSVImportConfig()
        config.format = format
        return config
    }

    /// Import a CSV/TSV file untimed (measurement is around the scenario's
    /// own operation, not the setup import).
    static func loadUntimed(
        _ engine: DataEngine,
        file: String,
        format: ImportFileFormat = .csv
    ) async throws -> ResultHandle {
        var config = csvConfig(format: format)
        if format == .json { config.format = .json }
        let url = URL(fileURLWithPath: file)
        let (handle, result) = try await engine.importSource(url: url, config: config)
        print("SETUP imported rows=\(result.rowCount) columns=\(result.columnCount)")
        return handle
    }

    // MARK: - Scenarios

    static func runPreflight(file: String, format: String) async throws {
        let engine = makeEngine()
        var config = csvConfig(format: format == "json" ? .json : .csv)
        if format == "json" { config.format = .json }
        let url = URL(fileURLWithPath: file)
        let preflight = try await engine.preflightImport(url: url, config: config)
        print("PREFLIGHT estimated_rows=\(preflight.estimatedRows)"
            + " estimated_columns=\(preflight.estimatedColumnCount)"
            + " estimated_resident_mb=\(Measure.mb(preflight.estimatedResidentBytes))"
            + " estimated_peak_mb=\(Measure.mb(preflight.estimatedPeakBytes))"
            + " available_mb=\(Measure.mb(preflight.availableMemoryBytes))"
            + " file_size_mb=\(Measure.mb(preflight.fileSizeBytes))"
            + " fits_budget=\(preflight.fitsBudget)"
            + " fits_memory=\(preflight.fitsAvailableMemory)"
            + " recommendation=\(preflight.recommendation.rawValue)")
    }

    static func runImport(file: String, format: String, expectedRows: Int?) async throws {
        printEnvironment(buildConfiguration: "release (via scripts/bench-engine.sh)")
        let engine = makeEngine()
        var config = csvConfig()
        if format == "json" { config.format = .json }
        let url = URL(fileURLWithPath: file)
        let result = try await timed("import_\(format)") {
            try await engine.importSource(url: url, config: config)
        }
        print("CHECK import_rows=\(result.result.rowCount) columns=\(result.result.columnCount)"
            + " profile_basis=\(result.result.profileBasis.mode.rawValue)"
            + "_sampled=\(result.result.profileBasis.isSampled)")
        if let expectedRows {
            let ok = result.result.rowCount == expectedRows
            print("CHECK expected_rows \(ok ? "ok" : "FAIL") expected=\(expectedRows) actual=\(result.result.rowCount)")
            if !ok { exit(1) }
        }
        let status = await engine.memoryStatus()
        print("MEMORY estimated_resident_mb=\(Measure.mb(status.residentBytes))"
            + " budget_mb=\(Measure.mb(status.budgetBytes))"
            + " over_budget=\(status.isOverBudget)"
            + " evicted=\(status.evictedDatasetCount)")
    }

    static func runPreviewPage(file: String) async throws {
        let engine = makeEngine()
        let handle = try await loadUntimed(engine, file: file)
        let rows = try await engine.rowCount(for: handle)
        // First page (offset 0) and a deep page near the end; both bounded.
        let first = try await timed("preview_page_offset_0_limit_500") {
            try await engine.preview(handle: handle, offset: 0, limit: 500)
        }
        print("CHECK preview_rows total=\(first.totalRows) page_rows=\(first.rowIDs.count)")
        let deep = try await timed("preview_page_offset_\(rows - 500)_limit_500") {
            try await engine.preview(handle: handle, offset: max(0, rows - 500), limit: 500)
        }
        print("CHECK preview_deep total=\(deep.totalRows) page_rows=\(deep.rowIDs.count)")
    }

    /// In-memory evaluator benchmark with no import, so filter/sort cost can be
    /// compared across implementations without a 4-minute CSV load.
    static func runPreviewInMemory(rows: Int) async throws {
        let engine = makeEngine()
        var frame = DataFrame()
        var ids: [Int] = []
        ids.reserveCapacity(rows)
        var values: [Double] = []
        values.reserveCapacity(rows)
        var regions: [String] = []
        regions.reserveCapacity(rows)
        for index in 0..<rows {
            ids.append(index)
            values.append(Double((index &* 37) % 100_000) / 10.0)
            regions.append("region_\(index % 8)")
        }
        frame.append(column: Column<Int>(name: "id", contents: ids))
        frame.append(column: Column<Double>(name: "f1", contents: values))
        frame.append(column: Column<String>(name: "region", contents: regions))
        let handle = await engine.storeDataset(
            frame: frame,
            schema: [
                ColumnSpec(name: "id", type: .integer),
                ColumnSpec(name: "f1", type: .decimal),
                ColumnSpec(name: "region", type: .string)
            ],
            columnOrder: ["id", "f1", "region"]
        )
        let query = PreviewQuery(
            filters: [PreviewFilter(column: "f1", op: .greaterThan, value: "5000")],
            sort: PreviewSort(column: "f1", direction: .descending),
            offset: 0,
            limit: 500
        )
        let page = try await timed("memory_filter_sort") {
            try await engine.preview(handle: handle, query: query)
        }
        print("CHECK memory_filtered=\(page.totalRows)")
        let filterOnly = PreviewQuery(
            filters: [PreviewFilter(column: "f1", op: .greaterThan, value: "5000")],
            offset: 0,
            limit: 500
        )
        _ = try await timed("memory_filter") {
            try await engine.preview(handle: handle, query: filterOnly)
        }
    }

    static func runPreviewFilterSort(file: String) async throws {
        let engine = makeEngine()
        let handle = try await loadUntimed(engine, file: file)
        // The P2-002 residual path: filter + stable sort evaluate over the
        // whole dataset per request, output bounded to one page.
        let query = PreviewQuery(
            filters: [PreviewFilter(column: "f1", op: .greaterThan, value: "5000")],
            sort: PreviewSort(column: "f1", direction: .descending),
            offset: 0,
            limit: 500
        )
        let page = try await timed("preview_filter_sort_f1_gt_5000_sort_desc_page_500") {
            try await engine.preview(handle: handle, query: query)
        }
        print("CHECK filtered_rows=\(page.totalRows) page_rows=\(page.rowIDs.count)")
        // Filter only (no sort) isolates the sort cost.
        let filterOnly = PreviewQuery(
            filters: [PreviewFilter(column: "f1", op: .greaterThan, value: "5000")],
            offset: 0,
            limit: 500
        )
        let pageOnly = try await timed("preview_filter_f1_gt_5000_page_500") {
            try await engine.preview(handle: handle, query: filterOnly)
        }
        print("CHECK filtered_rows_no_sort=\(pageOnly.totalRows)")
    }

    static func runProfile(file: String, modeName: String) async throws {
        let engine = makeEngine()
        let handle = try await loadUntimed(engine, file: file)
        let mode: ProfileMode = modeName == "full" ? .full : .quick
        let request: ProfileRequest
        if mode == .quick {
            // The import path caches a quick profile with the default
            // configuration, so a fresh engine would return a cache hit.
            // Sample size 9_999 keeps the quick sampling semantics (10k-class
            // sample) while forcing an honest cache-miss computation; the
            // default-configuration cost is already inside the import time.
            request = ProfileRequest(
                mode: .quick,
                configuration: ProfilingConfiguration(
                    quickRowThreshold: 100_000,
                    quickSampleSize: 9_999
                )
            )
        } else {
            request = ProfileRequest(mode: .full)
        }
        let result = try await timed("profile_\(modeName)_cache_miss") {
            try await engine.profileResult(handle: handle, request: request)
        }
        print("CHECK profile_basis mode=\(result.basis.mode.rawValue)"
            + " total=\(result.basis.rowsTotal) scanned=\(result.basis.rowsScanned)"
            + " sampled=\(result.basis.isSampled)")
    }

    /// How far the deterministic quick-profile sample is from the exact full
    /// scan — validates the `quickRowThreshold`/`quickSampleSize` defaults on
    /// the headline fixture without changing engine behaviour. `distinct_deficit`
    /// is expected to be large on unique columns (a 10k sample cannot see 1M
    /// distinct values); it is reported so that is visible rather than silently
    /// mistaken for an error. min/max errors are relative (dates: days).
    static func runProfileAccuracy(file: String, sampleSize: Int) async throws {
        let engine = makeEngine()
        let handle = try await loadUntimed(engine, file: file)
        let exact = try await timed("profile_full_exact") {
            try await engine.profileResult(handle: handle, request: ProfileRequest(mode: .full))
        }
        let quick = try await timed("profile_quick_sample_\(sampleSize)") {
            try await engine.profileResult(
                handle: handle,
                request: ProfileRequest(
                    mode: .quick,
                    configuration: ProfilingConfiguration(
                        quickRowThreshold: 100_000,
                        quickSampleSize: sampleSize
                    )
                )
            )
        }
        print("CHECK profile_accuracy sample_rows=\(quick.basis.rowsScanned)"
            + " total_rows=\(quick.basis.rowsTotal)"
            + " sampled=\(quick.basis.isSampled)")
        var worstMissing = 0.0
        var worstDistinct = 0.0
        var worstMin = 0.0
        var worstMax = 0.0
        for (exactProfile, sampledProfile) in zip(exact.profiles, quick.profiles)
        where exactProfile.columnName == sampledProfile.columnName {
            let missingPP = abs(sampledProfile.missingPercent - exactProfile.missingPercent)
            let distinctDeficit = exactProfile.distinctCount > 0
                ? Double(max(0, exactProfile.distinctCount - sampledProfile.distinctCount))
                    / Double(exactProfile.distinctCount)
                : 0
            let (minError, maxError) = statErrors(
                exact: exactProfile, sampled: sampledProfile
            )
            worstMissing = max(worstMissing, missingPP)
            worstDistinct = max(worstDistinct, distinctDeficit)
            worstMin = max(worstMin, minError)
            worstMax = max(worstMax, maxError)
            print("CHECK profile_accuracy column=\(exactProfile.columnName)"
                + " type=\(exactProfile.columnType.rawValue)"
                + " missing_pp=\(four(missingPP))"
                + " distinct_deficit=\(four(distinctDeficit))"
                + " min_exact=\(valueText(exactProfile.min))"
                + " min_sampled=\(valueText(sampledProfile.min))"
                + " min_err_span=\(four(minError))"
                + " max_exact=\(valueText(exactProfile.max))"
                + " max_sampled=\(valueText(sampledProfile.max))"
                + " max_err_span=\(four(maxError))")
        }
        print("CHECK profile_accuracy_worst"
            + " missing_pp=\(four(worstMissing))"
            + " distinct_deficit=\(four(worstDistinct))"
            + " min_err_span=\(four(worstMin)) max_err_span=\(four(worstMax))")
    }

    static func four(_ value: Double) -> String {
        String(format: "%.4f", value)
    }

    /// Min/max errors are normalised by the **observed span** of the column
    /// (exact max − exact min), not by the value itself: several benchmark
    /// columns have an exact min at or near zero, so a value-relative error
    /// explodes for a drift of 0.0001 and says nothing about quality. A
    /// span-normalised error is directly readable as "fraction of the column
    /// range that the sampled extreme is off by".
    static func statErrors(exact: ColumnProfile, sampled: ColumnProfile) -> (Double, Double) {
        let span = valueSpan(exact)
        let denominator: Double
        if let span, span > 1e-9 {
            denominator = span
        } else if let exactMin = exact.min.value {
            denominator = max(1, magnitude(exactMin))
        } else {
            denominator = 1
        }
        let minError = distance(exact.min.value, sampled.min.value) / denominator
        let maxError = distance(exact.max.value, sampled.max.value) / denominator
        return (minError, maxError)
    }

    static func valueSpan(_ profile: ColumnProfile) -> Double? {
        guard let low = profile.min.value, let high = profile.max.value else { return nil }
        return distance(low, high)
    }

    /// Absolute distance in the column's unit; dates are converted to days.
    static func distance(_ lhs: ProfileValue?, _ rhs: ProfileValue?) -> Double {
        guard let lhs, let rhs else { return 0 }
        switch (lhs, rhs) {
        case let (.integer(a), .integer(b)):
            return abs(Double(b) - Double(a))
        case let (.decimal(a), .decimal(b)):
            return abs(b - a)
        case let (.date(a), .date(b)):
            return abs(b.timeIntervalSince(a)) / 86_400.0
        default:
            return 0
        }
    }

    static func magnitude(_ value: ProfileValue) -> Double {
        switch value {
        case .integer(let number): return abs(Double(number))
        case .decimal(let number): return abs(number)
        case .date(let date): return abs(date.timeIntervalSince1970)
        }
    }

    static func valueText(_ statistic: ProfileStatistic) -> String {
        guard let value = statistic.value else { return "n/a" }
        switch value {
        case .integer(let number): return "\(number)"
        case .decimal(let number): return String(format: "%.4f", number)
        case .date(let date): return String(format: "%.0f", date.timeIntervalSince1970)
        }
    }

    static func runAggregate(file: String) async throws {
        let engine = makeEngine()
        let handle = try await loadUntimed(engine, file: file)
        let execution = ExecutionEngine(dataEngine: engine)
        let operation = Domain.Operation.aggregate(
            groupBy: ["region"],
            measures: [
                AggregateMeasure(function: .countStar),
                AggregateMeasure(function: .sum, column: "f1"),
                AggregateMeasure(function: .average, column: "f2"),
            ]
        )
        let result = try await timed("aggregate_groupby_region_count_sum_avg") {
            try await execution.executeOperation(
                operation, on: handle, nodeID: NodeID()
            )
        }
        print("CHECK aggregate_rows=\(result.rowCount) columns=\(result.columnCount)")
    }

    static func runUnpivot(file: String) async throws {
        let engine = makeEngine()
        let handle = try await loadUntimed(engine, file: file)
        let execution = ExecutionEngine(dataEngine: engine)
        let operation = Domain.Operation.unpivot(
            columns: ["v1", "v2"],
            nameColumn: "metric",
            valueColumn: "value"
        )
        let result = try await timed("unpivot_v1_v2") {
            try await execution.executeOperation(
                operation, on: handle, nodeID: NodeID()
            )
        }
        print("CHECK unpivot_rows=\(result.rowCount) columns=\(result.columnCount)")
    }

    static func runJoin(left: String, right: String) async throws {
        let engine = makeEngine()
        let leftHandle = try await loadUntimed(engine, file: left)
        // Pin the left input while the right side is imported. Under the
        // 256 MB budget in force when this evidence was collected, the 1M
        // import was already over budget, so registering the right table
        // would otherwise evict the left one and
        // the join would fail with `datasetEvicted` (the UI pins the working
        // upstream while the join node is selected, spec §5.6).
        try await engine.pin(handle: leftHandle)
        let rightHandle = try await loadUntimed(engine, file: right)
        let execution = ExecutionEngine(dataEngine: engine)
        let operation = Domain.Operation.join(
            kind: .inner,
            keys: [JoinKeyPair(leftColumn: "id", rightColumn: "key_id")]
        )
        let result = try await timed("join_inner_id_key_duplicate_right") {
            try await execution.executeOperation(
                operation, on: [leftHandle, rightHandle], nodeID: NodeID()
            )
        }
        await engine.unpin(handle: leftHandle)
        print("CHECK join_rows=\(result.rowCount) columns=\(result.columnCount)")
        if let diagnostics = result.joinDiagnostics {
            print("CHECK join_left_rows=\(diagnostics.leftRows) matched_left=\(diagnostics.matchedLeftRows)"
                + " unmatched_left=\(diagnostics.unmatchedLeftRows) unmatched_right=\(diagnostics.unmatchedRightRows)"
                + " duplicate_right_keys=\(diagnostics.duplicateRightKeys) many_to_many=\(diagnostics.isManyToMany)")
        }
    }

    static func runExport(file: String, destination: String, format: ImportFileFormat) async throws {
        let engine = makeEngine()
        let handle = try await loadUntimed(engine, file: file)
        let out = URL(fileURLWithPath: destination)
        switch format {
        case .csv:
            let artifact = try await timed("export_csv") {
                try await engine.exportCSV(handle: handle, to: out, settings: CSVExportSettings())
            }
            print("CHECK export rows=\(artifact.rowCount) bytes=\(artifact.byteCount)")
        case .json:
            let artifact = try await timed("export_json") {
                try await engine.exportJSON(handle: handle, to: out, settings: JSONExportSettings())
            }
            print("CHECK export rows=\(artifact.rowCount) bytes=\(artifact.byteCount)")
        default:
            throw usageError
        }
    }

    /// Eviction + reload on a forced small budget: the 1M-row dataset's
    /// estimate exceeds 96 MB, so importing it evicts the smaller resident
    /// dataset (LRU, unpinned, recomputable); reload then rebuilds from
    /// source + recorded config.
    static func runEvictReload(small: String, big: String) async throws {
        let engine = makeEngine(budgetBytes: 96 * 1024 * 1024)
        let smallHandle = try await loadUntimed(engine, file: small)
        _ = try await loadUntimed(engine, file: big)
        let statusAfterEviction = await engine.memoryStatus()
        print("CHECK after_two_imports residents=\(statusAfterEviction.residentDatasetCount)"
            + " evicted=\(statusAfterEviction.evictedDatasetCount)"
            + " estimated_resident_mb=\(Measure.mb(statusAfterEviction.residentBytes))"
            + " budget_mb=96.0")
        guard statusAfterEviction.evictedDatasetCount == 1,
              statusAfterEviction.residentDatasetCount == 1 else {
            print("CHECK eviction happened FAIL")
            exit(1)
        }
        print("CHECK eviction happened ok")
        let metadata = try await timed("reload_evicted_from_source") {
            try await engine.reload(handle: smallHandle)
        }
        print("CHECK reload rows=\(metadata.result.rowCount) status=\(metadata.status)")
        let final = await engine.memoryStatus()
        print("CHECK after_reload residents=\(final.residentDatasetCount) evicted=\(final.evictedDatasetCount)")
    }

    /// Budget behavior validation at the historical **256 MB** default used by
    /// the published benchmark (explicit here so the comparison stays
    /// reproducible after DEC-BRIEF-27 raised the product default to 1 GiB).
    /// Imports the 1M dataset, then a second import, and reports whether the
    /// engine auto-evicted the first dataset (policy behavior, no claims about
    /// real RAM).
    static func runBudgetDefault(big: String, small: String) async throws {
        let engine = makeEngine(budgetBytes: 256 * 1024 * 1024)
        let bigHandle = try await loadUntimed(engine, file: big)
        let afterBig = await engine.memoryStatus()
        print("MEMORY after_big estimated_resident_mb=\(Measure.mb(afterBig.residentBytes))"
            + " budget_mb=\(Measure.mb(afterBig.budgetBytes))"
            + " over_budget=\(afterBig.isOverBudget)"
            + " residents=\(afterBig.residentDatasetCount)"
            + " evicted=\(afterBig.evictedDatasetCount)")
        _ = try await loadUntimed(engine, file: small)
        let afterSmall = await engine.memoryStatus()
        print("MEMORY after_small estimated_resident_mb=\(Measure.mb(afterSmall.residentBytes))"
            + " residents=\(afterSmall.residentDatasetCount)"
            + " evicted=\(afterSmall.evictedDatasetCount)"
            + " big_still_resident=\(afterSmall.residentDatasetCount == 2)")
        // Reload the (possibly evicted) big dataset to prove recomputability.
        let metadata = try await timed("reload_big_default_budget") {
            try await engine.reload(handle: bigHandle)
        }
        print("CHECK reload_big status=\(metadata.status) resident=\(metadata.isResident)")
    }

    // MARK: - Suite modes (one process, one setup import, many measured ops)

    /// Full operation suite over the 1M CSV fixture. One shared import keeps
    /// wall time tractable; per-op memory is read as footprint before/after
    /// deltas, so the shared setup does not contaminate the primary metric.
    static func runSuiteCsv(big: String, small: String, exportDir: String) async throws {
        printEnvironment(buildConfiguration: "release (via scripts/bench-engine.sh)")
        try FileManager.default.createDirectory(atPath: exportDir, withIntermediateDirectories: true)
        let engine = makeEngine()

        // --- setup + import (the import itself is a headline measurement)
        let url = URL(fileURLWithPath: big)
        let imported = try await timed("import_csv_1m") {
            try await engine.importSource(url: url, config: csvConfig())
        }
        let handle = imported.handle
        print("CHECK import_rows=\(imported.result.rowCount) columns=\(imported.result.columnCount)"
            + " basis=\(imported.result.profileBasis.mode.rawValue)"
            + "_sampled=\(imported.result.profileBasis.isSampled)"
            + " scanned=\(imported.result.profileBasis.rowsScanned)")
        if imported.result.rowCount != 1_000_000 {
            print("CHECK expected_rows FAIL expected=1000000 actual=\(imported.result.rowCount)")
            exit(1)
        }
        let status = await engine.memoryStatus()
        print("MEMORY after_import estimated_resident_mb=\(Measure.mb(status.residentBytes))"
            + " budget_mb=\(Measure.mb(status.budgetBytes)) over_budget=\(status.isOverBudget)")
        let rows = try await engine.rowCount(for: handle)

        // Keep the working dataset resident for the whole suite (spec §5.6:
        // never evict a result currently in use — the UI pins the active
        // dataset while its node is selected). Without this pin, registering
        // the first derived result under the 256 MB budget in force when this
        // evidence was collected evicted the 1M import and the next operation
        // failed with `datasetEvicted` (v1 run 20261205-091142). The default-budget eviction policy is still
        // measured explicitly by the `evict-reload` scenario and the final
        // block below, which unpins before importing the second dataset.
        try await engine.pin(handle: handle)

        // --- preview paging (bounded output, unbounded scan)
        for run in 1...3 {
            let first = try await timed("preview_page_offset_0_limit_500_run\(run)") {
                try await engine.preview(handle: handle, offset: 0, limit: 500)
            }
            if run == 1 { print("CHECK preview_rows total=\(first.totalRows)") }
            _ = try await timed("preview_page_offset_\(rows - 500)_limit_500_run\(run)") {
                try await engine.preview(handle: handle, offset: max(0, rows - 500), limit: 500)
            }
        }

        // --- preview filter + stable sort (P2-002 residual scaling path)
        let query = PreviewQuery(
            filters: [PreviewFilter(column: "f1", op: .greaterThan, value: "5000")],
            sort: PreviewSort(column: "f1", direction: .descending),
            offset: 0,
            limit: 500
        )
        let filterOnly = PreviewQuery(
            filters: [PreviewFilter(column: "f1", op: .greaterThan, value: "5000")],
            offset: 0,
            limit: 500
        )
        for run in 1...3 {
            let page = try await timed("preview_filter_sort_f1_gt_5000_run\(run)") {
                try await engine.preview(handle: handle, query: query)
            }
            if run == 1 { print("CHECK filtered_rows=\(page.totalRows)") }
            let pageOnly = try await timed("preview_filter_f1_gt_5000_run\(run)") {
                try await engine.preview(handle: handle, query: filterOnly)
            }
            if run == 1 { print("CHECK filtered_rows_no_sort=\(pageOnly.totalRows)") }
        }

        // --- profiling: quick (cache-miss via 9_999 sample; the default-
        // configuration quick profile ran inside the import above) and full.
        let quickRequest = ProfileRequest(
            mode: .quick,
            configuration: ProfilingConfiguration(quickRowThreshold: 100_000, quickSampleSize: 9_999)
        )
        let quick = try await timed("profile_quick_1m_cache_miss") {
            try await engine.profileResult(handle: handle, request: quickRequest)
        }
        print("CHECK profile_quick basis=\(quick.basis.mode.rawValue) scanned=\(quick.basis.rowsScanned)"
            + " sampled=\(quick.basis.isSampled)")
        let full = try await timed("profile_full_1m_cache_miss") {
            try await engine.profileResult(handle: handle, request: ProfileRequest(mode: .full))
        }
        print("CHECK profile_full basis=\(full.basis.mode.rawValue) scanned=\(full.basis.rowsScanned)"
            + " sampled=\(full.basis.isSampled)")

        // --- reshape: aggregate + unpivot (via ExecutionEngine)
        // One NodeID per operation kind, like the inspector: re-executing the
        // same preview releases the previous ad-hoc result instead of pinning
        // one dataset per run (P3 gate G1C-08).
        let execution = ExecutionEngine(dataEngine: engine)
        let aggregateNode = NodeID()
        let aggregateOp = Domain.Operation.aggregate(
            groupBy: ["region"],
            measures: [
                AggregateMeasure(function: .countStar),
                AggregateMeasure(function: .sum, column: "f1"),
                AggregateMeasure(function: .average, column: "f2"),
            ]
        )
        for run in 1...3 {
            let result = try await timed("aggregate_groupby_region_run\(run)") {
                try await execution.executeOperation(aggregateOp, on: handle, nodeID: aggregateNode)
            }
            if run == 1 { print("CHECK aggregate_rows=\(result.rowCount) columns=\(result.columnCount)") }
        }
        let unpivotNode = NodeID()
        let unpivotOp = Domain.Operation.unpivot(
            columns: ["v1", "v2"], nameColumn: "metric", valueColumn: "value"
        )
        for run in 1...3 {
            let result = try await timed("unpivot_v1_v2_run\(run)") {
                try await execution.executeOperation(unpivotOp, on: handle, nodeID: unpivotNode)
            }
            if run == 1 { print("CHECK unpivot_rows=\(result.rowCount) columns=\(result.columnCount)") }
        }

        // --- export (each run writes a fresh destination: failIfExists)
        for run in 1...2 {
            let out = URL(fileURLWithPath: exportDir).appendingPathComponent("suite_csv_out_\(run).csv")
            let artifact = try await timed("export_csv_run\(run)") {
                try await engine.exportCSV(handle: handle, to: out, settings: CSVExportSettings())
            }
            if run == 1 { print("CHECK export_csv rows=\(artifact.rowCount) bytes=\(artifact.byteCount)") }
        }
        let jsonOut = URL(fileURLWithPath: exportDir).appendingPathComponent("suite_json_out.json")
        let jsonArtifact = try await timed("export_json_run1") {
            try await engine.exportJSON(handle: handle, to: jsonOut, settings: JSONExportSettings())
        }
        print("CHECK export_json rows=\(jsonArtifact.rowCount) bytes=\(jsonArtifact.byteCount)")

        // --- budget behavior: the 1M estimate vs the 256 MB policy used
        // when this evidence was collected (default is 1 GiB since DEC-BRIEF-27)
        // Unpin first: the UI no longer needs the working dataset, so the
        // policy is free to evict it when the second dataset registers.
        await engine.unpin(handle: handle)
        _ = try await loadUntimed(engine, file: small)
        let afterSmall = await engine.memoryStatus()
        print("MEMORY after_small_import estimated_resident_mb=\(Measure.mb(afterSmall.residentBytes))"
            + " residents=\(afterSmall.residentDatasetCount) evicted=\(afterSmall.evictedDatasetCount)"
            + " big_still_resident=\(afterSmall.residentDatasetCount == 2)")
        // Recompute-from-source after eviction is measured by the
        // `evict-reload` scenario (small dataset, cheap reload). Re-importing
        // the 1M dataset here would duplicate that evidence at import cost.
    }

    /// Small-fixture suite: the 100k threshold boundary (quick profile is an
    /// exact scan at exactly `quickRowThreshold`) and the 100k baseline for
    /// the preview/operation scaling table.
    static func runSuite100k(file: String, exportDir: String) async throws {
        printEnvironment(buildConfiguration: "release (via scripts/bench-engine.sh)")
        try FileManager.default.createDirectory(atPath: exportDir, withIntermediateDirectories: true)
        let engine = makeEngine()
        let url = URL(fileURLWithPath: file)
        let imported = try await timed("import_csv_100k") {
            try await engine.importSource(url: url, config: csvConfig())
        }
        let handle = imported.handle
        print("CHECK import_rows=\(imported.result.rowCount) basis=\(imported.result.profileBasis.mode.rawValue)"
            + "_sampled=\(imported.result.profileBasis.isSampled) scanned=\(imported.result.profileBasis.rowsScanned)")
        if imported.result.rowCount != 100_000 {
            print("CHECK expected_rows FAIL expected=100000 actual=\(imported.result.rowCount)")
            exit(1)
        }
        let status = await engine.memoryStatus()
        print("MEMORY after_import estimated_resident_mb=\(Measure.mb(status.residentBytes))"
            + " budget_mb=\(Measure.mb(status.budgetBytes)) over_budget=\(status.isOverBudget)")

        for run in 1...2 {
            _ = try await timed("preview_page_offset_0_limit_500_run\(run)") {
                try await engine.preview(handle: handle, offset: 0, limit: 500)
            }
        }
        let query = PreviewQuery(
            filters: [PreviewFilter(column: "f1", op: .greaterThan, value: "5000")],
            sort: PreviewSort(column: "f1", direction: .descending),
            offset: 0,
            limit: 500
        )
        for run in 1...3 {
            let page = try await timed("preview_filter_sort_f1_gt_5000_run\(run)") {
                try await engine.preview(handle: handle, query: query)
            }
            if run == 1 { print("CHECK filtered_rows=\(page.totalRows)") }
        }
        let quickRequest = ProfileRequest(
            mode: .quick,
            configuration: ProfilingConfiguration(quickRowThreshold: 100_000, quickSampleSize: 9_999)
        )
        let quick = try await timed("profile_quick_100k_cache_miss") {
            try await engine.profileResult(handle: handle, request: quickRequest)
        }
        print("CHECK profile_quick basis=\(quick.basis.mode.rawValue) scanned=\(quick.basis.rowsScanned)"
            + " sampled=\(quick.basis.isSampled)")
        let full = try await timed("profile_full_100k_cache_miss") {
            try await engine.profileResult(handle: handle, request: ProfileRequest(mode: .full))
        }
        print("CHECK profile_full basis=\(full.basis.mode.rawValue) scanned=\(full.basis.rowsScanned)")
        let execution = ExecutionEngine(dataEngine: engine)
        let aggregateOp = Domain.Operation.aggregate(
            groupBy: ["region"],
            measures: [AggregateMeasure(function: .countStar),
                       AggregateMeasure(function: .sum, column: "f1")]
        )
        let result = try await timed("aggregate_groupby_region_run1") {
            try await execution.executeOperation(aggregateOp, on: handle, nodeID: NodeID())
        }
        print("CHECK aggregate_rows=\(result.rowCount)")
    }
}
