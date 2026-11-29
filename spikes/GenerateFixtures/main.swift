// Fixture generator — deterministic synthetic datasets for Phase 0 benchmarks.
// Run: swift GenerateFixtures/main.swift fixtures/
import Foundation

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "fixtures"
try FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

var seed: UInt64 = 0x9E3779B97F4A7C15
func rand() -> Double {
    // xorshift64* — deterministic
    seed ^= seed >> 12
    seed ^= seed << 25
    seed ^= seed >> 27
    return Double(seed &* 2685821657736338717 & 0xFFFFFFFFFFFF) / Double(0xFFFFFFFFFFFF)
}
func randInt(_ n: Int) -> Int { Int(rand() * Double(n)) }

func writeCSV(_ name: String, header: [String], rows: [[String]]) throws {
    let url = URL(fileURLWithPath: outDir).appendingPathComponent(name)
    var s = header.joined(separator: ",") + "\n"
    for r in rows { s += r.joined(separator: ",") + "\n" }
    try s.data(using: .utf8)!.write(to: url)
    print("wrote \(name): \(rows.count) rows × \(header.count) cols")
}

// MARK: - Small: 10k × 10
var rows: [[String]] = []
for i in 0..<10_000 {
    rows.append([
        "\(i)", "name_\(i)", randInt(50) == 0 ? "" : "cust@\(randInt(10_000)).example.com",
        "\(randInt(100))", String(format: "%.2f", rand() * 1000),
        "2024-0\(1 + randInt(9))-\(String(format: "%02d", 1 + randInt(28)))",
        randInt(20) == 0 ? "true" : "false", "city_\(randInt(30))",
        randInt(10) == 0 ? "" : "tag_\(randInt(100))", "note \(i) lorem ipsum",
    ])
}
try writeCSV("small.csv", header: ["id","name","email","age","amount","signup_date","active","city","tag","note"], rows: rows)

// MARK: - Medium: 100k × 20
rows.removeAll(keepingCapacity: true)
for i in 0..<100_000 {
    rows.append([
        "\(i)", "user_\(i)", "\(randInt(1000))", "\(randInt(1000))", "\(randInt(1000))", "\(randInt(1000))",
        String(format: "%.4f", rand() * 10_000), String(format: "%.4f", rand() * 10_000),
        String(format: "%.4f", rand() * 10_000), String(format: "%.4f", rand() * 10_000),
        "2024-0\(1 + randInt(9))-\(String(format: "%02d", 1 + randInt(28)))",
        "2023-1\(randInt(2))-\(String(format: "%02d", 1 + randInt(28)))",
        randInt(10) == 0 ? "true" : "false", "region_\(randInt(8))", "segment_\(randInt(5))",
        "channel_\(randInt(4))", "status_\(randInt(6))", "cat_\(randInt(40))",
        randInt(15) == 0 ? "" : "text_\(i)", String(format: "%.2f", rand() * 100),
    ])
}
try writeCSV("medium.csv",
    header: ["id","name","v1","v2","v3","v4","f1","f2","f3","f4","date_a","date_b","flag","region","segment","channel","status","category","text","score"], rows: rows)

// MARK: - Wide: 50k × 100
rows.removeAll(keepingCapacity: true)
let wideHeader = (0..<100).map { $0 == 0 ? "id" : "col_\($0)" }
for i in 0..<50_000 {
    var r = ["\(i)"]
    for c in 1..<100 { r.append(c % 10 == 0 ? String(format: "%.3f", rand() * 100) : "v\(randInt(500))") }
    rows.append(r)
}
try writeCSV("wide.csv", header: wideHeader, rows: rows)

// MARK: - Join: left 100k (unique keys) + right 100k with 10% duplicate keys
// Also a duplicate-key variant of left.
rows.removeAll(keepingCapacity: true)
for i in 0..<100_000 {
    rows.append(["key_\(i)", "lname_\(i)", String(format: "%.2f", rand() * 500)])
}
try writeCSV("join_left.csv", header: ["lkey","lname","lval"], rows: rows)

rows.removeAll(keepingCapacity: true)
for i in 0..<100_000 {
    let key = randInt(10) == 0 ? "key_\(randInt(90_000))" : "key_\(i)" // 10% duplicates sampled from existing keys
    rows.append([key, "rname_\(i)", String(format: "%.2f", rand() * 500)])
}
try writeCSV("join_right_dup.csv", header: ["rkey","rname","rval"], rows: rows)

// Unique-key right table
rows.removeAll(keepingCapacity: true)
for i in 0..<100_000 { rows.append(["key_\(i)", "rname_\(i)", String(format: "%.2f", rand() * 500)]) }
try writeCSV("join_right_unique.csv", header: ["rkey","rname","rval"], rows: rows)

// MARK: - Dirty: nulls, malformed numbers, mixed dates, duplicates, long strings
rows.removeAll(keepingCapacity: true)
var dirtyRows: [[String]] = []
let longString = String(repeating: "long-word-", count: 30)
for i in 0..<20_000 {
    var r = [String]()
    r.append("\(i)")
    // numeric with occasional malformation
    r.append(randInt(10) == 0 ? "N/A" : String(format: "%.2f", rand() * 100))
    // dates mixed formats
    switch randInt(3) {
    case 0: r.append("2024-0\(1 + randInt(9))-\(String(format: "%02d", 1 + randInt(28)))")
    case 1: r.append("\(1 + randInt(28))/0\(1 + randInt(9))/2024")
    default: r.append("")
    }
    // category with whitespace/case issues
    switch randInt(4) {
    case 0: r.append("  apple  ")
    case 1: r.append("APPLE")
    case 2: r.append("Apple")
    default: r.append("banana")
    }
    // occasionally long string
    r.append(randInt(50) == 0 ? longString : "short \(i)")
    // duplicates: 5% repeat the previous full row
    if randInt(20) == 0, let prev = dirtyRows.last {
        dirtyRows.append(prev)
    } else {
        dirtyRows.append(r)
    }
}
try writeCSV("dirty.csv", header: ["id","num","date","category","text"], rows: dirtyRows)
print("done.")
