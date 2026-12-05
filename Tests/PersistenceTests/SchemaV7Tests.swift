// DataPrep Studio — PersistenceTests (P6-002): schema v7.
// Spec references: DPS-SSD-001 §8.1 (schema version, migration, recoverable
// backup), §4.7 (Pivot); owner DEC-BRIEF-28.
//
// v6→v7 adds pivot as persisted vocabulary: `Operation.pivot` and
// `NodeKind.pivot`. The change is additive: a v6 package decodes unchanged, is
// rewritten as v7, and keeps a recoverable `.pre-migration-v6-*` sibling
// backup. A v7 package containing a pivot step is intentionally unreadable by a
// v6 build (version gate, clean error).

import Foundation
import XCTest
import Domain
@testable import Persistence

final class SchemaV7Tests: XCTestCase {

    private var store: ProjectStore!
    private var workdir: URL!

    override func setUpWithError() throws {
        store = ProjectStore()
        workdir = FileManager.default.temporaryDirectory
            .appendingPathComponent("dps-v7-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workdir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workdir)
    }

    func testCurrentSchemaIsV7() {
        XCTAssertEqual(ProjectSchema.current, 8)
        XCTAssertEqual(ProjectStore.schemaVersion, 8)
    }

    // MARK: - v7 pivot vocabulary round-trip

    func testV7PackageRoundTripsPivotNode() throws {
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

        let package = workdir.appendingPathComponent("PivotV7.dataprep")
        try store.save(ProjectSnapshot(
            manifest: ProjectManifest(name: "Pivot v7"),
            sources: [source],
            workflow: workflow
        ), to: package)

        let workflowJSON = try String(
            contentsOf: package.appendingPathComponent("workflow.json"),
            encoding: .utf8
        )
        XCTAssertTrue(workflowJSON.contains("\"pivot\""), "pivot must persist")
        XCTAssertTrue(workflowJSON.contains("\"keyColumns\""))
        XCTAssertTrue(workflowJSON.contains("\"pivotColumn\""))

        let reopened = try store.open(at: package)
        XCTAssertEqual(reopened.manifest.schemaVersion, 8)
        XCTAssertEqual(reopened.workflow, workflow)
        XCTAssertEqual(reopened.workflow.nodes.first { $0.kind == .pivot }?.operation,
                       pivot.operation)

        let backups = try FileManager.default.contentsOfDirectory(atPath: workdir.path)
            .filter { $0.contains("pre-migration") }
        XCTAssertTrue(backups.isEmpty, "unexpected migration backup: \(backups)")
    }

    func testPivotWithCountStarRoundTripsWithoutValueColumn() throws {
        let node = FlowNode(
            title: "Count matrix",
            kind: .pivot,
            operation: .pivot(
                keyColumns: ["region", "status"],
                pivotColumn: "month",
                valueColumn: nil,
                measure: AggregateMeasure(function: .countStar)
            )
        )
        let output = FlowNode(title: "Result", kind: .output)
        let workflow = WorkflowDocument(
            nodes: [node, output],
            edges: [FlowEdge(source: node.id, target: output.id)]
        )
        let package = workdir.appendingPathComponent("CountStarV7.dataprep")
        try store.save(ProjectSnapshot(
            manifest: ProjectManifest(name: "Count star v7"),
            sources: [],
            workflow: workflow
        ), to: package)

        let reopened = try store.open(at: package)
        XCTAssertEqual(reopened.workflow.nodes.first { $0.kind == .pivot }?.operation,
                       node.operation)
    }

    // MARK: - v6 → v7 migration

    func testV6PackageMigratesToV7WithRecoverableBackup() throws {
        let csvURL = workdir.appendingPathComponent("orders.csv")
        try "id,status\n1,paid\n".write(to: csvURL, atomically: true, encoding: .utf8)
        let source = SourceReference(
            path: csvURL,
            displayName: "orders.csv",
            importConfiguration: ImportConfiguration(format: .csv)
        )
        let input = FlowNode(id: source.id, title: "orders.csv", kind: .input)
        let aggregate = FlowNode(
            title: "By status",
            kind: .aggregate,
            operation: .aggregate(
                groupBy: ["status"],
                measures: [AggregateMeasure(function: .countStar)]
            )
        )
        let output = FlowNode(title: "Result", kind: .output)
        let workflow = WorkflowDocument(
            nodes: [input, aggregate, output],
            edges: [
                FlowEdge(source: input.id, target: aggregate.id),
                FlowEdge(source: aggregate.id, target: output.id)
            ]
        )

        // Authored as v6: what an existing user has on disk.
        let package = workdir.appendingPathComponent("LegacyV6.dataprep")
        try store.save(ProjectSnapshot(
            manifest: ProjectManifest(name: "Legacy v6", schemaVersion: 6),
            sources: [source],
            workflow: workflow
        ), to: package)

        let originalSources = try Data(contentsOf: package.appendingPathComponent("sources.json"))
        let originalWorkflow = try Data(contentsOf: package.appendingPathComponent("workflow.json"))

        let migrated = try store.open(at: package)
        XCTAssertEqual(migrated.manifest.schemaVersion, 8)
        XCTAssertEqual(migrated.sources, [source])
        XCTAssertEqual(migrated.workflow, workflow)

        // Exactly one recoverable pre-migration-v6 backup, byte-identical.
        let backups = try FileManager.default.contentsOfDirectory(atPath: workdir.path)
            .filter { $0.hasPrefix(".LegacyV6.dataprep.pre-migration-v6-") }
        XCTAssertEqual(backups.count, 1, "expected one pre-migration-v6 backup")
        let backup = workdir.appendingPathComponent(try XCTUnwrap(backups.first))
        let backupManifest = try ProjectStore.makeDecoder().decode(
            ProjectManifest.self,
            from: Data(contentsOf: backup.appendingPathComponent("manifest.json"))
        )
        XCTAssertEqual(backupManifest.schemaVersion, 6)
        XCTAssertEqual(
            try Data(contentsOf: backup.appendingPathComponent("sources.json")),
            originalSources
        )
        XCTAssertEqual(
            try Data(contentsOf: backup.appendingPathComponent("workflow.json")),
            originalWorkflow
        )

        // Re-open uses the current schema; no second migration.
        let reopened = try store.open(at: package)
        XCTAssertEqual(reopened.manifest.schemaVersion, 8)
        let afterReopen = try FileManager.default.contentsOfDirectory(atPath: workdir.path)
            .filter { $0.hasPrefix(".LegacyV6.dataprep.pre-migration-") }
        XCTAssertEqual(afterReopen.count, 1)
    }
}
