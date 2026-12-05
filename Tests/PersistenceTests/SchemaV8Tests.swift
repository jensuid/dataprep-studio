// DataPrep Studio — PersistenceTests (P6-011): schema v8.
// Spec references: DPS-SSD-001 §8.1 (schema version, migration, recoverable
// backup), Release 1.x (calculated fields); owner DEC-BRIEF-26.
//
// v7→v8 adds calculated fields as persisted vocabulary:
// `Operation.calculatedField(name:expression:)` + `NodeKind.calculatedField`.
// The expression is stored as the original text (D9), so an older build can
// still display it and revalidate it instead of losing information.
//
// The change is additive: a v7 package decodes unchanged, is rewritten as v8,
// and keeps a recoverable `.pre-migration-v7-*` sibling backup. A v8 package
// containing a calculated-field step is intentionally unreadable by a v7 build
// (version gate, clean error).

import Foundation
import XCTest
import Domain
@testable import Persistence

final class SchemaV8Tests: XCTestCase {

    private var store: ProjectStore!
    private var workdir: URL!

    override func setUpWithError() throws {
        store = ProjectStore()
        workdir = FileManager.default.temporaryDirectory
            .appendingPathComponent("dps-v8-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workdir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workdir)
    }

    func testCurrentSchemaIsV8() {
        XCTAssertEqual(ProjectSchema.current, 8)
        XCTAssertEqual(ProjectStore.schemaVersion, 8)
    }

    // MARK: - v8 calculated-field vocabulary round-trip

    func testV8PackageRoundTripsCalculatedFieldNodeWithExpressionText() throws {
        let csvURL = workdir.appendingPathComponent("orders.csv")
        try "id,status,amount\n1,paid,10\n".write(
            to: csvURL, atomically: true, encoding: .utf8
        )
        let source = SourceReference(
            path: csvURL,
            displayName: "orders.csv",
            importConfiguration: ImportConfiguration(format: .csv)
        )
        let input = FlowNode(id: source.id, title: "orders.csv", kind: .input)

        // Whitespace, brackets and quotes must survive verbatim (D9).
        let expression = "  IF([status] = 'paid', [amount], 0) & ' '  "
        let calculated = FlowNode(
            title: "Paid label",
            kind: .calculatedField,
            operation: .calculatedField(name: "paid_label", expression: expression)
        )
        let output = FlowNode(title: "Result", kind: .output)
        let workflow = WorkflowDocument(
            nodes: [input, calculated, output],
            edges: [
                FlowEdge(source: input.id, target: calculated.id),
                FlowEdge(source: calculated.id, target: output.id)
            ]
        )

        let package = workdir.appendingPathComponent("CalculatedV8.dataprep")
        try store.save(ProjectSnapshot(
            manifest: ProjectManifest(name: "Calculated v8"),
            sources: [source],
            workflow: workflow
        ), to: package)

        let workflowJSON = try String(
            contentsOf: package.appendingPathComponent("workflow.json"),
            encoding: .utf8
        )
        XCTAssertTrue(workflowJSON.contains("\"calculatedField\""),
                      "calculatedField must persist")
        XCTAssertTrue(workflowJSON.contains("\"expression\""))
        XCTAssertTrue(workflowJSON.contains("paid_label"))

        let reopened = try store.open(at: package)
        XCTAssertEqual(reopened.manifest.schemaVersion, 8)
        XCTAssertEqual(reopened.workflow, workflow)
        XCTAssertEqual(
            reopened.workflow.nodes.first { $0.kind == .calculatedField }?.operation,
            .calculatedField(name: "paid_label", expression: expression)
        )

        let backups = try FileManager.default.contentsOfDirectory(atPath: workdir.path)
            .filter { $0.contains("pre-migration") }
        XCTAssertTrue(backups.isEmpty, "unexpected migration backup: \(backups)")
    }

    func testInvalidExpressionTextSurvivesOpenAndIsRevalidatedAtUse() throws {
        // D9: persistence stores text, not a parsed AST. A package written by a
        // future/older build with an expression this build rejects must still be
        // displayable; the hard error surfaces when the step runs.
        let calculated = FlowNode(
            title: "Future expression",
            kind: .calculatedField,
            operation: .calculatedField(
                name: "future",
                expression: "SUM([a])" // not a v1 function
            )
        )
        let input = FlowNode(title: "source", kind: .input)
        let output = FlowNode(title: "Result", kind: .output)
        let workflow = WorkflowDocument(
            nodes: [input, calculated, output],
            edges: [
                FlowEdge(source: input.id, target: calculated.id),
                FlowEdge(source: calculated.id, target: output.id)
            ]
        )

        let package = workdir.appendingPathComponent("FutureExpressionV8.dataprep")
        try store.save(ProjectSnapshot(
            manifest: ProjectManifest(name: "Future expression v8"),
            sources: [],
            workflow: workflow
        ), to: package)

        let reopened = try store.open(at: package)
        XCTAssertEqual(
            reopened.workflow.nodes.first { $0.kind == .calculatedField }?.operation,
            .calculatedField(name: "future", expression: "SUM([a])")
        )

        XCTAssertNotNil(
            CalculatedFieldPlan.structuralError(name: "future", expression: "SUM([a])"),
            "the expression must be rejected when the step is used"
        )
    }

    // MARK: - v7 → v8 migration

    func testV7PackageMigratesToV8WithRecoverableBackup() throws {
        let csvURL = workdir.appendingPathComponent("sales.csv")
        try "region,month,amount\nEast,jan,10\n".write(
            to: csvURL, atomically: true, encoding: .utf8
        )
        let source = SourceReference(
            path: csvURL,
            displayName: "sales.csv",
            importConfiguration: ImportConfiguration(format: .csv)
        )
        let input = FlowNode(id: source.id, title: "sales.csv", kind: .input)
        let pivot = FlowNode(
            title: "Pivot",
            kind: .pivot,
            operation: .pivot(
                keyColumns: ["region"],
                pivotColumn: "month",
                valueColumn: "amount",
                measure: AggregateMeasure(function: .sum, column: "amount")
            )
        )
        let output = FlowNode(title: "Result", kind: .output)
        let workflow = WorkflowDocument(
            nodes: [input, pivot, output],
            edges: [
                FlowEdge(source: input.id, target: pivot.id),
                FlowEdge(source: pivot.id, target: output.id)
            ]
        )

        // Authored as v7: what an existing user has on disk.
        let package = workdir.appendingPathComponent("LegacyV7.dataprep")
        try store.save(ProjectSnapshot(
            manifest: ProjectManifest(name: "Legacy v7", schemaVersion: 7),
            sources: [source],
            workflow: workflow
        ), to: package)

        let originalSources = try Data(contentsOf: package.appendingPathComponent("sources.json"))
        let originalWorkflow = try Data(contentsOf: package.appendingPathComponent("workflow.json"))

        let migrated = try store.open(at: package)
        XCTAssertEqual(migrated.manifest.schemaVersion, 8)
        XCTAssertEqual(migrated.sources, [source])
        XCTAssertEqual(migrated.workflow, workflow)

        // Exactly one recoverable pre-migration-v7 backup, byte-identical.
        let backups = try FileManager.default.contentsOfDirectory(atPath: workdir.path)
            .filter { $0.hasPrefix(".LegacyV7.dataprep.pre-migration-v7-") }
        XCTAssertEqual(backups.count, 1, "expected one pre-migration-v7 backup")
        let backup = workdir.appendingPathComponent(try XCTUnwrap(backups.first))
        let backupManifest = try ProjectStore.makeDecoder().decode(
            ProjectManifest.self,
            from: Data(contentsOf: backup.appendingPathComponent("manifest.json"))
        )
        XCTAssertEqual(backupManifest.schemaVersion, 7)
        XCTAssertEqual(
            try Data(contentsOf: backup.appendingPathComponent("sources.json")),
            originalSources
        )
        XCTAssertEqual(
            try Data(contentsOf: backup.appendingPathComponent("workflow.json")),
            originalWorkflow
        )

        // Re-open is a plain v8 open; no second migration.
        let reopened = try store.open(at: package)
        XCTAssertEqual(reopened.manifest.schemaVersion, 8)
        let afterReopen = try FileManager.default.contentsOfDirectory(atPath: workdir.path)
            .filter { $0.hasPrefix(".LegacyV7.dataprep.pre-migration-") }
        XCTAssertEqual(afterReopen.count, 1)
    }
}
