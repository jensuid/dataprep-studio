// DataPrep Studio — Workspace (P3) view model.
//
// Owns the flow graph (Domain, persistent shape), runtime bindings/statuses and
// the staged inspector draft. No DataFrame ever reaches this type: execution
// results are value types behind `ResultHandle` (spec §5.3). Every engine call
// goes through an async task; views never call the engine from `body`.

import Foundation
import SwiftUI
import Domain
import DataEngine
import Execution
import ExploreUI

// MARK: - Value types

public struct WorkspaceSource: Identifiable, Equatable {
    public let handle: ResultHandle
    public var nodeID: NodeID
    public var name: String
    public var schema: [ColumnSpec]
    public var rowCount: Int
    public var columnCount: Int
    public var isPartial: Bool
    public var sourceURL: URL?
    public var config: CSVImportConfig?
    public var report: ImportReport?

    public var id: UUID { handle.id }

    public init(
        handle: ResultHandle,
        nodeID: NodeID,
        name: String,
        schema: [ColumnSpec],
        rowCount: Int,
        columnCount: Int,
        isPartial: Bool = false,
        sourceURL: URL? = nil,
        config: CSVImportConfig? = nil,
        report: ImportReport? = nil
    ) {
        self.handle = handle
        self.nodeID = nodeID
        self.name = name
        self.schema = schema
        self.rowCount = rowCount
        self.columnCount = columnCount
        self.isPartial = isPartial
        self.sourceURL = sourceURL
        self.config = config
        self.report = report
    }
}

public enum RunPhase: Equatable {
    case idle
    case running
    case cancelled
}

public struct RunSummary: Equatable {
    public let completed: Int
    public let total: Int
    public let durationMilliseconds: Int
    public let cancelled: Bool

    public init(completed: Int, total: Int, durationMilliseconds: Int, cancelled: Bool) {
        self.completed = completed
        self.total = total
        self.durationMilliseconds = durationMilliseconds
        self.cancelled = cancelled
    }
}

public struct PreviewOutcome {
    public let nodeID: NodeID
    public let result: NodeExecutionResult
    public let page: PreviewPage?
    public let isDraft: Bool

    public init(nodeID: NodeID, result: NodeExecutionResult, page: PreviewPage?, isDraft: Bool) {
        self.nodeID = nodeID
        self.result = result
        self.page = page
        self.isDraft = isDraft
    }
}

public enum InspectorTab: String, CaseIterable, Identifiable {
    case config = "Config"
    case preview = "Preview"
    case diagnostics = "Diagnostics"

    public var id: String { rawValue }
}

// MARK: - Model

@MainActor
public final class WorkspaceModel: ObservableObject {

    // Engine
    public let dataEngine: DataEngine
    public let execution: ExecutionEngine

    // Graph (Domain; positions/operations are the persistent shape)
    @Published public private(set) var graph = FlowGraph()
    @Published public private(set) var bindings: [NodeID: ResultHandle] = [:]
    @Published public private(set) var sources: [WorkspaceSource] = []

    // Runtime
    @Published public private(set) var statuses: [NodeID: NodeExecutionStatus] = [:]
    @Published public private(set) var results: [NodeID: NodeExecutionResult] = [:]
    @Published public private(set) var issues: [GraphIssue] = []
    @Published public private(set) var stale: Set<NodeID> = []
    @Published public private(set) var runPhase: RunPhase = .idle
    @Published public private(set) var lastRunSummary: RunSummary?
    @Published public private(set) var isCancelling = false

    // Selection / inspector
    @Published public private(set) var selection: NodeID?
    @Published public var inspectorTab: InspectorTab = .config
    @Published public var draft: OperationDraft = OperationDraft(kind: .filter)
    @Published public private(set) var draftNodeID: NodeID?
    @Published public private(set) var draftIsDirty = false
    @Published public private(set) var previewOutcome: PreviewOutcome?
    @Published public private(set) var isPreviewing = false
    @Published public private(set) var previewError: String?
    @Published public private(set) var nodePreview: PreviewOutcome?
    @Published public private(set) var isLoadingNodePreview = false

    // Canvas interaction
    @Published public var connectingFrom: NodeID? {
        didSet { if connectingFrom != nil { statusMessage = nil } }
    }
    @Published public var zoom: Double = 1.0
    @Published public var panOffset: CGSize = .zero
    @Published public private(set) var fitRequest = 0

    // Shell
    @Published public var sidebarCollapsed = false
    @Published public var inspectorCollapsed = false
    @Published public var appearanceOverride: ColorScheme?
    @Published public var statusMessage: StatusMessage?

    // Internal
    private var savedDraft: OperationDraft = OperationDraft(kind: .filter)
    private var runTask: Task<Void, Never>?
    private var previewTask: Task<Void, Never>?
    private var nodePreviewToken = 0
    private var lastSpawnedPosition = PointCodable(x: 32, y: 48)

    public static let nodeWidth: Double = 168
    public static let nodeHeight: Double = 72
    public static let autoLayoutGapX: Double = 210
    public static let autoLayoutGapY: Double = 110
    public static let canvasPadding: Double = 32

    public init(
        dataEngine: DataEngine = DataEngine(),
        execution: ExecutionEngine? = nil
    ) {
        self.dataEngine = dataEngine
        self.execution = execution ?? ExecutionEngine(dataEngine: dataEngine)
    }

    // MARK: - Derived state

    public var hasNodes: Bool { !graph.nodes.isEmpty }
    public var hasData: Bool { !sources.isEmpty }

    public var selectedNode: FlowNode? {
        guard let selection else { return nil }
        return graph.node(selection)
    }

    public var selectedSource: WorkspaceSource? {
        guard let selection else { return nil }
        return sources.first { $0.nodeID == selection }
    }

    /// Ordered inputs for a node, honouring `in-0`, `in-1`, ... port IDs.
    public func orderedInputs(of nodeID: NodeID) -> [NodeID] {
        graph.edges
            .filter { $0.target == nodeID }
            .sorted { (GraphValidator.parseInputPortIndex($0.targetPortID) ?? 0)
                < (GraphValidator.parseInputPortIndex($1.targetPortID) ?? 0) }
            .map(\.source)
    }

    /// Left input schema for the selected node (nil when unconnected).
    public var draftLeftSchema: [ColumnSpec] {
        guard let draftNodeID else { return [] }
        return schemaForInput(draftNodeID, index: 0) ?? []
    }

    public var draftRightSchema: [ColumnSpec]? {
        guard let draftNodeID else { return nil }
        return schemaForInput(draftNodeID, index: 1)
    }

    private func schemaForInput(_ nodeID: NodeID, index: Int) -> [ColumnSpec]? {
        let inputs = orderedInputs(of: nodeID)
        guard inputs.indices.contains(index) else { return nil }
        let upstream = inputs[index]
        if let result = results[upstream] { return result.schema }
        let derived = expectedSchema(for: upstream)
        return derived.isEmpty ? nil : derived
    }

    /// Schema a node will produce once run, derived from the graph + operations
    /// without executing anything. Used for validation and summaries while
    /// upstream steps are still stale (and for join, whose left schema must be
    /// known before the first run).
    public func expectedSchema(for nodeID: NodeID) -> [ColumnSpec] {
        expectedSchema(nodeID, visiting: [])
    }

    private func expectedSchema(_ nodeID: NodeID, visiting: Set<NodeID>) -> [ColumnSpec] {
        guard !visiting.contains(nodeID), let node = graph.node(nodeID) else { return [] }
        let nested = visiting.union([nodeID])
        let inputs = orderedInputs(of: nodeID)
        switch node.kind {
        case .input:
            guard let binding = bindings[nodeID] else { return [] }
            return sources.first { $0.handle == binding }?.schema ?? []
        case .output:
            guard let first = inputs.first else { return [] }
            return expectedSchema(first, visiting: nested)
        default:
            guard let first = inputs.first else { return [] }
            let left = expectedSchema(first, visiting: nested)
            guard let operation = node.operation else { return left }
            switch operation {
            case .filter, .stringCleanup, .nullHandling, .dedupe:
                return left
            case .selectColumns(let columns):
                return columns.compactMap { name in left.first { $0.name == name } }
            case .typeConversion(let column, let target, _, _):
                return left.map { spec in
                    spec.name == column
                        ? ColumnSpec(name: spec.name, type: target, originalName: spec.originalName, nullable: spec.nullable)
                        : spec
                }
            case .splitColumn(let column, _, let names):
                var result: [ColumnSpec] = []
                for spec in left {
                    if spec.name == column {
                        result.append(contentsOf: names.map {
                            ColumnSpec(name: $0, type: .string, originalName: $0, nullable: true)
                        })
                    } else {
                        result.append(spec)
                    }
                }
                return result
            case .join(_, let keys):
                guard inputs.count > 1 else { return left }
                let right = expectedSchema(inputs[1], visiting: nested)
                let rightKeyNames = Set(keys.map(\.rightColumn))
                let leftNames = Set(left.map(\.name))
                var result = left
                for spec in right {
                    if rightKeyNames.contains(spec.name) && leftNames.contains(spec.name) { continue }
                    var name = spec.name
                    if leftNames.contains(name) || result.contains(where: { $0.name == name }) {
                        name += "_right"
                    }
                    var index = 2
                    while result.contains(where: { $0.name == name }) {
                        name = "\(spec.name)_right\(index)"
                        index += 1
                    }
                    result.append(ColumnSpec(name: name, type: spec.type,
                                             originalName: spec.originalName, nullable: true))
                }
                return result
            case .union:
                var result = left
                if !result.contains(where: { $0.name == "_source" }) {
                    result.append(ColumnSpec(name: "_source", type: .string, originalName: "_source", nullable: false))
                }
                return result
            }
        }
    }

    /// Schema of the selected node's own result (when it has run).
    public var selectedResult: NodeExecutionResult? {
        guard let selection else { return nil }
        return results[selection]
    }

    public var selectedNodeDiagnostics: [ExecutionDiagnostic] {
        selectedResult?.diagnostics ?? []
    }

    public var selectedNodeIssues: [GraphIssue] {
        guard let selection else { return [] }
        return issues.filter { $0.nodeID == selection }
    }

    public var draftValidationErrors: [String] {
        guard let draftNodeID, let node = graph.node(draftNodeID) else { return [] }
        if node.kind == .input || node.kind == .output { return [] }
        var errors = draft.validate(schema: draftLeftSchema, rightSchema: draftRightSchema)
        if node.kind == .join && draftRightSchema == nil {
            errors.append("Connect a second input.")
        }
        if node.kind == .union && draftRightSchema == nil {
            errors.append("Connect a second input.")
        }
        return errors
    }

    public var draftOperation: Domain.Operation? {
        draft.buildOperation(schema: draftLeftSchema, rightSchema: draftRightSchema)
    }

    public var canPreview: Bool {
        guard runPhase != .running else { return false }
        guard let node = selectedNode else { return false }
        guard node.kind != .input, node.kind != .output else { return false }
        return draftValidationErrors.isEmpty && !isPreviewing
    }

    public var canApply: Bool {
        guard runPhase != .running else { return false }
        guard let node = selectedNode else { return false }
        guard node.kind != .input else { return false }
        if node.kind == .output { return false }
        return draftValidationErrors.isEmpty && draftIsDirty
    }

    /// Mutating the graph while a run is in flight would apply the snapshot's
    /// outcome over a different graph (gate G1C-02). All edit entry points call
    /// this guard; position/title changes stay allowed because they are not data.
    private func guardNotRunning() -> Bool {
        guard runPhase != .running else {
            statusMessage = StatusMessage(
                kind: .warning,
                title: "A run is in progress.",
                detail: "Wait for it to finish or press Cancel before editing the flow."
            )
            return false
        }
        return true
    }

    public var staleCount: Int { stale.count }

    public var runningDescription: String? {
        guard runPhase == .running else { return nil }
        let relevant = statuses.filter { $0.value != .idle && $0.value != .disabled }
        let running = relevant.filter { $0.value == .running }.count
        let done = relevant.filter {
            [.succeeded, .succeededWithWarnings, .failed, .cancelled].contains($0.value)
        }.count
        guard !relevant.isEmpty else { return "Running…" }
        if running > 0 { return "Running \(done + running) of \(relevant.count)" }
        return "Running \(done) of \(relevant.count)"
    }

    // MARK: - Import / sources

    /// Adds an imported dataset as an input node and pins it (DEC-BRIEF-9).
    @discardableResult
    public func addInput(
        result: ImportResult,
        name: String,
        url: URL? = nil
    ) async -> NodeID? {
        guard guardNotRunning() else { return nil }
        try? await dataEngine.pin(handle: result.handle)
        let nodeID = NodeID()
        let position = nextInputPosition()
        let node = FlowNode(
            id: nodeID,
            title: name,
            kind: .input,
            position: position
        )
        graph.addNode(node)
        bindings[nodeID] = result.handle
        sources.append(WorkspaceSource(
            handle: result.handle,
            nodeID: nodeID,
            name: name,
            schema: result.schema,
            rowCount: result.rowCount,
            columnCount: result.columnCount,
            isPartial: result.report.isPartial,
            sourceURL: url,
            config: result.settings,
            report: result.report
        ))
        statuses[nodeID] = result.report.issues.isEmpty ? .succeeded : .succeededWithWarnings
        selectNode(nodeID)
        await refreshIssues()
        return nodeID
    }

    public func selectSource(_ source: WorkspaceSource) {
        selectNode(source.nodeID)
    }

    private func nextInputPosition() -> PointCodable {
        let base = PointCodable(
            x: Self.canvasPadding,
            y: Self.canvasPadding + Double(sources.count) * Self.autoLayoutGapY
        )
        return base
    }

    // MARK: - Graph editing

    /// Adds a step after the selected node (or the last terminal node) and
    /// connects it. Returns nil when there is no anchor.
    @discardableResult
    public func addStep(kind: NodeKind) -> NodeID? {
        guard guardNotRunning() else { return nil }
        guard let anchor = selectedNode ?? terminalNode else { return nil }
        let position = positionForNewStep(after: anchor)
        let nodeID = NodeID()
        var node = FlowNode(
            id: nodeID,
            title: NodeStyles.style(for: kind).label,
            kind: kind,
            position: position
        )
        let upstreamSchema = schemaForInput(anchor.id, index: 0)
            ?? results[anchor.id]?.schema
            ?? bindings[anchor.id].flatMap { handle in sources.first { $0.handle == handle }?.schema }
            ?? []
        var draft = OperationDraft.make(for: node, schema: upstreamSchema)
        if kind == .join || kind == .union {
            draft.matchByNameExact = true
        }
        node.operation = draft.buildOperation(schema: upstreamSchema, rightSchema: nil)
        graph.addNode(node)

        if anchor.kind != .output {
            let result = graph.connect(source: anchor.id, target: nodeID)
            if case .failure(let error) = result {
                graph.removeNode(nodeID)
                showConnectionError(error)
                return nil
            }
        }
        statuses[nodeID] = .idle
        selectNode(nodeID)
        inspectorTab = .config
        Task { await refreshIssues() }
        return nodeID
    }

    private var terminalNode: FlowNode? {
        graph.nodes.values
            .filter { graph.outputs(of: $0.id).isEmpty }
            .sorted { $0.position.y == $1.position.y ? $0.position.x < $1.position.x : $0.position.y < $1.position.y }
            .last
    }

    private func positionForNewStep(after anchor: FlowNode) -> PointCodable {
        var x = anchor.position.x + Self.autoLayoutGapX
        var y = anchor.position.y
        var guardCount = 0
        while graph.nodes.values.contains(where: { node in
            abs(node.position.x - x) < Self.nodeWidth + 8 && abs(node.position.y - y) < Self.nodeHeight + 8
        }), guardCount < 40 {
            y += Self.autoLayoutGapY
            guardCount += 1
        }
        if guardCount == 40 {
            x += Self.autoLayoutGapX
            y = anchor.position.y
        }
        lastSpawnedPosition = PointCodable(x: x, y: y)
        return lastSpawnedPosition
    }

    @discardableResult
    public func connect(source: NodeID, target: NodeID) -> Bool {
        guard guardNotRunning() else { return false }
        guard source != target else {
            statusMessage = StatusMessage(kind: .error, title: "Cannot connect a step to itself.")
            return false
        }
        guard graph.nodes[source] != nil, graph.nodes[target] != nil else { return false }
        let result = graph.connect(source: source, target: target)
        switch result {
        case .success:
            markStale(nodes: graph.downstream(from: target).union([target]), change: nil)
            connectingFrom = nil
            statusMessage = nil
            Task { await refreshIssues() }
            return true
        case .failure(let error):
            showConnectionError(error)
            return false
        }
    }

    public func beginConnection(from nodeID: NodeID) {
        connectingFrom = nodeID
    }

    public func cancelConnection() {
        connectingFrom = nil
    }

    public func disconnect(source: NodeID, target: NodeID) {
        guard guardNotRunning() else { return }
        graph.disconnect(source: source, target: target)
        let affected = graph.downstream(from: target).union([target])
        markStale(nodes: affected, change: nil)
        Task { await refreshIssues() }
    }

    public func moveNode(_ nodeID: NodeID, to position: PointCodable) {
        guard var node = graph.node(nodeID) else { return }
        node.position = position
        graph.updateNode(node)
        // Display-only: MUST NOT invalidate results (GraphChange.positionChanged).
    }

    public func renameNode(_ nodeID: NodeID, to title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, var node = graph.node(nodeID) else { return }
        node.title = trimmed
        graph.updateNode(node)
        if let index = sources.firstIndex(where: { $0.nodeID == nodeID }) {
            sources[index].name = trimmed
        }
        objectWillChange.send()
    }

    @discardableResult
    public func duplicateNode(_ nodeID: NodeID) -> NodeID? {
        guard guardNotRunning() else { return nil }
        guard let original = graph.node(nodeID), original.kind != .input else { return nil }
        var copy = original
        copy = FlowNode(
            id: NodeID(),
            title: original.title + " copy",
            kind: original.kind,
            position: PointCodable(x: original.position.x + 24, y: original.position.y + 24),
            operation: original.operation,
            isEnabled: original.isEnabled
        )
        graph.addNode(copy)
        for edge in graph.edges where edge.target == nodeID {
            _ = graph.connect(source: edge.source, target: copy.id)
        }
        statuses[copy.id] = .idle
        selectNode(copy.id)
        Task { await refreshIssues() }
        return copy.id
    }

    public func deleteNode(_ nodeID: NodeID) {
        guard guardNotRunning() else { return }
        guard graph.node(nodeID) != nil else { return }
        let downstream = graph.downstream(from: nodeID)
        graph.removeNode(nodeID)
        statuses.removeValue(forKey: nodeID)
        results.removeValue(forKey: nodeID)
        stale.remove(nodeID)
        stale.formUnion(downstream)
        for id in downstream where statuses[id] != nil { statuses[id] = .stale }
        if let binding = bindings.removeValue(forKey: nodeID) {
            if let source = sources.first(where: { $0.nodeID == nodeID }) {
                sources.removeAll { $0.nodeID == nodeID }
                Task {
                    await dataEngine.unpin(handle: binding)
                    if source.sourceURL == nil { await dataEngine.removeDataset(handle: binding) }
                }
            }
        }
        let executionEngine = execution
        Task { await executionEngine.invalidate(nodes: [nodeID]) }
        if selection == nodeID { selectNode(nil) }
        if connectingFrom == nodeID { connectingFrom = nil }
        Task { await refreshIssues() }
    }

    public func toggleEnabled(_ nodeID: NodeID) {
        guard guardNotRunning() else { return }
        guard var node = graph.node(nodeID) else { return }
        node.isEnabled.toggle()
        graph.updateNode(node)
        let affected = graph.downstream(from: nodeID).union([nodeID])
        markStale(nodes: affected, change: nil)
        if !node.isEnabled {
            statuses[nodeID] = .disabled
        }
        Task { await refreshIssues() }
    }

    /// Keyboard arrow navigation over the Flow Outline (W4/A9). Returns true
    /// when the selection moved.
    @discardableResult
    public func moveSelection(up: Bool) -> Bool {
        let nodes = outlineNodes
        guard !nodes.isEmpty else { return false }
        guard let current = selection,
              let index = nodes.firstIndex(where: { $0.id == current }) else {
            selectNode(nodes.first?.id)
            return true
        }
        let next = up ? index - 1 : index + 1
        guard nodes.indices.contains(next) else { return false }
        selectNode(nodes[next].id)
        return true
    }

    public func selectNode(_ nodeID: NodeID?) {
        let previousDraftNode = draftNodeID
        if let previousDraftNode, previousDraftNode != nodeID {
            let executionEngine = execution
            Task { await executionEngine.releasePreview(nodeID: previousDraftNode) }
        }
        selection = nodeID
        connectingFrom = nil
        previewOutcome = nil
        nodePreview = nil
        previewError = nil
        guard let nodeID, let node = graph.node(nodeID) else {
            draftNodeID = nil
            draftIsDirty = false
            return
        }
        draftNodeID = nodeID
        if node.kind == .input || node.kind == .output {
            draft = OperationDraft(kind: node.kind)
        } else {
            draft = OperationDraft.make(for: node, schema: schemaForInput(nodeID, index: 0) ?? [])
            if node.kind == .join, let second = orderedInputs(of: nodeID).dropFirst().first {
                draft.rightInputID = second
            }
        }
        savedDraft = draft
        draftIsDirty = false
        if inspectorTab == .preview || inspectorTab == .diagnostics {
            Task { await loadNodePreview(nodeID) }
        }
    }

    public func updateDraft(_ mutate: (inout OperationDraft) -> Void) {
        var copy = draft
        mutate(&copy)
        draft = copy
        draftIsDirty = (copy != savedDraft)
        previewError = nil
    }

    public func revertDraft() {
        draft = savedDraft
        draftIsDirty = false
        previewOutcome = nil
        previewError = nil
    }

    // MARK: - Apply / preview

    public func applyDraft(runAfter: Bool = false) {
        guard guardNotRunning() else { return }
        guard let nodeID = draftNodeID, var node = graph.node(nodeID) else { return }
        guard let operation = draftOperation else {
            statusMessage = StatusMessage(
                kind: .error,
                title: "This step is incomplete.",
                detail: draftValidationErrors.first
            )
            return
        }
        guard draftValidationErrors.isEmpty else {
            statusMessage = StatusMessage(
                kind: .error,
                title: "Fix the validation errors before applying.",
                detail: draftValidationErrors.first
            )
            return
        }
        node.operation = operation
        graph.updateNode(node)
        savedDraft = draft
        draftIsDirty = false
        markStale(nodes: graph.downstream(from: nodeID).union([nodeID]),
                  change: .configurationChanged(nodeID))
        statusMessage = StatusMessage(
            kind: .info,
            title: "Applied to \(node.title).",
            detail: "The step and its downstream nodes are stale. Run to update results."
        )
        Task { await refreshIssues() }
        if runAfter { run() }
    }

    public func previewChanges() {
        guard guardNotRunning() else { return }
        guard let nodeID = draftNodeID, let node = graph.node(nodeID) else { return }
        guard let operation = draftOperation, draftValidationErrors.isEmpty else {
            previewError = draftValidationErrors.first ?? "This step is incomplete."
            return
        }
        let inputIDs = orderedInputs(of: nodeID)
        guard !inputIDs.isEmpty else {
            previewError = "Connect an input first."
            return
        }
        var handles: [ResultHandle] = []
        for inputID in inputIDs {
            if let result = results[inputID] {
                handles.append(result.handle)
            } else if let binding = bindings[inputID] {
                handles.append(binding)
            } else {
                previewError = "Run the upstream step first."
                return
            }
        }
        guard node.kind != .input, node.kind != .output else { return }
        previewTask?.cancel()
        isPreviewing = true
        previewError = nil
        previewOutcome = nil
        let executionEngine = execution
        previewTask = Task { [weak self] in
            do {
                let result = try await executionEngine.executeOperation(operation, on: handles, nodeID: nodeID)
                let page = try? await self?.dataEngine.preview(handle: result.handle, offset: 0, limit: 8)
                await MainActor.run {
                    guard let self else { return }
                    self.isPreviewing = false
                    if self.draftNodeID != nodeID {
                        // The selection moved while the preview was running: do
                        // not leak its ad-hoc handle (G1C-08 race).
                        Task { await executionEngine.releasePreview(nodeID: nodeID) }
                        return
                    }
                    self.previewOutcome = PreviewOutcome(nodeID: nodeID, result: result, page: page, isDraft: true)
                    self.inspectorTab = .preview
                }
            } catch {
                await MainActor.run {
                    guard let self else { return }
                    self.isPreviewing = false
                    self.previewError = error.localizedDescription
                }
            }
        }
    }

    public func showSavedResult() {
        inspectorTab = .preview
        guard let selection else { return }
        Task { await loadNodePreview(selection) }
    }

    public func loadNodePreview(_ nodeID: NodeID) async {
        nodePreviewToken += 1
        let token = nodePreviewToken
        guard let result = results[nodeID] else {
            nodePreview = nil
            return
        }
        isLoadingNodePreview = true
        defer { if token == nodePreviewToken { isLoadingNodePreview = false } }
        let page = try? await dataEngine.preview(handle: result.handle, offset: 0, limit: 100)
        guard token == nodePreviewToken else { return }
        nodePreview = PreviewOutcome(nodeID: nodeID, result: result, page: page, isDraft: false)
    }

    // MARK: - Run / cancel

    public func run(targets: Set<NodeID>? = nil) {
        guard runPhase != .running else { return }
        guard graph.nodes.values.contains(where: { $0.kind != .input }) else { return }
        let targetNodes: Set<NodeID>?
        if let targets {
            targetNodes = targets
        } else if stale.isEmpty {
            targetNodes = nil
        } else {
            // Spec §5.5 / design D9: Run recomputes stale steps AND downstream.
            var expanded = stale
            for id in stale { expanded.formUnion(graph.downstream(from: id)) }
            targetNodes = expanded
        }
        let affected = affectedNodes(for: targetNodes)
        for id in affected where statuses[id] != .disabled {
            statuses[id] = .queued
        }
        runPhase = .running
        isCancelling = false
        lastRunSummary = nil
        statusMessage = nil
        let graphSnapshot = graph
        let bindingsSnapshot = bindings
        let executionEngine = execution
        runTask = Task { [weak self] in
            let outcome = await executionEngine.execute(
                graph: graphSnapshot,
                bindings: bindingsSnapshot,
                targets: targetNodes,
                progress: { nodeID, status in
                    Task { @MainActor in
                        self?.statuses[nodeID] = status
                    }
                }
            )
            await MainActor.run {
                guard let self else { return }
                self.applyOutcome(outcome)
            }
        }
    }

    public func runFrom(_ nodeID: NodeID) {
        run(targets: [nodeID])
    }

    public func cancelRun() {
        guard runPhase == .running, !isCancelling else { return }
        isCancelling = true
        let executionEngine = execution
        Task { await executionEngine.cancel() }
    }

    private func applyOutcome(_ outcome: ExecutionOutcome) {
        for (nodeID, status) in outcome.statuses {
            statuses[nodeID] = status
        }
        for (nodeID, result) in outcome.results {
            results[nodeID] = result
            stale.remove(nodeID)
        }
        issues = outcome.issues
        runPhase = outcome.cancelled ? .cancelled : .idle
        isCancelling = false
        let completed = outcome.results.count
        let total = max(completed, outcome.statuses.count)
        lastRunSummary = RunSummary(
            completed: completed,
            total: total,
            durationMilliseconds: outcome.durationMilliseconds,
            cancelled: outcome.cancelled
        )
        if outcome.cancelled {
            stale.formUnion(outcome.statuses.filter { $0.value == .cancelled }.keys)
            statusMessage = StatusMessage(
                kind: .warning,
                title: "Run stopped after \(completed) of \(total) steps.",
                detail: "Completed results are kept. Run again to finish."
            )
        } else if let failed = outcome.statuses.first(where: { $0.value == .failed })?.key,
                  let node = graph.node(failed) {
            statusMessage = StatusMessage(
                kind: .error,
                title: "\(node.title) failed.",
                detail: outcome.issues.first(where: { $0.nodeID == failed })?.message
                    ?? "Open Diagnostics for details."
            )
        } else {
            statusMessage = nil
        }
        if let selection, inspectorTab != .config {
            Task { await loadNodePreview(selection) }
        }
    }

    private func affectedNodes(for targets: Set<NodeID>?) -> Set<NodeID> {
        guard let targets else { return Set(graph.nodes.keys) }
        var affected = Set<NodeID>()
        for target in targets {
            affected.formUnion(graph.topologicalOrder(target: target) ?? [target])
        }
        return affected
    }

    // MARK: - Staleness

    public func markStale(nodes: Set<NodeID>, change: GraphChange?) {
        guard !nodes.isEmpty else { return }
        stale.formUnion(nodes)
        for id in nodes {
            guard let node = graph.node(id) else { continue }
            if !node.isEnabled {
                statuses[id] = .disabled
            } else if statuses[id] != .failed {
                statuses[id] = .stale
            }
        }
        let executionEngine = execution
        Task { await executionEngine.invalidate(nodes: nodes) }
    }

    public func refreshIssues() async {
        issues = await execution.validate(graph: graph, bindings: bindings)
    }

    // MARK: - Export

    public func exportContext(for nodeID: NodeID?) async -> ExportContext? {
        guard let nodeID else { return nil }
        let handle: ResultHandle?
        if let result = results[nodeID] {
            handle = result.handle
        } else if let binding = bindings[nodeID] {
            handle = binding
        } else {
            handle = nil
        }
        guard let handle else {
            statusMessage = StatusMessage(
                kind: .warning,
                title: "Nothing to export yet.",
                detail: "Run this step first."
            )
            return nil
        }
        let node = graph.node(nodeID)
        let schema = results[nodeID]?.schema
            ?? sources.first { $0.nodeID == nodeID }?.schema
            ?? []
        let rowCount = results[nodeID]?.rowCount
            ?? sources.first { $0.nodeID == nodeID }?.rowCount
            ?? 0
        let metadata = try? await dataEngine.runtimeMetadata(for: handle)
        let config = sources.first { $0.nodeID == nodeID }?.config
        let name = (node?.title ?? "result") + ".csv"
        return ExportContext(
            handle: handle,
            name: name,
            rowCount: rowCount,
            columnCount: schema.count,
            config: config,
            sourceURL: sources.first { $0.nodeID == nodeID }?.sourceURL,
            diagnostics: metadata?.diagnostics ?? [],
            report: sources.first { $0.nodeID == nodeID }?.report,
            selectedProfile: nil,
            profileBasis: nil,
            isPartial: sources.first { $0.nodeID == nodeID }?.isPartial ?? false,
            rowsRead: sources.first { $0.nodeID == nodeID }?.report?.rowsRead ?? rowCount,
            protectedSourceURLs: sources.compactMap(\.sourceURL)
        )
    }

    // MARK: - Canvas

    public func zoomIn() { zoom = min(2.0, (zoom + 0.1).rounded(toPlaces: 2)) }
    public func zoomOut() { zoom = max(0.25, (zoom - 0.1).rounded(toPlaces: 2)) }
    public func resetZoom() { zoom = 1.0 }

    public func requestFit() {
        // The canvas computes the actual content bounds; the view consumes this
        // counter and writes back via `setZoom`.
        fitRequest += 1
    }

    public func setZoom(_ value: Double) {
        zoom = min(2.0, max(0.25, value))
    }

    /// Stable topological order for the accessible Flow Outline (sources first,
    /// then by x/y so the list matches the canvas reading direction).
    public var outlineNodes: [FlowNode] {
        var indegree: [NodeID: Int] = [:]
        for id in graph.nodes.keys { indegree[id] = 0 }
        for edge in graph.edges { indegree[edge.target, default: 0] += 1 }
        var ready = graph.nodes.values
            .filter { indegree[$0.id] == 0 }
            .sorted(by: nodeOrder)
        var ordered: [FlowNode] = []
        while let next = ready.first {
            ready.removeFirst()
            ordered.append(next)
            for target in graph.outputs(of: next.id) {
                indegree[target, default: 0] -= 1
                if indegree[target] == 0, let node = graph.node(target) {
                    ready.append(node)
                    ready.sort(by: nodeOrder)
                }
            }
        }
        // Any leftover (should not happen in a valid DAG) is appended stably.
        let seen = Set(ordered.map(\.id))
        ordered.append(contentsOf: graph.nodes.values.filter { !seen.contains($0.id) }.sorted(by: nodeOrder))
        return ordered
    }

    private func nodeOrder(_ lhs: FlowNode, _ rhs: FlowNode) -> Bool {
        if lhs.position.x != rhs.position.x { return lhs.position.x < rhs.position.x }
        if lhs.position.y != rhs.position.y { return lhs.position.y < rhs.position.y }
        return lhs.title < rhs.title
    }

    /// Indentation level for the outline (longest upstream path, capped).
    public func outlineDepth(of nodeID: NodeID) -> Int {
        func depth(_ id: NodeID, visited: Set<NodeID>) -> Int {
            if visited.contains(id) { return 0 }
            let ups = orderedInputs(of: id)
            if ups.isEmpty { return 0 }
            return 1 + (ups.map { depth($0, visited: visited.union([id])) }.max() ?? 0)
        }
        return min(3, depth(nodeID, visited: []))
    }

    public var contentBounds: CGRect {
        guard !graph.nodes.isEmpty else { return CGRect(x: 0, y: 0, width: 1, height: 1) }
        var minX = Double.greatestFiniteMagnitude, minY = Double.greatestFiniteMagnitude
        var maxX = -Double.greatestFiniteMagnitude, maxY = -Double.greatestFiniteMagnitude
        for node in graph.nodes.values {
            minX = min(minX, node.position.x)
            minY = min(minY, node.position.y)
            maxX = max(maxX, node.position.x + Self.nodeWidth)
            maxY = max(maxY, node.position.y + Self.nodeHeight)
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    public func fitScale(canvasSize: CGSize) -> Double {
        guard canvasSize.width > 40, canvasSize.height > 40 else { return 1 }
        let bounds = contentBounds.insetBy(dx: -40, dy: -40)
        let scale = min(canvasSize.width / bounds.width, canvasSize.height / bounds.height)
        return min(1.0, max(0.25, (Double(scale) * 100).rounded() / 100))
    }

    // MARK: - Connection errors

    private func showConnectionError(_ error: GraphValidationError) {
        let title: String
        switch error {
        case .cycleDetected:
            title = "Cannot connect: that would create a cycle."
        case .duplicateEdge:
            title = "Those steps are already connected."
        case .outputNodeCannotBeSource:
            title = "Output has no outgoing connection."
        case .inputNodeCannotBeTarget:
            title = "An input cannot receive a connection."
        case .incompatibleInputCount(_, _, let required, let found):
            title = "Too many inputs: this step accepts \(required), found \(found)."
        case .duplicateTargetPort:
            title = "That input port is already in use."
        case .incompatiblePort:
            title = "That port does not accept this connection."
        case .missingNode, .nodeNotFound:
            title = "One of the steps no longer exists."
        }
        statusMessage = StatusMessage(kind: .error, title: title)
    }

    // MARK: - Test / snapshot helpers

    public func replaceGraphForSnapshot(
        graph: FlowGraph,
        bindings: [NodeID: ResultHandle] = [:],
        sources: [WorkspaceSource] = [],
        statuses: [NodeID: NodeExecutionStatus] = [:],
        results: [NodeID: NodeExecutionResult] = [:],
        issues: [GraphIssue] = [],
        stale: Set<NodeID> = []
    ) {
        self.graph = graph
        self.bindings = bindings
        self.sources = sources
        self.statuses = statuses
        self.results = results
        self.issues = issues
        self.stale = stale
    }

    public func setSelectionForSnapshot(_ nodeID: NodeID?) {
        if let nodeID, let node = graph.node(nodeID) {
            draft = OperationDraft.make(for: node, schema: schemaForInput(nodeID, index: 0) ?? [])
            savedDraft = draft
            draftNodeID = nodeID
        }
        selection = nodeID
        draftIsDirty = false
    }

    public func setDraftForSnapshot(_ draft: OperationDraft, dirty: Bool = true) {
        self.draft = draft
        self.draftIsDirty = dirty
    }

    public func setRunPhaseForSnapshot(_ phase: RunPhase, summary: RunSummary? = nil) {
        runPhase = phase
        lastRunSummary = summary
    }

    public func setStatusForSnapshot(_ status: NodeExecutionStatus, node: NodeID) {
        statuses[node] = status
    }

    public func setPreviewOutcomeForSnapshot(_ outcome: PreviewOutcome?) {
        previewOutcome = outcome
        if outcome != nil { inspectorTab = .preview }
    }

    public func setNodePreviewForSnapshot(_ outcome: PreviewOutcome?) {
        nodePreview = outcome
    }
}

private extension Double {
    func rounded(toPlaces places: Int) -> Double {
        let divisor = pow(10.0, Double(places))
        return (self * divisor).rounded() / divisor
    }
}
