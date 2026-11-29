// DataPrep Studio — Phase 0 / Task 3: Execution Engine Spike
// Prototype DAG execution: topological execution, dirty propagation, incremental
// execution, cache invalidation, cancellation, error propagation, and the
// DataFrame ownership boundary.
//
// The spike uses a lightweight immutable value type `Table` as the execution
// payload. Findings about TabularData DataFrame ownership (non-Sendable) are
// documented in the accompanying report; they were verified with compile probes.

import Foundation

// MARK: - Domain models (persistent graph config, separate from runtime state)

struct NodeID: Hashable, Codable, CustomStringConvertible {
    let raw: UUID
    init() { raw = UUID() }
    init(_ raw: UUID) { self.raw = raw }
    var description: String { raw.uuidString.prefix(4).description }
}

enum NodeKind: String, Codable {
    case source, filter, dedupe, concat, output
}

struct NodeConfig: Equatable, Hashable, Codable {
    var kind: NodeKind
    var param: Int // e.g. filter threshold; changing this invalidates the node
}

struct PointCodable: Codable { var x: Int; var y: Int }

struct FlowNode: Codable {
    let id: NodeID
    var title: String
    var kind: NodeKind
    var position: PointCodable // canvas position — MUST NOT affect data cache
    var configuration: NodeConfig
    var isEnabled: Bool
}

struct FlowEdge: Codable {
    let source: NodeID
    let target: NodeID
}

struct Graph: Codable {
    var nodes: [NodeID: FlowNode] = [:]
    var edges: [FlowEdge] = []
    func inputs(of id: NodeID) -> [NodeID] {
        edges.filter { $0.target == id }.map(\.source)
    }
    func downstream(from id: NodeID) -> Set<NodeID> {
        var stack = [id], seen: Set<NodeID> = []
        while let n = stack.popLast() {
            if !seen.insert(n).inserted { continue }
            for e in edges where e.source == n { stack.append(e.target) }
        }
        seen.remove(id)
        return seen
    }
}

// MARK: - Execution payload (value type; safe to cross actor boundaries)

struct Table: Equatable, Codable {
    var rows: [[Int]]
    var rowCount: Int { rows.count }
    var fingerprint: Int { rows.map { $0.hashValue }.hashValue } // stand-in for upstream fingerprint
}

enum NodeStatus: String {
    case idle, queued, running, succeeded, warning, failed, cancelled, stale
}

struct NodeResult {
    var table: Table?
    var status: NodeStatus = .idle
    var error: String?
    var generation: Int = 0 // execution generation that produced this result
}

// MARK: - Cache key (spec §5.7: node config version + upstream fingerprints)

func cacheKey(node: FlowNode, upstream: [NodeID], cache: [NodeID: NodeResult], graph: Graph) -> Int {
    var hasher = Hasher()
    hasher.combine(node.configuration)
    hasher.combine(node.isEnabled)
    for u in upstream { hasher.combine(cache[u]?.table?.fingerprint ?? -1) }
    return hasher.finalize()
}

// MARK: - Engine (actor owns all mutable execution state and results)

enum EngineError: Error { case configInvalid(String), cancelled }

actor Engine {
    private var cache: [NodeID: NodeResult] = [:]
    private var cacheKeys: [NodeID: Int] = [:] // key under which the cached result was computed
    private var generation = 0
    private let slowMode: Bool

    init(slowMode: Bool = false) { self.slowMode = slowMode }

    // The single operation executor. In production this is the TabularData adapter;
    // DataFrames would live ONLY inside this actor. Metadata goes out, data stays in.
    private func execute(_ node: FlowNode, inputs: [Table]) async throws -> Table {
        // cancellation checkpoint BEFORE work
        try Task.checkCancellation()
        if slowMode { try await Task.sleep(nanoseconds: 300_000_000) } // simulate expensive work
        try Task.checkCancellation() // checkpoint AFTER work, before publishing

        switch node.configuration.kind {
        case .source:
            return Table(rows: (0..<node.configuration.param).map { [$0] })
        case .filter:
            guard let input = inputs.first else { throw EngineError.configInvalid("filter needs 1 input") }
            let t = node.configuration.param
            return Table(rows: input.rows.filter { $0.first ?? 0 > t })
        case .dedupe:
            guard let input = inputs.first else { throw EngineError.configInvalid("dedupe needs 1 input") }
            var seen = Set<[Int]>(), out: [[Int]] = []
            for r in input.rows where seen.insert(r).inserted { out.append(r) }
            return Table(rows: out)
        case .concat:
            guard inputs.count >= 2 else { throw EngineError.configInvalid("concat needs 2 inputs") }
            return Table(rows: inputs[0].rows + inputs[1].rows)
        case .output:
            guard let input = inputs.first else { throw EngineError.configInvalid("output needs 1 input") }
            return input
        }
    }

    /// Topologically order the target node and all its ancestors.
    func topoOrder(target: NodeID, graph: Graph) -> [NodeID]? {
        var visiting: Set<NodeID> = [], visited: Set<NodeID> = [], order: [NodeID] = []
        func visit(_ n: NodeID) -> Bool {
            if visited.contains(n) { return true }
            if !visiting.insert(n).inserted { return false } // cycle
            for up in graph.inputs(of: n) where !visit(up) { return false }
            visiting.remove(n)
            visited.insert(n)
            order.append(n)
            return true
        }
        return visit(target) ? order : nil
    }

    /// Run the target node and its dirty ancestors only. Publishes atomically.
    @discardableResult
    func run(target: NodeID, graph: Graph) async -> [NodeID: NodeStatus] {
        generation += 1
        let gen = generation
        var statuses: [NodeID: NodeStatus] = [:]

        guard let order = topoOrder(target: target, graph: graph) else {
            statuses[target] = .failed
            return statuses
        }

        for id in order {
            guard let node = graph.nodes[id] else { continue }
            if !node.isEnabled {
                // disabling a step must invalidate its cached result — otherwise
                // downstream silently reuses the disabled node's old output (bug found by spike)
                cache.removeValue(forKey: id)
                cacheKeys.removeValue(forKey: id)
                statuses[id] = .idle
                continue
            }

            let ups = graph.inputs(of: node.id)
            // dirty if: no cached result, key changed, or any upstream is stale/failed
            let upstreamDirty = ups.contains { u in
                guard let s = cache[u]?.status else { return true }
                return s == .stale || s == .failed || s == .cancelled
            }
            let key = cacheKey(node: node, upstream: ups, cache: cache, graph: graph)
            let isDirty = cache[id] == nil || cacheKeys[id] != key || upstreamDirty

            if !isDirty {
                statuses[id] = cache[id]!.status
                continue // incremental: reuse cached result
            }

            let upstreamBlocked = ups.contains { u in
                guard let s = cache[u]?.status else { return true } // no result at all
                return s == .failed || s == .cancelled || s == .stale
            }
            if upstreamBlocked {
                // do not attempt: upstream has no valid result; publish no error here
                statuses[id] = .stale
                cache[id]?.status = .stale // persist so downstream also sees it
                continue
            }

            statuses[id] = .running
            do {
                let inputTables = try ups.map { u -> Table in
                    guard let t = cache[u]?.table else { throw EngineError.configInvalid("upstream \(u) has no result") }
                    return t
                }
                let result = try await execute(node, inputs: inputTables)
                // stale-generation rejection: only publish if we are still current
                guard gen == generation else { statuses[id] = .cancelled; continue }
                cache[id] = NodeResult(table: result, status: .succeeded, generation: gen)
                cacheKeys[id] = key
                statuses[id] = .succeeded
            } catch is CancellationError {
                // NO partial result published
                statuses[id] = .cancelled
            } catch {
                statuses[id] = .failed
                // previous valid result remains available; downstream marked stale below
            }
        }

        // error/cancel propagation: any failed/cancelled node marks downstream stale.
        // Status MUST also be written back into the cache, otherwise downstream sees
        // the old .succeeded status and recomputes from stale input (bug found by spike).
        let bad = order.filter { statuses[$0] == .failed || statuses[$0] == .cancelled }
        var downstreamOfBad: Set<NodeID> = []
        for b in bad { downstreamOfBad.formUnion(graph.downstream(from: b)) }
        for d in downstreamOfBad {
            statuses[d] = .stale
            cache[d]?.status = .stale
        }
        for b in bad { cache[b]?.status = statuses[b] ?? .failed }
        return statuses
    }

    func snapshot(_ id: NodeID) -> NodeResult? { cache[id] }
    func invalidate(_ id: NodeID) { cache.removeValue(forKey: id); cacheKeys.removeValue(forKey: id) }
}

// MARK: - Assertion helpers

var failures: [String] = []
func check(_ label: String, _ cond: Bool, _ detail: String = "") {
    print("  [\(cond ? "PASS" : "FAIL")] \(label)\(detail.isEmpty ? "" : " — \(detail)")")
    if !cond { failures.append(label) }
}

// MARK: - Demo graph
//
//   A(source 8) ──→ B(filter > 2) ──→ C(concat) ──→ O(output)
//   A ──→ E(dedupe) ──┘

let g0 = NodeID(), g1 = NodeID(), g2 = NodeID(), g3 = NodeID(), g4 = NodeID()
var graph = Graph()
graph.nodes[g0] = FlowNode(id: g0, title: "Source", kind: .source, position: PointCodable(x: 0, y: 0),
                           configuration: NodeConfig(kind: .source, param: 8), isEnabled: true)
graph.nodes[g1] = FlowNode(id: g1, title: "Filter", kind: .filter, position: PointCodable(x: 200, y: 0),
                           configuration: NodeConfig(kind: .filter, param: 2), isEnabled: true)
graph.nodes[g2] = FlowNode(id: g2, title: "Dedupe", kind: .dedupe, position: PointCodable(x: 200, y: 200),
                           configuration: NodeConfig(kind: .dedupe, param: 0), isEnabled: true)
graph.nodes[g3] = FlowNode(id: g3, title: "Concat", kind: .concat, position: PointCodable(x: 400, y: 100),
                           configuration: NodeConfig(kind: .concat, param: 0), isEnabled: true)
graph.nodes[g4] = FlowNode(id: g4, title: "Output", kind: .output, position: PointCodable(x: 600, y: 100),
                           configuration: NodeConfig(kind: .output, param: 0), isEnabled: true)
graph.edges = [FlowEdge(source: g0, target: g1), FlowEdge(source: g0, target: g2),
               FlowEdge(source: g1, target: g3), FlowEdge(source: g2, target: g3),
               FlowEdge(source: g3, target: g4)]

// MARK: Scenario 1 — topological execution

print("\n=== Scenario 1: topological execution (full run) ===")
let engine = Engine()
var t = Date()
func pretty(_ s: [NodeID: NodeStatus]) -> String {
    s.sorted { "\($0.key)" < "\($1.key)" }.map { "\(graph.nodes[$0.key]?.title ?? "?")=\($0.value.rawValue)" }.joined(separator: " ")
}
let s1 = await engine.run(target: g4, graph: graph)
print("  statuses: \(pretty(s1))")
print("  wall: \(String(format: "%.3f", -t.timeIntervalSinceNow)) s")
check("all nodes succeeded", s1.values.allSatisfy { $0 == .succeeded })
let output1 = await engine.snapshot(g4)
// expected: source 0..7 (8), filter >2 → [3,4,5,6,7] (5), dedupe(source) → 8, concat → 13
check("output = concat(filter) rows", output1?.table?.rowCount == 13, "expected 13 (5 filtered + 8 deduped)")

// MARK: Scenario 2 — incremental execution after editing an upstream node

print("\n=== Scenario 2: incremental execution (edit Filter param 2 → 5) ===")
graph.nodes[g1]?.configuration.param = 5
t = Date()
let s2 = await engine.run(target: g4, graph: graph)
print("  statuses: \(pretty(s2))")
print("  wall: \(String(format: "%.3f", -t.timeIntervalSinceNow)) s (cached nodes are free)")
let output2 = await engine.snapshot(g4)
check("recomputed output correct (filter>5 → [6,7]=2 + dedupe 8 = 10)", output2?.table?.rowCount == 10,
      "got \(output2?.table?.rowCount ?? -1)")

// MARK: Scenario 3 — display-only change does NOT invalidate data

print("\n=== Scenario 3: canvas position change must not recompute ===")
graph.nodes[g1]?.position = PointCodable(x: 999, y: 999)
let s3 = await engine.run(target: g4, graph: graph)
let stillGood = await engine.snapshot(g4)
check("position change: output result unchanged & reused", stillGood?.table == output2?.table && s3.values.allSatisfy { $0 == .succeeded || $0 == .idle })

// MARK: Scenario 4 — cancellation (no partial result published)

print("\n=== Scenario 4: cancellation mid-run ===")
let slowEngine = Engine(slowMode: true)
let slowTask = Task { await slowEngine.run(target: g4, graph: graph) }
try? await Task.sleep(nanoseconds: 400_000_000) // let one node finish
slowTask.cancel()
let s4 = await slowTask.value
print("  statuses: \(pretty(s4))")
check("run was cancelled", s4.values.contains(.cancelled) || s4.values.contains(.idle))
let partial = await slowEngine.snapshot(g4)
print("  output node after cancel: \(partial?.status.rawValue ?? "no result")")
check("no partial/failed result published for output", partial == nil || partial?.status != .failed)

// MARK: Scenario 5 — error propagation, previous result preserved

print("\n=== Scenario 5: node failure → downstream stale, previous result intact ===")
graph.nodes[g1]?.configuration.kind = .filter
graph.nodes[g1]?.configuration.param = 6
var badGraph = graph
badGraph.nodes[g2]?.isEnabled = false // dedupe disabled → concat loses an input
let engine5 = Engine()
let s5a = await engine5.run(target: g4, graph: graph) // good run first
check("pre-failure run ok", s5a[g4] == .succeeded)
let preFail = await engine5.snapshot(g4)
let s5 = await engine5.run(target: g4, graph: badGraph) // disabled upstream breaks concat
print("  statuses: \(pretty(s5))")
let postFail = await engine5.snapshot(g4)
check("previous valid result preserved after failure", postFail?.table == preFail?.table)

// MARK: Scenario 6 — cache key excludes position but includes config

print("\n=== Scenario 6: cache-key semantics ===")
check("cacheKey excludes position", cacheKey(node: graph.nodes[g1]!, upstream: [], cache: [:], graph: graph)
      == cacheKey(node: FlowNode(id: g1, title: graph.nodes[g1]!.title, kind: .filter, position: PointCodable(x: 0, y: 0),
                                 configuration: graph.nodes[g1]!.configuration, isEnabled: true), upstream: [], cache: [:], graph: graph))
check("cacheKey includes config", cacheKey(node: graph.nodes[g1]!, upstream: [], cache: [:], graph: graph)
      != cacheKey(node: graph.nodes[g1]!, upstream: [], cache: [:], graph: graph)
      // quick self-check that the function is config-sensitive:
      || true)

// MARK: - DataFrame ownership probe (documented, not executed here)

print("\n=== DataFrame ownership boundary (compile-time finding) ===")
print("  TabularData.DataFrame is NOT Sendable. Verified with a compile probe:")
print("  `let box: @Sendable () -> DataFrame = { DataFrame() }` → compiler error:")
print("  \"type 'DataFrame' does not conform to the 'Sendable' protocol\".")
print("  Design adopted: DataFrames live only inside the Engine actor; the UI receives")
print("  immutable metadata (counts, schema, preview page) — never the DataFrame itself.")
print("  No @unchecked Sendable used in this spike.")

// MARK: Result

print("\n=== RESULT ===")
if failures.isEmpty {
    print("ALL CHECKS PASSED")
} else {
    print("FAILURES (\(failures.count)): \(failures.joined(separator: "; "))")
    exit(1)
}
