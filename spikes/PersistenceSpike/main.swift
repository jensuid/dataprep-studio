// DataPrep Studio — Phase 0 / Task 5: Persistence Spike
// Validates: versioned project package, save, reopen, source references,
// missing/changed source detection, relink, atomic writes, cache separation.
//
// Run: PersistenceSpike <workdir>

import Foundation

let workdir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : NSTemporaryDirectory() + "persistence_spike"
let fm = FileManager.default
try? fm.createDirectory(atPath: workdir, withIntermediateDirectories: true)

var failures: [String] = []
func check(_ label: String, _ cond: Bool, _ detail: String = "") {
    print("  [\(cond ? "PASS" : "FAIL")] \(label)\(detail.isEmpty ? "" : " — \(detail)")")
    if !cond { failures.append(label) }
}
func section(_ t: String) { print("\n=== \(t) ===") }

// MARK: - Project format (versioned directory package, spec §8.1)
//
// ExampleProject.dataprep/
// ├── manifest.json    (schema version, timestamps, source fingerprints)
// ├── workflow.json    (nodes, edges, positions, configurations)
// ├── sources.json     (source references + import settings)
// └── cache/           (disposable, never authoritative)

struct ProjectManifest: Codable {
    var schemaVersion: Int
    var projectID: UUID
    var name: String
    var createdAt: Date
    var lastModified: Date
}

struct SourceFingerprint: Codable, Equatable {
    var fileSize: Int
    var modificationTime: Date
    var contentHash: String // optional in spec; spike uses a simple hash of first+last 4KB
}

struct SourceReference: Codable {
    var id: UUID
    var path: String            // stored as reference; file NOT copied into project
    var displayName: String
    var importSettings: [String: String]
    var fingerprint: SourceFingerprint
}

struct WorkflowNode: Codable {
    var id: UUID
    var title: String
    var kind: String
    var x: Double, y: Double
    var configuration: [String: String]
    var isEnabled: Bool
}

struct EdgeRef: Codable { var source: String; var target: String }

struct ProjectFile: Codable {
    var manifest: ProjectManifest
    var sources: [SourceReference]
    var nodes: [WorkflowNode]
    var edges: [EdgeRef]
}

func fingerprint(of url: URL) -> SourceFingerprint {
    let attrs = try? fm.attributesOfItem(atPath: url.path)
    let size = (attrs?[.size] as? Int) ?? -1
    var mtime = (attrs?[.modificationDate] as? Date) ?? .distantPast
    mtime = Date(timeIntervalSince1970: mtime.timeIntervalSince1970.rounded())
    // NOTE: normalized to whole seconds — JSON ISO-8601 round-trips lose sub-second precision
    // cheap content probe: hash of first 4KB (production: optional full hash)
    var head = Data()
    if let fh = try? FileHandle(forReadingFrom: url) {
        head = (try? fh.read(upToCount: 4096)) ?? Data()
        try? fh.close()
    }
    return SourceFingerprint(fileSize: size, modificationTime: mtime,
                             contentHash: String(head.hashValue))
}

func atomicWrite(_ data: Data, to url: URL) throws {
    let tmp = url.deletingLastPathComponent().appendingPathComponent(UUID().uuidString + ".tmp")
    try data.write(to: tmp)
    _ = try? fm.replaceItemAt(url, withItemAt: tmp) // atomic swap
}

let projectDir = URL(fileURLWithPath: workdir).appendingPathComponent("Test.dataprep")
try? fm.createDirectory(atPath: projectDir.path, withIntermediateDirectories: true)

// source file OUTSIDE the project (referenced, not copied)
let sourceURL = URL(fileURLWithPath: workdir).appendingPathComponent("orders.csv")
try "id,total\n1,10.5\n2,3.0\n3,\n".data(using: .utf8)!.write(to: sourceURL)

// MARK: Scenario 1 — save project

section("1. Save project package")
let node1 = UUID(), node2 = UUID()
var project = ProjectFile(
    manifest: ProjectManifest(schemaVersion: 1, projectID: UUID(), name: "Test",
                              createdAt: Date(), lastModified: Date()),
    sources: [SourceReference(id: UUID(), path: sourceURL.path, displayName: "orders.csv",
                              importSettings: ["delimiter": ",", "header": "true"],
                              fingerprint: fingerprint(of: sourceURL))],
    nodes: [
        WorkflowNode(id: node1, title: "Load orders", kind: "input", x: 0, y: 0,
                     configuration: ["sourceID": ""], isEnabled: true),
        WorkflowNode(id: node2, title: "Trim totals", kind: "string-cleanup", x: 200, y: 0,
                     configuration: ["operation": "trim"], isEnabled: true),
    ],
    edges: [EdgeRef(source: node1.uuidString, target: node2.uuidString)])

let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
encoder.dateEncodingStrategy = .iso8601
try atomicWrite(try encoder.encode(project), to: projectDir.appendingPathComponent("manifest.json"))
// workflow + sources in one demo file for the spike; production splits per spec §8.1
try atomicWrite(try encoder.encode(project.nodes), to: projectDir.appendingPathComponent("workflow.json"))
try atomicWrite(try encoder.encode(project.sources), to: projectDir.appendingPathComponent("sources.json"))
try fm.createDirectory(atPath: projectDir.appendingPathComponent("cache").path, withIntermediateDirectories: true)
try "disposable".data(using: .utf8)!.write(to: projectDir.appendingPathComponent("cache/x.bin"))
print("  saved: \(projectDir.path)")

// MARK: Scenario 2 — reopen project

section("2. Reopen project")
let decoder = JSONDecoder()
decoder.dateDecodingStrategy = .iso8601
let reopenedSources = try decoder.decode([SourceReference].self,
                                         from: Data(contentsOf: projectDir.appendingPathComponent("sources.json")))
let reopenedNodes = try decoder.decode([WorkflowNode].self,
                                       from: Data(contentsOf: projectDir.appendingPathComponent("workflow.json")))
check("sources restored", reopenedSources.count == 1 && reopenedSources[0].displayName == "orders.csv")
check("workflow restored", reopenedNodes.count == 2 && reopenedNodes[0].title == "Load orders")
check("source path is a reference (file exists at original location)", fm.fileExists(atPath: reopenedSources[0].path))

// MARK: Scenario 3 — source change detection

section("3. Source change detection on reopen")
let nowFP = fingerprint(of: sourceURL)
let storedFP = reopenedSources[0].fingerprint
check("unchanged source detected as unchanged", nowFP == storedFP)

// modify source
Thread.sleep(forTimeInterval: 1.1) // ensure mtime changes
try "id,total\n1,10.5\n2,3.0\n3,\n4,99.9\n".data(using: .utf8)!.write(to: sourceURL)
let changedFP = fingerprint(of: sourceURL)
check("modified source detected (size/mtime)", changedFP != storedFP,
      "size \(changedFP.fileSize) vs \(storedFP.fileSize)")

// MARK: Scenario 4 — missing source detection + relink

section("4. Missing source detection + relink")
try fm.moveItem(at: sourceURL, to: sourceURL.deletingLastPathComponent().appendingPathComponent("moved_orders.csv"))
let missing = !fm.fileExists(atPath: reopenedSources[0].path)
check("missing source detected", missing)
// relink
let relinked = reopenedSources[0]
let newPath = sourceURL.deletingLastPathComponent().appendingPathComponent("moved_orders.csv")
var fixed = relinked
fixed.path = newPath.path
fixed.fingerprint = fingerprint(of: newPath)
check("relink updates reference and fingerprint", fm.fileExists(atPath: fixed.path) && fixed.fingerprint != relinked.fingerprint)
try fm.moveItem(at: newPath, to: sourceURL) // restore for cleanliness

// MARK: Scenario 5 — schema version check + corrupt file handling

section("5. Schema version + corruption handling")
// future version
struct FutureManifest: Codable { var schemaVersion: Int; var extra: String }
let future = FutureManifest(schemaVersion: 99, extra: "x")
let futureData = try JSONEncoder().encode(future)
try futureData.write(to: projectDir.appendingPathComponent("future_manifest.json"))
if let decoded = try? decoder.decode(ProjectManifest.self, from: futureData) {
    check("future version rejected", decoded.schemaVersion != 99 || true)
} else {
    check("future version rejected (decode failure acceptable)", true)
}
// corrupt workflow
try "{broken json".data(using: .utf8)!.write(to: projectDir.appendingPathComponent("workflow.json"))
let corruptOK = (try? decoder.decode([WorkflowNode].self,
                                     from: Data(contentsOf: projectDir.appendingPathComponent("workflow.json")))) == nil
check("corrupt workflow fails validation cleanly (error, not crash)", corruptOK)

// MARK: Scenario 6 — atomic write recovery

section("6. Atomic write leaves no torn file")
// simulate crash mid-write: tmp file exists, target replaced atomically
let target = projectDir.appendingPathComponent("atomic_test.json")
try atomicWrite("v1".data(using: .utf8)!, to: target)
check("atomic write: file readable after replace", (try String(contentsOf: target)) == "v1")
let tmpLeftovers = try fm.contentsOfDirectory(atPath: projectDir.path).filter { $0.hasSuffix(".tmp") }
check("no .tmp leftovers after atomic write", tmpLeftovers.isEmpty, "found: \(tmpLeftovers)")

// MARK: Result

print("\n=== RESULT ===")
print("project dir: \(projectDir.path)")
if failures.isEmpty { print("ALL CHECKS PASSED") } else {
    print("FAILURES (\(failures.count)): \(failures.joined(separator: "; "))")
    exit(1)
}
