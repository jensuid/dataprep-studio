// DataPrep Studio — Workspace (P3) view model.
//
// Owns the flow graph (Domain, persistent shape), runtime bindings/statuses and
// the staged inspector draft. No DataFrame ever reaches this type: execution
// results are value types behind `ResultHandle` (spec §5.3). Every engine call
// goes through an async task; views never call the engine from `body`.

import Foundation
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import Domain
import DataEngine
import Execution
import ExploreUI
import Learning
import Challenges
import Persistence

// MARK: - Value types

public struct WorkspaceSource: Identifiable, Equatable, Sendable {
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

/// Per-source load state after open/reload (TASK-P4-002). Kept separate from
/// `NodeExecutionStatus`: a source can be loaded but the file changed, and a
/// missing file must be re-openable without pretending the node never existed.
public enum SourceLoadState: Equatable, Sendable {
    case loading
    case loaded
    case changed
    case missing
    case failed(String)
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

    // Project document (P4)
    @Published public private(set) var projectID = UUID()
    @Published public private(set) var projectName = "Untitled"
    @Published public private(set) var projectURL: URL?
    @Published public private(set) var projectCreatedAt = Date()
    @Published public private(set) var isDirty = false
    @Published public private(set) var lastSavedAt: Date?
    @Published public private(set) var lastAutosavedAt: Date?
    /// Number of successful recovery writes; proves coalescing in tests (A4).
    @Published public private(set) var autosaveWriteCount = 0
    @Published public private(set) var autosaveError: String?
    @Published public private(set) var isRecovered = false
    /// False immediately after a recovery; becomes true on the first edit so
    /// the toolbar can truthfully say "Recovered — not saved" until then.
    private var recoveredEdited = false
    @Published public private(set) var pendingRecovery: RecoveryRecord?
    /// Test seam for the unsaved-changes confirmation (NSAlert is not usable in
    /// headless tests). Production leaves this nil.
    public var discardConfirmationOverride: (() -> Bool)?
    /// Test seam for the "recovery will be discarded" confirmation (G4R2-04).
    public var openWithoutRecoveryConfirmationOverride: (() -> Bool)?
    @Published public private(set) var openWarnings: [GraphValidationError] = []
    @Published public private(set) var sourceLoadStates: [NodeID: SourceLoadState] = [:]
    @Published public private(set) var sourceReferences: [NodeID: SourceReference] = [:]
    @Published public private(set) var canUndo = false
    @Published public private(set) var canRedo = false
    /// Guards against autosave while a project open is still importing sources.
    @Published public private(set) var isLoadingProject = false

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

    // P5 learning layer (TASK-P5-004). SESSION-ONLY (Q7): `LearningState` is
    // not Codable and never reaches `ProjectSnapshot`/the project schema.
    // `expandedLearningCardIDs` and `learnMoreCard` are pure view state.
    @Published public private(set) var learning = LearningState()
    @Published public private(set) var expandedLearningCardIDs: Set<String> = []
    /// Cards opened with the header **Learn** action while Learner Mode is OFF.
    /// Learn never changes the mode (FROZEN §P5 P5-D4); it is a one-shot bypass.
    @Published public private(set) var explicitlyOpenedLearningCardIDs: Set<String> = []
    @Published public var learnMoreCard: ConceptCard?

    // Guided challenges (TASK-P5-006). Session-only; never persisted.
    @Published public internal(set) var challenge = ChallengeSession()
    /// Result generation bumped by every durable graph/result mutation; a check
    /// only publishes pass/fail when the epoch did not move underneath it.
    @Published public internal(set) var resultEpoch = 0
    var challengeCheckTask: Task<Void, Never>?
    var challengeLoadGeneration = 0
    var challengeCheckGeneration = 0
    /// Incremented when the panel closes so the outline flag can take focus.
    @Published public internal(set) var challengeFocusRequest = 0
    /// Incremented when the panel opens so its first header action can take focus.
    @Published public internal(set) var challengeOpenFocusRequest = 0

    // Internal
    private var savedDraft: OperationDraft = OperationDraft(kind: .filter)
    private var runTask: Task<Void, Never>?
    private var previewTask: Task<Void, Never>?
    /// Generation token for Preview changes (TASK-P4-008). Incremented by
    /// selection/draft changes so a select-away-select-back cannot commit the
    /// stale in-flight outcome (G3C-07).
    private(set) var previewEpoch = 0
    private var nodePreviewToken = 0
    private var lastSpawnedPosition = PointCodable(x: 32, y: 48)

    // P4: project lifecycle / undo / autosave
    public let projectStore: ProjectStore
    public let recoveryStore: RecoveryStore
    public let autosaveInterval: TimeInterval
    private var history: WorkspaceHistory
    private var autosaveTask: Task<Void, Never>?
    private var isRestoringHistory = false
    private var draggingNodeID: NodeID?
    private var pendingAutosaveAfterDrag = false
    private var projectOpenGeneration = 0

    /// The most recently active model (single-window app). Used only by the app
    /// delegate for the close/quit guard; tests never rely on it.
    public static weak var active: WorkspaceModel?

    public static let nodeWidth: Double = 168
    public static let nodeHeight: Double = 72
    public static let autoLayoutGapX: Double = 210
    public static let autoLayoutGapY: Double = 110
    public static let canvasPadding: Double = 32

    public init(
        dataEngine: DataEngine = DataEngine(),
        execution: ExecutionEngine? = nil,
        projectStore: ProjectStore = ProjectStore(),
        recoveryStore: RecoveryStore? = nil,
        autosaveInterval: TimeInterval = 2.0,
        historyLimit: Int = WorkspaceHistory.defaultLimit
    ) {
        self.dataEngine = dataEngine
        self.execution = execution ?? ExecutionEngine(dataEngine: dataEngine)
        self.projectStore = projectStore
        self.recoveryStore = recoveryStore ?? RecoveryStore(store: projectStore)
        self.autosaveInterval = autosaveInterval
        self.history = WorkspaceHistory(limit: historyLimit)
        WorkspaceModel.active = self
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

    // MARK: - Learning layer (P5-004)

    /// Concept card for the selected node. Total: the Learning catalog returns
    /// a per-kind generic fallback for kinds without dedicated copy, so every
    /// selected node has a Learn path. No selection → no card.
    public var selectedConceptCard: ConceptCard? {
        guard let node = selectedNode else { return nil }
        return ConceptCardCatalog.conceptCard(for: node.kind)
    }

    /// Auto-presented card: Learner Mode ON and not dismissed. An explicit Learn
    /// action can show the card once without turning the mode on.
    public var isLearningCardVisible: Bool {
        guard let card = selectedConceptCard,
              !learning.isConceptCardDismissed(id: card.id) else { return false }
        return learning.isLearnerModeEnabled
            || explicitlyOpenedLearningCardIDs.contains(card.id)
    }

    public var isLearningCardExpanded: Bool {
        guard let card = selectedConceptCard, isLearningCardVisible else { return false }
        return expandedLearningCardIDs.contains(card.id)
    }

    public var learnerModeAccessibilityValue: String {
        learning.isLearnerModeEnabled ? "on" : "off"
    }

    public var learningCardAccessibilityValue: String {
        isLearningCardExpanded ? "expanded" : "collapsed"
    }

    /// Exactly one quality hint per selected node, mapped from the REAL engine
    /// diagnostics of the last completed result (error > warning > info, engine
    /// order otherwise). `basis` is exact: the P5 engine always scans exactly.
    public var selectedQualityHint: QualityHint? {
        guard let node = selectedNode,
              let diagnostics = results[node.id]?.diagnostics,
              !diagnostics.isEmpty else { return nil }
        let chosen = diagnostics.first { $0.severity == .error }
            ?? diagnostics.first { $0.severity == .warning }
            ?? diagnostics.first
        guard let chosen else { return nil }
        return QualityHintMapper.hint(for: QualityDiagnostic(
            diagnosticID: chosen.id,
            code: chosen.code,
            severity: Self.hintSeverity(for: chosen.severity),
            message: chosen.message,
            column: chosen.column,
            nodeID: node.id,
            basis: .exact
        ))
    }

    public var isQualityHintVisible: Bool {
        guard let hint = selectedQualityHint else { return false }
        return learning.isHintVisible(hint)
    }

    public var hasDismissedQualityHintForSelectedNode: Bool {
        guard let hint = selectedQualityHint else { return false }
        return learning.isHintDismissed(id: hint.id)
    }

    /// Header `Hints (1)` is only for a dismissed hint of the selected node.
    /// The learning layer (including this chip) is hidden while Learner Mode is
    /// off, per ST-37; re-opening never turns the mode on.
    public var showsHintsChip: Bool {
        learning.isLearnerModeEnabled && hasDismissedQualityHintForSelectedNode
    }

    private static func hintSeverity(for severity: ExecutionDiagnostic.Severity)
        -> QualityHint.Severity {
        switch severity {
        case .info: return .info
        case .warning: return .warning
        case .error: return .error
        }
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

    /// Rows currently available on the selected draft node's first input.
    /// `nil` when the upstream step has not run and is not a bound source — the
    /// inspector must not present an invented `0 rows → 0 rows` estimate.
    public var draftInputRowCount: Int? {
        guard let draftNodeID, let first = orderedInputs(of: draftNodeID).first else {
            return nil
        }
        if let result = results[first] { return result.rowCount }
        if let binding = bindings[first] {
            return sources.first { $0.handle == binding }?.rowCount
        }
        return nil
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
            case .aggregate(let groupBy, let measures):
                // Same planner as the engine, so the node card and downstream
                // hints show the exact output names/types before a run.
                return (try? AggregatePlan.make(
                    groupBy: groupBy,
                    measures: measures,
                    inputSchema: left
                ))?.schema ?? []
            case .unpivot(let columns, let nameColumn, let valueColumn):
                // Same planner as the engine (single source of truth): output
                // order, collision suffixes and the mixed-type fallback are
                // identical to what the run will produce.
                return (try? UnpivotPlan.make(
                    columns: columns,
                    nameColumn: nameColumn,
                    valueColumn: valueColumn,
                    inputSchema: left
                ))?.schema ?? []
            case .pivot:
                // The output columns depend on the data's distinct values, so
                // the schema is unknown until the node runs. The inspector uses
                // the executed result schema (TASK-P6-002 is engine-only).
                return []
            case .calculatedField(let name, let expression):
                // Schema-only inference: the plan validates the expression
                // against the upstream schema and appends the derived column.
                // Invalid drafts contribute no column (the inspector UI is a
                // separate design card; TASK-P6-011 is engine-only).
                return (try? CalculatedFieldPlan.make(
                    name: name,
                    expression: expression,
                    inputSchema: left
                ))?.schema(inputSchema: left) ?? []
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

    // MARK: - Project status / undo availability

    /// Human-readable save state for the toolbar (spec §8.2 "clearly indicate
    /// unsaved or recovery state"). No colour is the only signal.
    public var saveStatusText: String {
        if let autosaveError {
            return "Autosave failed — \(autosaveError)"
        }
        if isLoadingProject {
            return "Opening…"
        }
        if isRecovered && !recoveredEdited {
            return "Recovered — not saved"
        }
        if isDirty {
            if let lastAutosavedAt {
                return "Autosaved \(Self.timeText(lastAutosavedAt)) · unsaved changes"
            }
            return "Unsaved changes"
        }
        if let lastSavedAt {
            return "Saved \(Self.timeText(lastSavedAt))"
        }
        return "Not saved yet"
    }

    public var projectDisplayName: String {
        projectName.isEmpty ? "Untitled" : projectName
    }

    public var hasPendingRecovery: Bool { pendingRecovery != nil }

    /// First source problem to surface as a banner (changed/missing/failed).
    public var firstSourceProblem: (nodeID: NodeID, state: SourceLoadState, name: String)? {
        func rank(_ state: SourceLoadState) -> Int? {
            switch state {
            case .missing: return 0
            case .failed: return 1
            case .changed: return 2
            case .loading, .loaded: return nil
            }
        }
        let candidates = sourceLoadStates.compactMap { nodeID, state -> (Int, NodeID, SourceLoadState)? in
            guard let rank = rank(state) else { return nil }
            return (rank, nodeID, state)
        }
        guard let first = candidates.min(by: { lhs, rhs in
            if lhs.0 != rhs.0 { return lhs.0 < rhs.0 }
            return lhs.1.uuidString < rhs.1.uuidString
        }) else { return nil }
        return (first.1, first.2,
                sourceReferences[first.1]?.displayName
                    ?? graph.node(first.1)?.title
                    ?? "A source")
    }

    public var sourceProblemCount: Int {
        sourceLoadStates.values.filter {
            switch $0 {
            case .missing, .changed, .failed: return true
            case .loading, .loaded: return false
            }
        }.count
    }

    /// Synchronous best-effort flush used on termination; also called by the
    /// close guard before the app exits.
    public func flushAutosaveBeforeTermination() {
        autosaveTask?.cancel()
        autosaveTask = nil
        guard isDirty || pendingRecovery != nil else { return }
        _ = try? performAutosaveSync()
    }

    /// Cached formatter: `Date.formatted` resolves `NSLocale.autoupdatingCurrent`
    /// on every call and registers an observer, which is both slow inside a
    /// SwiftUI body and can feed render loops (HANG-1 stress).
    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()

    private static func timeText(_ date: Date) -> String {
        timeFormatter.string(from: date)
    }

    // MARK: - Undo / redo

    private func currentHistorySnapshot() -> WorkspaceHistorySnapshot {
        WorkspaceHistorySnapshot(
            workflow: WorkflowDocument(graph: graph),
            sources: sources,
            sourceReferences: sourceReferences,
            selection: selection
        )
    }

    /// Records the pre-mutation state. Callers invoke this immediately before a
    /// durable graph/config mutation; transient UI (selection, tab, zoom,
    /// draft keystrokes) is never recorded.
    private func recordHistory() {
        commitHistory(currentHistorySnapshot())
    }

    private func commitHistory(_ snapshot: WorkspaceHistorySnapshot) {
        guard !isRestoringHistory else { return }
        let evicted = history.record(snapshot)
        canUndo = history.canUndo
        canRedo = history.canRedo
        if let evicted {
            releaseUnreferencedHandles(from: evicted)
        }
    }

    private func releaseUnreferencedHandles(from evicted: WorkspaceHistorySnapshot) {
        let referenced = history.referencedHandles(live: sources)
        let engine = dataEngine
        for handle in evicted.sources.map(\.handle) where !referenced.contains(handle) {
            Task {
                await engine.unpin(handle: handle)
                await engine.removeDataset(handle: handle)
            }
        }
    }

    private func restoreHistorySnapshot(_ snapshot: WorkspaceHistorySnapshot) {
        isRestoringHistory = true
        defer { isRestoringHistory = false }

        graph = snapshot.workflow.asGraph()
        sources = snapshot.sources
        sourceReferences = snapshot.sourceReferences
        sourceLoadStates = sourceLoadStates.filter { graph.node($0.key) != nil }
        bindings = Dictionary(uniqueKeysWithValues: sources.map { ($0.nodeID, $0.handle) })
        results.removeAll()
        issues.removeAll()
        stale = Set(graph.nodes.values.filter { $0.kind != .input }.map(\.id))
        statuses = [:]
        for node in graph.nodes.values {
            if node.kind == .input {
                statuses[node.id] = bindings[node.id] == nil ? .failed : .succeeded
            } else if !node.isEnabled {
                statuses[node.id] = .disabled
            } else {
                statuses[node.id] = .stale
            }
        }
        let previous = selection
        if let selected = snapshot.selection, graph.node(selected) != nil {
            selectNode(selected)
        } else {
            selectNode(nil)
        }
        _ = previous
        let executionEngine = execution
        Task { await executionEngine.invalidateAll() }
        Task { await refreshIssues() }
        documentDidChange(autosave: true)
    }

    /// Restores the graph/config BEFORE the last durable mutation. Results are
    /// stale by definition (re-execution may be required; spec §8.2).
    public func undo() {
        guard guardNotRunning() else { return }
        guard let target = history.undo(current: currentHistorySnapshot()) else { return }
        canUndo = history.canUndo
        canRedo = history.canRedo
        restoreHistorySnapshot(target)
        statusMessage = StatusMessage(
            kind: .info,
            title: "Undid the last change.",
            detail: "Run the affected steps again to refresh results."
        )
        AccessibilityAnnouncer.announce("Undid the last change.")
    }

    public func redo() {
        guard guardNotRunning() else { return }
        guard let target = history.redo(current: currentHistorySnapshot()) else { return }
        canUndo = history.canUndo
        canRedo = history.canRedo
        restoreHistorySnapshot(target)
        statusMessage = StatusMessage(
            kind: .info,
            title: "Redid the change.",
            detail: "Run the affected steps again to refresh results."
        )
        AccessibilityAnnouncer.announce("Redid the change.")
    }

    // MARK: - Dirty / autosave

    private func documentDidChange(autosave: Bool) {
        isDirty = true
        resultEpoch &+= 1
        if isRecovered { recoveredEdited = true }
        if autosave { scheduleAutosave() }
    }

    /// Coalesced autosave: a burst of edits collapses into one recovery write
    /// after `autosaveInterval` (spec §8.2 "short coalescing interval"). Drag
    /// updates call `documentDidChange(autosave: false)` and only commit once
    /// on gesture end.
    private func scheduleAutosave() {
        guard !isLoadingProject else { return }
        autosaveTask?.cancel()
        let interval = autosaveInterval
        autosaveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(max(0, interval) * 1_000_000_000))
            guard !Task.isCancelled else { return }
            guard let self else { return }
            await self.performAutosave()
        }
    }

    /// Writes the recovery package now (does not touch the user's saved file).
    public func performAutosave() async {
        guard isDirty, !isLoadingProject, runPhase != .running else { return }
        do {
            let metadata = try performAutosaveSync()
            lastAutosavedAt = metadata.savedAt
            autosaveError = nil
        } catch {
            autosaveError = error.localizedDescription
            statusMessage = StatusMessage(
                kind: .warning,
                title: "Autosave failed.",
                detail: "Your edits are still in memory. Save the project or check the recovery folder."
            )
        }
    }

    /// Synchronous implementation (small JSON + atomic package swap). Kept
    /// separate so termination can flush without an async hop.
    private func performAutosaveSync() throws -> RecoveryMetadata {
        let built = WorkspaceProjectIO.makeSnapshot(
            projectID: projectID,
            name: projectName,
            createdAt: projectCreatedAt,
            graph: graph,
            sources: sources,
            references: sourceReferences
        )
        guard built.missingSourceNodeIDs.isEmpty else {
            throw ProjectDocumentError.sourceWithoutFilePath(built.missingSourceNodeIDs)
        }
        let metadata = try recoveryStore.write(built.snapshot,
                                               originalURL: projectURL,
                                               savedAt: Date())
        autosaveWriteCount += 1
        return metadata
    }

    // MARK: - New / open / save

    public func newProject() {
        guard guardNotRunning() else { return }
        let engine = dataEngine
        let liveHandles = Set(sources.map(\.handle))
        let historyHandles = history.allHandles.subtracting(liveHandles)
        for source in sources {
            Task {
                await engine.unpin(handle: source.handle)
                await engine.removeDataset(handle: source.handle)
            }
        }
        for handle in historyHandles {
            Task {
                await engine.unpin(handle: handle)
                await engine.removeDataset(handle: handle)
            }
        }
        let executionEngine = execution
        Task { await executionEngine.invalidateAll() }
        autosaveTask?.cancel()
        autosaveTask = nil
        recoveryStore.clear(projectID: projectID)
        graph = FlowGraph()
        bindings.removeAll()
        sources.removeAll()
        sourceReferences.removeAll()
        sourceLoadStates.removeAll()
        statuses.removeAll()
        results.removeAll()
        stale.removeAll()
        issues.removeAll()
        selection = nil
        draftNodeID = nil
        draftIsDirty = false
        previewOutcome = nil
        nodePreview = nil
        // Learning mode and session dismissals survive a project switch (Q7);
        // only transient card/sheet view state is cleared.
        learnMoreCard = nil
        expandedLearningCardIDs.removeAll()
        explicitlyOpenedLearningCardIDs.removeAll()
        pendingRecovery = nil
        projectID = UUID()
        projectName = "Untitled"
        projectURL = nil
        projectCreatedAt = Date()
        isDirty = false
        isRecovered = false
        recoveredEdited = false
        lastSavedAt = nil
        lastAutosavedAt = nil
        autosaveError = nil
        history.clear()
        canUndo = false
        canRedo = false
        statusMessage = nil
    }

    /// Opens a project package, imports every source from its recorded
    /// configuration, and reports missing/changed files instead of failing the
    /// whole open (spec §4.1).
    @discardableResult
    public func openProject(at url: URL) async -> Bool {
        guard guardNotRunning() else { return false }
        guard !isLoadingProject else { return false }
        projectOpenGeneration += 1
        let generation = projectOpenGeneration
        isLoadingProject = true
        defer {
            if generation == projectOpenGeneration { isLoadingProject = false }
        }

        let diagnostics: OpenDiagnostics
        do {
            diagnostics = try projectStore.openWithDiagnostics(at: url)
        } catch {
            statusMessage = StatusMessage(
                kind: .error,
                title: "Could not open the project.",
                detail: error.localizedDescription
            )
            return false
        }

        let snapshot = diagnostics.snapshot
        if pendingRecovery?.metadata.projectID == snapshot.manifest.projectID {
            guard confirmDiscardRecoveryForOpen() else { return false }
        }
        await resetRuntimeForOpen()
        guard generation == projectOpenGeneration else { return false }

        projectID = snapshot.manifest.projectID
        projectName = snapshot.manifest.name
        projectCreatedAt = snapshot.manifest.createdAt
        projectURL = url
        if pendingRecovery?.metadata.projectID == snapshot.manifest.projectID {
            recoveryStore.clear(projectID: snapshot.manifest.projectID)
        }
        // Hide the stale banner for the session. A recovery file for another
        // project is kept on disk (it will prompt on the next launch) instead
        // of silently overwriting the project the user just chose to open.
        pendingRecovery = nil
        isRecovered = false
        recoveredEdited = false
        isDirty = false
        lastSavedAt = snapshot.manifest.lastModified
        lastAutosavedAt = nil
        autosaveError = nil
        openWarnings = diagnostics.warnings
        history.clear()
        canUndo = false
        canRedo = false

        graph = snapshot.workflow.asGraph()
        for node in graph.nodes.values { statuses[node.id] = .idle }
        for reference in snapshot.sources {
            sourceReferences[reference.id] = reference
        }

        // Import sources sequentially. Missing files leave the node unbound and
        // surface a locatable warning.
        for reference in snapshot.sources {
            guard generation == projectOpenGeneration else { return false }
            guard let node = graph.node(reference.id), node.kind == .input else {
                // A source reference without a matching input node is stale
                // metadata, not a reason to fail the whole open.
                continue
            }
            _ = node
            let state: SourceLoadState
            let url = reference.path
            if !FileManager.default.fileExists(atPath: url.path) {
                sourceLoadStates[reference.id] = .missing
                statuses[reference.id] = .failed
                continue
            }
            if let stored = reference.fingerprint,
               let current = projectStore.fingerprint(of: url),
               stored != current {
                state = .changed
            } else {
                state = .loaded
            }
            sourceLoadStates[reference.id] = state
            statuses[reference.id] = .queued
            do {
                let config = WorkspaceProjectIO.importConfig(from: reference.importConfiguration)
                let imported = try await dataEngine.importSource(url: url, config: config)
                try? await dataEngine.pin(handle: imported.result.handle)
                bindings[reference.id] = imported.result.handle
                sources.append(WorkspaceSource(
                    handle: imported.result.handle,
                    nodeID: reference.id,
                    name: reference.displayName,
                    schema: imported.result.schema,
                    rowCount: imported.result.rowCount,
                    columnCount: imported.result.columnCount,
                    isPartial: imported.result.report.isPartial,
                    sourceURL: url,
                    config: imported.result.settings,
                    report: imported.result.report
                ))
                statuses[reference.id] = imported.result.report.issues.isEmpty ? .succeeded : .succeededWithWarnings
            } catch {
                sourceLoadStates[reference.id] = .failed(error.localizedDescription)
                statuses[reference.id] = .failed
            }
        }

        await refreshIssues()
        if let changed = sourceLoadStates.first(where: { $0.value == .changed })?.key {
            let name = sourceReferences[changed]?.displayName ?? "A source"
            statusMessage = StatusMessage(
                kind: .warning,
                title: "\(name) changed on disk.",
                detail: "The current file was imported; results may differ from the saved run. Reload or locate the source to acknowledge."
            )
        }
        return true
    }

    private func resetRuntimeForOpen() async {
        autosaveTask?.cancel()
        autosaveTask = nil
        let engine = dataEngine
        let liveHandles = Set(sources.map(\.handle))
        let historyHandles = history.allHandles.subtracting(liveHandles)
        for source in sources {
            await engine.unpin(handle: source.handle)
            await engine.removeDataset(handle: source.handle)
        }
        for handle in historyHandles {
            await engine.unpin(handle: handle)
            await engine.removeDataset(handle: handle)
        }
        history.clear()
        canUndo = false
        canRedo = false
        await execution.invalidateAll()
        graph = FlowGraph()
        bindings.removeAll()
        sources.removeAll()
        sourceReferences.removeAll()
        sourceLoadStates.removeAll()
        statuses.removeAll()
        results.removeAll()
        stale.removeAll()
        issues.removeAll()
        selection = nil
        draftNodeID = nil
        draftIsDirty = false
        previewOutcome = nil
        nodePreview = nil
        learnMoreCard = nil
        expandedLearningCardIDs.removeAll()
        explicitlyOpenedLearningCardIDs.removeAll()
    }

    /// Saves to the current project URL. Returns false when there is no URL
    /// (caller should show Save As) or when persistence fails.
    @discardableResult
    public func saveProject() async -> Bool {
        guard let url = projectURL else {
            statusMessage = StatusMessage(
                kind: .info,
                title: "Choose where to save this project.",
                detail: "Use Save As to create a .dataprep package."
            )
            return false
        }
        return await saveProject(to: url, name: projectName)
    }

    @discardableResult
    public func saveProject(to url: URL, name: String? = nil) async -> Bool {
        guard guardNotRunning() else { return false }
        let name = name ?? url.deletingPathExtension().lastPathComponent
        let built = WorkspaceProjectIO.makeSnapshot(
            projectID: projectID,
            name: name,
            createdAt: projectCreatedAt,
            graph: graph,
            sources: sources,
            references: sourceReferences
        )
        guard built.missingSourceNodeIDs.isEmpty else {
            statusMessage = StatusMessage(
                kind: .error,
                title: "This project has a source without a file path.",
                detail: "Relink the source before saving."
            )
            return false
        }
        do {
            try projectStore.save(built.snapshot, to: url)
        } catch {
            statusMessage = StatusMessage(
                kind: .error,
                title: "Could not save the project.",
                detail: error.localizedDescription
            )
            return false
        }
        autosaveTask?.cancel()
        autosaveTask = nil
        projectURL = url
        projectName = name
        projectID = built.snapshot.manifest.projectID
        lastSavedAt = Date()
        lastAutosavedAt = nil
        autosaveError = nil
        isDirty = false
        isRecovered = false
        recoveredEdited = false
        pendingRecovery = nil
        for (nodeID, state) in sourceLoadStates where state == .changed {
            sourceLoadStates[nodeID] = .loaded
        }
        recoveryStore.clear(projectID: projectID)
        statusMessage = StatusMessage(
            kind: .info,
            title: "Project saved.",
            detail: url.lastPathComponent
        )
        AccessibilityAnnouncer.announce("Project saved, \(url.lastPathComponent).")
        return true
    }

    // MARK: - Recovery

    /// Called once at launch. A recovery record older than the saved project is
    /// stale and is cleared instead of prompting (avoids a prompt after every
    /// clean save).
    public func checkForRecovery() {
        guard let record = recoveryStore.latestRecovery() else { return }
        if let original = record.metadata.originalURL,
           let attrs = try? FileManager.default.attributesOfItem(atPath: original.path),
           let savedDate = attrs[.modificationDate] as? Date,
           savedDate.timeIntervalSince(record.metadata.savedAt) > 1 {
            recoveryStore.clear(projectID: record.metadata.projectID)
            return
        }
        pendingRecovery = record
        AccessibilityAnnouncer.announce("An unsaved project can be recovered.")
    }

    @discardableResult
    public func recoverPendingProject() async -> Bool {
        guard let record = pendingRecovery else { return false }
        guard guardNotRunning() else { return false }
        guard confirmDiscardUnsavedChanges() else { return false }
        let originalURL = record.metadata.originalURL
        // Write the recovery package to a temporary location first so open does
        // not depend on Application Support permissions mid-flight.
        let opened = await applySnapshot(record.snapshot, originalURL: originalURL)
        guard opened else { return false }
        projectID = record.metadata.projectID
        projectName = record.metadata.projectName
        isRecovered = true
        recoveredEdited = false
        isDirty = true
        lastSavedAt = nil
        pendingRecovery = nil
        statusMessage = StatusMessage(
            kind: .warning,
            title: "Recovered unsaved project.",
            detail: "Review the flow, then Save to keep it or close without saving to discard."
        )
        scheduleAutosave()
        return true
    }

    func resetAutosaveWriteCountForTesting() {
        autosaveWriteCount = 0
    }

    public func discardPendingRecovery() {
        if let record = pendingRecovery {
            recoveryStore.clear(projectID: record.metadata.projectID)
        }
        pendingRecovery = nil
    }

    /// Shared by `openProject` and recovery. Imports sources and restores the
    /// durable configuration; runtime statuses are rebuilt from what loaded.
    private func applySnapshot(_ snapshot: ProjectSnapshot,
                               originalURL: URL?) async -> Bool {
        await resetRuntimeForOpen()
        projectID = snapshot.manifest.projectID
        projectName = snapshot.manifest.name
        projectCreatedAt = snapshot.manifest.createdAt
        projectURL = originalURL
        graph = snapshot.workflow.asGraph()
        for node in graph.nodes.values { statuses[node.id] = .idle }
        for reference in snapshot.sources { sourceReferences[reference.id] = reference }
        for reference in snapshot.sources {
            guard graph.node(reference.id)?.kind == .input else { continue }
            let url = reference.path
            if !FileManager.default.fileExists(atPath: url.path) {
                sourceLoadStates[reference.id] = .missing
                statuses[reference.id] = .failed
                continue
            }
            if let stored = reference.fingerprint,
               let current = projectStore.fingerprint(of: url),
               stored != current {
                sourceLoadStates[reference.id] = .changed
            } else {
                sourceLoadStates[reference.id] = .loaded
            }
            do {
                let config = WorkspaceProjectIO.importConfig(from: reference.importConfiguration)
                let imported = try await dataEngine.importSource(url: url, config: config)
                try? await dataEngine.pin(handle: imported.result.handle)
                bindings[reference.id] = imported.result.handle
                sources.append(WorkspaceSource(
                    handle: imported.result.handle,
                    nodeID: reference.id,
                    name: reference.displayName,
                    schema: imported.result.schema,
                    rowCount: imported.result.rowCount,
                    columnCount: imported.result.columnCount,
                    isPartial: imported.result.report.isPartial,
                    sourceURL: url,
                    config: imported.result.settings,
                    report: imported.result.report
                ))
                statuses[reference.id] = imported.result.report.issues.isEmpty ? .succeeded : .succeededWithWarnings
            } catch {
                sourceLoadStates[reference.id] = .failed(error.localizedDescription)
                statuses[reference.id] = .failed
            }
        }
        await refreshIssues()
        return true
    }

    /// Reloads one source from its recorded path + settings and refreshes the
    /// fingerprint (clears `changed`). This is a data refresh, not a graph edit:
    /// it does not create an undo entry, and it rewrites the handle in every
    /// existing history snapshot so undo can never restore a released handle
    /// (gate P4 G4-01).
    public func reloadSource(_ nodeID: NodeID) async {
        guard let reference = sourceReferences[nodeID],
              FileManager.default.fileExists(atPath: reference.path.path) else {
            statusMessage = StatusMessage(kind: .warning, title: "Source file is missing.")
            return
        }
        do {
            let config = WorkspaceProjectIO.importConfig(from: reference.importConfiguration)
            let imported = try await dataEngine.importSource(url: reference.path, config: config)
            try? await dataEngine.pin(handle: imported.result.handle)
            if let old = bindings[nodeID] {
                await dataEngine.unpin(handle: old)
                await dataEngine.removeDataset(handle: old)
            }
            bindings[nodeID] = imported.result.handle
            let updatedSource = WorkspaceSource(
                handle: imported.result.handle,
                nodeID: nodeID,
                name: reference.displayName,
                schema: imported.result.schema,
                rowCount: imported.result.rowCount,
                columnCount: imported.result.columnCount,
                isPartial: imported.result.report.isPartial,
                sourceURL: reference.path,
                config: imported.result.settings,
                report: imported.result.report
            )
            if let index = sources.firstIndex(where: { $0.nodeID == nodeID }) {
                sources[index] = updatedSource
            } else {
                sources.append(updatedSource)
            }
            let updatedReference = SourceReference(
                id: nodeID,
                path: reference.path,
                displayName: reference.displayName,
                importConfiguration: WorkspaceProjectIO.importConfiguration(
                    from: imported.result.settings,
                    format: WorkspaceProjectIO.format(for: reference.path,
                                                      delimiter: imported.result.settings.delimiter)
                ),
                fingerprint: projectStore.fingerprint(of: reference.path)
            )
            sourceReferences[nodeID] = updatedReference
            history.replaceSource(updatedSource)
            history.replaceReference(updatedReference)
            sourceLoadStates[nodeID] = .loaded
            statuses[nodeID] = imported.result.report.issues.isEmpty ? .succeeded : .succeededWithWarnings
            let affected = graph.downstream(from: nodeID).union([nodeID])
            markStale(nodes: affected, change: .sourceFingerprintChanged(nodeID))
            documentDidChange(autosave: true)
            await refreshIssues()
        } catch {
            sourceLoadStates[nodeID] = .failed(error.localizedDescription)
            statusMessage = StatusMessage(kind: .error, title: "Could not reload the source.",
                                          detail: error.localizedDescription)
        }
    }

    /// Points a source at a new file (relink), then reloads it. Used by the
    /// "Locate…" action for missing sources (spec §4.1).
    public func relinkSource(_ nodeID: NodeID, to url: URL) async {
        guard var reference = sourceReferences[nodeID] else { return }
        guard FileManager.default.fileExists(atPath: url.path) else {
            statusMessage = StatusMessage(kind: .error, title: "That file does not exist.",
                                          detail: url.lastPathComponent)
            return
        }
        reference.path = url
        reference.displayName = url.lastPathComponent
        reference.fingerprint = projectStore.fingerprint(of: url)
        // Relinking may cross formats (e.g. a missing CSV source replaced by a
        // JSON export). Keep the persisted format vocabulary aligned with the
        // new file extension so reload dispatches through the right importer.
        reference.importConfiguration.format = WorkspaceProjectIO.format(
            for: url,
            delimiter: reference.importConfiguration.delimiter
        )
        sourceReferences[nodeID] = reference
        if var node = graph.node(nodeID) {
            node.title = url.lastPathComponent
            graph.updateNode(node)
        }
        await reloadSource(nodeID)
        documentDidChange(autosave: true)
    }

    // MARK: - Unsaved-change confirmation

    /// Returns true when it is safe to discard the current document (no dirty
    /// state, or the user explicitly chooses Discard). Used by New/Open and the
    /// menu-bar commands so no path silently drops edits.
    public func confirmDiscardUnsavedChanges() -> Bool {
        guard isDirty else { return true }
        if let discardConfirmationOverride { return discardConfirmationOverride() }
        let alert = NSAlert()
        alert.messageText = "Discard unsaved changes?"
        alert.informativeText = "The current flow has changes that are not saved to a project file."
        alert.addButton(withTitle: "Discard")
        alert.addButton(withTitle: "Cancel")
        alert.alertStyle = .warning
        return alert.runModal() == .alertFirstButtonReturn
    }

    /// Opening the saved file of the project that also has a pending recovery
    /// would discard that recovery. Ask explicitly instead of doing it silently
    /// (G4R2-04).
    private func confirmDiscardRecoveryForOpen() -> Bool {
        if let override = openWithoutRecoveryConfirmationOverride { return override() }
        let alert = NSAlert()
        alert.messageText = "A recovery version of this project exists."
        alert.informativeText = "Opening the saved version discards the autosaved recovery. Choose Cancel, then press Recover if you want the recovered edits instead."
        alert.addButton(withTitle: "Open Saved Version")
        alert.addButton(withTitle: "Cancel")
        alert.alertStyle = .warning
        return alert.runModal() == .alertFirstButtonReturn
    }

    // MARK: - Termination

    /// Close/quit guard (spec §8.2 "clearly indicate unsaved or recovery state";
    /// no silent data loss). Called from the app delegate.
    public func applicationShouldTerminate() -> NSApplication.TerminateReply {
        if !isDirty && pendingRecovery == nil {
            return .terminateNow
        }
        if runPhase == .running { cancelRun() }

        let alert = NSAlert()
        alert.messageText = "Save changes to \(projectDisplayName)?"
        alert.informativeText = isRecovered
            ? "This project was recovered after an unexpected exit."
            : "Your flow configuration has unsaved changes."
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Discard")
        alert.addButton(withTitle: "Cancel")
        alert.alertStyle = .warning

        switch alert.runModal() {
        case .alertFirstButtonReturn:
            let url = projectURL ?? Self.chooseSaveURL(defaultName: projectDisplayName)
            guard let url else { return .terminateCancel }
            Task { @MainActor [weak self] in
                guard let self else {
                    NSApp.reply(toApplicationShouldTerminate: false)
                    return
                }
                let saved = await self.saveProject(to: url,
                                                   name: url.deletingPathExtension().lastPathComponent)
                if saved { self.recoveryStore.clear(projectID: self.projectID) }
                NSApp.reply(toApplicationShouldTerminate: saved)
            }
            return .terminateLater
        case .alertSecondButtonReturn:
            // Explicit Discard removes the recovery copy too; a crash path
            // (no dialog) still leaves it for the next launch.
            recoveryStore.clear(projectID: projectID)
            pendingRecovery = nil
            isDirty = false
            return .terminateNow
        default:
            return .terminateCancel
        }
    }

    public static func chooseSaveURL(defaultName: String) -> URL? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "dataprep") ?? .data]
        panel.nameFieldStringValue = "\(defaultName).dataprep"
        panel.canCreateDirectories = true
        panel.title = "Save DataPrep Studio Project"
        panel.message = "The project stores the flow, source references, and import settings — not the data itself."
        return panel.runModal() == .OK ? panel.url : nil
    }

    public static func chooseDataSourceURL() -> URL? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = ["csv", "tsv", "json", "txt"].compactMap {
            UTType(filenameExtension: $0)
        }
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.title = "Locate Source File"
        panel.message = "Choose the CSV, TSV, or JSON file this source should use."
        return panel.runModal() == .OK ? panel.url : nil
    }

    public static func chooseOpenURL() -> URL? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "dataprep") ?? .data]
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.title = "Open DataPrep Studio Project"
        panel.message = "Choose a .dataprep project package."
        return panel.runModal() == .OK ? panel.url : nil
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
        recordHistory()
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
        if let url {
            sourceReferences[nodeID] = SourceReference(
                id: nodeID,
                path: url,
                displayName: name,
                importConfiguration: WorkspaceProjectIO.importConfiguration(
                    from: result.settings,
                    format: WorkspaceProjectIO.format(for: url, delimiter: result.settings.delimiter)
                ),
                fingerprint: projectStore.fingerprint(of: url)
            )
            sourceLoadStates[nodeID] = .loaded
        }
        selectNode(nodeID)
        documentDidChange(autosave: true)
        await refreshIssues()
        return nodeID
    }

    /// Replaces the current flow with a challenge's starting inputs as ONE
    /// undo step (P5-A2). Project identity is kept; the previous flow and its
    /// handles stay alive in history until it is evicted (so ⌘Z works).
    @discardableResult
    func replaceFlowForChallenge(
        _ inputs: [(imported: ImportResult, dataset: ChallengeDataset, url: URL)]
    ) async -> NodeID? {
        guard guardNotRunning(), !inputs.isEmpty else { return nil }
        recordHistory()
        autosaveTask?.cancel()
        autosaveTask = nil
        await execution.invalidateAll()

        graph = FlowGraph()
        bindings.removeAll()
        sources.removeAll()
        sourceReferences.removeAll()
        sourceLoadStates.removeAll()
        statuses.removeAll()
        results.removeAll()
        stale.removeAll()
        issues.removeAll()
        selection = nil
        draftNodeID = nil
        draftIsDirty = false
        previewOutcome = nil
        nodePreview = nil
        openWarnings = []
        statusMessage = nil

        var firstNode: NodeID?
        for (index, input) in inputs.enumerated() {
            try? await dataEngine.pin(handle: input.imported.handle)
            let nodeID = NodeID()
            let position = PointCodable(
                x: Self.canvasPadding,
                y: Self.canvasPadding + Double(index) * Self.autoLayoutGapY
            )
            let node = FlowNode(
                id: nodeID,
                title: input.dataset.nodeTitle,
                kind: .input,
                position: position
            )
            graph.addNode(node)
            bindings[nodeID] = input.imported.handle
            sources.append(WorkspaceSource(
                handle: input.imported.handle,
                nodeID: nodeID,
                name: input.dataset.nodeTitle,
                schema: input.imported.schema,
                rowCount: input.imported.rowCount,
                columnCount: input.imported.columnCount,
                isPartial: input.imported.report.isPartial,
                sourceURL: input.url,
                config: input.imported.settings,
                report: input.imported.report
            ))
            statuses[nodeID] = input.imported.report.issues.isEmpty
                ? .succeeded : .succeededWithWarnings
            sourceReferences[nodeID] = SourceReference(
                id: nodeID,
                path: input.url,
                displayName: input.dataset.nodeTitle,
                importConfiguration: WorkspaceProjectIO.importConfiguration(
                    from: input.imported.settings,
                    format: WorkspaceProjectIO.format(for: input.url,
                                                      delimiter: input.imported.settings.delimiter)
                ),
                fingerprint: projectStore.fingerprint(of: input.url)
            )
            sourceLoadStates[nodeID] = .loaded
            if firstNode == nil { firstNode = nodeID }
        }
        selectNode(firstNode)
        documentDidChange(autosave: true)
        await refreshIssues()
        return firstNode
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
        recordHistory()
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
        documentDidChange(autosave: true)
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
        let before = currentHistorySnapshot()
        let result = graph.connect(source: source, target: target)
        switch result {
        case .success:
            commitHistory(before)
            markStale(nodes: graph.downstream(from: target).union([target]), change: nil)
            connectingFrom = nil
            statusMessage = nil
            documentDidChange(autosave: true)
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
        recordHistory()
        graph.disconnect(source: source, target: target)
        let affected = graph.downstream(from: target).union([target])
        markStale(nodes: affected, change: nil)
        documentDidChange(autosave: true)
        Task { await refreshIssues() }
    }

    public func moveNode(_ nodeID: NodeID, to position: PointCodable) {
        guard var node = graph.node(nodeID) else { return }
        // A zero-delta update (e.g. a click that the DragGesture recognises
        // with a modifier held) must not invalidate the view again, or the
        // canvas can enter a render loop (HANG-1).
        guard node.position != position else { return }
        if draggingNodeID != nodeID {
            guard draggingNodeID == nil else { return }
            beginNodeDrag(nodeID)
        }
        node.position = position
        graph.updateNode(node)
        documentDidChange(autosave: false)
        // Display-only: MUST NOT invalidate results (GraphChange.positionChanged).
    }

    /// Starts one undoable drag transaction. A whole drag is one history entry
    /// and one autosave commit (spec §8.2: never autosave per pointer movement).
    public func beginNodeDrag(_ nodeID: NodeID) {
        guard draggingNodeID == nil else { return }
        draggingNodeID = nodeID
        recordHistory()
    }

    public func endNodeDrag() {
        guard draggingNodeID != nil else { return }
        draggingNodeID = nil
        documentDidChange(autosave: true)
    }

    public func renameNode(_ nodeID: NodeID, to title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, var node = graph.node(nodeID) else { return }
        guard trimmed != node.title else { return }
        recordHistory()
        node.title = trimmed
        graph.updateNode(node)
        if let index = sources.firstIndex(where: { $0.nodeID == nodeID }) {
            sources[index].name = trimmed
        }
        if var reference = sourceReferences[nodeID] {
            reference.displayName = trimmed
            sourceReferences[nodeID] = reference
        }
        documentDidChange(autosave: true)
        objectWillChange.send()
    }

    @discardableResult
    public func duplicateNode(_ nodeID: NodeID) -> NodeID? {
        guard guardNotRunning() else { return nil }
        guard let original = graph.node(nodeID), original.kind != .input else { return nil }
        recordHistory()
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
        documentDidChange(autosave: true)
        Task { await refreshIssues() }
        return copy.id
    }

    public func deleteNode(_ nodeID: NodeID) {
        guard guardNotRunning() else { return }
        guard graph.node(nodeID) != nil else { return }
        recordHistory()
        let downstream = graph.downstream(from: nodeID)
        graph.removeNode(nodeID)
        statuses.removeValue(forKey: nodeID)
        results.removeValue(forKey: nodeID)
        stale.remove(nodeID)
        stale.formUnion(downstream)
        for id in downstream where statuses[id] != nil { statuses[id] = .stale }
        // The handle is NOT released here: the undo history may restore the
        // node, and handles are references (no DataFrame duplication). It is
        // released when the last history reference is evicted, or on New/Open.
        bindings.removeValue(forKey: nodeID)
        sources.removeAll { $0.nodeID == nodeID }
        sourceReferences.removeValue(forKey: nodeID)
        sourceLoadStates.removeValue(forKey: nodeID)
        let executionEngine = execution
        Task { await executionEngine.invalidate(nodes: [nodeID]) }
        if selection == nodeID { selectNode(nil) }
        if connectingFrom == nodeID { connectingFrom = nil }
        documentDidChange(autosave: true)
        Task { await refreshIssues() }
    }

    public func toggleEnabled(_ nodeID: NodeID) {
        guard guardNotRunning() else { return }
        guard var node = graph.node(nodeID) else { return }
        recordHistory()
        node.isEnabled.toggle()
        graph.updateNode(node)
        let affected = graph.downstream(from: nodeID).union([nodeID])
        markStale(nodes: affected, change: nil)
        if !node.isEnabled {
            statuses[nodeID] = .disabled
        }
        documentDidChange(autosave: true)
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
        previewEpoch += 1
        previewTask?.cancel()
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

    // MARK: - Learning actions (P5-004)

    /// Toolbar toggle. Default OFF for a new session (Q6).
    public func toggleLearnerMode() {
        setLearnerModeEnabled(!learning.isLearnerModeEnabled)
    }

    public func setLearnerModeEnabled(_ enabled: Bool) {
        guard learning.setLearnerModeEnabled(enabled) else { return }
        if !enabled {
            // Turning learning aids off hides any card that Learn had opened
            // once; the header Learn button itself stays (ST-37).
            explicitlyOpenedLearningCardIDs.removeAll()
        }
        AccessibilityAnnouncer.announce(enabled ? "Learning aids on." : "Learning aids off.")
    }

    /// Header **Learn** action: opens the selected node's card without changing
    /// Learner Mode. It also clears a session dismissal and expands the card so
    /// one action always reveals the content.
    public func learnAboutSelectedNode() {
        guard let card = selectedConceptCard else { return }
        learning.reopenConceptCard(id: card.id)
        explicitlyOpenedLearningCardIDs.insert(card.id)
        expandedLearningCardIDs.insert(card.id)
        // The card lives at the top of Config; Learn from Preview/Diagnostics
        // must actually reveal it (it never commits or runs anything).
        inspectorTab = .config
        AccessibilityAnnouncer.announce("Concept card opened: \(card.title).")
    }

    /// Collapsed-row disclosure. Expanding also clears a dismissal (a dismissed
    /// card is not rendered, so this is the explicit re-open path as well).
    public func toggleLearningCardExpansion() {
        guard let card = selectedConceptCard else { return }
        if expandedLearningCardIDs.contains(card.id) {
            expandedLearningCardIDs.remove(card.id)
        } else {
            learning.reopenConceptCard(id: card.id)
            explicitlyOpenedLearningCardIDs.insert(card.id)
            expandedLearningCardIDs.insert(card.id)
        }
    }

    /// Session-only dismissal (Q7). The graph, the operation and Diagnostics are
    /// untouched; Learn re-opens the card.
    public func dismissLearningCard() {
        guard let card = selectedConceptCard else { return }
        learning.dismissConceptCard(id: card.id)
        expandedLearningCardIDs.remove(card.id)
        explicitlyOpenedLearningCardIDs.remove(card.id)
        AccessibilityAnnouncer.announce("Concept card dismissed. Learn reopens it.")
    }

    public func openLearnMore() {
        guard let card = selectedConceptCard else { return }
        learnMoreCard = card
    }

    public func closeLearnMore() {
        learnMoreCard = nil
    }

    /// Hides only the hint row; the diagnostic stays on the node badge and in
    /// the Diagnostics tab (design flow §4.2).
    public func dismissQualityHint() {
        guard let hint = selectedQualityHint else { return }
        learning.dismissHint(id: hint.id)
        AccessibilityAnnouncer.announce(
            "Quality hint dismissed. 1 hint available in the inspector header.")
    }

    /// Re-opens the dismissed hint. Never enables Learner Mode and never runs.
    public func reopenQualityHint() {
        guard let hint = selectedQualityHint else { return }
        learning.reopenHint(id: hint.id)
        AccessibilityAnnouncer.announce("Quality hint reopened.")
    }

    /// `Show details` moves to the existing Diagnostics tab (not a dialog, no
    /// operation/graph change).
    public func showQualityHintDetails() {
        inspectorTab = .diagnostics
        AccessibilityAnnouncer.announce("Showing Diagnostics for this step.")
    }

    public func updateDraft(_ mutate: (inout OperationDraft) -> Void) {
        previewEpoch += 1
        previewTask?.cancel()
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
        recordHistory()
        node.operation = operation
        graph.updateNode(node)
        savedDraft = draft
        draftIsDirty = false
        markStale(nodes: graph.downstream(from: nodeID).union([nodeID]),
                  change: .configurationChanged(nodeID))
        documentDidChange(autosave: true)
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
        previewEpoch += 1
        let epoch = previewEpoch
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
                    let outcome = PreviewOutcome(nodeID: nodeID, result: result, page: page, isDraft: true)
                    if !self.commitPreviewOutcome(outcome, nodeID: nodeID, epoch: epoch) {
                        // The selection/draft changed while the preview ran: do
                        // not leak its ad-hoc handle (G1C-08/G3C-07 race).
                        Task { await executionEngine.releasePreview(nodeID: nodeID) }
                    }
                }
            } catch {
                await MainActor.run {
                    guard let self else { return }
                    // A stale failure must not surface on a newer selection
                    // (same ABA class as the success path; gate P4 G4-15).
                    guard epoch == self.previewEpoch, self.draftNodeID == nodeID else { return }
                    self.isPreviewing = false
                    self.previewError = error.localizedDescription
                }
            }
        }
    }

    /// Commits a Preview-changes result only when it still belongs to the
    /// current selection and draft generation. Internal for the ABA regression
    /// test; production uses it from `previewChanges`.
    @discardableResult
    func commitPreviewOutcome(_ outcome: PreviewOutcome,
                              nodeID: NodeID,
                              epoch: Int) -> Bool {
        guard epoch == previewEpoch, draftNodeID == nodeID else { return false }
        previewOutcome = outcome
        inspectorTab = .preview
        return true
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
        resultEpoch &+= 1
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
        resultEpoch &+= 1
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
        // Provenance must be the pipeline's ancestors, not every source in the
        // project (gate P4 G4-07).
        let ancestors = graph.upstream(of: nodeID).union([nodeID])
        let originNames = sources.filter { ancestors.contains($0.nodeID) }.map(\.name)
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
            protectedSourceURLs: sources.compactMap(\.sourceURL),
            originSourceNames: originNames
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
        history.clear()
        canUndo = false
        canRedo = false
        isDirty = false
        lastSavedAt = nil
        lastAutosavedAt = nil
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
