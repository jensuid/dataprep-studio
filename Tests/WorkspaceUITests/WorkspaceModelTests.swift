// DataPrep Studio — Workspace (P3): model + interaction contract tests.
//
// These tests exercise the real model, the real DataEngine import and the real
// Execution engine; they do not mock the pipeline. They are the regression net
// for the P3 gate's contract claims.

import XCTest
import AppKit
import Domain
import DataEngine
import Execution
import ExploreUI
@testable import WorkspaceUI

@MainActor
final class WorkspaceModelTests: XCTestCase {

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
            .appendingPathComponent("workspace-\(UUID().uuidString).csv")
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
        timeout: TimeInterval = 8,
        _ condition: @escaping () -> Bool
    ) async {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return }
            try? await Task.sleep(nanoseconds: 40_000_000)
        }
    }

    // MARK: - Styles

    func testEveryNodeStyleSymbolExistsOnMacOS13() {
        for style in NodeStyles.all {
            XCTAssertNotNil(
                NSImage(systemSymbolName: style.symbol, accessibilityDescription: nil),
                "Missing SF Symbol \(style.symbol) for \(style.kind)"
            )
        }
        for status in NodeStatusStyles.all {
            XCTAssertNotNil(
                NSImage(systemSymbolName: status.symbol, accessibilityDescription: nil),
                "Missing SF Symbol \(status.symbol) for \(status.status)"
            )
        }
        let offered = Set(NodeStyles.addStepGroups.flatMap(\.kinds))
        // TASK-P5-005 added Aggregate/Unpivot to “Add Step” (Reshape group) after
        // the P5 design freeze. TASK-P6-002 adds the pivot *engine* vocabulary
        // (schema v7) but NOT its UI: Pivot is offered only after its design
        // addendum is FROZEN, so the assertion excludes both `input` and
        // `pivot` (A4 note in docs/phase-6/p6-002-pivot.md §4).
        // TASK-P6-011 likewise adds `.calculatedField` as engine vocabulary
        // only (schema v8); it stays out of Add Step until its editing UI is
        // designed (A4 note in docs/phase-6/p6-011-calculated-fields.md §4).
        XCTAssertEqual(offered, Set(NodeKind.allCases).subtracting([.input, .pivot, .calculatedField]))
        XCTAssertEqual(NodeStyles.addStepGroups.first { $0.title == "Reshape" }?.kinds,
                       [.aggregate, .unpivot])
    }

    // MARK: - Draft contracts

    func testFilterDraftBuildsTypedOperationAndValidates() {
        let schema = [
            ColumnSpec(name: "status", type: .string),
            ColumnSpec(name: "total", type: .decimal)
        ]
        var draft = OperationDraft(kind: .filter)
        draft.column = "status"
        draft.filterOperator = .equals
        draft.value = "paid"
        XCTAssertTrue(draft.validate(schema: schema).isEmpty)
        XCTAssertEqual(draft.buildOperation(schema: schema, rightSchema: nil),
                       .filter(column: "status", op: .equals, value: "paid"))

        draft.value = ""
        XCTAssertFalse(draft.validate(schema: schema).isEmpty,
                       "equals needs a value")

        draft.column = "missing"
        XCTAssertFalse(draft.validate(schema: schema).isEmpty)
    }

    func testJoinDraftValidatesKeyTypesAndRequiresSecondSchema() {
        let left = [ColumnSpec(name: "customer_id", type: .integer)]
        let right = [ColumnSpec(name: "customer_id", type: .string)]
        var draft = OperationDraft(kind: .join)
        draft.joinKeys = [JoinKeyPair(leftColumn: "customer_id", rightColumn: "customer_id")]
        XCTAssertFalse(draft.validate(schema: left, rightSchema: nil).isEmpty,
                       "join must require a second input")
        XCTAssertFalse(draft.validate(schema: left, rightSchema: right).isEmpty,
                       "integer = string must be rejected")
        let rightInt = [ColumnSpec(name: "customer_id", type: .integer)]
        XCTAssertTrue(draft.validate(schema: left, rightSchema: rightInt).isEmpty)
    }

    func testSelectDraftKeepOrderFollowsSourceOrder() {
        let schema = [
            ColumnSpec(name: "c", type: .string),
            ColumnSpec(name: "a", type: .string),
            ColumnSpec(name: "b", type: .string)
        ]
        var draft = OperationDraft(kind: .selectColumns)
        draft.selectedColumns = ["a", "c"]
        XCTAssertEqual(draft.orderedColumns(schema: schema), ["c", "a"])
        draft.columnMode = .remove
        XCTAssertEqual(draft.orderedColumns(schema: schema), ["b"])
    }

    // MARK: - Graph editing

    func testAddInputCreatesBoundSourceAndSelection() async throws {
        let (model, node) = try await makeModelWithInput()
        XCTAssertEqual(model.sources.count, 1)
        XCTAssertEqual(model.bindings[node]?.id, model.sources[0].handle.id)
        XCTAssertEqual(model.selection, node)
        XCTAssertEqual(model.statuses[node], .succeeded)
        XCTAssertEqual(model.sources[0].rowCount, 4)
        XCTAssertEqual(model.sources[0].columnCount, 4)
    }

    func testApplyDoesNotRunAndMarksNodeStale() async throws {
        let (model, input) = try await makeModelWithInput()
        guard let filter = model.addStep(kind: .filter) else { return XCTFail("no filter") }
        model.updateDraft { $0.column = "status"; $0.filterOperator = .equals; $0.value = "paid" }
        XCTAssertTrue(model.canApply)
        model.applyDraft()
        XCTAssertEqual(model.graph.node(filter)?.operation,
                       .filter(column: "status", op: .equals, value: "paid"))
        XCTAssertTrue(model.stale.contains(filter))
        XCTAssertEqual(model.statuses[filter], .stale)
        XCTAssertNil(model.results[filter], "Apply must not execute")
    }

    func testPreviewChangesDoesNotCommitTheDraft() async throws {
        let (model, _) = try await makeModelWithInput()
        guard let filter = model.addStep(kind: .filter) else { return XCTFail("no filter") }
        let saved = model.graph.node(filter)?.operation
        model.updateDraft { $0.column = "status"; $0.filterOperator = .equals; $0.value = "paid" }
        model.previewChanges()
        await waitUntil { model.previewOutcome != nil || model.previewError != nil }
        XCTAssertNil(model.previewError)
        XCTAssertEqual(model.previewOutcome?.result.rowCount, 2)
        XCTAssertEqual(model.graph.node(filter)?.operation, saved, "Preview must not commit")
        XCTAssertEqual(model.statuses[filter], .idle)
    }

    func testRunExecutesFilterAndKeepsSourceUnchanged() async throws {
        let (model, input) = try await makeModelWithInput()
        guard let filter = model.addStep(kind: .filter) else { return XCTFail("no filter") }
        model.updateDraft { $0.column = "status"; $0.filterOperator = .equals; $0.value = "paid" }
        model.applyDraft()
        model.run(targets: [filter])
        await waitUntil { model.runPhase == .idle }
        XCTAssertEqual(model.runPhase, .idle)
        XCTAssertEqual(model.results[filter]?.rowCount, 2)
        XCTAssertEqual(model.statuses[filter], .succeeded)
        XCTAssertTrue(model.stale.isEmpty, "successful run clears stale")
        XCTAssertEqual(model.bindings[input]?.id, model.sources[0].handle.id, "source handle unchanged")
    }

    func testMoveNodeDoesNotInvalidateResults() async throws {
        let (model, _) = try await makeModelWithInput()
        guard let filter = model.addStep(kind: .filter) else { return XCTFail("no filter") }
        model.updateDraft { $0.column = "status"; $0.filterOperator = .equals; $0.value = "paid" }
        model.applyDraft()
        model.run(targets: [filter])
        await waitUntil { model.runPhase == .idle }
        XCTAssertTrue(model.stale.isEmpty)
        model.moveNode(filter, to: PointCodable(x: 500, y: 400))
        XCTAssertTrue(model.stale.isEmpty, "position is display-only")
        XCTAssertEqual(model.statuses[filter], .succeeded)
    }

    func testConnectRejectsCycleAndDuplicate() async throws {
        let (model, _) = try await makeModelWithInput()
        guard let a = model.addStep(kind: .filter),
              let b = model.addStep(kind: .selectColumns) else { return XCTFail("no nodes") }
        XCTAssertFalse(model.connect(source: b, target: a), "cycle must be rejected")
        XCTAssertNotNil(model.statusMessage)
        XCTAssertFalse(model.connect(source: a, target: b), "duplicate edge must be rejected")
    }

    func testDisableMarksBypassAndStale() async throws {
        let (model, _) = try await makeModelWithInput()
        guard let filter = model.addStep(kind: .filter) else { return XCTFail("no filter") }
        model.toggleEnabled(filter)
        XCTAssertEqual(model.graph.node(filter)?.isEnabled, false)
        XCTAssertEqual(model.statuses[filter], .disabled)
        XCTAssertTrue(model.stale.contains(filter))
    }

    func testDeleteNodeRemovesEdgesAndStalesDownstream() async throws {
        let (model, _) = try await makeModelWithInput()
        guard let filter = model.addStep(kind: .filter),
              let select = model.addStep(kind: .selectColumns) else { return XCTFail("no nodes") }
        XCTAssertTrue(model.graph.edges.contains { $0.source == filter && $0.target == select })
        model.deleteNode(filter)
        XCTAssertNil(model.graph.node(filter))
        XCTAssertFalse(model.graph.edges.contains { $0.source == filter || $0.target == filter })
        XCTAssertTrue(model.stale.contains(select))
    }

    func testRunFromNodeOnlyTouchesThatSubgraph() async throws {
        let (model, input) = try await makeModelWithInput()
        guard let filter = model.addStep(kind: .filter) else { return XCTFail("no filter") }
        model.updateDraft { $0.column = "status"; $0.filterOperator = .equals; $0.value = "paid" }
        model.applyDraft()
        guard let select = model.addStep(kind: .selectColumns) else { return XCTFail("no select") }
        model.applyDraft()
        model.runFrom(select)
        await waitUntil { model.runPhase == .idle }
        XCTAssertNotNil(model.results[select])
        XCTAssertNotNil(model.results[filter], "upstream is computed to satisfy the target")
        XCTAssertNotNil(model.bindings[input])
    }

    func testDraftValidationSurfacesMissingInput() async throws {
        let engine = DataEngine()
        let model = WorkspaceModel(dataEngine: engine)
        // A step with no input cannot be configured.
        model.replaceGraphForSnapshot(graph: {
            var graph = FlowGraph()
            graph.addNode(FlowNode(title: "Filter", kind: .filter))
            return graph
        }())
        if let id = model.graph.nodes.keys.first { model.selectNode(id) }
        XCTAssertFalse(model.draftValidationErrors.isEmpty)
    }
}

extension WorkspaceModelTests {
    func testJoinFlowRunsWithSecondInputAndDiagnostics() async throws {
        let engine = DataEngine(memoryBudgetBytes: 64 * 1024 * 1024, maxPreviewRows: 100)
        let model = WorkspaceModel(dataEngine: engine)

        let ordersURL = try makeCSV()
        let customersURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("customers-\(UUID().uuidString).csv")
        try """
        customer_id,name
        1,Alice
        2,Bob
        9,Zoe
        """.write(to: customersURL, atomically: true, encoding: .utf8)
        addTeardownBlock { try? FileManager.default.removeItem(at: customersURL) }

        let orders = try await engine.importCSV(url: ordersURL, config: CSVImportConfig())
        let ordersAdded = await model.addInput(result: orders.result, name: "orders.csv", url: ordersURL)
        let ordersNode = try XCTUnwrap(ordersAdded)
        model.selectNode(ordersNode)
        guard let filter = model.addStep(kind: .filter) else { return XCTFail("no filter") }
        model.updateDraft { $0.column = "status"; $0.filterOperator = .equals; $0.value = "paid" }
        model.applyDraft()
        guard let select = model.addStep(kind: .selectColumns) else { return XCTFail("no select") }
        model.applyDraft()
        guard let join = model.addStep(kind: .join) else { return XCTFail("no join") }

        let customers = try await engine.importCSV(url: customersURL, config: CSVImportConfig())
        let customersAdded = await model.addInput(result: customers.result, name: "customers.csv", url: customersURL)
        let customersNode = try XCTUnwrap(customersAdded)
        model.selectNode(join)
        XCTAssertTrue(model.connect(source: customersNode, target: join))
        model.updateDraft { draft in
            draft.joinKind = .inner
            draft.joinKeys = [JoinKeyPair(leftColumn: "id", rightColumn: "customer_id")]
        }
        XCTAssertTrue(model.draftValidationErrors.isEmpty, "\(model.draftValidationErrors)")
        model.applyDraft()
        model.run(targets: [join])
        await waitUntil(timeout: 20) { model.runPhase == .idle }
        let description = model.graph.nodes.values.map { "\($0.title)=\(model.statuses[$0.id]?.rawValue ?? "nil")" }
        XCTAssertEqual(model.statuses[join], .succeeded, "nodes: \(description) issues: \(model.issues.map(\.message))")
        XCTAssertNotNil(model.results[join]?.joinDiagnostics)
        XCTAssertEqual(model.results[join]?.rowCount, 2)
    }
}

extension WorkspaceModelTests {
    func testRunStaleAlsoRunsDownstreamNodes() async throws {
        let (model, _) = try await makeModelWithInput()
        guard let filter = model.addStep(kind: .filter) else { return XCTFail("no filter") }
        model.updateDraft { $0.column = "status"; $0.filterOperator = .equals; $0.value = "paid" }
        model.applyDraft()
        model.run(targets: [filter])
        await waitUntil { model.runPhase == .idle }
        guard let select = model.addStep(kind: .selectColumns) else { return XCTFail("no select") }
        model.applyDraft()
        guard let output = model.addStep(kind: .output) else { return XCTFail("no output") }
        XCTAssertTrue(model.stale.contains(select))
        model.run() // stale set is non-empty: Run must also visit downstream (spec §5.5/D9)
        await waitUntil { model.runPhase == .idle }
        XCTAssertNotNil(model.results[select])
        XCTAssertNotNil(model.results[output], "downstream output must run when an upstream step is stale")
        XCTAssertTrue(model.stale.isEmpty)
    }
}

extension WorkspaceModelTests {
    func testFixtureJoinProducesRowsAndDiagnostics() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("wsfix-\(UUID().uuidString)")
        let paths = try SnapshotFixture.writeAll(to: dir, orderRows: 2_000)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let engine = DataEngine(memoryBudgetBytes: 128 * 1024 * 1024, maxPreviewRows: 500)
        let model = WorkspaceModel(dataEngine: engine)
        let orders = try await engine.importCSV(url: paths.orders, config: SnapshotFixture.ordersConfig)
        let ordersAdded = await model.addInput(result: orders.result, name: "orders.csv", url: paths.orders)
        let ordersNode = try XCTUnwrap(ordersAdded)
        model.selectNode(ordersNode)
        guard let filter = model.addStep(kind: .filter) else { return XCTFail("no filter") }
        model.updateDraft { $0.column = "status"; $0.filterOperator = .equals; $0.value = "paid" }
        model.applyDraft()
        guard let select = model.addStep(kind: .selectColumns) else { return XCTFail("no select") }
        model.applyDraft()
        guard let join = model.addStep(kind: .join) else { return XCTFail("no join") }
        let customers = try await engine.importCSV(url: paths.customers, config: SnapshotFixture.customersConfig)
        let customersAdded = await model.addInput(result: customers.result, name: "customers.csv", url: paths.customers)
        let customersNode = try XCTUnwrap(customersAdded)
        model.selectNode(join)
        XCTAssertTrue(model.connect(source: customersNode, target: join))
        model.updateDraft { draft in
            draft.joinKeys = [JoinKeyPair(leftColumn: "customer_id", rightColumn: "customer_id")]
        }
        XCTAssertTrue(model.draftValidationErrors.isEmpty, "\(model.draftValidationErrors)")
        model.applyDraft()
        model.run(targets: [join])
        await waitUntil(timeout: 20) { model.runPhase == .idle }
        let result = model.results[join]
        XCTAssertNotNil(result, "issues \(model.issues.map(\.message))")
        // debug line removed after verification
        XCTAssertGreaterThan(result?.rowCount ?? 0, 0)
        XCTAssertNotNil(result?.joinDiagnostics)
    }
}

extension WorkspaceModelTests {
    func testPipelineExportOriginNamesOnlyIncludeAncestors() async throws {
        let (model, _) = try await makeModelWithInput()
        let secondURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("other-\(UUID().uuidString).csv")
        try "customer_id,name\n1,Alice\n".write(to: secondURL, atomically: true, encoding: .utf8)
        addTeardownBlock { try? FileManager.default.removeItem(at: secondURL) }
        let second = try await model.dataEngine.importCSV(url: secondURL, config: CSVImportConfig())
        _ = await model.addInput(result: second.result, name: "other.csv", url: secondURL)

        model.selectNode(model.sources[0].nodeID)
        guard let filter = model.addStep(kind: .filter) else { return XCTFail("no filter") }
        model.updateDraft { $0.column = "status"; $0.filterOperator = .equals; $0.value = "paid" }
        model.applyDraft()
        model.run(targets: [filter])
        await waitUntil { model.runPhase == .idle }
        guard let context = await model.exportContext(for: filter) else {
            return XCTFail("no context")
        }
        XCTAssertEqual(context.originSourceNames, ["orders.csv"],
                       "unrelated source must not appear as pipeline provenance")
    }

    func testPipelineExportCannotOverwriteSourceByUIOrEngine() async throws {
        let (model, _) = try await makeModelWithInput()
        let source = model.sources[0].sourceURL!
        let original = try String(contentsOf: source, encoding: .utf8)
        guard let filter = model.addStep(kind: .filter) else { return XCTFail("no filter") }
        model.updateDraft { $0.column = "status"; $0.filterOperator = .equals; $0.value = "paid" }
        model.applyDraft()
        model.run(targets: [filter])
        await waitUntil { model.runPhase == .idle }
        guard let result = model.results[filter] else { return XCTFail("no result") }

        // UI pre-block: the derived result carries every origin source.
        guard let context = await model.exportContext(for: filter) else { return XCTFail("no context") }
        XCTAssertTrue(context.protectedSourceURLs.contains(source))
        let draft = ExportDraft(context: context, engine: model.dataEngine)
        draft.setDestination(source)
        XCTAssertTrue(draft.destinationMatchesSource)
        XCTAssertNotNil(draft.validationMessage)
        XCTAssertFalse(draft.canExport)

        // Engine deny-list: even a direct low-level call is refused.
        var settings = CSVExportSettings()
        settings.overwritePolicy = .overwrite
        do {
            _ = try await model.dataEngine.exportCSV(handle: result.handle, to: source, settings: settings)
            XCTFail("pipeline export to an original source must be refused")
        } catch {
            XCTAssertEqual(try String(contentsOf: source, encoding: .utf8), original)
        }
    }

    func testApplyDuringRunIsBlockedAndDoesNotMutateGraph() async throws {
        let (model, _) = try await makeModelWithInput()
        guard let filter = model.addStep(kind: .filter) else { return XCTFail("no filter") }
        let saved = model.graph.node(filter)?.operation
        model.updateDraft { $0.column = "status"; $0.filterOperator = .equals; $0.value = "paid" }
        XCTAssertTrue(model.canApply)
        model.setRunPhaseForSnapshot(.running)
        XCTAssertFalse(model.canApply)
        XCTAssertFalse(model.canPreview)
        model.applyDraft()
        XCTAssertEqual(model.graph.node(filter)?.operation, saved)
        XCTAssertFalse(model.connect(source: model.sources[0].nodeID, target: filter))
        model.setRunPhaseForSnapshot(.idle)
    }

    func testApplyStalesDownstreamAndApplyAndRunRefreshesIt() async throws {
        let (model, _) = try await makeModelWithInput()
        guard let filter = model.addStep(kind: .filter) else { return XCTFail("no filter") }
        model.updateDraft { $0.column = "status"; $0.filterOperator = .equals; $0.value = "paid" }
        model.applyDraft()
        guard let select = model.addStep(kind: .selectColumns) else { return XCTFail("no select") }
        model.applyDraft()
        guard let output = model.addStep(kind: .output) else { return XCTFail("no output") }
        model.run()
        await waitUntil { model.runPhase == .idle }
        XCTAssertTrue(model.stale.isEmpty)

        model.selectNode(filter)
        model.updateDraft { $0.value = "pending" }
        model.applyDraft(runAfter: true)
        XCTAssertTrue(model.stale.contains(select) || model.results[select] != nil)
        await waitUntil { model.runPhase == .idle }
        XCTAssertTrue(model.stale.isEmpty, "Apply & Run must refresh the downstream")
        XCTAssertEqual(model.results[filter]?.rowCount, 1)
        XCTAssertEqual(model.results[output]?.rowCount, 1)
    }

    func testDeleteNodeReleasesExecutionCache() async throws {
        let (model, _) = try await makeModelWithInput()
        guard let filter = model.addStep(kind: .filter) else { return XCTFail("no filter") }
        model.updateDraft { $0.column = "status"; $0.filterOperator = .equals; $0.value = "paid" }
        model.applyDraft()
        model.run(targets: [filter])
        await waitUntil { model.runPhase == .idle }
        let cached = await model.execution.cachedResult(for: filter)
        XCTAssertNotNil(cached)
        model.deleteNode(filter)
        var after: NodeExecutionResult? = cached
        for _ in 0..<100 {
            after = await model.execution.cachedResult(for: filter)
            if after == nil { break }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertNil(after)
    }

    func testConnectStalesDownstreamOfTarget() async throws {
        let (model, _) = try await makeModelWithInput()
        guard let a = model.addStep(kind: .filter),
              let b = model.addStep(kind: .selectColumns),
              let c = model.addStep(kind: .output) else { return XCTFail("no nodes") }
        model.applyDraft()
        model.run()
        await waitUntil { model.runPhase == .idle }
        model.disconnect(source: b, target: c)
        XCTAssertTrue(model.stale.contains(c))
        _ = a
    }
}

extension WorkspaceModelTests {
    func testDisabledNodeWithoutInputStaysDisabled() async throws {
        let engine = DataEngine()
        let model = WorkspaceModel(dataEngine: engine)
        var graph = FlowGraph()
        let disabled = FlowNode(title: "Filter", kind: .filter, isEnabled: false)
        graph.addNode(disabled)
        model.replaceGraphForSnapshot(graph: graph)
        model.run()
        for _ in 0..<100 where model.runPhase == .running {
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertEqual(model.statuses[disabled.id], .disabled)
    }

    func testConnectStalesTargetAndDownstream() async throws {
        let (model, _) = try await makeModelWithInput()
        guard let a = model.addStep(kind: .filter) else { return XCTFail("no filter") }
        model.applyDraft()
        guard let b = model.addStep(kind: .selectColumns) else { return XCTFail("no select") }
        model.applyDraft()
        guard let c = model.addStep(kind: .output) else { return XCTFail("no output") }
        model.run()
        await waitUntil { model.runPhase == .idle }
        model.disconnect(source: b, target: c)
        model.connect(source: b, target: c)
        XCTAssertTrue(model.stale.contains(c))
        _ = a
    }
}

extension WorkspaceModelTests {
    func testAddInputIsBlockedDuringRun() async throws {
        let engine = DataEngine()
        let model = WorkspaceModel(dataEngine: engine)
        let url = try makeCSV()
        let imported = try await engine.importCSV(url: url, config: CSVImportConfig())
        model.setRunPhaseForSnapshot(.running)
        let blocked = await model.addInput(result: imported.result, name: "orders.csv", url: url)
        XCTAssertNil(blocked)
        XCTAssertTrue(model.sources.isEmpty)
        model.setRunPhaseForSnapshot(.idle)
        let accepted = await model.addInput(result: imported.result, name: "orders.csv", url: url)
        XCTAssertNotNil(accepted)
    }
}
