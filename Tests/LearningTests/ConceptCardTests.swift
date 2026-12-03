// DataPrep Studio — LearningTests (P5): TASK-P5-003 concept-card contract.
// The oracle is the FINAL engine contract text (docs/phase-5/p5-001/002), not
// intuition. Each assertion names the rule it protects.

import Foundation
import XCTest
import Domain
import Learning

final class ConceptCardTests: XCTestCase {

    // MARK: - Catalog completeness / identity

    func testEveryNodeKindHasOneStableCardAndGenericFallbackIsKindSpecific() {
        var seenIDs = Set<String>()
        for kind in NodeKind.allCases {
            let card = ConceptCardCatalog.conceptCard(for: kind)
            XCTAssertEqual(card.kind, kind, "Card kind must match the requested kind")
            XCTAssertFalse(card.id.isEmpty)
            XCTAssertFalse(card.title.isEmpty)
            XCTAssertFalse(card.summary.isEmpty)
            XCTAssertGreaterThan(card.estimatedReadSeconds, 0)
            XCTAssertEqual(card.estimatedReadLabel, "\(card.estimatedReadSeconds) sec")
            XCTAssertEqual(card.bodyParagraphs.count, 4)
            XCTAssertTrue(seenIDs.insert(card.id).inserted,
                          "Card id must be unique per kind: \(card.id)")
        }

        XCTAssertEqual(ConceptCardCatalog.conceptCard(for: .aggregate).id, "concept.aggregate")
        XCTAssertEqual(ConceptCardCatalog.conceptCard(for: .unpivot).id, "concept.unpivot")
        XCTAssertFalse(ConceptCardCatalog.conceptCard(for: .aggregate).isGenericFallback)
        XCTAssertFalse(ConceptCardCatalog.conceptCard(for: .unpivot).isGenericFallback)

        // Kinds outside Aggregate/Unpivot use the generic fallback, but each
        // kind keeps its own id so dismissing one never hides another.
        let genericKinds: [NodeKind] = [.input, .filter, .selectColumns, .stringCleanup,
                                        .nullHandling, .dedupe, .typeConversion,
                                        .splitColumn, .join, .union, .output]
        for kind in genericKinds {
            let card = ConceptCardCatalog.conceptCard(for: kind)
            XCTAssertTrue(card.isGenericFallback, "Expected generic fallback for \(kind)")
            XCTAssertEqual(card.id, "concept.generic.\(kind.rawValue)")
        }

        XCTAssertEqual(ConceptCardCatalog.specificCards.count, 2)
    }

    func testSpecificCardsUseTheFinalAggregateNullSemantics() {
        let card = ConceptCardCatalog.aggregate
        let text = ([card.what, card.why, card.caution, card.learnMore.body]).joined(separator: " ")

        // P5-001 §2 contract: count(*) vs count(column), NULL ignores,
        // sum/avg/min/max NULL (never 0), NULL group key, overflow fails.
        XCTAssertTrue(text.contains("count(*)"))
        XCTAssertTrue(text.contains("count(column)"))
        XCTAssertTrue(text.contains("count distinct ignores NULL"))
        XCTAssertTrue(text.contains("sum, average, min and max ignore NULL"))
        XCTAssertTrue(text.contains("not 0"))
        XCTAssertTrue(text.contains("group key"))
        XCTAssertTrue(text.contains("NULL is its own group key"))
        XCTAssertTrue(text.contains("never wraps"))
        XCTAssertTrue(card.what.contains("one row per group"))
        XCTAssertTrue(card.caution.contains("\"\""))

        // Design D3: what + why <= 90 words.
        let words = (card.what + " " + card.why)
            .split(whereSeparator: { $0 == " " || $0 == "\n" })
            .count
        XCTAssertLessThanOrEqual(words, 90)
    }

    func testSpecificCardsUseTheFinalUnpivotTypeAndProvenanceSemantics() {
        let card = ConceptCardCatalog.unpivot
        let text = ([card.what, card.why, card.caution, card.learnMore.body]).joined(separator: " ")

        // P5-002 §2 contract: one row per kept row × selected column, kept
        // identifiers, string fallback + warning, NULL ≠ "", name = provenance.
        XCTAssertTrue(text.contains("one row per selected column"))
        XCTAssertTrue(text.contains("kept"))
        XCTAssertTrue(text.contains("string"))
        XCTAssertTrue(text.contains("mixed") || text.contains("different types"))
        XCTAssertTrue(text.contains("NULL stays NULL"))
        XCTAssertTrue(text.contains("\"\" stays empty"))
        XCTAssertTrue(text.contains("provenance"))
        XCTAssertTrue(text.contains("name column"))
        XCTAssertTrue(text.contains("no separate _source"))
        XCTAssertTrue(card.beforeAfter.after.contains("18 rows"))
        XCTAssertTrue(card.beforeAfter.before.contains("9 rows"))

        let words = (card.what + " " + card.why)
            .split(whereSeparator: { $0 == " " || $0 == "\n" })
            .count
        XCTAssertLessThanOrEqual(words, 90)
    }

    func testGenericFallbackDoesNotClaimAggregateOrUnpivotSemantics() {
        for kind in [NodeKind.filter, .join, .output] {
            let card = ConceptCardCatalog.conceptCard(for: kind)
            let text = ([card.what, card.why, card.beforeAfter.caption, card.caution]).joined(separator: " ")
            XCTAssertFalse(text.contains("count(*)"))
            XCTAssertFalse(text.contains("Group by"))
            XCTAssertFalse(text.contains("unpivot"))
            XCTAssertTrue(card.caution.contains("Preview"))
            XCTAssertTrue(card.caution.contains("Diagnostics"))
        }
    }

    // MARK: - Operation → content (anti-drift guard)

    func testEveryOperationCaseMapsToTheMatchingCardKind() {
        // Adding a new Operation case must fail to compile in
        // ConceptCardCatalog.kind(for:), so this list is exhaustive by hand and
        // mirrors the persisted vocabulary.
        let cases: [(Domain.Operation, NodeKind)] = [
            (.filter(column: "region", op: .equals, value: "East"), .filter),
            (.selectColumns(columns: ["region"]), .selectColumns),
            (.stringCleanup(column: "region", modes: [.trim]), .stringCleanup),
            (.nullHandling(column: "region", policy: .keep), .nullHandling),
            (.dedupe(keyColumns: ["region"], keep: .first), .dedupe),
            (.typeConversion(column: "total", targetType: .decimal,
                             invalidPolicy: .keepOriginal, dateFormat: nil), .typeConversion),
            (.splitColumn(column: "region", delimiter: ",", outputNames: ["a", "b"]), .splitColumn),
            (.join(kind: .inner, keys: [JoinKeyPair(leftColumn: "id", rightColumn: "id")]), .join),
            (.union(matchByNameExact: true), .union),
            (.aggregate(groupBy: ["region"],
                        measures: [AggregateMeasure(function: .countStar)]), .aggregate),
            (.unpivot(columns: ["jan", "feb"], nameColumn: "month",
                      valueColumn: "amount"), .unpivot)
        ]

        for (operation, expectedKind) in cases {
            let card = ConceptCardCatalog.conceptCard(for: operation)
            XCTAssertEqual(card.kind, expectedKind, "Card drift for \(operation)")
            XCTAssertEqual(card.id, ConceptCardCatalog.conceptCard(for: expectedKind).id)
        }

        // The two reshapes keep dedicated, not generic, copy.
        let aggregateCard = ConceptCardCatalog.conceptCard(for: cases[9].0)
        let unpivotCard = ConceptCardCatalog.conceptCard(for: cases[10].0)
        XCTAssertEqual(aggregateCard.id, "concept.aggregate")
        XCTAssertEqual(unpivotCard.id, "concept.unpivot")
        XCTAssertFalse(aggregateCard.isGenericFallback)
        XCTAssertFalse(unpivotCard.isGenericFallback)
    }
}
