// DataPrep Studio — Domain layer: pure models and rules.
// No SwiftUI dependency. No file I/O. No runtime execution state in these types.
//
// Spec references: DPS-SSD-001 §5.3 (domain model separation), §4.4–4.6 (operations).

import Foundation

// MARK: - Primitives

/// Codable point representation — never use platform geometry types as the
/// persistence contract (spec §5.3; confirmed by Phase 0 persistence spike).
public struct PointCodable: Hashable, Codable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public typealias NodeID = UUID

// MARK: - Node kinds and port rules

public enum NodeKind: String, Codable, CaseIterable, Sendable {
    case input
    case filter
    case selectColumns
    case stringCleanup
    case nullHandling
    case dedupe
    case typeConversion
    case splitColumn
    case join
    case union
    /// P5 (TASK-P5-001): Group By + aggregations (spec §4.7).
    case aggregate
    /// P5 (TASK-P5-002): selected columns become `name`/`value` rows (spec §4.7).
    case unpivot
    /// P6 (TASK-P6-002): long → wide; one column per distinct pivot value
    /// (spec §4.7, DEC-BRIEF-28).
    case pivot
    /// P6 (TASK-P6-011): append one calculated column evaluated row-wise from a
    /// deliberately small expression language (Release 1.x, DEC-BRIEF-26).
    case calculatedField
    case output

    /// Number of incoming connections required (nil = no constraint yet / node under construction).
    public var requiredInputCount: Int? {
        switch self {
        case .input: return 0
        case .join: return 2
        case .union: return 2 // MVP UI starts with two; engine supports ≥2 (spec §3.3)
        case .output, .filter, .selectColumns, .stringCleanup, .nullHandling,
             .dedupe, .typeConversion, .splitColumn, .aggregate, .unpivot, .pivot,
             .calculatedField: return 1
        }
    }

    /// Output nodes have no outgoing data connection (spec §3.3).
    public var mayHaveOutgoingConnections: Bool {
        switch self {
        case .output: return false
        default: return true
        }
    }

    /// Input nodes may not receive incoming connections.
    public var mayHaveIncomingConnections: Bool {
        switch self {
        case .input: return false
        default: return true
        }
    }
}

// MARK: - Operation configuration (typed, serializable, deterministic — spec §4.4)

public enum FilterOperator: String, Codable, CaseIterable, Sendable {
    case equals, notEquals
    case contains, startsWith, endsWith
    case greaterThan, greaterThanOrEqual, lessThan, lessThanOrEqual
    case isNull, isNotNull, isEmpty, isNotEmpty
}

public enum ColumnType: String, Codable, CaseIterable, Sendable {
    case string, integer, decimal, boolean, date, datetime
}

/// Column specification in a dataset schema.
public struct ColumnSpec: Hashable, Codable, Sendable {
    public var name: String
    public var type: ColumnType
    public var originalName: String
    public var nullable: Bool

    public init(name: String, type: ColumnType, originalName: String? = nil, nullable: Bool = true) {
        self.name = name
        self.type = type
        self.originalName = originalName ?? name
        self.nullable = nullable
    }
}

public enum InvalidValuePolicy: String, Codable, CaseIterable, Sendable {
    case keepOriginal
    case convertToNull
    case rejectOperation
}

public enum KeepStrategy: String, Codable, CaseIterable, Sendable {
    case first, last
}

public enum CleanupMode: String, Codable, CaseIterable, Sendable {
    case trim
    case collapseWhitespace
    case uppercase
    case lowercase
    case titleCase
}

public enum NullPolicy: Hashable, Codable, Sendable {
    case keep
    case replace(value: String)
    case removeRows
}

/// Persisted join vocabulary (schema v5 adds `right`/`full`).
///
/// `right` keeps every right row (unmatched rows get NULL left columns) and
/// `full` keeps every row from both inputs. NULL keys never match, duplicate
/// keys still produce pairs, and the output order is deterministic: matched
/// pairs in left order, then right-only rows in right order (Q-C5).
public enum JoinKind: String, Codable, CaseIterable, Sendable {
    case inner, left, right, full
}

public struct JoinKeyPair: Hashable, Codable, Sendable {
    public var leftColumn: String
    public var rightColumn: String

    public init(leftColumn: String, rightColumn: String) {
        self.leftColumn = leftColumn
        self.rightColumn = rightColumn
    }
}

// MARK: - Aggregation configuration (P5, spec §4.7)

/// Aggregate functions supported by the P5 engine.
///
/// `countStar` is `count(*)`: it takes no column and counts every row in the
/// group. Every other function needs an explicit column. Raw values are the
/// persisted project vocabulary (schema v3) and must not change silently.
public enum AggregateFunction: String, Codable, CaseIterable, Sendable {
    case countStar
    case count
    case countDistinct
    case sum
    case average
    case min
    case max

    /// User-facing name (short; used in messages and summaries).
    public var displayName: String {
        switch self {
        case .countStar: return "count(*)"
        case .count: return "count"
        case .countDistinct: return "count distinct"
        case .sum: return "sum"
        case .average: return "average"
        case .min: return "min"
        case .max: return "max"
        }
    }

    /// Prefix of the derived output column name (`sum` + `total` → `sum_total`).
    public var outputPrefix: String {
        switch self {
        case .countStar: return "count"
        case .count: return "count"
        case .countDistinct: return "count_distinct"
        case .sum: return "sum"
        case .average: return "avg"
        case .min: return "min"
        case .max: return "max"
        }
    }
}

/// One aggregation inside an aggregate step.
///
/// `column` is `nil` only for `countStar`; every other function requires a
/// non-empty column name. Codable keeps the persisted shape stable (nil is
/// omitted from JSON by Swift's synthesized encoder).
public struct AggregateMeasure: Hashable, Codable, Sendable {
    public var function: AggregateFunction
    public var column: String?

    public init(function: AggregateFunction, column: String? = nil) {
        self.function = function
        self.column = column
    }

    public var displayName: String {
        switch function {
        case .countStar: return "count(*)"
        default: return "\(function.displayName)(\(column ?? ""))"
        }
    }
}

/// Every operation is a typed, serializable configuration. Operations must be
/// deterministic for the same input snapshot and configuration (spec §4.4).
public enum Operation: Hashable, Codable, Sendable {
    case filter(column: String, op: FilterOperator, value: String)
    case selectColumns(columns: [String])
    case stringCleanup(column: String, modes: [CleanupMode])
    case nullHandling(column: String, policy: NullPolicy)
    /// Empty `keyColumns` means compare on all columns (spec §4.4 Deduplication).
    case dedupe(keyColumns: [String], keep: KeepStrategy)
    case typeConversion(column: String, targetType: ColumnType,
                        invalidPolicy: InvalidValuePolicy, dateFormat: String?)
    case splitColumn(column: String, delimiter: String, outputNames: [String])
    /// Join keys are column-name pairs; the right input comes through an edge, not config.
    case join(kind: JoinKind, keys: [JoinKeyPair])
    /// MVP default is exact name matching (spec §4.6).
    case union(matchByNameExact: Bool)
    /// Group By one or more columns, then compute aggregations per group
    /// (spec §4.7; schema v3). Group order and output naming are deterministic
    /// — see `AggregatePlan`.
    case aggregate(groupBy: [String], measures: [AggregateMeasure])
    /// Unpivot selected columns into `nameColumn`/`valueColumn` rows
    /// (spec §4.7; schema v4). Output order, naming and type fallback are
    /// deterministic — see `UnpivotPlan`.
    case unpivot(columns: [String], nameColumn: String, valueColumn: String)
    /// Pivot long → wide: one output row per distinct `keyColumns` combination,
    /// one output column per distinct non-NULL `pivotColumn` value, each cell the
    /// `measure` over the matching rows. `valueColumn` is nil only for
    /// `count(*)`. Names/types/order are defined by `PivotPlan`
    /// (DEC-BRIEF-28: sorted columns, NULL rules, 1..n keys, limits).
    case pivot(
        keyColumns: [String],
        pivotColumn: String,
        valueColumn: String?,
        measure: AggregateMeasure
    )
    /// Append one derived column: evaluate `expression` row-wise and store the
    /// result under `name` (spec Release 1.x; schema v8; DEC-BRIEF-26).
    ///
    /// `expression` is persisted as the original text, not an AST, so older
    /// builds keep it displayable and it is revalidated on every open.
    /// Semantics (types, NULLs, errors, limits) live in `CalculatedFieldPlan`.
    case calculatedField(name: String, expression: String)
}

// MARK: - Graph elements

public struct FlowNode: Hashable, Codable, Identifiable, Sendable {
    public let id: NodeID
    public var title: String
    public var kind: NodeKind
    public var position: PointCodable
    public var operation: Operation?
    public var isEnabled: Bool

    public init(id: NodeID = UUID(), title: String, kind: NodeKind,
                position: PointCodable = PointCodable(x: 0, y: 0),
                operation: Operation? = nil, isEnabled: Bool = true) {
        self.id = id
        self.title = title
        self.kind = kind
        self.position = position
        self.operation = operation
        self.isEnabled = isEnabled
    }
}

/// Edge dengan port ID (Spek §5.3): `sourcePortID`/`targetPortID` membuat
/// port berganda (input kiri/kanan `join`) dapat direpresentasikan dan
/// divalidasi. Keputusan DEC-BRIEF-5: field ditambahkan dengan skema TETAP v1
/// (belum ada proyek di lapangan); decoder menerima file lama tanpa port ID
/// lewat nilai default.
public struct FlowEdge: Hashable, Codable, Identifiable, Sendable {
    public static let defaultSourcePort = "out"
    public static let defaultTargetPort = "in-0"

    public var id: String { "\(source.uuidString)/\(sourcePortID)->\(target.uuidString)/\(targetPortID)" }
    public let source: NodeID
    public let target: NodeID
    public var sourcePortID: String
    public var targetPortID: String

    public init(source: NodeID, target: NodeID) {
        self.init(source: source, sourcePortID: FlowEdge.defaultSourcePort,
                  target: target, targetPortID: FlowEdge.defaultTargetPort)
    }

    public init(source: NodeID, sourcePortID: String,
                target: NodeID, targetPortID: String) {
        self.source = source
        self.target = target
        self.sourcePortID = sourcePortID
        self.targetPortID = targetPortID
    }

    // Decoder toleran: file v1 awal (sebelum DEC-BRIEF-5) tidak punya port ID.
    private enum CodingKeys: String, CodingKey {
        case source, target, sourcePortID, targetPortID
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        source = try c.decode(NodeID.self, forKey: .source)
        target = try c.decode(NodeID.self, forKey: .target)
        sourcePortID = try c.decodeIfPresent(String.self, forKey: .sourcePortID)
            ?? FlowEdge.defaultSourcePort
        targetPortID = try c.decodeIfPresent(String.self, forKey: .targetPortID)
            ?? FlowEdge.defaultTargetPort
    }
}

// MARK: - Runtime execution status (NOT part of persistent project config)

/// Runtime-only vocabulary shared with the execution engine and UI.
/// These values are never serialized into project configuration (spec §5.3).
public enum NodeExecutionStatus: String, Sendable {
    case idle
    case queued
    case running
    case succeeded
    case succeededWithWarnings
    case failed
    case cancelled
    case stale
    case disabled
}
