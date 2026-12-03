// DataPrep Studio — Learning (P5): TASK-P5-003 quality hints.
// Spec references: DPS-SSD-001 §7.1 (quality diagnostics), §7.2 (statistical
// basis), §7.3 (Learner Mode). Design reference: docs/design/p5/flow.md §4.2
// and §5.5.
//
// A quality hint is a READ-ONLY explanation of an existing diagnostic. The
// mapper takes a value snapshot (code/severity/message/column) and never calls
// the engine, never mutates an `Operation`, and never applies anything. The
// engine message is preserved verbatim; known codes get plain-language copy,
// unknown codes get an explicit fallback that still shows code and message
// (unknown issues are never swallowed).
//
// This target depends on Domain only: ExecutionDiagnostic and GraphIssue are
// mapped to `QualityDiagnostic` at the UI boundary (the test target does that
// against the real engine).

import Foundation
import Domain

/// A quality hint ready for display. Immutable value type.
public struct QualityHint: Hashable, Sendable, Identifiable {

    public enum Severity: String, CaseIterable, Sendable {
        case info
        case warning
        case error
    }

    /// Evidence basis required by §7.2. Always rendered as explicit text.
    public enum Basis: String, CaseIterable, Sendable {
        case exact
        case sampled
        case heuristic
    }

    /// Stable identity for dismissal. Derived from the source diagnostic id
    /// when one is supplied, otherwise from node + code + column.
    public let id: String
    /// Machine-readable engine code, preserved unchanged.
    public let code: String
    public let severity: Severity
    /// Short plain-language heading.
    public let title: String
    /// The engine message, preserved verbatim (never rewritten or dropped).
    public let message: String
    /// Plain-language explanation of what the code means.
    public let explanation: String
    /// Suggested next step (spec §7.3); nil only if there is genuinely none.
    public let suggestedAction: String?
    /// Column referenced by the diagnostic, when present.
    public let column: String?
    /// Evidence/calculation basis (§7.2).
    public let basis: Basis
    /// Optional sampled-row detail, e.g. "2,000 rows".
    public let basisDetail: String?
    /// True when the code has no dedicated learning copy. The fallback still
    /// carries code, severity and the original message.
    public let isFallback: Bool

    public init(
        id: String,
        code: String,
        severity: Severity,
        title: String,
        message: String,
        explanation: String,
        suggestedAction: String?,
        column: String?,
        basis: Basis,
        basisDetail: String?,
        isFallback: Bool
    ) {
        self.id = id
        self.code = code
        self.severity = severity
        self.title = title
        self.message = message
        self.explanation = explanation
        self.suggestedAction = suggestedAction
        self.column = column
        self.basis = basis
        self.basisDetail = basisDetail
        self.isFallback = isFallback
    }

    /// Explicit evidence label (§7.2). Never icon-only.
    public var basisLabel: String {
        switch basis {
        case .exact:
            return "Basis: exact scan"
        case .sampled:
            if let basisDetail, !basisDetail.isEmpty {
                return "Basis: sampled (\(basisDetail))"
            }
            return "Basis: sampled scan"
        case .heuristic:
            return "Basis: heuristic"
        }
    }
}

/// Value snapshot of one diagnostic at the learning boundary. It deliberately
/// mirrors the fields of `ExecutionDiagnostic`/`GraphIssue` without importing
/// Execution into the production target.
public struct QualityDiagnostic: Hashable, Sendable {

    /// Source diagnostic id when available (engine diagnostics are node-scoped
    /// and unique). Used for stable hint identity; optional.
    public let diagnosticID: String?
    public let code: String
    public let severity: QualityHint.Severity
    public let message: String
    public let column: String?
    public let nodeID: UUID?
    public let basis: QualityHint.Basis
    public let basisDetail: String?

    public init(
        diagnosticID: String? = nil,
        code: String,
        severity: QualityHint.Severity,
        message: String,
        column: String? = nil,
        nodeID: UUID? = nil,
        basis: QualityHint.Basis = .exact,
        basisDetail: String? = nil
    ) {
        self.diagnosticID = diagnosticID
        self.code = code
        self.severity = severity
        self.message = message
        self.column = column
        self.nodeID = nodeID
        self.basis = basis
        self.basisDetail = basisDetail
    }
}

/// Pure diagnostic → hint mapping. No engine calls, no mutation.
public enum QualityHintMapper {

    /// Engine codes with dedicated learning copy (P5-001/P5-002 final codes).
    public static let knownCodes: [String] = [
        "aggregate.emptyInput",
        "aggregate.nullGroupKeys",
        "aggregate.nullMeasure",
        "aggregate.overflow",
        "unpivot.mixedTypes",
        "unpivot.emptyInput"
    ]

    public static func isKnown(code: String) -> Bool {
        knownCodes.contains(code)
    }

    /// Map one diagnostic/value snapshot to a hint. Total: unknown codes get a
    /// fallback hint rather than being dropped.
    public static func hint(for diagnostic: QualityDiagnostic) -> QualityHint {
        let copy = copy(for: diagnostic.code)
        return QualityHint(
            id: hintID(for: diagnostic),
            code: diagnostic.code,
            severity: diagnostic.severity,
            title: copy?.title ?? "Issue in this step",
            message: diagnostic.message,
            explanation: copy?.explanation
                ?? "The engine reported '\(diagnostic.code)'. No dedicated learning explanation "
                + "is available yet; Diagnostics keeps the original code and message.",
            suggestedAction: copy?.action ?? "Open Diagnostics for the full message and code.",
            column: diagnostic.column,
            basis: diagnostic.basis,
            basisDetail: diagnostic.basisDetail,
            isFallback: copy == nil
        )
    }

    /// Map diagnostics in order. Order is preserved; nothing is deduplicated
    /// here (the UI shows at most one hint per node, design flow §4.2).
    public static func hints(for diagnostics: [QualityDiagnostic]) -> [QualityHint] {
        diagnostics.map { hint(for: $0) }
    }

    // MARK: - Copy table

    private struct Copy {
        let title: String
        let explanation: String
        let action: String
    }

    private static func copy(for code: String) -> Copy? {
        switch code {
        case "aggregate.emptyInput":
            return Copy(
                title: "Empty input",
                explanation: "The input has 0 rows, so the output has 0 rows. Aggregate does not "
                    + "invent a global row for an empty input.",
                action: "Check that the upstream step produced rows before running Aggregate."
            )
        case "aggregate.nullGroupKeys":
            return Copy(
                title: "NULL group keys",
                explanation: "NULL is its own group key. Rows with a NULL value in a Group by "
                    + "column are kept as their own groups; they are not dropped and empty text is not NULL.",
                action: "Choose a key column without NULLs if those groups should not appear."
            )
        case "aggregate.nullMeasure":
            return Copy(
                title: "A measure is NULL for every group",
                explanation: "sum, average, min and max ignore NULL. A measure with no non-NULL "
                    + "values is NULL, not 0.",
                action: "Check the source column or choose a different measure."
            )
        case "aggregate.overflow":
            return Copy(
                title: "Integer sum overflow",
                explanation: "Summing an integer column exceeded the integer range. The step failed "
                    + "and no partial result was kept; it never wraps around.",
                action: "Convert the column to decimal before summing."
            )
        case "unpivot.mixedTypes":
            return Copy(
                title: "Mixed types stored as string",
                explanation: "The selected columns have different types, so the whole value column "
                    + "is stored as string. This is an explicit fallback, not a silent lossy cast; "
                    + "dates use ISO 8601 UTC and booleans use true/false.",
                action: "Select columns of one type if a typed value column is required."
            )
        case "unpivot.emptyInput":
            return Copy(
                title: "Empty input",
                explanation: "The input has 0 rows, so the unpivot produced 0 rows. No synthetic "
                    + "rows are added.",
                action: "Check that the upstream step produced rows before running Unpivot."
            )
        default:
            return nil
        }
    }

    // MARK: - Identity

    /// Stable, deterministic hint id. Source diagnostic ids already contain the
    /// node scope; the fallback is explicit so two nodes never collide.
    private static func hintID(for diagnostic: QualityDiagnostic) -> String {
        if let diagnosticID = diagnostic.diagnosticID, !diagnosticID.isEmpty {
            return "hint/\(diagnosticID)"
        }
        let node = diagnostic.nodeID?.uuidString ?? "graph"
        let column = diagnostic.column ?? ""
        return "hint/\(node)/\(diagnostic.code)/\(column)"
    }
}
