// DataPrep Studio — P5 [UI] Aggregate/Unpivot slice (TASK-P5-005).
//
// These tests exercise the real model, the real DataEngine import and the real
// Execution engine; they are the regression net for the reshape inspector
// contract (FROZEN §P5 P5-D1/P5-D2/P5-D3) and the A4 note that lifts the
// engine-only exception for aggregate/unpivot.

import XCTest
import AppKit
import Domain
import DataEngine
import Execution
import Persistence
import ExploreUI
@testable import WorkspaceUI

@MainActor
final class ReshapeSliceTests: XCTestCase {

    // MARK: - Fixtures

    private func makeCSV(rows: String? = nil) throws -> URL {
        let body = rows ?? """
        id,name,status,total
        1,Alice,paid,10.50
        2,Bob,paid,20.00
        3,Cara,pending,30.00
        4,Dan,refunded,40.00
        """
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("reshape-\(UUID().uuidString).csv")
        try body.write(to: url, atomically: true, encoding: .utf8)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    private func makeModelWithInput() async throws -> (WorkspaceModel, NodeID) {
        let engine = DataEngine(memoryBudgetBytes: 64 * 1024 * 1024, maxPreviewRows: 100)
        let model = WorkspaceModel(dataEngine: engine)
        let url = try makeCSV()
        let imported = try await engine.importCSV(url: url, config: CSVImportConfig())
        let added = await model.addInput(result: imported.result, name: "orders.csv", url: url)
        return (model, try XCTUnwrap(added))
    }

    private func waitUntil(
        timeout: TimeInterval = 10,
        _ condition: @escaping () -> Bool
    ) async {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return }
            try? await Task.sleep(nanoseconds: 40_000_000)
        }
    }

    private func waitForPreview(_ model: WorkspaceModel) async {
        await waitUntil {
            !model.isPreviewing
                && (model.previewOutcome != nil || model.previewError != nil)
        }
    }

    private func waitForRun(_ model: WorkspaceModel) async {
        await waitUntil { model.runPhase != .running }
    }

    private let aggregateSchema: [ColumnSpec] = [
        ColumnSpec(name: "status", type: .string),
        ColumnSpec(name: "total", type: .decimal),
        ColumnSpec(name: "count", type: .integer),
        ColumnSpec(name: "flag", type: .boolean)
    ]

    // MARK: - Styles / Add Step

    func testReshapeNodeStylesAreNeutralWithVerifiedSymbols() {
        for kind in [NodeKind.aggregate, .unpivot] {
            let style = NodeStyles.style(for: kind)
            XCTAssertEqual(style.kind, kind)
            XCTAssertFalse(style.label.isEmpty)
            XCTAssertNotEqual(style.purpose, "Unknown step.")
            XCTAssertEqual(style.token, DesignTokens.textSecondary,
                           "Q1 is pending: \(kind) must use the neutral text-secondary token")
            XCTAssertNotNil(NSImage(systemSymbolName: style.symbol, accessibilityDescription: nil),
                            "Missing SF Symbol \(style.symbol) for \(kind)")
        }
        XCTAssertEqual(NodeStyles.style(for: .aggregate).label, "Aggregate")
        XCTAssertEqual(NodeStyles.style(for: .unpivot).label, "Unpivot")
        XCTAssertEqual(NodeStyles.style(for: .aggregate).symbol, "sum")
        XCTAssertEqual(NodeStyles.style(for: .unpivot).symbol, "rectangle.split.3x1")

        let groups = NodeStyles.addStepGroups
        XCTAssertEqual(groups.first { $0.title == "Reshape" }?.kinds, [.aggregate, .unpivot])
        // TASK-P6-002 adds `.pivot` as engine vocabulary only; its UI waits for
        // the design addendum (A4 note in docs/phase-6/p6-002-pivot.md §4).
        // TASK-P6-011 likewise adds `.calculatedField` (schema v8) without UI
        // (A4 note in docs/phase-6/p6-011-calculated-fields.md §4).
        XCTAssertEqual(Set(groups.flatMap(\.kinds)), Set(NodeKind.allCases).subtracting([.input, .pivot, .calculatedField]))
    }

    func testAddStepCreatesReshapeNodesWithDefaultOperations() async throws {
        let (model, input) = try await makeModelWithInput()
        model.selectNode(input)

        let aggregate = try XCTUnwrap(model.addStep(kind: .aggregate))
        let aggregateNode = try XCTUnwrap(model.graph.node(aggregate))
        XCTAssertEqual(aggregateNode.kind, .aggregate)
        XCTAssertEqual(aggregateNode.title, "Aggregate")
        XCTAssertEqual(aggregateNode.operation,
                       .aggregate(groupBy: ["name"],
                                  measures: [AggregateMeasure(function: .countStar)]))
        XCTAssertTrue(model.draftValidationErrors.isEmpty)
        XCTAssertFalse(model.canApply, "a freshly added step has no unapplied changes")
        XCTAssertTrue(model.canPreview)
        XCTAssertEqual(model.draft.groupBy, ["name"])
        XCTAssertEqual(model.draft.measures, [AggregateMeasure(function: .countStar)])

        let unpivot = try XCTUnwrap(model.addStep(kind: .unpivot))
        let unpivotNode = try XCTUnwrap(model.graph.node(unpivot))
        XCTAssertEqual(unpivotNode.kind, .unpivot)
        XCTAssertEqual(unpivotNode.title, "Unpivot")
        XCTAssertEqual(unpivotNode.operation,
                       .unpivot(columns: ["name"], nameColumn: "name", valueColumn: "value"))
        XCTAssertTrue(model.draftValidationErrors.isEmpty)
        XCTAssertTrue(model.canPreview)
        XCTAssertEqual(model.draft.selectedColumns, ["name"])
        XCTAssertEqual(model.draft.nameColumn, "name")
        XCTAssertEqual(model.draft.valueColumn, "value")
    }

    // MARK: - Aggregate draft

    func testAggregateDraftBuildsValidatesAndNamesOutputs() {
        var draft = OperationDraft(kind: .aggregate)
        draft.groupBy = ["status"]
        draft.measures = [
            AggregateMeasure(function: .countStar),
            AggregateMeasure(function: .sum, column: "total"),
            AggregateMeasure(function: .average, column: "total")
        ]

        XCTAssertTrue(draft.validate(schema: aggregateSchema).isEmpty)
        XCTAssertEqual(draft.buildOperation(schema: aggregateSchema, rightSchema: nil),
                       .aggregate(groupBy: ["status"], measures: draft.measures))

        let plan = try? XCTUnwrap(draft.aggregatePlan(schema: aggregateSchema))
        XCTAssertEqual(plan?.outputNames, ["status", "count", "sum_total", "avg_total"])
        XCTAssertEqual(plan?.schema.map(\.type), [.string, .integer, .decimal, .decimal])
        XCTAssertEqual(draft.summary(schema: aggregateSchema), "Group status · 3 measures")
        XCTAssertTrue(draft.aggregateNameNotes(schema: aggregateSchema).isEmpty)

        var emptyGroup = draft
        emptyGroup.groupBy = []
        XCTAssertTrue(emptyGroup.validate(schema: aggregateSchema)
            .contains("Choose at least one column to group by."))
        XCTAssertNil(emptyGroup.buildOperation(schema: aggregateSchema, rightSchema: nil))

        var missingGroup = draft
        missingGroup.groupBy = ["ghost"]
        XCTAssertTrue(missingGroup.validate(schema: aggregateSchema)
            .contains { $0.contains("not in the input schema") })

        var missingMeasureColumn = draft
        missingMeasureColumn.measures = [AggregateMeasure(function: .sum, column: "")]
        XCTAssertTrue(missingMeasureColumn.validate(schema: aggregateSchema)
            .contains("Choose a column for sum."))

        var nonNumeric = draft
        nonNumeric.measures = [AggregateMeasure(function: .sum, column: "status")]
        XCTAssertTrue(nonNumeric.validate(schema: aggregateSchema)
            .contains { $0.contains("needs a numeric column") })

        var booleanMin = draft
        booleanMin.measures = [AggregateMeasure(function: .min, column: "flag")]
        XCTAssertTrue(booleanMin.validate(schema: aggregateSchema)
            .contains { $0.contains("cannot aggregate a boolean column") })
    }

    func testAggregateOutputSuffixIsPreviewedBeforeApply() {
        var draft = OperationDraft(kind: .aggregate)
        draft.groupBy = ["count"]
        draft.measures = [AggregateMeasure(function: .countStar)]

        XCTAssertTrue(draft.validate(schema: aggregateSchema).isEmpty)
        let plan = draft.aggregatePlan(schema: aggregateSchema)
        XCTAssertEqual(plan?.outputNames, ["count", "count_2"])
        XCTAssertEqual(draft.aggregateNameNotes(schema: aggregateSchema).count, 1)
        XCTAssertTrue(draft.aggregateNameNotes(schema: aggregateSchema)[0].contains("count_2"))
        XCTAssertEqual(draft.summary(schema: aggregateSchema), "Group count · 1 measure")
    }

    // MARK: - Unpivot draft

    func testUnpivotDraftBuildsValidatesSuffixesAndPreservesOrder() {
        let schema = aggregateSchema + [ColumnSpec(name: "name", type: .string)]
        var draft = OperationDraft(kind: .unpivot)
        draft.selectedColumns = ["total", "count"]
        draft.unpivotColumnOrder = ["total", "count"]
        draft.nameColumn = "metric"
        draft.valueColumn = "value"

        XCTAssertTrue(draft.validate(schema: schema).isEmpty)
        XCTAssertEqual(draft.buildOperation(schema: schema, rightSchema: nil),
                       .unpivot(columns: ["total", "count"],
                                nameColumn: "metric", valueColumn: "value"))
        XCTAssertEqual(draft.orderedUnpivotColumns(schema: schema), ["total", "count"])
        XCTAssertEqual(Set(draft.unpivotMixedTypes(schema: schema)), [.integer, .decimal])
        XCTAssertEqual(draft.unpivotPlan(schema: schema)?.valueColumn.type, .string)
        XCTAssertEqual(draft.summary(schema: schema), "2 columns → metric/value")

        // Requested `name` collides with an input column: planner suffixes to
        // name_2 and the UI explains it as info (never a validation error).
        var collision = OperationDraft(kind: .unpivot)
        collision.selectedColumns = ["total"]
        collision.unpivotColumnOrder = ["total"]
        XCTAssertTrue(collision.validate(schema: schema).isEmpty)
        XCTAssertEqual(collision.unpivotPlan(schema: schema)?.nameColumn.name, "name_2")
        XCTAssertEqual(collision.unpivotNameNotes(schema: schema).count, 1)
        XCTAssertTrue(collision.unpivotNameNotes(schema: schema)[0].contains("name_2"))

        // A saved operation keeps its configured column order (row order).
        var saved = OperationDraft(kind: .unpivot)
        saved.apply(.unpivot(columns: ["count", "total"],
                             nameColumn: "metric", valueColumn: "value"))
        XCTAssertEqual(saved.orderedUnpivotColumns(schema: schema), ["count", "total"])
        XCTAssertEqual(saved.buildOperation(schema: schema, rightSchema: nil),
                       .unpivot(columns: ["count", "total"],
                                nameColumn: "metric", valueColumn: "value"))

        var empty = draft
        empty.selectedColumns = []
        empty.unpivotColumnOrder = []
        XCTAssertTrue(empty.validate(schema: schema)
            .contains("Select at least one column to turn into rows."))

        var missing = draft
        missing.selectedColumns = ["ghost"]
        XCTAssertTrue(missing.validate(schema: schema)
            .contains { $0.contains("not in the input schema") })

        var sameNames = draft
        sameNames.valueColumn = "metric"
        XCTAssertTrue(sameNames.validate(schema: schema)
            .contains("The name and value columns need different names."))

        var emptyName = draft
        emptyName.nameColumn = " "
        XCTAssertTrue(emptyName.validate(schema: schema).contains("Enter a name column."))
    }

    // MARK: - Engine wiring: aggregate preview / apply / run

    func testAggregatePreviewApplyAndRunThroughModel() async throws {
        let (model, input) = try await makeModelWithInput()
        model.selectNode(input)
        let aggregate = try XCTUnwrap(model.addStep(kind: .aggregate))
        model.updateDraft { draft in
            draft.groupBy = ["status"]
            draft.measures = [
                AggregateMeasure(function: .countStar),
                AggregateMeasure(function: .sum, column: "total")
            ]
        }
        XCTAssertTrue(model.draftValidationErrors.isEmpty)
        XCTAssertTrue(model.canApply)
        XCTAssertTrue(model.canPreview)

        model.previewChanges()
        await waitForPreview(model)
        XCTAssertNil(model.previewError)
        let preview = try XCTUnwrap(model.previewOutcome)
        XCTAssertEqual(preview.nodeID, aggregate)
        XCTAssertTrue(preview.isDraft)
        XCTAssertEqual(preview.result.summary.inputRows, [4])
        XCTAssertEqual(preview.result.summary.outputRows, 3)
        XCTAssertEqual(preview.result.schema.map(\.name), ["status", "count", "sum_total"])
        XCTAssertEqual(preview.result.schema.map(\.type), [.string, .integer, .decimal])
        XCTAssertTrue(preview.result.diagnostics.isEmpty)
        XCTAssertEqual(preview.page?.totalRows, 3)
        XCTAssertEqual(preview.page?.rows.first, ["paid", "2", "30.5"])

        model.applyDraft()
        XCTAssertEqual(model.graph.node(aggregate)?.operation,
                       .aggregate(groupBy: ["status"],
                                  measures: [AggregateMeasure(function: .countStar),
                                             AggregateMeasure(function: .sum, column: "total")]))
        XCTAssertTrue(model.stale.contains(aggregate))
        XCTAssertFalse(model.draftIsDirty)

        model.run()
        await waitForRun(model)
        let result = try XCTUnwrap(model.results[aggregate])
        XCTAssertEqual(result.rowCount, 3)
        XCTAssertEqual(result.columnCount, 3)
        XCTAssertEqual(result.summary.inputRows, [4])
        XCTAssertEqual(result.summary.outputRows, 3)
        XCTAssertEqual(model.statuses[aggregate], .succeeded)
    }

    func testUnpivotMixedTypePreviewKeepsWarningAndRuns() async throws {
        let (model, input) = try await makeModelWithInput()
        model.selectNode(input)
        let unpivot = try XCTUnwrap(model.addStep(kind: .unpivot))
        model.updateDraft { draft in
            draft.selectedColumns = ["id", "total"]
            draft.unpivotColumnOrder = ["id", "total"]
            draft.nameColumn = "metric"
            draft.valueColumn = "value"
        }
        XCTAssertTrue(model.draftValidationErrors.isEmpty,
                      "mixed types are a warning, not a blocking error")

        model.previewChanges()
        await waitForPreview(model)
        XCTAssertNil(model.previewError)
        let preview = try XCTUnwrap(model.previewOutcome)
        XCTAssertEqual(preview.nodeID, unpivot)
        XCTAssertEqual(preview.result.summary.inputRows, [4])
        XCTAssertEqual(preview.result.summary.outputRows, 8)
        XCTAssertEqual(preview.result.schema.map(\.name), ["name", "status", "metric", "value"])
        XCTAssertEqual(preview.result.schema.map(\.type), [.string, .string, .string, .string])
        XCTAssertTrue(preview.result.diagnostics.contains { $0.code == "unpivot.mixedTypes" })

        model.applyDraft()
        model.run()
        await waitForRun(model)
        let result = try XCTUnwrap(model.results[unpivot])
        XCTAssertEqual(result.rowCount, 8)
        XCTAssertEqual(result.columnCount, 4)
        XCTAssertTrue(result.diagnostics.contains { $0.code == "unpivot.mixedTypes" })
    }

    func testUnpivotAfterAggregateUsesPlannedIdentifiers() async throws {
        let (model, input) = try await makeModelWithInput()
        model.selectNode(input)
        let aggregate = try XCTUnwrap(model.addStep(kind: .aggregate))
        model.updateDraft { draft in
            draft.groupBy = ["status"]
            draft.measures = [
                AggregateMeasure(function: .countStar),
                AggregateMeasure(function: .sum, column: "total")
            ]
        }
        model.applyDraft()
        model.run()
        await waitForRun(model)

        let unpivot = try XCTUnwrap(model.addStep(kind: .unpivot))
        model.updateDraft { draft in
            draft.selectedColumns = ["sum_total"]
            draft.unpivotColumnOrder = ["sum_total"]
            draft.nameColumn = "metric"
            draft.valueColumn = "value"
        }
        XCTAssertTrue(model.draftValidationErrors.isEmpty)
        model.previewChanges()
        await waitForPreview(model)
        let preview = try XCTUnwrap(model.previewOutcome)
        XCTAssertEqual(preview.result.summary.inputRows, [3])
        XCTAssertEqual(preview.result.summary.outputRows, 3)
        XCTAssertEqual(preview.result.schema.map(\.name), ["status", "count", "metric", "value"])
        XCTAssertEqual(preview.result.schema.map(\.type), [.string, .integer, .string, .decimal])

        model.applyDraft()
        model.run()
        await waitForRun(model)
        let result = try XCTUnwrap(model.results[unpivot])
        XCTAssertEqual(result.rowCount, 3)
        XCTAssertEqual(model.graph.node(aggregate)?.operation != nil, true)
    }

    // MARK: - Persistence / undo

    func testReshapeOperationsRoundTripThroughCurrentSchemaProject() async throws {
        let engine = DataEngine(memoryBudgetBytes: 64 * 1024 * 1024, maxPreviewRows: 100)
        let model = WorkspaceModel(dataEngine: engine)
        let url = try makeCSV()
        let imported = try await engine.importCSV(url: url, config: CSVImportConfig())
        let addedInput = await model.addInput(result: imported.result,
                                              name: "orders.csv", url: url)
        let input = try XCTUnwrap(addedInput)
        model.selectNode(input)
        let aggregate = try XCTUnwrap(model.addStep(kind: .aggregate))
        model.updateDraft { draft in
            draft.groupBy = ["status"]
            draft.measures = [
                AggregateMeasure(function: .countStar),
                AggregateMeasure(function: .sum, column: "total")
            ]
        }
        model.applyDraft()
        let unpivot = try XCTUnwrap(model.addStep(kind: .unpivot))
        model.updateDraft { draft in
            draft.selectedColumns = ["sum_total"]
            draft.unpivotColumnOrder = ["sum_total"]
            draft.nameColumn = "metric"
            draft.valueColumn = "value"
        }
        model.applyDraft()

        XCTAssertEqual(ProjectStore.schemaVersion, 8)
        let projectURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("reshape-\(UUID().uuidString).dataprep", isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: projectURL) }
        let saved = await model.saveProject(to: projectURL, name: "Reshape")
        XCTAssertTrue(saved)

        let opened = WorkspaceModel(dataEngine: engine)
        let didOpen = await opened.openProject(at: projectURL)
        XCTAssertTrue(didOpen)
        XCTAssertEqual(opened.graph.node(aggregate)?.kind, .aggregate)
        XCTAssertEqual(opened.graph.node(aggregate)?.operation,
                       .aggregate(groupBy: ["status"],
                                  measures: [AggregateMeasure(function: .countStar),
                                             AggregateMeasure(function: .sum, column: "total")]))
        XCTAssertEqual(opened.graph.node(unpivot)?.kind, .unpivot)
        XCTAssertEqual(opened.graph.node(unpivot)?.operation,
                       .unpivot(columns: ["sum_total"],
                                nameColumn: "metric", valueColumn: "value"))
        XCTAssertEqual(opened.graph.edges.count, 2)
        XCTAssertEqual(opened.sources.count, 1)
    }

    func testAggregateApplyUndoRedoRestoresOperation() async throws {
        let (model, input) = try await makeModelWithInput()
        model.selectNode(input)
        let aggregate = try XCTUnwrap(model.addStep(kind: .aggregate))
        let initial = model.graph.node(aggregate)?.operation
        model.updateDraft { draft in
            draft.groupBy = ["status"]
            draft.measures = [AggregateMeasure(function: .countStar)]
        }
        model.applyDraft()
        XCTAssertNotEqual(model.graph.node(aggregate)?.operation, initial)

        model.undo()
        XCTAssertEqual(model.graph.node(aggregate)?.operation, initial)
        model.redo()
        XCTAssertEqual(model.graph.node(aggregate)?.operation,
                       .aggregate(groupBy: ["status"],
                                  measures: [AggregateMeasure(function: .countStar)]))
        XCTAssertTrue(model.canUndo || model.canRedo)
    }
}
