// DataPrep Studio — LearningTests (P5): TASK-P5-003 content/hint ↔ engine proof.
// Each test runs the REAL aggregate/unpivot executor on a small deterministic
// fixture, maps the REAL ExecutionDiagnostic/GraphIssue to a QualityHint, and
// asserts code + severity + basis. This is the anti-drift oracle: copy that no
// longer matches the engine would contradict an observed diagnostic/value.

import Foundation
import XCTest
import Domain
import DataEngine
import Execution
import Learning

final class LearningSemanticsTests: XCTestCase {

    // MARK: - Aggregate

    /// Five rows, three groups in first-appearance order. The NULL-region row
    /// also makes `aggregate.nullGroupKeys` real; `discount` is all NULL so
    /// `aggregate.nullMeasure` is real too.
    private func makeAggregateFixture(_ engine: DataEngine) async -> ResultHandle {
        await makeLearningHandle(engine, [
            .strings("region", ["East", "West", "East", nil, "West"]),
            .decimals("total", [10.5, 20.0, 5.5, nil, 4.0]),
            .decimals("discount", [nil, nil, nil, nil, nil])
        ])
    }

    func testAggregateDiagnosticsMapToHintsAndMatchContentClaims() async throws {
        let engine = DataEngine()
        let input = await makeAggregateFixture(engine)
        let operation = Domain.Operation.aggregate(
            groupBy: ["region"],
            measures: [
                AggregateMeasure(function: .countStar),
                AggregateMeasure(function: .count, column: "total"),
                AggregateMeasure(function: .sum, column: "discount")
            ]
        )

        let result = try await runLearningOperation(operation, on: input, engine: engine)

        // Real diagnostics from the P5-001 executor.
        XCTAssertEqual(result.diagnostics.map(\.code).sorted(),
                       ["aggregate.nullGroupKeys", "aggregate.nullMeasure"])
        let nullGroups = try XCTUnwrap(result.diagnostics.first {
            $0.code == "aggregate.nullGroupKeys"
        })
        let nullMeasure = try XCTUnwrap(result.diagnostics.first {
            $0.code == "aggregate.nullMeasure"
        })
        XCTAssertEqual(nullGroups.severity, .warning)
        XCTAssertEqual(nullMeasure.severity, .info)
        XCTAssertEqual(nullMeasure.column, "discount")

        // Map the real diagnostics through the Learning boundary.
        let hints = QualityHintMapper.hints(for: result.diagnostics.map {
            learningDiagnostic(from: $0, nodeID: result.nodeID)
        })
        XCTAssertEqual(hints.map(\.code), result.diagnostics.map(\.code))
        for (diagnostic, hint) in zip(result.diagnostics, hints) {
            XCTAssertEqual(hint.code, diagnostic.code)
            XCTAssertEqual(hint.severity, learningSeverity(diagnostic.severity))
            XCTAssertEqual(hint.basis, .exact)
            XCTAssertEqual(hint.basisLabel, "Basis: exact scan")
            XCTAssertEqual(hint.message, diagnostic.message)
            XCTAssertFalse(hint.isFallback)
        }
        XCTAssertTrue(hints[0].explanation.contains("NULL"))
        XCTAssertTrue(hints[1].explanation.contains("not 0"))

        // The values prove the card's count(*) / count(column) claim:
        // group East=2 rows, West=2 rows, NULL=1 row; count(total) ignores NULL
        // so the NULL group has 0.
        let counts = try await learningColumnValues(Int.self, engine: engine,
                                                    handle: result.handle, column: "count")
        XCTAssertEqual(counts, [2, 2, 1])
        let countTotals = try await learningColumnValues(Int.self, engine: engine,
                                                         handle: result.handle,
                                                         column: "count_total")
        XCTAssertEqual(countTotals, [2, 2, 0])

        let card = ConceptCardCatalog.conceptCard(for: operation)
        XCTAssertEqual(card.id, "concept.aggregate")
        XCTAssertTrue(card.caution.contains("count(*)"))
        XCTAssertTrue(card.caution.contains("count(column)"))
        XCTAssertTrue(card.caution.contains("not 0"))
    }

    func testAggregateEmptyInputDiagnosticMapsToKnownHint() async throws {
        let engine = DataEngine()
        let input = await makeLearningHandle(engine, [
            .strings("region", []),
            .decimals("total", [])
        ])
        let operation = Domain.Operation.aggregate(
            groupBy: ["region"],
            measures: [AggregateMeasure(function: .countStar)]
        )

        let result = try await runLearningOperation(operation, on: input, engine: engine)
        XCTAssertEqual(result.rowCount, 0)

        let diagnostic = try XCTUnwrap(result.diagnostics.first {
            $0.code == "aggregate.emptyInput"
        })
        XCTAssertEqual(diagnostic.severity, .info)
        let hint = QualityHintMapper.hint(for: learningDiagnostic(
            from: diagnostic, nodeID: result.nodeID))
        XCTAssertEqual(hint.code, "aggregate.emptyInput")
        XCTAssertEqual(hint.severity, .info)
        XCTAssertEqual(hint.basis, .exact)
        XCTAssertFalse(hint.isFallback)
        XCTAssertTrue(hint.explanation.contains("global row"))
    }

    /// Overflow surfaces as a GraphIssue (`aggregate.overflow`, error) from the
    /// DAG executor, not as a per-node diagnostic. Map it through the same
    /// boundary the UI will use.
    func testAggregateOverflowIssueMapsToErrorHint() async throws {
        let engine = DataEngine()
        let input = await makeLearningHandle(engine, [
            .strings("group", ["a", "a"]),
            .integers("qty", [Int.max, 1])
        ])
        let source = makeLearningNode(.input, title: "Source")
        let aggregate = makeLearningNode(
            .aggregate,
            title: "Aggregate",
            operation: .aggregate(groupBy: ["group"], measures: [
                AggregateMeasure(function: .sum, column: "qty")
            ])
        )
        let graph = makeLearningGraph(
            nodes: [source, aggregate],
            edges: [(source: source.id, target: aggregate.id)]
        )
        let execution = ExecutionEngine(dataEngine: engine)

        let outcome = await execution.execute(
            graph: graph,
            bindings: [source.id: input],
            targets: [aggregate.id]
        )

        let issue = try XCTUnwrap(outcome.issues.first { $0.code == "aggregate.overflow" })
        XCTAssertEqual(issue.severity, .error)
        XCTAssertEqual(outcome.statuses[aggregate.id], .failed)
        XCTAssertNil(outcome.results[aggregate.id])

        let hint = QualityHintMapper.hint(for: learningDiagnostic(from: issue))
        XCTAssertEqual(hint.code, "aggregate.overflow")
        XCTAssertEqual(hint.severity, .error)
        XCTAssertEqual(hint.basis, .exact)
        XCTAssertEqual(hint.basisLabel, "Basis: exact scan")
        XCTAssertEqual(hint.message, issue.message)
        XCTAssertFalse(hint.isFallback)
        XCTAssertTrue(hint.title.contains("overflow"))
        XCTAssertTrue(hint.explanation.contains("never wraps"))
    }

    // MARK: - Unpivot

    /// Two rows, three selected columns with mixed types (integer, decimal,
    /// string) plus a NULL and an empty string. Produces the real
    /// `unpivot.mixedTypes` warning and a string value column.
    private func makeUnpivotFixture(_ engine: DataEngine) async -> ResultHandle {
        await makeLearningHandle(engine, [
            .strings("id", ["r1", "r2"]),
            .integers("i", [7, nil]),
            .decimals("d", [1.5, 2.5]),
            .strings("s", ["", "x"])
        ])
    }

    func testUnpivotDiagnosticsMapToHintsAndMatchContentClaims() async throws {
        let engine = DataEngine()
        let input = await makeUnpivotFixture(engine)
        let operation = Domain.Operation.unpivot(
            columns: ["i", "d", "s"],
            nameColumn: "field",
            valueColumn: "value"
        )

        let result = try await runLearningOperation(operation, on: input, engine: engine)
        XCTAssertEqual(result.rowCount, 6)
        XCTAssertEqual(result.schema.first { $0.name == "value" }?.type, .string)

        // NULL stays NULL, "" stays "", and integer/decimal render as text.
        let values = try await learningColumnValues(String.self, engine: engine,
                                                    handle: result.handle, column: "value")
        XCTAssertEqual(values, ["7", "1.5", "", nil, "2.5", "x"])
        let names = try await learningColumnValues(String.self, engine: engine,
                                                   handle: result.handle, column: "field")
        XCTAssertEqual(names, ["i", "d", "s", "i", "d", "s"])

        let diagnostic = try XCTUnwrap(result.diagnostics.first {
            $0.code == "unpivot.mixedTypes"
        })
        XCTAssertEqual(diagnostic.severity, .warning)
        XCTAssertEqual(diagnostic.column, "value")

        let hint = QualityHintMapper.hint(for: learningDiagnostic(
            from: diagnostic, nodeID: result.nodeID))
        XCTAssertEqual(hint.code, "unpivot.mixedTypes")
        XCTAssertEqual(hint.severity, .warning)
        XCTAssertEqual(hint.basis, .exact)
        XCTAssertEqual(hint.message, diagnostic.message)
        XCTAssertFalse(hint.isFallback)
        XCTAssertTrue(hint.explanation.contains("string"))

        let card = ConceptCardCatalog.conceptCard(for: operation)
        XCTAssertEqual(card.id, "concept.unpivot")
        XCTAssertTrue(card.caution.contains("string"))
        XCTAssertTrue(card.caution.contains("provenance"))
        XCTAssertTrue(card.caution.contains("NULL"))
        XCTAssertTrue(card.caution.contains("\"\""))
    }

    func testUnpivotEmptyInputDiagnosticMapsToKnownHint() async throws {
        let engine = DataEngine()
        let input = await makeLearningHandle(engine, [
            .strings("id", []),
            .integers("jan", []),
            .integers("feb", [])
        ])
        let operation = Domain.Operation.unpivot(
            columns: ["jan", "feb"],
            nameColumn: "month",
            valueColumn: "amount"
        )

        let result = try await runLearningOperation(operation, on: input, engine: engine)
        XCTAssertEqual(result.rowCount, 0)
        let diagnostic = try XCTUnwrap(result.diagnostics.first {
            $0.code == "unpivot.emptyInput"
        })
        XCTAssertEqual(diagnostic.severity, .info)
        let hint = QualityHintMapper.hint(for: learningDiagnostic(
            from: diagnostic, nodeID: result.nodeID))
        XCTAssertEqual(hint.code, "unpivot.emptyInput")
        XCTAssertEqual(hint.severity, .info)
        XCTAssertFalse(hint.isFallback)
        XCTAssertTrue(hint.explanation.contains("synthetic"))
    }

    /// A genuine engine error with no dedicated learning code falls back
    /// explicitly: code, severity and message are preserved, not swallowed.
    func testUnknownEngineIssueFallsBackThroughTheLearningBoundary() async throws {
        let engine = DataEngine()
        let input = await makeLearningHandle(engine, [
            .strings("id", ["r1"]),
            .integers("jan", [1])
        ])
        let source = makeLearningNode(.input, title: "Source")
        let unpivot = makeLearningNode(
            .unpivot,
            title: "Unpivot",
            operation: .unpivot(columns: ["ghost"], nameColumn: "name",
                                valueColumn: "value")
        )
        let graph = makeLearningGraph(
            nodes: [source, unpivot],
            edges: [(source: source.id, target: unpivot.id)]
        )
        let execution = ExecutionEngine(dataEngine: engine)

        let outcome = await execution.execute(
            graph: graph,
            bindings: [source.id: input],
            targets: [unpivot.id]
        )

        let issue = try XCTUnwrap(outcome.issues.first { $0.code == "operation.columnNotFound" })
        XCTAssertEqual(issue.severity, .error)
        let hint = QualityHintMapper.hint(for: learningDiagnostic(from: issue))
        XCTAssertTrue(hint.isFallback)
        XCTAssertEqual(hint.code, "operation.columnNotFound")
        XCTAssertEqual(hint.severity, .error)
        XCTAssertEqual(hint.basis, .exact)
        XCTAssertEqual(hint.message, issue.message)
        XCTAssertTrue(hint.message.contains("ghost"))
    }
}
