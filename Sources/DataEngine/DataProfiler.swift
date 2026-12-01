// DataPrep Studio — Data Engine (P2): column profiling.
// Computes column-level statistics for the Explore view (spec §4.3).
// Every statistic carries an explicit basis: exact full scan or a
// deterministic quick-profile sample; samples are never labeled exact.

import Foundation
import TabularData
import Domain

/// Computes column profiles under an explicit quick/full policy.
public struct DataProfiler: Sendable {

    public init() {}

    /// Backwards-compatible convenience: quick profile, no progress callback.
    public func profile(
        frame: DataFrame,
        schema: [ColumnSpec]
    ) -> [ColumnProfile] {
        let output = try? profile(
            frame: frame,
            schema: schema,
            mode: .quick,
            configuration: ProfilingConfiguration(),
            progress: nil
        )
        return output?.profiles ?? []
    }

    /// Profile all columns and return the profiles plus their basis.
    ///
    /// - Quick mode samples deterministically when `rows > quickRowThreshold`;
    ///   the sample size and threshold are part of the recorded basis.
    /// - Full mode always scans every row, even for large datasets.
    /// - Throws `CancellationError` when the surrounding task is cancelled.
    public func profile(
        frame: DataFrame,
        schema: [ColumnSpec],
        mode: ProfileMode,
        configuration: ProfilingConfiguration = ProfilingConfiguration(),
        progress: (@Sendable (ProfileProgress) -> Void)? = nil
    ) throws -> (profiles: [ColumnProfile], basis: ProfileBasis) {
        try Task.checkCancellation()

        let rowCount = frame.rows.count
        let sampledIndices: [Int]?
        switch mode {
        case .full:
            sampledIndices = nil
        case .quick:
            // Sampling only matters when the configured sample is a strict
            // subset; scanning every row must stay labeled exact.
            if rowCount > configuration.quickRowThreshold,
               configuration.quickSampleSize < rowCount {
                sampledIndices = deterministicSampleIndices(
                    total: rowCount,
                    sampleSize: configuration.quickSampleSize
                )
            } else {
                sampledIndices = nil
            }
        }

        let rowsScanned = sampledIndices?.count ?? rowCount
        let isSampled = sampledIndices != nil
        let basis = ProfileBasis(
            mode: mode,
            rowsTotal: rowCount,
            rowsScanned: rowsScanned,
            isSampled: isSampled,
            configuration: configuration
        )
        let statLabel: ProfileLabel = isSampled
            ? .sampled(sample: rowsScanned, total: rowCount)
            : .exact(rowCount)

        var profiles: [ColumnProfile] = []
        profiles.reserveCapacity(schema.count)

        for (index, spec) in schema.enumerated() {
            try Task.checkCancellation()
            profiles.append(profileColumn(
                frame: frame,
                columnName: spec.name,
                columnType: spec.type,
                rowCount: rowCount,
                sampleIndices: sampledIndices,
                statLabel: statLabel
            ))
            if let progress {
                let completed = index + 1
                progress(ProfileProgress(
                    completedColumns: completed,
                    totalColumns: schema.count,
                    fraction: Double(completed) / Double(schema.count)
                ))
            }
        }

        return (profiles, basis)
    }

    /// Wraps a value with the statistic's basis so sampled min/max can never
    /// be reported as exact (spec §4.3, gate B-02).
    private func statistic(_ value: ProfileValue, label: ProfileLabel) -> ProfileStatistic {
        switch label {
        case .sampled(let sample, let total):
            return .sampledValue(value, sample: sample, total: total)
        case .exact:
            return .value(value)
        case .notApplicable:
            return .notApplicable
        }
    }

    // MARK: - Per-column profiling

    private func profileColumn(
        frame: DataFrame,
        columnName: String,
        columnType: ColumnType,
        rowCount: Int,
        sampleIndices: [Int]?,
        statLabel: ProfileLabel
    ) -> ColumnProfile {
        let missingCount = countMissing(frame: frame, columnName: columnName, sampleIndices: sampleIndices)
        let effectiveTotal = sampleIndices?.count ?? rowCount
        let missingPct = effectiveTotal > 0 ? Double(missingCount) / Double(effectiveTotal) * 100.0 : 0.0

        switch columnType {
        case .integer, .decimal:
            return profileNumeric(frame: frame, columnName: columnName, columnType: columnType,
                                  sampleIndices: sampleIndices,
                                  statLabel: statLabel, missingCount: missingCount, missingPct: missingPct)
        case .string:
            return profileString(frame: frame, columnName: columnName,
                                 sampleIndices: sampleIndices,
                                 statLabel: statLabel, missingCount: missingCount, missingPct: missingPct)
        case .boolean:
            return profileBoolean(frame: frame, columnName: columnName,
                                  sampleIndices: sampleIndices,
                                  statLabel: statLabel, missingCount: missingCount, missingPct: missingPct)
        case .date, .datetime:
            return profileDate(frame: frame, columnName: columnName, columnType: columnType,
                               sampleIndices: sampleIndices,
                               statLabel: statLabel, missingCount: missingCount, missingPct: missingPct)
        }
    }

    // MARK: - Numeric profiling

    private func profileNumeric(
        frame: DataFrame, columnName: String, columnType: ColumnType,
        sampleIndices: [Int]?,
        statLabel: ProfileLabel, missingCount: Int, missingPct: Double
    ) -> ColumnProfile {
        if columnType == .integer {
            let stats = computeNumericStats(frame: frame, columnName: columnName, sampleIndices: sampleIndices, as: Int.self)
            return ColumnProfile(
                columnName: columnName, columnType: columnType,
                missingCount: missingCount, missingPercent: missingPct,
                distinctCount: stats.distinct, topDistribution: stats.distribution,
                min: stats.min.map { statistic(.integer($0), label: statLabel) } ?? .notApplicable,
                max: stats.max.map { statistic(.integer($0), label: statLabel) } ?? .notApplicable,
                statLabel: statLabel
            )
        } else {
            let stats = computeNumericStats(frame: frame, columnName: columnName, sampleIndices: sampleIndices, as: Double.self)
            return ColumnProfile(
                columnName: columnName, columnType: columnType,
                missingCount: missingCount, missingPercent: missingPct,
                distinctCount: stats.distinct, topDistribution: stats.distribution,
                min: stats.min.map { statistic(.decimal($0), label: statLabel) } ?? .notApplicable,
                max: stats.max.map { statistic(.decimal($0), label: statLabel) } ?? .notApplicable,
                statLabel: statLabel
            )
        }
    }

    // MARK: - String profiling

    private func profileString(
        frame: DataFrame, columnName: String,
        sampleIndices: [Int]?,
        statLabel: ProfileLabel, missingCount: Int, missingPct: Double
    ) -> ColumnProfile {
        let (distinct, topDist) = computeStringStats(frame: frame, columnName: columnName, sampleIndices: sampleIndices)
        return ColumnProfile(
            columnName: columnName, columnType: .string,
            missingCount: missingCount, missingPercent: missingPct,
            distinctCount: distinct, topDistribution: topDist,
            min: .notApplicable, max: .notApplicable,
            statLabel: statLabel
        )
    }

    // MARK: - Boolean profiling

    private func profileBoolean(
        frame: DataFrame, columnName: String,
        sampleIndices: [Int]?,
        statLabel: ProfileLabel, missingCount: Int, missingPct: Double
    ) -> ColumnProfile {
        let (distinct, distribution) = computeBooleanStats(frame: frame, columnName: columnName, sampleIndices: sampleIndices)
        return ColumnProfile(
            columnName: columnName, columnType: .boolean,
            missingCount: missingCount, missingPercent: missingPct,
            distinctCount: distinct, topDistribution: distribution,
            min: .notApplicable, max: .notApplicable,
            statLabel: statLabel
        )
    }

    // MARK: - Date profiling

    private func profileDate(
        frame: DataFrame, columnName: String, columnType: ColumnType,
        sampleIndices: [Int]?,
        statLabel: ProfileLabel, missingCount: Int, missingPct: Double
    ) -> ColumnProfile {
        let (distinct, minDate, maxDate) = computeDateStats(frame: frame, columnName: columnName, sampleIndices: sampleIndices)
        return ColumnProfile(
            columnName: columnName, columnType: columnType,
            missingCount: missingCount, missingPercent: missingPct,
            distinctCount: distinct, topDistribution: nil,
            min: minDate.map { statistic(.date($0), label: statLabel) } ?? .notApplicable,
            max: maxDate.map { statistic(.date($0), label: statLabel) } ?? .notApplicable,
            statLabel: statLabel
        )
    }

    // MARK: - Missing count

    private func countMissing(
        frame: DataFrame, columnName: String,
        sampleIndices: [Int]?
    ) -> Int {
        guard frame.containsColumn(columnName) else { return 0 }
        let anyCol = frame[columnName]
        let indices = sampleIndices ?? Array(0..<frame.rows.count)
        var missing = 0
        for i in indices {
            if anyCol[i] == nil { missing += 1 }
        }
        return missing
    }

    // MARK: - Numeric stats

    private func computeNumericStats<T: Comparable & Hashable>(
        frame: DataFrame, columnName: String,
        sampleIndices: [Int]?, as type: T.Type
    ) -> (distinct: Int, min: T?, max: T?, distribution: [String: Int]?) {
        guard let col = typedColumn(frame, columnName, T.self) else { return (0, nil, nil, nil) }
        let indices = sampleIndices ?? Array(0..<frame.rows.count)
        var seen = Set<T>()
        var minVal: T?
        var maxVal: T?
        var freq: [String: Int] = [:]

        for i in indices {
            guard let v = col[i] else { continue }
            seen.insert(v)
            if minVal == nil || v < minVal! { minVal = v }
            if maxVal == nil || v > maxVal! { maxVal = v }
            if seen.count <= 20 {
                let key = String(describing: v)
                freq[key, default: 0] += 1
            }
        }

        let topDist: [String: Int]?
        if seen.count <= 20 {
            topDist = freq
        } else {
            topDist = nil
        }

        return (seen.count, minVal, maxVal, topDist)
    }

    // MARK: - String stats

    private func computeStringStats(
        frame: DataFrame, columnName: String, sampleIndices: [Int]?
    ) -> (distinct: Int, distribution: [String: Int]?) {
        guard let col = typedColumn(frame, columnName, String.self) else { return (0, nil) }
        let indices = sampleIndices ?? Array(0..<frame.rows.count)
        var seen = Set<String>()
        var freq: [String: Int] = [:]

        for i in indices {
            guard let v = col[i] else { continue }
            seen.insert(v)
            freq[v, default: 0] += 1
        }

        let topEntries = freq.sorted { $0.value > $1.value }.prefix(10)
        let topDist = Dictionary(uniqueKeysWithValues: topEntries.map { ($0.key, $0.value) })
        return (seen.count, topDist.isEmpty ? nil : topDist)
    }

    // MARK: - Boolean stats

    private func computeBooleanStats(
        frame: DataFrame, columnName: String, sampleIndices: [Int]?
    ) -> (distinct: Int, distribution: [String: Int]?) {
        guard let col = typedColumn(frame, columnName, Bool.self) else { return (0, nil) }
        let indices = sampleIndices ?? Array(0..<frame.rows.count)
        var trueCount = 0
        var falseCount = 0
        var hasTrue = false
        var hasFalse = false

        for i in indices {
            guard let v = col[i] else { continue }
            if v { trueCount += 1; hasTrue = true } else { falseCount += 1; hasFalse = true }
        }

        var dist: [String: Int] = [:]
        if hasTrue { dist["true"] = trueCount }
        if hasFalse { dist["false"] = falseCount }
        let distinct = (hasTrue ? 1 : 0) + (hasFalse ? 1 : 0)
        return (distinct, dist.isEmpty ? nil : dist)
    }

    // MARK: - Date stats

    private func computeDateStats(
        frame: DataFrame, columnName: String, sampleIndices: [Int]?
    ) -> (distinct: Int, min: Date?, max: Date?) {
        guard let col = typedColumn(frame, columnName, Date.self) else { return (0, nil, nil) }
        let indices = sampleIndices ?? Array(0..<frame.rows.count)
        var seen = Set<Date>()
        var minVal: Date?
        var maxVal: Date?

        for i in indices {
            guard let v = col[i] else { continue }
            seen.insert(v)
            if minVal == nil || v < minVal! { minVal = v }
            if maxVal == nil || v > maxVal! { maxVal = v }
        }

        return (seen.count, minVal, maxVal)
    }

    // MARK: - Helpers

    private func typedColumn<T>(_ frame: DataFrame, _ name: String, _ type: T.Type) -> Column<T>? {
        guard frame.containsColumn(name) else { return nil }
        let anyCol = frame[name]
        guard anyCol.wrappedElementType == T.self else { return nil }
        return frame[name, T.self]
    }

    /// Deterministic stride-based sample indices (no randomness, no duplicates).
    private func deterministicSampleIndices(total: Int, sampleSize: Int) -> [Int] {
        guard sampleSize > 0 else { return [] }
        guard sampleSize < total else { return Array(0..<total) }
        let step = Double(total) / Double(sampleSize)
        var indices: [Int] = []
        indices.reserveCapacity(sampleSize)
        for i in 0..<sampleSize {
            indices.append(min(Int(Double(i) * step), total - 1))
        }
        return indices
    }
}
