// Sources/DataEngineBench/Harness.swift
// TASK-P6-001-BENCH — deterministic fixture generation + measurement helpers
// for the data-engine benchmark harness. Benchmark-only code: never linked
// into the app, touches public APIs only (no engine behavior change).
//
// Fixtures are generated into a scratch directory (never committed); rows are
// a pure function of the row index so CSV and JSON contain identical data and
// repeated runs are byte-identical (spec §9.3 deterministic fixtures).

import Foundation
import Darwin

// MARK: - Deterministic fixtures

enum BenchFixture {

    /// 12-column benchmark schema (mixed types, mirrors the Phase 0 medium
    /// fixture shape: ints, doubles, a date string, a bool, low-cardinality
    /// strings, free text, score).
    static let columns = [
        "id", "name", "v1", "v2", "f1", "f2",
        "date", "flag", "region", "status", "text", "score",
    ]

    static let header = columns.joined(separator: ",")

    /// Field values for one row. A per-row seeded LCG (same constants as
    /// spikes/GenerateFixtures) keeps every row independent of generation
    /// order, so CSV/JSON parity holds and files are reproducible.
    static func fields(for index: Int) -> [String] {
        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15 ^ UInt64(truncatingIfNeeded: index)
        func rand() -> Double {
            seed ^= seed >> 12
            seed ^= seed << 25
            seed ^= seed >> 27
            return Double(seed &* 2_685_821_657_736_338_717 & 0x000F_FFFF_FFFF_FFFF)
                / Double(0x000F_FFFF_FFFF_FFFF)
        }
        func randInt(_ n: Int) -> Int { Int(rand() * Double(n)) }

        return [
            "\(index)",
            "user_\(index)",
            "\(randInt(1000))",
            "\(randInt(1000))",
            String(format: "%.4f", rand() * 10_000),
            String(format: "%.4f", rand() * 10_000),
            String(format: "2024-0%d-%02d", 1 + randInt(9), 1 + randInt(28)),
            randInt(10) == 0 ? "true" : "false",
            "region_\(randInt(8))",
            "status_\(randInt(6))",
            "text_\(index) lorem ipsum",
            String(format: "%.2f", rand() * 100),
        ]
    }

    /// JSON object for one row (same logical data as `fields(for:)`).
    static func jsonRow(for index: Int) -> String {
        let f = fields(for: index)
        return "{"
            + "\"id\":\(f[0]),"
            + "\"name\":\"\(f[1])\","
            + "\"v1\":\(f[2]),"
            + "\"v2\":\(f[3]),"
            + "\"f1\":\(f[4]),"
            + "\"f2\":\(f[5]),"
            + "\"date\":\"\(f[6])\","
            + "\"flag\":\(f[7]),"
            + "\"region\":\"\(f[8])\","
            + "\"status\":\"\(f[9])\","
            + "\"text\":\"\(f[10])\","
            + "\"score\":\(f[11])"
            + "}"
    }

    /// Write `rowCount` rows to `directory/<name>` in the given format.
    /// Streams in chunks so generation itself stays memory-bounded.
    static func generate(
        directory: String,
        name: String,
        format: String,
        rowCount: Int
    ) throws {
        try FileManager.default.createDirectory(
            atPath: directory, withIntermediateDirectories: true
        )
        let url = URL(fileURLWithPath: directory).appendingPathComponent(name)
        FileManager.default.createFile(atPath: url.path, contents: nil)
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }

        func write(_ string: String) throws {
            try handle.write(contentsOf: Data(string.utf8))
        }

        let chunkSize = 4_096
        if format == "json" {
            try write("[\n")
            var index = 0
            while index < rowCount {
                let end = min(index + chunkSize, rowCount)
                var chunk: [String] = []
                chunk.reserveCapacity(end - index)
                for i in index..<end { chunk.append(jsonRow(for: i)) }
                try write(chunk.joined(separator: ",\n"))
                if end < rowCount { try write(",\n") }
                index = end
            }
            try write("\n]\n")
        } else {
            try write(header + "\n")
            var index = 0
            while index < rowCount {
                let end = min(index + chunkSize, rowCount)
                var lines: [String] = []
                lines.reserveCapacity(end - index)
                for i in index..<end { lines.append(fields(for: i).joined(separator: ",")) }
                try write(lines.joined(separator: "\n") + "\n")
                index = end
            }
        }

        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let bytes = (attributes[.size] as? NSNumber)?.intValue ?? 0
        print("FIXTURE \(name) rows=\(rowCount) bytes=\(bytes)")
    }

    /// Generate the full benchmark fixture set for one directory.
    /// - bench_1m.csv / bench_1m.json: 1,000,000 rows × 12 columns
    /// - bench_100k.csv: 100,000 rows × 12 columns (threshold boundary)
    /// - bench_1m_right.csv: 500,000 rows × 2 columns; key_id = i % 250_000
    ///   so every key appears exactly twice (duplicate-key join variant) and
    ///   matches half of the left ids.
    static func generateAll(directory: String) throws {
        try generate(directory: directory, name: "bench_1m.csv", format: "csv", rowCount: 1_000_000)
        try generate(directory: directory, name: "bench_1m.json", format: "json", rowCount: 1_000_000)
        try generate(directory: directory, name: "bench_100k.csv", format: "csv", rowCount: 100_000)

        try FileManager.default.createDirectory(
            atPath: directory, withIntermediateDirectories: true
        )
        let url = URL(fileURLWithPath: directory).appendingPathComponent("bench_1m_right.csv")
        FileManager.default.createFile(atPath: url.path, contents: nil)
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        var out = "key_id,attr\n"
        for i in 0..<500_000 {
            out += "\(i % 250_000),attr_\(i)\n"
            if i % 4_096 == 4_095 {
                try handle.write(contentsOf: Data(out.utf8))
                out.removeAll(keepingCapacity: true)
            }
        }
        try handle.write(contentsOf: Data(out.utf8))
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        print("FIXTURE bench_1m_right.csv rows=500000 bytes=\((attributes[.size] as? NSNumber)?.intValue ?? 0)")
    }
}

// MARK: - Measurement

enum Measure {

    /// Current physical footprint (mach task_vm_info.phys_footprint) — the
    /// closest userspace proxy for real resident memory charged to the task.
    static func physFootprint() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size
        )
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        return Int(info.phys_footprint)
    }

    /// Peak resident set size so far (getrusage ru_maxrss; bytes on macOS).
    static func peakRSS() -> Int {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        return Int(usage.ru_maxrss)
    }

    static func mb(_ bytes: Int) -> String {
        String(format: "%.1f", Double(bytes) / (1024 * 1024))
    }

    static func seconds(_ interval: UInt64) -> String {
        String(format: "%.3f", Double(interval) / 1_000_000_000)
    }
}

/// Runs `block`, then prints one machine-readable RESULT line:
///   RESULT <name> time_s=<s> footprint_before_mb=<mb> footprint_after_mb=<mb>
///     footprint_delta_mb=<mb> peak_rss_mb=<mb>
/// Footprint delta is the primary memory metric; peak_rss covers the whole
/// process lifetime and is only informative in scenarios that dominate it.
func timed<T>(_ name: String, _ block: () async throws -> T) async rethrows -> T {
    let before = Measure.physFootprint()
    let start = DispatchTime.now().uptimeNanoseconds
    let value = try await block()
    let elapsed = DispatchTime.now().uptimeNanoseconds - start
    let after = Measure.physFootprint()
    let delta = max(0, after - before)
    print("RESULT \(name) time_s=\(Measure.seconds(elapsed))"
        + " footprint_before_mb=\(Measure.mb(before))"
        + " footprint_after_mb=\(Measure.mb(after))"
        + " footprint_delta_mb=\(Measure.mb(delta))"
        + " peak_rss_mb=\(Measure.mb(Measure.peakRSS()))")
    return value
}

/// Environment metadata for the evidence doc (spec §9.3 requires hardware,
/// OS, compiler and build configuration to be recorded).
func printEnvironment(buildConfiguration: String) {
    let info = ProcessInfo.processInfo
    print("ENV os=\(info.operatingSystemVersionString)")
    print("ENV host=\(info.hostName) cpu_count=\(info.activeProcessorCount) phys_mem_mb=\(Measure.mb(Int(info.physicalMemory)))")
    print("ENV swift_compiler=\(swiftCompilerVersion)")
    print("ENV build_config=\(buildConfiguration)")
    print("ENV benchmark=\(BenchmarkVersion.tag)")
}

enum BenchmarkVersion {
    /// Bump when the scenario set or fixture shape changes so old numbers
    /// are never compared against new ones silently.
    ///
    /// v1 → v2: the operation suite now pins its working dataset and reuses
    /// one preview NodeID per operation, so derived results are released the
    /// way the inspector releases them (ExecutionEngine.releasePreview). With
    /// v1 the suite's 1M import was evicted by the 256 MB default budget when
    /// the aggregate result registered, and the second aggregate run failed
    /// with `datasetEvicted` (run 20261205-091142). Fixtures and the
    /// import/preflight/preview/profiling scenarios are unchanged; the
    /// default-budget eviction behaviour is still measured explicitly by the
    /// `evict-reload` scenario and the suite's final budget block.
    static let tag = "p6-bench-v2"
}

let swiftCompilerVersion: String = {
    // The harness links the same toolchain the package was built with.
    if let version = ProcessInfo.processInfo.environment["SWIFT_VERSION"], !version.isEmpty {
        return version
    }
    return "unknown (see bench-engine.sh header for `swift --version` capture)"
}()
