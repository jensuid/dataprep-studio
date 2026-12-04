// DataPrep Studio — Execution (P3): TASK-P3-001.
// DAG executor: topological target execution, input bindings, signature-based
// result cache, between-node cancellation, per-node status/diagnostics, and
// before/after summaries (spec §5.5, §5.7, §3.6).
//
// CONTRACT DEC-BRIEF (disabled nodes): a disabled step is NOT executed. Its
// output is the first input's result unchanged, it reports status `.disabled`,
// and it carries an informational `disabled.bypass` diagnostic. Downstream
// steps therefore keep running on the same data.
//
// Cache keys are deterministic strings (never Swift hashValue):
//   input:     input | nodeID | enabled | bound handle UUID
//   operation: op | nodeID | kind | enabled | canonical JSON operation
//                    | ordered upstream signatures
// Position, title, and selection are deliberately absent, so moving a node or
// renaming it never invalidates data. Changing a config, enabled state, binding
// or upstream edge order does.
//
// Cancellation is cooperative and checked between nodes. Completed results are
// kept; planned-but-unexecuted nodes end as `.cancelled`.

import Foundation
import Dispatch
import Domain
import DataEngine

public actor ExecutionEngine {

    // MARK: - State

    private struct CacheEntry {
        let signature: String
        let result: NodeExecutionResult
        let status: NodeExecutionStatus
        /// Operation outputs own + pin their handle. Pass-through results
        /// (input, output, disabled bypass) borrow the upstream handle and must
        /// never be unpinned or removed by cache invalidation (source safety).
        let ownsHandle: Bool
    }

    private let dataEngine: DataEngine
    private var cache: [NodeID: CacheEntry] = [:]
    /// Results produced by `executeOperation` (Preview changes). Not part of the
    /// graph cache; replaced per node and released by invalidate/next preview.
    private var adHocHandles: [NodeID: ResultHandle] = [:]
    private var lastErrors: [NodeID: String] = [:]
    private var cancelRequested = false
    /// Deterministic test seam (TASK-P4-008): called after a node is marked
    /// running and before it is handled. Returning true requests cooperative
    /// cancellation (the current node still finishes; remaining nodes are
    /// cancelled). Production leaves this nil.
    private var beforeNodeHook: (@Sendable (NodeID) async -> Bool)?

    public init(dataEngine: DataEngine) {
        self.dataEngine = dataEngine
    }

    // MARK: - DAG execution

    /// Execute the selected targets and everything they depend on. When targets
    /// is nil, every output/terminal node is a target (whole graph).
    ///
    /// `progress` reports `.queued` for every planned node when the run starts
    /// and `.running` immediately before each node is handled (cache hits
    /// included). Final statuses are in `ExecutionOutcome.statuses`.
    public func execute(
        graph: FlowGraph,
        bindings: [NodeID: ResultHandle],
        targets: Set<NodeID>? = nil,
        progress: (@Sendable (NodeID, NodeExecutionStatus) -> Void)? = nil
    ) async -> ExecutionOutcome {
        let startMillis = currentMillis()
        var issues: [GraphIssue] = []
        var results: [NodeID: NodeExecutionResult] = [:]
        var statuses: [NodeID: NodeExecutionStatus] = [:]
        var cancelled = false
        var failureRoot: [NodeID: NodeID] = [:]

        lastErrors.removeAll()
        defer { cancelRequested = false }

        // Cycle: no execution at all (spec §3.3).
        if GraphValidator.hasCycle(graph: graph) {
            let issue = GraphIssue(
                nodeID: nil,
                severity: .error,
                code: "graph.cycle",
                message: "The graph contains a cycle; nothing was executed."
            )
            return ExecutionOutcome(
                results: [:],
                issues: [issue],
                statuses: [:],
                cancelled: false,
                durationMilliseconds: max(0, currentMillis() - startMillis)
            )
        }

        // Resolve targets deterministically.
        var resolvedTargets: [NodeID] = []
        if let targets {
            for id in targets.sorted(by: { $0.uuidString < $1.uuidString }) {
                if graph.node(id) == nil {
                    Self.appendUnique(
                        GraphIssue(
                            nodeID: id,
                            severity: .error,
                            code: "target.unknown",
                            message: "Target node \(id.uuidString) is not part of the graph."
                        ),
                        to: &issues
                    )
                } else {
                    resolvedTargets.append(id)
                }
            }
        } else {
            resolvedTargets = graph.nodes.values
                .filter { node in
                    node.kind == .output || graph.outputs(of: node.id).isEmpty
                }
                .map(\.id)
                .sorted { $0.uuidString < $1.uuidString }
        }

        guard let plan = topologicalPlan(graph: graph, targets: resolvedTargets) else {
            let issue = GraphIssue(
                nodeID: nil,
                severity: .error,
                code: "graph.cycle",
                message: "The graph contains a cycle; nothing was executed."
            )
            return ExecutionOutcome(
                results: [:],
                issues: [issue],
                statuses: [:],
                cancelled: false,
                durationMilliseconds: max(0, currentMillis() - startMillis)
            )
        }

        for id in plan { progress?(id, .queued) }

        // A cancel requested before the run starts consumes the flag and yields
        // a deterministic all-cancelled outcome (no data work).
        if cancelRequested {
            for id in plan { statuses[id] = .cancelled }
            return ExecutionOutcome(
                results: [:],
                issues: [],
                statuses: statuses,
                cancelled: true,
                durationMilliseconds: max(0, currentMillis() - startMillis)
            )
        }

        // Execution only reports issues for the plan (target ancestors), while
        // `validate` remains whole-graph. An unrelated broken branch must not
        // fail a partial run.
        let planned = Set(plan)
        for issue in validate(graph: graph, bindings: bindings) {
            if let nodeID = issue.nodeID, !planned.contains(nodeID) { continue }
            Self.appendUnique(issue, to: &issues)
        }

        // Deterministic signatures are computed in topological order.
        let signatures = computeSignatures(graph: graph, bindings: bindings, plan: plan)

        for id in plan {
            if cancelRequested {
                cancelled = true
                break
            }
            guard let node = graph.node(id) else { continue }
            let nodeStart = currentMillis()
            progress?(id, .running)
            if let hook = beforeNodeHook, await hook(id) {
                cancelRequested = true
            }
            let signature = signatures[id] ?? ""

            // Cache reuse / replacement.
            if let entry = cache[id], entry.signature == signature {
                results[id] = entry.result.withCacheMarker(isCached: true, durationMilliseconds: 0)
                statuses[id] = entry.status
                lastErrors.removeValue(forKey: id)
                continue
            }
            if let stale = cache.removeValue(forKey: id) {
                await release(stale)
            }

            if node.kind == .input {
                guard let handle = bindings[id] else {
                    statuses[id] = .failed
                    failureRoot[id] = id
                    lastErrors[id] = "Input step is not bound to a data source."
                    Self.appendUnique(Self.unboundInputIssue(for: node), to: &issues)
                    continue
                }
                do {
                    let (frame, schema, order, _) = try await dataEngine.dataset(handle: handle)
                    let table = try ExecutionTable.load(
                        frame: frame,
                        schema: schema,
                        columnOrder: order
                    )
                    let result = NodeExecutionResult(
                        nodeID: id,
                        handle: handle,
                        schema: schema,
                        columnOrder: order,
                        rowCount: table.rowCount,
                        columnCount: order.count,
                        diagnostics: [],
                        summary: OperationSummary(
                            inputRows: [],
                            inputColumns: [],
                            outputRows: table.rowCount,
                            outputColumns: order.count
                        ),
                        joinDiagnostics: nil,
                        durationMilliseconds: max(0, currentMillis() - nodeStart),
                        isCached: false
                    )
                    results[id] = result
                    statuses[id] = .succeeded
                    cache[id] = CacheEntry(
                        signature: signature,
                        result: result,
                        status: .succeeded,
                        ownsHandle: false
                    )
                    lastErrors.removeValue(forKey: id)
                } catch {
                    statuses[id] = .failed
                    failureRoot[id] = id
                    lastErrors[id] = "Could not read input data: \(error.localizedDescription)"
                    Self.appendUnique(
                        GraphIssue(
                            nodeID: id,
                            severity: .error,
                            code: "input.unavailable",
                            message: "Could not read input data: \(error.localizedDescription)"
                        ),
                        to: &issues
                    )
                }
                continue
            }

            let inputIDs = orderedInputs(of: id, graph: graph)
            let isDisabled = !node.isEnabled

            if isDisabled {
                guard let firstID = inputIDs.first else {
                    // D10: a disabled node is disabled even without an input;
                    // keep the missing-input warning as a diagnostic.
                    statuses[id] = .disabled
                    Self.appendUnique(Self.missingInputIssue(for: node, found: 0), to: &issues)
                    continue
                }
                guard let upstream = results[firstID] else {
                    markStale(
                        nodeID: id,
                        blockedBy: firstID,
                        failureRoot: failureRoot,
                        statuses: &statuses,
                        issues: &issues
                    )
                    continue
                }
                let bypassDiagnostic = Self.diagnostic(
                    nodeID: id,
                    severity: .info,
                    code: "disabled.bypass",
                    message: "Step is disabled; its first input passed through unchanged.",
                    column: nil
                )
                let result = NodeExecutionResult(
                    nodeID: id,
                    handle: upstream.handle,
                    schema: upstream.schema,
                    columnOrder: upstream.columnOrder,
                    rowCount: upstream.rowCount,
                    columnCount: upstream.columnCount,
                    diagnostics: [bypassDiagnostic],
                    summary: OperationSummary(
                        inputRows: [upstream.rowCount],
                        inputColumns: [upstream.columnCount],
                        outputRows: upstream.rowCount,
                        outputColumns: upstream.columnCount,
                        rowsRemoved: 0,
                        rowsAdded: 0,
                        valuesChanged: 0,
                        conversionFailures: 0,
                        duplicateRowsRemoved: nil
                    ),
                    joinDiagnostics: nil,
                    durationMilliseconds: max(0, currentMillis() - nodeStart),
                    isCached: false
                )
                results[id] = result
                statuses[id] = .disabled
                cache[id] = CacheEntry(
                    signature: signature,
                    result: result,
                    status: .disabled,
                    ownsHandle: false
                )
                lastErrors.removeValue(forKey: id)
                continue
            }

            let required = node.kind.requiredInputCount ?? 0
            if inputIDs.count < required {
                statuses[id] = .idle
                Self.appendUnique(Self.missingInputIssue(for: node, found: inputIDs.count), to: &issues)
                continue
            }
            if node.kind != .union && inputIDs.count > required {
                statuses[id] = .failed
                failureRoot[id] = id
                let message = Self.excessInputMessage(for: node, found: inputIDs.count)
                lastErrors[id] = message
                Self.appendUnique(
                    GraphIssue(
                        nodeID: id,
                        severity: .error,
                        code: "inputs.excess",
                        message: message
                    ),
                    to: &issues
                )
                continue
            }

            // All required upstream results must exist.
            var upstreamResults: [NodeExecutionResult] = []
            var blockedBy: NodeID?
            for inputID in inputIDs {
                if let result = results[inputID] {
                    upstreamResults.append(result)
                } else {
                    blockedBy = inputID
                    break
                }
            }
            if let blockedBy {
                markStale(
                    nodeID: id,
                    blockedBy: blockedBy,
                    failureRoot: failureRoot,
                    statuses: &statuses,
                    issues: &issues
                )
                continue
            }

            if node.kind == .output {
                guard let upstream = upstreamResults.first else {
                    statuses[id] = .stale
                    continue
                }
                let result = NodeExecutionResult(
                    nodeID: id,
                    handle: upstream.handle,
                    schema: upstream.schema,
                    columnOrder: upstream.columnOrder,
                    rowCount: upstream.rowCount,
                    columnCount: upstream.columnCount,
                    diagnostics: [],
                    summary: OperationSummary(
                        inputRows: [upstream.rowCount],
                        inputColumns: [upstream.columnCount],
                        outputRows: upstream.rowCount,
                        outputColumns: upstream.columnCount,
                        rowsRemoved: 0,
                        rowsAdded: 0,
                        valuesChanged: 0,
                        conversionFailures: 0,
                        duplicateRowsRemoved: nil
                    ),
                    joinDiagnostics: nil,
                    durationMilliseconds: max(0, currentMillis() - nodeStart),
                    isCached: false
                )
                results[id] = result
                statuses[id] = .succeeded
                cache[id] = CacheEntry(
                    signature: signature,
                    result: result,
                    status: .succeeded,
                    ownsHandle: false
                )
                lastErrors.removeValue(forKey: id)
                continue
            }

            guard let operation = node.operation else {
                fail(
                    nodeID: id,
                    code: "operation.missing",
                    message: "Step has no operation configured.",
                    statuses: &statuses,
                    issues: &issues,
                    failureRoot: &failureRoot
                )
                continue
            }
            guard OperationValidation.kind(for: operation) == node.kind else {
                fail(
                    nodeID: id,
                    code: "operation.kindMismatch",
                    message: "Step kind '\(node.kind.rawValue)' does not match its operation.",
                    statuses: &statuses,
                    issues: &issues,
                    failureRoot: &failureRoot
                )
                continue
            }

            var tables: [ExecutionTable] = []
            var loadError: Error?
            for upstream in upstreamResults {
                do {
                    let (frame, schema, order, _) = try await dataEngine.dataset(handle: upstream.handle)
                    tables.append(try ExecutionTable.load(frame: frame, schema: schema, columnOrder: order))
                } catch {
                    loadError = error
                    break
                }
            }
            if let loadError {
                fail(
                    nodeID: id,
                    code: "input.unavailable",
                    message: "Could not read an upstream result: \(loadError.localizedDescription)",
                    statuses: &statuses,
                    issues: &issues,
                    failureRoot: &failureRoot
                )
                continue
            }

            do {
                let output = try OperationExecutor.execute(
                    operation: operation,
                    inputs: tables,
                    nodeID: id
                )
                let frame = output.table.makeFrame()
                let handle = await dataEngine.storeDataset(
                    frame: frame,
                    schema: output.table.schema,
                    columnOrder: output.table.columnOrder
                )
                try? await dataEngine.pin(handle: handle)

                let status = Self.status(for: output.diagnostics)
                let result = NodeExecutionResult(
                    nodeID: id,
                    handle: handle,
                    schema: output.table.schema,
                    columnOrder: output.table.columnOrder,
                    rowCount: output.table.rowCount,
                    columnCount: output.table.columnCount,
                    diagnostics: output.diagnostics,
                    summary: output.summary,
                    joinDiagnostics: output.joinDiagnostics,
                    joinKind: Self.joinKind(of: operation),
                    durationMilliseconds: max(0, currentMillis() - nodeStart),
                    isCached: false
                )
                results[id] = result
                statuses[id] = status
                cache[id] = CacheEntry(
                    signature: signature,
                    result: result,
                    status: status,
                    ownsHandle: true
                )
                lastErrors.removeValue(forKey: id)
            } catch let error as ExecutionError {
                fail(
                    nodeID: id,
                    code: Self.issueCode(for: error),
                    message: error.localizedDescription,
                    statuses: &statuses,
                    issues: &issues,
                    failureRoot: &failureRoot
                )
            } catch {
                fail(
                    nodeID: id,
                    code: "operation.failed",
                    message: error.localizedDescription,
                    statuses: &statuses,
                    issues: &issues,
                    failureRoot: &failureRoot
                )
            }
        }

        // Keep a mid-run cancellation AND ignore a Cancel that arrives after the
        // last node (that must not rewrite a fully completed run) — G1C-05.
        cancelled = cancelled || plan.contains { statuses[$0] == .cancelled }
        if cancelled {
            for id in plan where statuses[id] == nil {
                statuses[id] = .cancelled
            }
        }

        return ExecutionOutcome(
            results: results,
            issues: issues,
            statuses: statuses,
            cancelled: cancelled,
            durationMilliseconds: max(0, currentMillis() - startMillis)
        )
    }

    // MARK: - Single-operation execution (Preview changes)

    /// Execute one operation against one input handle without graph caching.
    /// Convenience overload for unary operations; delegates to the array form.
    public func executeOperation(
        _ operation: Domain.Operation,
        on inputHandle: ResultHandle,
        nodeID: NodeID
    ) async throws -> NodeExecutionResult {
        try await executeOperation(operation, on: [inputHandle], nodeID: nodeID)
    }

    /// Release a Preview-changes handle when its node is no longer selected, so
    /// a deselected inspector does not pin one dataset per previewed node
    /// (P3 gate G1C-08).
    public func releasePreview(nodeID: NodeID) async {
        guard let handle = adHocHandles.removeValue(forKey: nodeID) else { return }
        await dataEngine.unpin(handle: handle)
        await dataEngine.removeDataset(handle: handle)
    }

    /// Execute one operation against ordered input handles (left, right, ...)
    /// without graph caching. Used by the inspector so join/union previews are
    /// honest. The produced handle is pinned and replaced on the next preview
    /// for the same node.
    public func executeOperation(
        _ operation: Domain.Operation,
        on inputHandles: [ResultHandle],
        nodeID: NodeID
    ) async throws -> NodeExecutionResult {
        let startMillis = currentMillis()
        guard !inputHandles.isEmpty else {
            throw ExecutionError.missingInput(node: nodeID, required: 1, found: 0)
        }

        var tables: [ExecutionTable] = []
        tables.reserveCapacity(inputHandles.count)
        for handle in inputHandles {
            let (frame, schema, order, _) = try await dataEngine.dataset(handle: handle)
            tables.append(try ExecutionTable.load(frame: frame, schema: schema, columnOrder: order))
        }

        let output = try OperationExecutor.execute(
            operation: operation,
            inputs: tables,
            nodeID: nodeID
        )
        let frame = output.table.makeFrame()
        let handle = await dataEngine.storeDataset(
            frame: frame,
            schema: output.table.schema,
            columnOrder: output.table.columnOrder
        )
        try? await dataEngine.pin(handle: handle)

        if let previous = adHocHandles[nodeID],
           previous != handle,
           !inputHandles.contains(previous) {
            await dataEngine.unpin(handle: previous)
            await dataEngine.removeDataset(handle: previous)
        }
        adHocHandles[nodeID] = handle

        return NodeExecutionResult(
            nodeID: nodeID,
            handle: handle,
            schema: output.table.schema,
            columnOrder: output.table.columnOrder,
            rowCount: output.table.rowCount,
            columnCount: output.table.columnCount,
            diagnostics: output.diagnostics,
            summary: output.summary,
            joinDiagnostics: output.joinDiagnostics,
            joinKind: Self.joinKind(of: operation),
            durationMilliseconds: max(0, currentMillis() - startMillis),
            isCached: false
        )
    }

    // MARK: - Validation

    /// Validate the graph, input bindings and operation configurations without
    /// running. Input/handle availability is runtime and is re-checked by
    /// `execute`; this method never touches DataEngine.
    public func validate(graph: FlowGraph, bindings: [NodeID: ResultHandle]) -> [GraphIssue] {
        var issues: [GraphIssue] = []

        if GraphValidator.hasCycle(graph: graph) {
            Self.appendUnique(
                GraphIssue(
                    nodeID: nil,
                    severity: .error,
                    code: "graph.cycle",
                    message: "The graph contains a cycle; nothing can be executed."
                ),
                to: &issues
            )
        }

        // Dangling edges: report once per affected target.
        for edge in graph.edges {
            if graph.nodes[edge.source] == nil {
                Self.appendUnique(
                    GraphIssue(
                        nodeID: edge.target,
                        severity: .error,
                        code: "graph.missingNode",
                        message: "An edge references node \(edge.source.uuidString), which is not in the graph."
                    ),
                    to: &issues
                )
            }
            if graph.nodes[edge.target] == nil {
                Self.appendUnique(
                    GraphIssue(
                        nodeID: edge.target,
                        severity: .error,
                        code: "graph.missingNode",
                        message: "An edge references node \(edge.target.uuidString), which is not in the graph."
                    ),
                    to: &issues
                )
            }
        }

        let nodes = graph.nodes.values.sorted { $0.id.uuidString < $1.id.uuidString }
        for node in nodes {
            if node.kind == .input {
                if bindings[node.id] == nil {
                    Self.appendUnique(Self.unboundInputIssue(for: node), to: &issues)
                }
                continue
            }

            let found = orderedInputs(of: node.id, graph: graph).count
            let required = node.kind.requiredInputCount ?? 0
            if found < required {
                Self.appendUnique(Self.missingInputIssue(for: node, found: found), to: &issues)
            } else if node.kind != .union && found > required {
                Self.appendUnique(
                    GraphIssue(
                        nodeID: node.id,
                        severity: .error,
                        code: "inputs.excess",
                        message: Self.excessInputMessage(for: node, found: found)
                    ),
                    to: &issues
                )
            }

            if node.kind == .output { continue }

            guard let operation = node.operation else {
                Self.appendUnique(
                    GraphIssue(
                        nodeID: node.id,
                        severity: .error,
                        code: "operation.missing",
                        message: "Step '\(Self.displayName(node))' has no operation configured."
                    ),
                    to: &issues
                )
                continue
            }
            guard OperationValidation.kind(for: operation) == node.kind else {
                Self.appendUnique(
                    GraphIssue(
                        nodeID: node.id,
                        severity: .error,
                        code: "operation.kindMismatch",
                        message: "Step '\(Self.displayName(node))' has kind \(node.kind.rawValue) but its operation belongs to another kind."
                    ),
                    to: &issues
                )
                continue
            }
            if let message = OperationValidation.configurationError(operation) {
                Self.appendUnique(
                    GraphIssue(
                        nodeID: node.id,
                        severity: .error,
                        code: "operation.invalidConfiguration",
                        message: "Step '\(Self.displayName(node))': \(message)"
                    ),
                    to: &issues
                )
            }
        }

        return issues.sorted { lhs, rhs in
            let leftNode = lhs.nodeID?.uuidString ?? ""
            let rightNode = rhs.nodeID?.uuidString ?? ""
            if leftNode != rightNode { return leftNode < rightNode }
            if lhs.code != rhs.code { return lhs.code < rhs.code }
            return lhs.message < rhs.message
        }
    }

    // MARK: - Cache lifecycle

    /// Drop cached results for these nodes. The caller includes downstream
    /// nodes (see FlowGraph.dirtySet). Owned handles are unpinned + removed;
    /// borrowed input/output handles are never touched.
    public func invalidate(nodes: Set<NodeID>) async {
        for id in nodes.sorted(by: { $0.uuidString < $1.uuidString }) {
            if let entry = cache.removeValue(forKey: id) {
                await release(entry)
            }
            if let handle = adHocHandles.removeValue(forKey: id) {
                await dataEngine.unpin(handle: handle)
                await dataEngine.removeDataset(handle: handle)
            }
            lastErrors.removeValue(forKey: id)
        }
    }

    public func invalidateAll() async {
        for id in cache.keys.sorted(by: { $0.uuidString < $1.uuidString }) {
            if let entry = cache.removeValue(forKey: id) {
                await release(entry)
            }
        }
        for id in adHocHandles.keys.sorted(by: { $0.uuidString < $1.uuidString }) {
            if let handle = adHocHandles.removeValue(forKey: id) {
                await dataEngine.unpin(handle: handle)
                await dataEngine.removeDataset(handle: handle)
            }
        }
        adHocHandles.removeAll()
        lastErrors.removeAll()
    }

    /// Cooperative cancel flag for the current run. May be set before a run
    /// starts (which yields an all-cancelled outcome) or while execute awaits.
    public func cancel() async {
        cancelRequested = true
    }

    /// Test-only deterministic cancellation hook. Not used by the app.
    public func setBeforeNodeHookForTesting(_ hook: (@Sendable (NodeID) async -> Bool)?) {
        beforeNodeHook = hook
    }

    private static func joinKind(of operation: Domain.Operation) -> JoinKind? {
        if case .join(let kind, _) = operation { return kind }
        return nil
    }

    /// Full typed output of a completed result, used by the guided-challenge
    /// validator (TASK-P5-006). Throws when the handle no longer exists so the
    /// UI can show a check error instead of inventing a pass/fail.
    public func snapshot(for result: NodeExecutionResult) async throws -> ResultSnapshot {
        let (frame, schema, order, _) = try await dataEngine.dataset(handle: result.handle)
        let table = try ExecutionTable.load(frame: frame, schema: schema, columnOrder: order)
        let rows: [[ResultCell]] = (0..<table.rowCount).map { row in
            table.columns.map { column in
                guard let value = column.values[row] else { return .null }
                switch value {
                case .string(let text): return .string(text)
                case .integer(let number): return .integer(number)
                case .decimal(let number): return .decimal(number)
                case .boolean(let flag): return .boolean(flag)
                case .date(let date): return .date(date)
                }
            }
        }
        return ResultSnapshot(columns: table.schema, rows: rows)
    }

    public func cachedResult(for nodeID: NodeID) -> NodeExecutionResult? {
        cache[nodeID]?.result
    }

    /// Latest error for a node that failed in the last `execute` run.
    public func lastError(for nodeID: NodeID) -> String? {
        lastErrors[nodeID]
    }

    // MARK: - Signatures / ordering

    private func computeSignatures(
        graph: FlowGraph,
        bindings: [NodeID: ResultHandle],
        plan: [NodeID]
    ) -> [NodeID: String] {
        var signatures: [NodeID: String] = [:]
        for id in plan {
            guard let node = graph.node(id) else { continue }
            let upstream = orderedInputs(of: id, graph: graph)
                .map { signatures[$0] ?? "missing:\($0.uuidString)" }
                .joined(separator: ",")

            switch node.kind {
            case .input:
                let binding = bindings[id]?.id.uuidString ?? "unbound"
                signatures[id] = "input|\(id.uuidString)|\(node.isEnabled)|\(binding)"
            default:
                let operation = operationSignature(node.operation)
                signatures[id] = "op|\(id.uuidString)|\(node.kind.rawValue)|\(node.isEnabled)|\(operation)|\(upstream)"
            }
        }
        return signatures
    }

    private func operationSignature(_ operation: Domain.Operation?) -> String {
        guard let operation else { return "nil" }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(operation),
              let text = String(data: data, encoding: .utf8)
        else {
            // JSONEncoder on a Codable enum is deterministic; this fallback is
            // only defensive and never uses hashValue.
            return String(describing: operation)
        }
        return text
    }

    /// Input edges ordered by target port (`in-0` = first/left), then by their
    /// order in the graph. Union provenance and join left/right depend on this.
    private func orderedInputs(of nodeID: NodeID, graph: FlowGraph) -> [NodeID] {
        let indexed = graph.edges.enumerated().filter { $0.element.target == nodeID }
        let sorted = indexed.sorted { lhs, rhs in
            let leftPort = GraphValidator.parseInputPortIndex(lhs.element.targetPortID) ?? Int.max
            let rightPort = GraphValidator.parseInputPortIndex(rhs.element.targetPortID) ?? Int.max
            if leftPort != rightPort { return leftPort < rightPort }
            return lhs.offset < rhs.offset
        }
        return sorted.map(\.element.source)
    }

    private func topologicalPlan(graph: FlowGraph, targets: [NodeID]) -> [NodeID]? {
        var visiting = Set<NodeID>()
        var visited = Set<NodeID>()
        var order: [NodeID] = []

        func visit(_ id: NodeID) -> Bool {
            guard graph.node(id) != nil else { return true }
            if visited.contains(id) { return true }
            guard visiting.insert(id).inserted else { return false }
            for input in orderedInputs(of: id, graph: graph) where graph.node(input) != nil {
                if !visit(input) { return false }
            }
            visiting.remove(id)
            visited.insert(id)
            order.append(id)
            return true
        }

        for target in targets.sorted(by: { $0.uuidString < $1.uuidString }) {
            if !visit(target) { return nil }
        }
        return order
    }

    // MARK: - Cache helpers

    private func release(_ entry: CacheEntry) async {
        guard entry.ownsHandle else { return }
        await dataEngine.unpin(handle: entry.result.handle)
        await dataEngine.removeDataset(handle: entry.result.handle)
    }

    // MARK: - Status / issue helpers

    private func markStale(
        nodeID: NodeID,
        blockedBy: NodeID,
        failureRoot: [NodeID: NodeID],
        statuses: inout [NodeID: NodeExecutionStatus],
        issues: inout [GraphIssue]
    ) {
        statuses[nodeID] = .stale
        if let root = failureRoot[blockedBy] {
            Self.appendUnique(
                GraphIssue(
                    nodeID: nodeID,
                    severity: .error,
                    code: "upstream.failed",
                    message: "Skipped because upstream node \(root.uuidString) failed. Fix that step and run again."
                ),
                to: &issues
            )
        } else {
            Self.appendUnique(
                GraphIssue(
                    nodeID: nodeID,
                    severity: .warning,
                    code: "upstream.unavailable",
                    message: "Skipped because an upstream step did not produce a result. Finish configuring it and run again."
                ),
                to: &issues
            )
        }
    }

    private func fail(
        nodeID: NodeID,
        code: String,
        message: String,
        statuses: inout [NodeID: NodeExecutionStatus],
        issues: inout [GraphIssue],
        failureRoot: inout [NodeID: NodeID]
    ) {
        statuses[nodeID] = .failed
        self.lastErrors[nodeID] = message
        failureRoot[nodeID] = nodeID
        Self.appendUnique(
            GraphIssue(nodeID: nodeID, severity: .error, code: code, message: message),
            to: &issues
        )
    }

    private static func status(for diagnostics: [ExecutionDiagnostic]) -> NodeExecutionStatus {
        let hasWarning = diagnostics.contains { $0.severity == .warning || $0.severity == .error }
        return hasWarning ? .succeededWithWarnings : .succeeded
    }

    private static func diagnostic(
        nodeID: NodeID,
        severity: ExecutionDiagnostic.Severity,
        code: String,
        message: String,
        column: String?
    ) -> ExecutionDiagnostic {
        let scoped = ExecutionDiagnostic.defaultIdentifier(code: code, column: column)
        return ExecutionDiagnostic(
            id: "\(nodeID.uuidString)/\(scoped)",
            severity: severity,
            code: code,
            message: message,
            column: column
        )
    }

    private static func issueCode(for error: ExecutionError) -> String {
        switch error {
        case .columnNotFound: return "operation.columnNotFound"
        case .invalidConfiguration: return "operation.invalidConfiguration"
        case .invalidComparison: return "filter.invalidComparison"
        case .conversionRejected: return "typeConversion.rejected"
        case .aggregateOverflow: return "aggregate.overflow"
        case .incompatibleJoinKey: return "join.incompatibleKey"
        case .incompatibleUnionType: return "union.incompatibleType"
        case .missingInput: return "inputs.missing"
        case .cycleDetected: return "graph.cycle"
        case .upstreamFailed: return "upstream.failed"
        case .cancelled: return "execution.cancelled"
        }
    }

    private static func appendUnique(_ issue: GraphIssue, to issues: inout [GraphIssue]) {
        if !issues.contains(where: { $0.id == issue.id }) {
            issues.append(issue)
        }
    }

    private static func displayName(_ node: FlowNode) -> String {
        node.title.isEmpty ? node.id.uuidString : node.title
    }

    private static func unboundInputIssue(for node: FlowNode) -> GraphIssue {
        GraphIssue(
            nodeID: node.id,
            severity: .error,
            code: "input.unbound",
            message: "Input step '\(displayName(node))' is not bound to a data source. Add or re-import its source before running."
        )
    }

    private static func missingInputIssue(for node: FlowNode, found: Int) -> GraphIssue {
        let required = node.kind.requiredInputCount ?? 0
        return GraphIssue(
            nodeID: node.id,
            severity: .warning,
            code: "inputs.missing",
            message: "Step '\(displayName(node))' requires \(required) input(s) but has \(found). Connect an input to run this step."
        )
    }

    private static func excessInputMessage(for node: FlowNode, found: Int) -> String {
        let required = node.kind.requiredInputCount ?? 0
        return "Step '\(displayName(node))' accepts \(required) input(s) but has \(found). Remove the extra connection(s)."
    }

    // MARK: - Clock

    private func currentMillis() -> Int {
        Int(DispatchTime.now().uptimeNanoseconds / 1_000_000)
    }
}
