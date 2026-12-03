// DataPrep Studio — LearningTests (P5): TASK-P5-003 shared fixtures.
// In-memory DataFrame fixtures only (no file I/O, no UI). The helpers map REAL
// ExecutionDiagnostic/GraphIssue values into the Learning boundary type so the
// content/hint contract is validated against the engine, not against copies.

import Foundation
import XCTest
import TabularData
import Domain
import DataEngine
import Execution
import Learning

// MARK: - Typed fixtures

enum LearningTestColumn {
    case strings(String, [String?])
    case integers(String, [Int?])
    case decimals(String, [Double?])
    case booleans(String, [Bool?])
    case dates(String, [Date?])

    var name: String {
        switch self {
        case .strings(let name, _),
             .integers(let name, _),
             .decimals(let name, _),
             .booleans(let name, _),
             .dates(let name, _):
            return name
        }
    }

    var type: ColumnType {
        switch self {
        case .strings: return .string
        case .integers: return .integer
        case .decimals: return .decimal
        case .booleans: return .boolean
        case .dates: return .date
        }
    }

    func append(to frame: inout DataFrame) {
        switch self {
        case .strings(let name, let values):
            frame.append(column: Column<String>(name: name, contents: values))
        case .integers(let name, let values):
            frame.append(column: Column<Int>(name: name, contents: values))
        case .decimals(let name, let values):
            frame.append(column: Column<Double>(name: name, contents: values))
        case .booleans(let name, let values):
            frame.append(column: Column<Bool>(name: name, contents: values))
        case .dates(let name, let values):
            frame.append(column: Column<Date>(name: name, contents: values))
        }
    }
}

/// Stores an in-memory DataFrame directly in DataEngine (no CSV, no disk).
func makeLearningHandle(_ engine: DataEngine, _ columns: [LearningTestColumn]) async -> ResultHandle {
    var frame = DataFrame()
    var schema: [ColumnSpec] = []
    for column in columns {
        column.append(to: &frame)
        schema.append(ColumnSpec(name: column.name, type: column.type))
    }
    return await engine.storeDataset(
        frame: frame,
        schema: schema,
        columnOrder: schema.map(\.name)
    )
}

func makeLearningNode(
    _ kind: NodeKind,
    title: String? = nil,
    operation: Domain.Operation? = nil,
    enabled: Bool = true
) -> FlowNode {
    FlowNode(
        title: title ?? kind.rawValue,
        kind: kind,
        operation: operation,
        isEnabled: enabled
    )
}

func makeLearningGraph(
    nodes: [FlowNode],
    edges: [(source: NodeID, target: NodeID)] = []
) -> FlowGraph {
    var graph = FlowGraph()
    for node in nodes { graph.addNode(node) }
    for edge in edges {
        graph.addEdgeUnsafe(source: edge.source, target: edge.target)
    }
    return graph
}

func utcDate(_ year: Int, _ month: Int, _ day: Int) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? TimeZone.current
    let components = DateComponents(
        calendar: calendar,
        timeZone: TimeZone(secondsFromGMT: 0),
        year: year,
        month: month,
        day: day
    )
    return calendar.date(from: components) ?? Date(timeIntervalSince1970: 0)
}

/// Typed, optional-preserving column read (nil is NULL; "" is empty text).
func learningColumnValues<T>(
    _ type: T.Type,
    engine: DataEngine,
    handle: ResultHandle,
    column: String
) async throws -> [T?] {
    let (frame, _, _, _) = try await engine.dataset(handle: handle)
    guard frame.containsColumn(column) else { return [] }
    let anyColumn = frame[column]
    return (0..<frame.rows.count).map { index in
        anyColumn[index] as? T
    }
}

// MARK: - Engine execution

func runLearningOperation(
    _ operation: Domain.Operation,
    on handle: ResultHandle,
    engine: DataEngine
) async throws -> NodeExecutionResult {
    let execution = ExecutionEngine(dataEngine: engine)
    return try await execution.executeOperation(operation, on: handle, nodeID: UUID())
}

// MARK: - Diagnostic boundary mapping

func learningSeverity(_ severity: ExecutionDiagnostic.Severity) -> QualityHint.Severity {
    switch severity {
    case .info: return .info
    case .warning: return .warning
    case .error: return .error
    }
}

func learningSeverity(_ severity: GraphIssue.Severity) -> QualityHint.Severity {
    switch severity {
    case .warning: return .warning
    case .error: return .error
    }
}

/// Maps a real engine diagnostic into the Learning boundary snapshot.
func learningDiagnostic(
    from diagnostic: ExecutionDiagnostic,
    nodeID: NodeID,
    basis: QualityHint.Basis = .exact,
    basisDetail: String? = nil
) -> QualityDiagnostic {
    QualityDiagnostic(
        diagnosticID: diagnostic.id,
        code: diagnostic.code,
        severity: learningSeverity(diagnostic.severity),
        message: diagnostic.message,
        column: diagnostic.column,
        nodeID: nodeID,
        basis: basis,
        basisDetail: basisDetail
    )
}

/// Maps a real graph/configuration issue into the Learning boundary snapshot.
func learningDiagnostic(
    from issue: GraphIssue,
    basis: QualityHint.Basis = .exact,
    basisDetail: String? = nil
) -> QualityDiagnostic {
    QualityDiagnostic(
        diagnosticID: issue.id,
        code: issue.code,
        severity: learningSeverity(issue.severity),
        message: issue.message,
        column: nil,
        nodeID: issue.nodeID,
        basis: basis,
        basisDetail: basisDetail
    )
}

// MARK: - JSON helper (read-only assertions)

func encodedJSON<T: Encodable>(_ value: T) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    return try encoder.encode(value)
}
