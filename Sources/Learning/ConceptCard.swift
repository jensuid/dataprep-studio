// DataPrep Studio — Learning (P5): TASK-P5-003.
// Spec references: DPS-SSD-001 §7.3 (Learner Mode), §3.4 (inspector), §4.7
// (Aggregate/Unpivot). Design reference: docs/design/p5/flow.md §4.1 and §5.4.
//
// This target is model-only: no SwiftUI, no DataEngine, no Execution, no file
// I/O and no network. It depends on Domain only. A concept card is immutable
// content; showing, dismissing or reopening it never applies an operation.
//
// Content is deliberately keyed by NodeKind AND reachable from Operation. The
// operation→kind switch in `ConceptCardCatalog.kind(for:)` is exhaustive, so
// adding a new `Operation` case breaks the build here instead of letting the
// learning copy drift silently. The text is written against the FINAL engine
// contracts:
//   Aggregate  docs/phase-5/p5-001-aggregate.md §2
//   Unpivot    docs/phase-5/p5-002-unpivot.md §2

import Foundation
import Domain

/// One learner concept card (spec §7.3: what / why / before-after / caution /
/// optional Learn more, plus an estimated reading time).
public struct ConceptCard: Hashable, Sendable, Identifiable {

    /// Small before/after illustration. The values are static examples from
    /// the Phase 0 fixture, never a live engine result (design C4 / flow §5.4).
    public struct BeforeAfter: Hashable, Sendable {
        public let before: String
        public let after: String
        public let caption: String

        public init(before: String, after: String, caption: String) {
            self.before = before
            self.after = after
            self.caption = caption
        }
    }

    /// "Learn more" reference. `reference` is a stable local document anchor
    /// that the UI can resolve; `body` is the longer in-app explanation. No
    /// network request is ever made.
    public struct LearnMore: Hashable, Sendable {
        public let title: String
        public let reference: String
        public let body: String

        public init(title: String, reference: String, body: String) {
            self.title = title
            self.reference = reference
            self.body = body
        }
    }

    /// Stable identity used by `LearningState` dismissal. It is content-scoped
    /// (not node-scoped): the same card is explained identically for every node
    /// of that kind.
    public let id: String
    public let kind: NodeKind
    public let title: String
    /// One-line purpose, used in the collapsed card row.
    public let summary: String
    public let what: String
    public let why: String
    public let beforeAfter: BeforeAfter
    public let caution: String
    public let learnMore: LearnMore
    /// Rough reading estimate for the collapsed-row meta label (design: "40 sec").
    public let estimatedReadSeconds: Int
    /// True for the per-kind generic fallback used outside Aggregate/Unpivot.
    public let isGenericFallback: Bool

    public init(
        id: String,
        kind: NodeKind,
        title: String,
        summary: String,
        what: String,
        why: String,
        beforeAfter: BeforeAfter,
        caution: String,
        learnMore: LearnMore,
        estimatedReadSeconds: Int,
        isGenericFallback: Bool
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.summary = summary
        self.what = what
        self.why = why
        self.beforeAfter = beforeAfter
        self.caution = caution
        self.learnMore = learnMore
        self.estimatedReadSeconds = estimatedReadSeconds
        self.isGenericFallback = isGenericFallback
    }

    /// Collapsed-row meta label ("40 sec"). Kept deterministic and local.
    public var estimatedReadLabel: String {
        "\(estimatedReadSeconds) sec"
    }

    /// Convenience for a complete card body check in tests / Learn-more sheet.
    public var bodyParagraphs: [String] {
        [what, why, "\(beforeAfter.before) → \(beforeAfter.after)", caution]
    }
}

// MARK: - Catalog

/// The learning content catalog. Cards are immutable value types.
///
/// The per-kind retrieval is total: every `NodeKind` (including future ones)
/// receives either its specific card or a generic fallback. The per-operation
/// retrieval is exhaustive over `Operation`, which is the anti-drift guard:
/// adding a new persisted operation case requires touching this file.
public enum ConceptCardCatalog {

    // MARK: Specific cards

    /// Aggregate card. Null/type wording follows the final P5-001 contract.
    public static let aggregate = ConceptCard(
        id: "concept.aggregate",
        kind: .aggregate,
        title: "Aggregate",
        summary: "Collapse rows into one row per group, with one value per measure.",
        what: "Aggregate collapses rows into one row per group. You choose the Group by columns and the measures computed for each group.",
        why: "Use it for totals, counts and averages, or to shrink a large table before joining, charting or exporting.",
        beforeAfter: ConceptCard.BeforeAfter(
            before: "7,992 rows · 12 columns",
            after: "9 groups · 5 columns",
            caption: "Example: orders.csv grouped by channel × status."
        ),
        caution: "NULL is its own group key: (East, NULL) is not (NULL, paid). "
            + "count(*) counts every row, including rows whose measure column is NULL. "
            + "count(column) counts only non-NULL values; \"\" counts. count distinct ignores NULL. "
            + "sum, average, min and max ignore NULL and return NULL — not 0 — when a group has no non-NULL value. "
            + "Integer sum overflow fails the step; it never wraps.",
        learnMore: ConceptCard.LearnMore(
            title: "Learn more about Aggregate",
            reference: "docs/phase-5/p5-001-aggregate.md",
            body: "Aggregate groups rows by the configured Group by columns and computes one value per measure and group. "
                + "Group order follows first appearance in the input, never a hash or a sort. "
                + "Output names are deterministic: count(*) becomes count, other measures become "
                + "<prefix>_<column> (sum_total, avg_total, ...), and collisions get _2, _3. "
                + "If no Group By column is chosen the operation is invalid; 0 input rows produce 0 groups, not a global row. "
                + "See the engine contract for the complete null and typing rules."
        ),
        estimatedReadSeconds: 40,
        isGenericFallback: false
    )

    /// Unpivot card. Type-fallback/provenance wording follows the final P5-002
    /// contract.
    public static let unpivot = ConceptCard(
        id: "concept.unpivot",
        kind: .unpivot,
        title: "Unpivot",
        summary: "Turn selected columns into name/value rows.",
        what: "Unpivot turns selected columns into rows. Each kept row produces one row per selected column, with a name column and a value column.",
        why: "Use it when a wide table (one column per month or metric) needs a long shape for charts, aggregation or export.",
        beforeAfter: ConceptCard.BeforeAfter(
            before: "9 rows · 5 columns",
            after: "18 rows · 5 columns",
            caption: "Example: 2 of 5 columns unpivoted; 9 kept rows become 18 rows."
        ),
        caution: "Every unselected column is kept as an identifier: one kept row produces one row per selected column. "
            + "If the selected columns have different types, the whole value column is stored as string "
            + "(never a silent per-cell cast) and a warning is raised. "
            + "NULL stays NULL and an empty string \"\" stays empty. "
            + "The name column records the source column name (provenance); no separate _source column is added.",
        learnMore: ConceptCard.LearnMore(
            title: "Learn more about Unpivot",
            reference: "docs/phase-5/p5-002-unpivot.md",
            body: "Unpivot emits one output row per (input row, selected column). "
                + "Output order is input row order, then the configured column order. "
                + "Unselected columns stay as identifiers; name and value columns are unique and get a _2 suffix on collision. "
                + "Mixed selected types make the entire value column string and raise unpivot.mixedTypes; no value is lost silently. "
                + "NULL and the empty string remain distinguishable. See the engine contract for the complete rules."
        ),
        estimatedReadSeconds: 40,
        isGenericFallback: false
    )

    /// Cards with dedicated copy. The generic per-kind fallback is built on
    /// demand so its identity stays kind-specific.
    public static var specificCards: [ConceptCard] { [aggregate, unpivot] }

    // MARK: Lookup

    /// Total lookup by node kind. Aggregate/Unpivot get their contract copy;
    /// every other kind gets a kind-specific generic fallback card.
    public static func conceptCard(for kind: NodeKind) -> ConceptCard {
        switch kind {
        case .aggregate:
            return aggregate
        case .unpivot:
            return unpivot
        default:
            return genericCard(for: kind)
        }
    }

    /// Lookup for a configured operation. The switch is exhaustive on purpose:
    /// a new `Operation` case fails to compile until its learning mapping (and
    /// therefore its content review) is added here.
    public static func conceptCard(for operation: Domain.Operation) -> ConceptCard {
        conceptCard(for: kind(for: operation))
    }

    // MARK: Operation → kind (exhaustive anti-drift guard)

    static func kind(for operation: Domain.Operation) -> NodeKind {
        switch operation {
        case .filter:
            return .filter
        case .selectColumns:
            return .selectColumns
        case .stringCleanup:
            return .stringCleanup
        case .nullHandling:
            return .nullHandling
        case .dedupe:
            return .dedupe
        case .typeConversion:
            return .typeConversion
        case .splitColumn:
            return .splitColumn
        case .join:
            return .join
        case .union:
            return .union
        case .aggregate:
            return .aggregate
        case .unpivot:
            return .unpivot
        case .pivot:
            return .pivot
        case .calculatedField:
            return .calculatedField
        }
    }

    // MARK: Generic fallback

    /// Generic card for every kind without dedicated learning copy. It makes no
    /// claim about Aggregate/Unpivot semantics and points the learner at the
    /// real Preview/Diagnostics surfaces instead of inventing an explanation.
    private static func genericCard(for kind: NodeKind) -> ConceptCard {
        let title = displayName(for: kind)
        return ConceptCard(
            id: "concept.generic.\(kind.rawValue)",
            kind: kind,
            title: title,
            summary: "Inspect this step before you apply it.",
            what: "This step defines how the table is transformed or passed through.",
            why: "Use it when the table needs a different shape or values before the next step.",
            beforeAfter: ConceptCard.BeforeAfter(
                before: "Input table",
                after: "Transformed table",
                caption: "Use Preview changes to compare the real input and output counts."
            ),
            caution: "Preview changes before Apply. Warnings and errors stay visible in Diagnostics, "
                + "and nothing is applied automatically.",
            learnMore: ConceptCard.LearnMore(
                title: "Learn more about this step",
                reference: "docs/design/workspace/README.md",
                body: "The Workspace inspector shows the operation configuration, a bounded preview of "
                    + "the input and output, and Diagnostics. Preview changes does not commit anything; "
                    + "Apply updates the flow and Run executes it."
            ),
            estimatedReadSeconds: 20,
            isGenericFallback: true
        )
    }

    /// Human-readable title for the generic fallback. Kept in Learning (not
    /// Domain/UI) so the content stays in one target and can evolve with copy.
    private static func displayName(for kind: NodeKind) -> String {
        switch kind {
        case .input: return "Input"
        case .filter: return "Filter"
        case .selectColumns: return "Select columns"
        case .stringCleanup: return "Clean up text"
        case .nullHandling: return "Handle NULLs"
        case .dedupe: return "Remove duplicates"
        case .typeConversion: return "Convert type"
        case .splitColumn: return "Split column"
        case .join: return "Join"
        case .union: return "Union"
        case .aggregate: return "Aggregate"
        case .unpivot: return "Unpivot"
        case .pivot: return "Pivot"
        case .calculatedField: return "Calculated field"
        case .output: return "Output"
        }
    }
}
