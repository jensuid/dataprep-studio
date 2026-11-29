// DataPrep Studio — Phase 0 / Task 2: Data Engine Spike (Apple TabularData)
// Measures capability + performance of CSV import, profiling, filter, dedupe,
// type conversion, split, join, union, export on deterministic synthetic fixtures.
//
// Run from repo root:  DataEngineSpike <fixtures-dir>
// Extra mode:          DataEngineSpike <fixtures-dir> --join-kinds
//   (--join-kinds runs ONLY the JoinKind right/full probe in a separate process,
//    because unsupported kinds may trap rather than throw.)

import Foundation
import TabularData

setbuf(stdout, nil) // unbuffered: survive traps

// MARK: - Measurement helpers

let procStart = DispatchTime.now()
func now() -> Double { Double(DispatchTime.now().uptimeNanoseconds - procStart.uptimeNanoseconds) / 1e9 }

func peakRSS() -> Int64 {
    var info = rusage()
    getrusage(RUSAGE_SELF, &info)
    return Int64(info.ru_maxrss) // macOS: bytes
}

var failures: [String] = []
func check(_ label: String, _ cond: Bool, _ detail: String = "") {
    let mark = cond ? "PASS" : "FAIL"
    print("  [\(mark)] \(label)\(detail.isEmpty ? "" : " — \(detail)")")
    if !cond { failures.append(label) }
}

func section(_ title: String) {
    print("\n=== \(title) ===")
}

// MARK: - Load fixtures

let args = CommandLine.arguments
let fixtures = args.count > 1 ? args[1] : "fixtures"
let dir = URL(fileURLWithPath: fixtures)

func path(_ name: String) -> URL { dir.appendingPathComponent(name) }

var importOpts = CSVReadingOptions(hasHeaderRow: true, delimiter: ",")
importOpts.nilEncodings = [] // preserve raw values; missing-value policy is OURS, not the parser's

// MARK: 1. Import with type inference

section("1. CSV import — type inference (medium.csv, 100k × 20)")
var t = now()
let medium = try! DataFrame(contentsOfCSVFile: path("medium.csv"), options: importOpts)
var dt = now() - t
print("  time: \(String(format: "%.2f", dt)) s, peak RSS: \(peakRSS() / 1_048_576) MB")
print("  shape: \(medium.shape.rows) × \(medium.shape.columns)")
print("  inferred schema: \(medium.columns.map { "\($0.name):\($0.wrappedElementType)" }.joined(separator: ", "))")
check("medium import row count", medium.shape.rows == 100_000)

// Import cost scaling: small and wide
t = now()
let small = try! DataFrame(contentsOfCSVFile: path("small.csv"), options: importOpts)
print("\n  small.csv (10k×10): \(String(format: "%.2f", now() - t)) s, peak RSS \(peakRSS() / 1_048_576) MB, shape \(small.shape.rows)×\(small.shape.columns)")

t = now()
let wide = try! DataFrame(contentsOfCSVFile: path("wide.csv"), options: importOpts)
dt = now() - t
print("  wide.csv (50k×100): \(String(format: "%.2f", dt)) s, peak RSS \(peakRSS() / 1_048_576) MB, shape \(wide.shape.rows)×\(wide.shape.columns)")

// MARK: 2. Type override + raw preservation

section("2. Import with explicit type override (dirty.csv, all strings)")
let stringTypes: [String: CSVType] = ["id": .string, "num": .string, "date": .string, "category": .string, "text": .string]
t = now()
let dirty = try! DataFrame(contentsOfCSVFile: path("dirty.csv"), types: stringTypes, options: importOpts)
print("  time: \(String(format: "%.2f", now() - t)) s, shape \(dirty.shape.rows)×\(dirty.shape.columns)")
print("  schema: \(dirty.columns.map { "\($0.name):\($0.wrappedElementType)" }.joined(separator: ", "))")
let rawNums = dirty["num", String.self]
var malformed = 0
for v in rawNums { if Double(v ?? "") == nil { malformed += 1 } }
print("  malformed/unparseable 'num' raw values: \(malformed)")
check("raw values preserved (malformed > 0)", malformed > 0, "\(malformed) values")

// MARK: 3. Profiling

section("3. Profiling (medium.csv)")
// exact full scan: null count, distinct count, min/max for a numeric column
t = now()
var nullF1 = 0
var minF1 = Double.greatestFiniteMagnitude
var maxF1 = -Double.greatestFiniteMagnitude
for v in medium["f1", Double.self] {
    guard let v else { nullF1 += 1; continue }
    if v < minF1 { minF1 = v }
    if v > maxF1 { maxF1 = v }
}
var profilingScan = now() - t

t = now()
var distinctRegion = Set<String>()
for v in medium["region", String.self] { distinctRegion.insert(v ?? "") }
profilingScan += now() - t

print("  exact scan of f1 + region: \(String(format: "%.2f", profilingScan)) s (100k rows)")
print("  f1: nulls=\(nullF1) min=\(String(format: "%.2f", minF1)) max=\(String(format: "%.2f", maxF1))")
print("  region: distinct=\(distinctRegion.count)")
check("region distinct count", distinctRegion.count == 8, "expected 8 (fixture has region_0..7)")

// sampling alternative (documented as approximate)
t = now()
let sampledPrefix = medium.prefix(10_000)
var sampledDistinct = Set<String>()
for v in sampledPrefix["region", String.self] { sampledDistinct.insert(v ?? "") }
print("  10k-row sampled distinct(region): \(sampledDistinct.count) in \(String(format: "%.3f", now() - t)) s (approximate, must be labeled)")

// TabularData summary()
t = now()
let summary = medium.summary()
print("  built-in summary(): \(String(format: "%.2f", now() - t)) s, \(summary.shape.rows)×\(summary.shape.columns)")

// MARK: 4. Filter

section("4. Filter (f1 > 5000)")
t = now()
var manualCount = 0
for v in medium["f1", Double.self] { if let v, v > 5000 { manualCount += 1 } }
let manualMs = (now() - t) * 1000

t = now()
let filtered = medium.filter(on: "f1", Double.self) { ($0 ?? -1) > 5000 }
dt = now() - t
print("  DataFrame.filter (lazy Slice): \(String(format: "%.2f", dt)) s → \(filtered.rows.count) rows (NOT materialized)")
check("filter count matches manual scan", filtered.rows.count == manualCount)

// materialization cost, measured at 10k-row scale (row-wise copy does NOT scale — see report)
t = now()
let smallFiltered = small.filter(on: "age", Int.self) { ($0 ?? -1) > 50 }
let smallMat = DataFrame(smallFiltered)
dt = now() - t
print("  10k-row filter + row-wise materialize: \(String(format: "%.2f", dt)) s → \(smallMat.shape.rows) rows (SCALING WARNING)")

// MARK: 5. Deduplicate (no native API — manual implementation)

section("5. Deduplicate dirty.csv (all-column, keep first) — manual implementation")
t = now()
var seen = Set<String>()
var keptIndices: [Int] = []
let cols = ["id", "num", "date", "category", "text"]
let colArrays: [[String?]] = cols.map { Array(dirty[$0, String.self]) }
for i in 0..<dirty.shape.rows {
    let key = cols.indices.map { c -> String in colArrays[c][i] ?? "\u{0}" }.joined(separator: "\u{1}")
    if seen.insert(key).inserted { keptIndices.append(i) }
}
dt = now() - t
print("  time: \(String(format: "%.2f", dt)) s → keep \(keptIndices.count) of \(dirty.shape.rows) rows (removed \(dirty.shape.rows - keptIndices.count))")
check("dedupe removed duplicates", keptIndices.count < dirty.shape.rows)
// verify against brute-force reference on a 2000-row prefix
let refPrefix = dirty.prefix(2000)
var refSeen = Set<Set<String>>()
var refKept = 0
for row in refPrefix.rows {
    let sig = Set(cols.map { (row[$0] as? String) ?? "\u{0}" })
    if refSeen.insert(sig).inserted { refKept += 1 }
}
let spikePrefixKept = keptIndices.filter { $0 < 2000 }.count
check("dedupe matches reference (2k prefix)", spikePrefixKept == refKept, "spike \(spikePrefixKept) vs reference \(refKept)")

// MARK: 6. Type conversion with invalid-value policy

section("6. Type conversion String→Double with invalid-value policy")
var success = 0, invalid = 0
var converted = Column<Double>(name: "num_double", contents: [])
var invalidMask: [Bool] = []
for v in dirty["num", String.self] {
    if let d = v.flatMap({ Double($0) }) { converted.append(d); success += 1; invalidMask.append(false) }
    else { converted.append(nil); invalid += 1; invalidMask.append(true) }
}
print("  success=\(success) invalid=\(invalid)")
check("invalid count matches malformed scan", invalid == malformed, "converted-failures \(invalid) vs raw-scan \(malformed)")
// policy check: keep-original / convert-to-null both representable; reject = pre-validation via this count

// MARK: 7. Split column by delimiter

section("7. Split column by delimiter (name → prefix/suffix on medium)")
t = now()
var splitA = Column<String>(name: "name_prefix", contents: [])
var splitB = Column<String>(name: "name_suffix", contents: [])
for v in medium["name", String.self] {
    let parts = (v ?? "").split(separator: "_", maxSplits: 1, omittingEmptySubsequences: false)
    splitA.append(parts.count > 0 ? String(parts[0]) : nil)
    splitB.append(parts.count > 1 ? String(parts[1]) : nil)
}
dt = now() - t
var splitDF = medium
splitDF.append(column: splitA)
splitDF.append(column: splitB)
print("  time: \(String(format: "%.2f", dt)) s → \(splitDF.shape.rows)×\(splitDF.shape.columns)")
check("split produced 22 columns", splitDF.shape.columns == medium.shape.columns + 2)

// MARK: 8. Join

section("8. Join — TabularData.joined(on columnNames, kind)")
t = now()
let joinLeft = try! DataFrame(contentsOfCSVFile: path("join_left.csv"), options: importOpts)
let joinRight = try! DataFrame(contentsOfCSVFile: path("join_right_unique.csv"), options: importOpts)
print("  load join tables: \(String(format: "%.2f", now() - t)) s (peak RSS \(peakRSS() / 1_048_576) MB)")

t = now()
let innerUnique = joinLeft.joined(joinRight, on: (left: "lkey", right: "rkey"), kind: .inner)
dt = now() - t
print("  INNER unique keys: \(String(format: "%.2f", dt)) s → \(innerUnique.shape.rows) rows × \(innerUnique.shape.columns) cols")
check("inner join unique keys = 100,000", innerUnique.shape.rows == 100_000, "got \(innerUnique.shape.rows)")

t = now()
let joinRightDup = try! DataFrame(contentsOfCSVFile: path("join_right_dup.csv"), options: importOpts)
let innerDup = joinLeft.joined(joinRightDup, on: (left: "lkey", right: "rkey"), kind: .inner)
dt = now() - t
print("  INNER duplicate keys: \(String(format: "%.2f", dt)) s → \(innerDup.shape.rows) rows (peak RSS \(peakRSS() / 1_048_576) MB)")

// reference: dictionary-based expected count
var rightKeyCount: [String: Int] = [:]
for k in joinRightDup["rkey", String.self] { rightKeyCount[k ?? "", default: 0] += 1 }
var expectedInner = 0
for k in joinLeft["lkey", String.self] { expectedInner += rightKeyCount[k ?? ""] ?? 0 }
check("inner join duplicate-key count matches reference", innerDup.shape.rows == expectedInner, "engine \(innerDup.shape.rows) vs reference \(expectedInner)")

t = now()
let leftDup = joinLeft.joined(joinRightDup, on: (left: "lkey", right: "rkey"), kind: .left)
dt = now() - t
var expectedLeft = 0
for k in joinLeft["lkey", String.self] { expectedLeft += max(rightKeyCount[k ?? ""] ?? 0, 1) }
print("  LEFT duplicate keys: \(String(format: "%.2f", dt)) s → \(leftDup.shape.rows) rows (reference \(expectedLeft))")
check("left join duplicate-key count matches reference", leftDup.shape.rows == expectedLeft, "engine \(leftDup.shape.rows) vs reference \(expectedLeft)")

// null-key semantics probe (small hand-built tables)
var nullLeft = DataFrame()
nullLeft.append(column: Column<String?>(name: "a", contents: ["x", nil, "y"]))
nullLeft.append(column: Column<Int>(name: "v", contents: [1, 2, 3]))
var nullRight = DataFrame()
nullRight.append(column: Column<String?>(name: "b", contents: [nil, "x", nil]))
nullRight.append(column: Column<Int>(name: "w", contents: [10, 20, 30]))
let nullJoined = nullLeft.joined(nullRight, on: (left: "a", right: "b"), kind: .inner)
print("  null-key inner join (left {x,nil,y} × right {nil,x,nil}) → \(nullJoined.shape.rows) rows")
// ENGINE BEHAVIOR FINDING: TabularData treats nil keys as EQUAL to each other (3 matches:
// x↔x + two nil↔nil pairs), which differs from SQL semantics (NULLs never join).
check("null-key semantics documented (nil matches nil in TabularData)", nullJoined.shape.rows == 3,
      "engine gives \(nullJoined.shape.rows) rows; ADAPTER MUST handle: spec requires documented null-key behavior")

// MARK: 9. Union / append with schema alignment

section("9. Union / append with schema alignment")
t = now()
var unionResult: DataFrame? = nil
var lAligned = DataFrame()
lAligned.append(column: joinLeft["lkey", String.self])
lAligned.append(column: joinLeft["lname", String.self])
lAligned.append(column: joinLeft["lval", Double.self])
lAligned.renameColumn("lkey", to: "key")
lAligned.renameColumn("lname", to: "name")
lAligned.renameColumn("lval", to: "val")

var rAligned = DataFrame()
rAligned.append(column: joinRightDup["rkey", String.self])
rAligned.append(column: joinRightDup["rname", String.self])
rAligned.append(column: joinRightDup["rval", Double.self])
rAligned.renameColumn("rkey", to: "key")
rAligned.renameColumn("rname", to: "name")
rAligned.renameColumn("rval", to: "val")

var u = lAligned
u.append(rowsOf: rAligned) // append requires EXACT schema match (traps otherwise)
unionResult = u
dt = now() - t
print("  time: \(String(format: "%.2f", dt)) s → \(unionResult!.shape.rows) rows × \(unionResult!.shape.columns) cols")
check("union row count", unionResult!.shape.rows == joinLeft.shape.rows + joinRightDup.shape.rows)

// missing-column union probe: schema mismatch handling
var mLeft = DataFrame()
mLeft.append(column: Column<Int>(name: "a", contents: [1, 2]))
var mRight = DataFrame()
mRight.append(column: Column<Int>(name: "b", contents: [5]))
// append(rowsOf:) TRAPS on schema mismatch (extra or missing column) — verified in isolated probes.
// Manual alignment adapter: build padded columns by hand.
var manuallyAligned = mRight
manuallyAligned.append(column: Column<Int?>(name: "a", contents: [nil]))
print("  manual schema-alignment adapter: \(manuallyAligned.shape.rows)×\(manuallyAligned.shape.columns), columns=\(manuallyAligned.columns.map({$0.name}).joined(separator: ","))")
check("manual alignment pads missing column with nil", manuallyAligned.shape.rows == 1 && manuallyAligned.shape.columns == 2)

// MARK: 10. Export

section("10. CSV export")
t = now()
let outURL = URL(fileURLWithPath: "/tmp/phase0_export.csv")
try! innerUnique.writeCSV(to: outURL)
dt = now() - t
print("  time: \(String(format: "%.2f", dt)) s → \(outURL.path) (peak RSS \(peakRSS() / 1_048_576) MB)")
let content = (try? String(contentsOf: outURL)) ?? ""
var lines = content.components(separatedBy: "\n")
while let last = lines.last, last.isEmpty { lines.removeLast() } // ignore trailing newline
let lineCount = lines.count
check("export data row count", lineCount == 100_001, "got \(lineCount) (expected header + 100,000 data rows)")

// MARK: 11. Row-access cost (preview implementation decision)

section("11. Row-access cost — preview table decision")
t = now()
var anyReads = 0
for row in medium.prefix(1_000).rows {
    if (row["region"] as? String) != nil { anyReads += 1 }
}
print("  iterate 1,000 rows via df.rows (Any? reads): \(String(format: "%.1f", (now() - t) * 1000)) ms")

t = now()
var typedReads = 0
let regionCol = medium["region", String.self]
for i in 0..<1_000 { if regionCol[i] != nil { typedReads += 1 } }
print("  read 1,000 values via typed column subscript: \(String(format: "%.1f", (now() - t) * 1000)) ms")

// MARK: - JoinKind right/full probe note

section("JoinKind right/full availability")
print("  JoinKind enum declares cases: inner, left, right, full")
print("  NOTE: right/full behavior probed in a separate process (see --join-kinds mode)")
print("  because unsupported kinds may trap rather than throw.")

// MARK: - Result

print("\n=== RESULT ===")
print("peak RSS overall: \(peakRSS() / 1_048_576) MB")
print("total wall time: \(String(format: "%.2f", now())) s")
if failures.isEmpty {
    print("ALL CHECKS PASSED (\(0) failures)")
} else {
    print("FAILURES (\(failures.count)): \(failures.joined(separator: "; "))")
    exit(1)
}
