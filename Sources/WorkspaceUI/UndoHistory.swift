// DataPrep Studio — undo/redo history (TASK-P4-001).
//
// A history entry stores only durable graph configuration, source METADATA
// (the `ResultHandle` values are opaque references), and selection. It never
// stores a DataFrame: `WorkspaceSource.handle` is a UUID-sized value and the
// data itself stays owned by `DataEngine` (spec §8.2 "Undo/redo MUST NOT
// require storing duplicate full DataFrames").
//
// Limit rationale: 100 entries is a bounded UI-history constant chosen for P4
// (configurable); every entry is tiny (WorkflowDocument + source metadata), so
// memory does not scale with dataset size. Recorded as DEC-BRIEF-21 for owner
// ratification rather than hidden as a magic number.

import Foundation
import Domain
import DataEngine
import Persistence

public struct WorkspaceHistorySnapshot: Equatable, Sendable {
    public var workflow: WorkflowDocument
    public var sources: [WorkspaceSource]
    public var sourceReferences: [NodeID: SourceReference]
    public var selection: NodeID?

    public init(workflow: WorkflowDocument,
                sources: [WorkspaceSource],
                sourceReferences: [NodeID: SourceReference] = [:],
                selection: NodeID?) {
        self.workflow = workflow
        self.sources = sources
        self.sourceReferences = sourceReferences
        self.selection = selection
    }
}

public struct WorkspaceHistory: Sendable {
    public static let defaultLimit = 100

    public let limit: Int
    public private(set) var undoStack: [WorkspaceHistorySnapshot] = []
    public private(set) var redoStack: [WorkspaceHistorySnapshot] = []

    public init(limit: Int = WorkspaceHistory.defaultLimit) {
        self.limit = max(1, limit)
    }

    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }

    /// Pushes `snapshot` as the state BEFORE a mutation. Clears redo.
    /// Returns the evicted snapshot when the limit is exceeded.
    @discardableResult
    public mutating func record(_ snapshot: WorkspaceHistorySnapshot) -> WorkspaceHistorySnapshot? {
        undoStack.append(snapshot)
        redoStack.removeAll()
        guard undoStack.count > limit else { return nil }
        return undoStack.removeFirst()
    }

    /// Returns the state to restore for Undo and pushes `current` onto redo.
    public mutating func undo(current: WorkspaceHistorySnapshot) -> WorkspaceHistorySnapshot? {
        guard let target = undoStack.popLast() else { return nil }
        redoStack.append(current)
        return target
    }

    /// Returns the state to restore for Redo and pushes `current` onto undo.
    public mutating func redo(current: WorkspaceHistorySnapshot) -> WorkspaceHistorySnapshot? {
        guard let target = redoStack.popLast() else { return nil }
        undoStack.append(current)
        return target
    }

    public mutating func clear() {
        undoStack.removeAll()
        redoStack.removeAll()
    }

    /// Handles referenced by any history entry or by the live document. Used to
    /// release source datasets only after the last reference disappears.
    /// Refresh one source (and its handle) in every stored snapshot after a
    /// Reload/Locate. Without this, an older undo entry would point at a handle
    /// the engine has already released (gate P4 G4-01).
    public mutating func replaceSource(_ source: WorkspaceSource) {
        for index in undoStack.indices {
            replace(source, in: &undoStack[index])
        }
        for index in redoStack.indices {
            replace(source, in: &redoStack[index])
        }
    }

    public mutating func replaceReference(_ reference: SourceReference) {
        for index in undoStack.indices {
            undoStack[index].sourceReferences[reference.id] = reference
        }
        for index in redoStack.indices {
            redoStack[index].sourceReferences[reference.id] = reference
        }
    }

    private func replace(_ source: WorkspaceSource,
                         in snapshot: inout WorkspaceHistorySnapshot) {
        if let index = snapshot.sources.firstIndex(where: { $0.nodeID == source.nodeID }) {
            snapshot.sources[index] = source
        }
    }

    /// Every handle referenced by history (including entries about to be
    /// cleared). Used by New/Open to release deleted-source datasets.
    public var allHandles: Set<ResultHandle> {
        var handles = Set<ResultHandle>()
        for snapshot in undoStack + redoStack {
            handles.formUnion(snapshot.sources.map(\.handle))
        }
        return handles
    }

    public func referencedHandles(live: [WorkspaceSource]) -> Set<ResultHandle> {
        var handles = Set(live.map(\.handle))
        for snapshot in undoStack + redoStack {
            handles.formUnion(snapshot.sources.map(\.handle))
        }
        return handles
    }
}
