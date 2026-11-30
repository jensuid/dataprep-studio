// DataPrep Studio — FlowGraph: persistent workflow configuration.
// Runtime DataFrames, caches, and execution state are never stored here (spec §5.3).

import Foundation

public enum GraphValidationError: Error, Equatable, Sendable {
    case missingNode(NodeID)                     // edge references a node that does not exist
    case cycleDetected                           // DAG violation (spec §3.3)
    case duplicateEdge(source: NodeID, target: NodeID)
    case duplicateTargetPort(node: NodeID, portID: String) // two edges into the same target port
    case outputNodeCannotBeSource(NodeID)        // output nodes have no outgoing connection
    case inputNodeCannotBeTarget(NodeID)         // input nodes have no incoming connection
    case incompatibleInputCount(node: NodeID, kind: NodeKind, required: Int, found: Int)
    /// Edge uses a port ID that is not valid for the node kind (Spek §3.3
    /// "node port compatibility MUST be validated"; gate r2 N-3):
    /// source must be `out`, target must be `in-N` within the kind's capacity.
    case incompatiblePort(node: NodeID, portID: String)
    case nodeNotFound(NodeID)

    /// Severity classification for persistence-time validation (DEC-BRIEF-4):
    /// - BLOCKING = graph integrity broken (cycle, missing node, duplicate,
    ///   direction, duplicate port) → the project MUST NOT open/save.
    /// - WARNING = node "under construction" (inputs FEWER than required) →
    ///   the project still opens/saves; reported as diagnostics.
    /// - BLOCKING includes OVER-capacity (more inputs than allowed) — that is
    ///   a wiring error, not a construction state (gate r2 N-2).
    public var isBlocking: Bool {
        switch self {
        case .incompatibleInputCount(_, _, let required, let found):
            return found > required // under-capacity = warning; over-capacity = blocking
        case .missingNode, .cycleDetected, .duplicateEdge, .duplicateTargetPort,
             .incompatiblePort, .outputNodeCannotBeSource, .inputNodeCannotBeTarget,
             .nodeNotFound:
            return true
        }
    }
}

// MARK: - Graph changes (what triggered invalidation — spec §5.5)

public enum GraphChange: Sendable {
    case configurationChanged(NodeID)     // invalidates node + downstream
    case positionChanged(NodeID)          // display-only: MUST NOT invalidate data results
    case enabledStateChanged(NodeID)      // invalidates node + downstream
    case nodeRemoved(NodeID)              // invalidates downstream of removed node
    case edgeChanged                      // invalidates downstream of target node
    case sourceFingerprintChanged(NodeID) // invalidates source node + downstream
}

// MARK: - FlowGraph

public struct FlowGraph: Sendable {
    private(set) public var nodes: [NodeID: FlowNode] = [:]
    private(set) public var edges: [FlowEdge] = []

    public init() {}

    // MARK: Mutations

    public mutating func addNode(_ node: FlowNode) {
        nodes[node.id] = node
    }

    /// Adds an edge without `connect()` rules, defaulting its ports. Intended
    /// for tests; persisted graphs go through `addEdgeUnsafe(_ edge:)` so port
    /// IDs survive deserialization. Free-form edges (duplicate ports,
    /// incompatible ports, over-capacity) are caught by `GraphValidator`,
    /// which runs in `ProjectStore.open`/`save` (DEC-BRIEF-4).
    public mutating func addEdgeUnsafe(source: NodeID, target: NodeID) {
        edges.append(FlowEdge(source: source,
                              sourcePortID: FlowEdge.defaultSourcePort,
                              target: target,
                              targetPortID: FlowEdge.defaultTargetPort))
    }

    /// Deserialization/test variant that PRESERVES the persisted port IDs
    /// (gate r2 N-1: `addEdgeUnsafe(source:target:)` used to reset them,
    /// corrupting valid join/union graphs). Validation happens at
    /// `GraphValidator`, not here.
    public mutating func addEdgeUnsafe(_ edge: FlowEdge) {
        edges.append(edge)
    }

    public mutating func removeNode(_ id: NodeID) {
        nodes.removeValue(forKey: id)
        edges.removeAll { $0.source == id || $0.target == id }
    }

    public mutating func updateNode(_ node: FlowNode) {
        guard nodes[node.id] != nil else { return }
        nodes[node.id] = node
    }

    /// Validates and connects two nodes. Invalid connections are rejected
    /// before they can ever be saved (spec §3.3).
    public mutating func connect(source: NodeID, target: NodeID) -> Result<Void, GraphValidationError> {
        guard let sourceNode = nodes[source] else { return .failure(.nodeNotFound(source)) }
        guard let targetNode = nodes[target] else { return .failure(.nodeNotFound(target)) }

        if !sourceNode.kind.mayHaveOutgoingConnections { return .failure(.outputNodeCannotBeSource(source)) }
        if !targetNode.kind.mayHaveIncomingConnections { return .failure(.inputNodeCannotBeTarget(target)) }
        if edges.contains(where: { $0.source == source && $0.target == target }) {
            return .failure(.duplicateEdge(source: source, target: target))
        }

        // Capacity check only: reject when the new edge would EXCEED the node's
        // input capacity. Under-capacity states (node under construction, e.g.
        // join with one input so far) are allowed here and reported by
        // GraphValidator at full-graph validation (TASK-P1-002 review finding 1).
        // Target port = smallest FREE in-N index (gate r2 N-4: fill-order
        // numbering created duplicate ports after disconnect + reconnect);
        // parsed with the canonical grammar (gate r3 N-17) so a non-canonical
        // persisted ID cannot make connect() allocate a colliding port.
        let usedIndices = Set(edges.filter { $0.target == target }.compactMap {
            GraphValidator.parseInputPortIndex($0.targetPortID)
        })
        var index = 0
        while usedIndices.contains(index) { index += 1 }
        let targetPort = "in-\(index)"
        edges.append(FlowEdge(source: source,
                              sourcePortID: FlowEdge.defaultSourcePort,
                              target: target,
                              targetPortID: targetPort))
        let inputCount = inputs(of: target).count
        if let required = targetNode.kind.requiredInputCount,
           targetNode.kind != .union, inputCount > required {
            edges.removeLast()
            return .failure(.incompatibleInputCount(node: target, kind: targetNode.kind, required: required, found: inputCount))
        }

        if GraphValidator.hasCycle(graph: self) {
            edges.removeLast()
            return .failure(.cycleDetected)
        }
        return .success(())
    }

    public mutating func disconnect(source: NodeID, target: NodeID) {
        edges.removeAll { $0.source == source && $0.target == target }
    }

    public mutating func disconnect(_ edge: FlowEdge) {
        edges.removeAll { $0 == edge }
    }

    // MARK: Queries

    public func node(_ id: NodeID) -> FlowNode? { nodes[id] }

    public func inputs(of id: NodeID) -> [NodeID] {
        edges.filter { $0.target == id }.map(\.source)
    }

    public func outputs(of id: NodeID) -> [NodeID] {
        edges.filter { $0.source == id }.map(\.target)
    }

    /// All downstream nodes reachable from `id` (excluding `id` itself).
    public func downstream(from id: NodeID) -> Set<NodeID> {
        var stack: [NodeID] = [id]
        var seen: Set<NodeID> = []
        while let n = stack.popLast() {
            guard seen.insert(n).inserted else { continue }
            for t in outputs(of: n) { stack.append(t) }
        }
        seen.remove(id)
        return seen
    }

    /// All upstream nodes feeding `id` (excluding `id` itself).
    public func upstream(of id: NodeID) -> Set<NodeID> {
        var stack: [NodeID] = [id]
        var seen: Set<NodeID> = []
        while let n = stack.popLast() {
            guard seen.insert(n).inserted else { continue }
            for s in inputs(of: n) { stack.append(s) }
        }
        seen.remove(id)
        return seen
    }

    /// Topological order of `id` and all its ancestors (target first appended last).
    /// Returns nil if the graph contains a cycle.
    public func topologicalOrder(target: NodeID) -> [NodeID]? {
        var visiting: Set<NodeID> = []
        var visited: Set<NodeID> = []
        var order: [NodeID] = []

        func visit(_ n: NodeID) -> Bool {
            guard !visited.contains(n) else { return true }
            guard visiting.insert(n).inserted else { return false } // cycle
            for up in inputs(of: n) where !visit(up) { return false }
            visiting.remove(n)
            visited.insert(n)
            order.append(n)
            return true
        }
        return visit(target) ? order : nil
    }

    /// Nodes whose cached results must be invalidated by a graph change (spec §5.5).
    public func dirtySet(for change: GraphChange) -> Set<NodeID> {
        switch change {
        case .positionChanged:
            return [] // display-only change must not trigger data execution
        case .configurationChanged(let id),
             .enabledStateChanged(let id),
             .sourceFingerprintChanged(let id):
            return downstream(from: id).union([id])
        case .nodeRemoved(let id):
            return downstream(from: id)
        case .edgeChanged:
            // conservative: every edge change can change any downstream path
            return Set(nodes.keys)
        }
    }
}
