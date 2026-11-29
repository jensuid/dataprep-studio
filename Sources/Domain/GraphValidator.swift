// DataPrep Studio — GraphValidator: full-graph validation rules (spec §3.3, §4.5, §4.6).

import Foundation

public enum GraphValidator {
    /// Returns all violations in the graph. An empty array means the graph is valid.
    public static func validate(graph: FlowGraph) -> [GraphValidationError] {
        var errors: [GraphValidationError] = []

        // Edge references
        for edge in graph.edges {
            if graph.nodes[edge.source] == nil { errors.append(.missingNode(edge.source)) }
            if graph.nodes[edge.target] == nil { errors.append(.missingNode(edge.target)) }
        }

        // Duplicate edges
        var seen = Set<FlowEdge>()
        for edge in graph.edges where !seen.insert(edge).inserted {
            errors.append(.duplicateEdge(source: edge.source, target: edge.target))
        }

        // Duplicate target ports (port IDs per Spek §5.3 / DEC-BRIEF-5):
        // two edges into the same (node, portID) is a wiring error.
        var usedPorts: Set<String> = []
        for edge in graph.edges where !usedPorts.insert("\(edge.target.uuidString)/\(edge.targetPortID)").inserted {
            errors.append(.duplicateTargetPort(node: edge.target, portID: edge.targetPortID))
        }

        // Port compatibility (Spek §3.3 "MUST be validated"; gate r2 N-3):
        // source port must be the single `out`; target port must be `in-N`
        // with N inside the kind's input capacity (union: any N ≥ 0).
        for edge in graph.edges {
            if let s = graph.nodes[edge.source], s.kind.mayHaveOutgoingConnections,
               edge.sourcePortID != FlowEdge.defaultSourcePort {
                errors.append(.incompatiblePort(node: edge.source, portID: edge.sourcePortID))
            }
            if let t = graph.nodes[edge.target], t.kind.mayHaveIncomingConnections,
               let index = parseInputPortIndex(edge.targetPortID) {
                if let required = t.kind.requiredInputCount, index >= required,
                   t.kind != .union {
                    errors.append(.incompatiblePort(node: edge.target, portID: edge.targetPortID))
                }
            } else if graph.nodes[edge.target] != nil {
                errors.append(.incompatiblePort(node: edge.target, portID: edge.targetPortID))
            }
        }

        // Direction constraints
        for edge in graph.edges {
            if let s = graph.nodes[edge.source], !s.kind.mayHaveOutgoingConnections {
                errors.append(.outputNodeCannotBeSource(edge.source))
            }
            if let t = graph.nodes[edge.target], !t.kind.mayHaveIncomingConnections {
                errors.append(.inputNodeCannotBeTarget(edge.target))
            }
        }

        // Input-count constraints per node
        for node in graph.nodes.values {
            guard let required = node.kind.requiredInputCount else { continue }
            let found = graph.inputs(of: node.id).count
            switch node.kind {
            case .union:
                // union requires at least two inputs
                if found < required {
                    errors.append(.incompatibleInputCount(node: node.id, kind: .union, required: required, found: found))
                }
            default:
                if found != required {
                    errors.append(.incompatibleInputCount(node: node.id, kind: node.kind, required: required, found: found))
                }
            }
        }

        // Cycle detection (DFS over the whole graph)
        if hasCycle(graph: graph) { errors.append(.cycleDetected) }

        return errors
    }

    /// `in-3` → 3; anything else → nil.
    private static func parseInputPortIndex(_ portID: String) -> Int? {
        guard portID.hasPrefix("in-"), let n = Int(portID.dropFirst(3)), n >= 0
        else { return nil }
        return n
    }

    public static func hasCycle(graph: FlowGraph) -> Bool {
        var visiting: Set<NodeID> = []
        var visited: Set<NodeID> = []

        func visit(_ n: NodeID) -> Bool {
            guard !visited.contains(n) else { return false }
            guard visiting.insert(n).inserted else { return true } // back edge → cycle
            for t in graph.outputs(of: n) where visit(t) { return true }
            visiting.remove(n)
            visited.insert(n)
            return false
        }

        for id in graph.nodes.keys where visit(id) { return true }
        return false
    }
}
