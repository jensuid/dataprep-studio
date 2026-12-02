// DataPrep Studio — ExecutionTests (P3): TASK-P3-001.
// Shared helpers: in-memory DataFrames only (no file I/O), typed column
// fixtures, graph builders, and value readers.
//
// SOURCE SAFETY: this target never writes to disk. Handles are created with
// DataEngine.storeDataset and inspected through DataEngine.dataset/preview.

import Foundation
import XCTest
import TabularData
import Domain
import DataEngine
import Execution

typealias DataOperation = Domain.Operation

// MARK: - Typed fixtures

enum TestColumn {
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

    var count: Int {
        switch self {
        case .strings(_, let values): return values.count
        case .integers(_, let values): return values.count
        case .decimals(_, let values): return values.count
        case .booleans(_, let values): return values.count
        case .dates(_, let values): return values.count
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

/// Stores a DataFrame directly in DataEngine (no CSV, no disk).
func makeHandle(_ engine: DataEngine, _ columns: [TestColumn]) async -> ResultHandle {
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

/// Typed, optional-preserving column read. `nil` is NULL; `""` is empty text.
func columnValues<T>(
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

func rowCount(_ engine: DataEngine, _ handle: ResultHandle) async throws -> Int {
    try await engine.rowCount(for: handle)
}

// MARK: - Graph helpers

func makeNode(
    _ kind: NodeKind,
    title: String? = nil,
    operation: DataOperation? = nil,
    enabled: Bool = true
) -> FlowNode {
    FlowNode(
        title: title ?? kind.rawValue,
        kind: kind,
        operation: operation,
        isEnabled: enabled
    )
}

func makeGraph(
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

// MARK: - Dates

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

// MARK: - Assertions

func assertThrowsExecutionError<T>(
    file: StaticString = #filePath,
    line: UInt = #line,
    _ check: (ExecutionError) -> Bool,
    _ expression: () async throws -> T
) async {
    do {
        _ = try await expression()
        XCTFail("Expected ExecutionError", file: file, line: line)
    } catch let error as ExecutionError {
        XCTAssertTrue(check(error), "Unexpected ExecutionError: \(error)", file: file, line: line)
    } catch {
        XCTFail("Expected ExecutionError, got \(error)", file: file, line: line)
    }
}

// MARK: - Operation convenience

func runOperation(
    _ operation: DataOperation,
    on handle: ResultHandle,
    engine: DataEngine
) async throws -> NodeExecutionResult {
    let execution = ExecutionEngine(dataEngine: engine)
    return try await execution.executeOperation(operation, on: handle, nodeID: UUID())
}

func runOperation(
    _ operation: DataOperation,
    on handles: [ResultHandle],
    engine: DataEngine
) async throws -> NodeExecutionResult {
    let execution = ExecutionEngine(dataEngine: engine)
    return try await execution.executeOperation(operation, on: handles, nodeID: UUID())
}

/// Async-friendly wrapper because XCTest autoclosures cannot `await`.
func assertColumnValues<T: Equatable>(
    _ type: T.Type,
    engine: DataEngine,
    handle: ResultHandle,
    column: String,
    equals expected: [T?],
    file: StaticString = #filePath,
    line: UInt = #line
) async throws {
    let actual = try await columnValues(type, engine: engine, handle: handle, column: column)
    XCTAssertEqual(actual, expected, file: file, line: line)
}
