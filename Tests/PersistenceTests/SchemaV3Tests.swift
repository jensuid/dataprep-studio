// DataPrep Studio — PersistenceTests (P5): TASK-P5-001 schema v3 regression
// after the TASK-P5-002 v4 bump.
// Spec references: DPS-SSD-001 §8.1 (schema version, migration, recoverable
// backup), §4.7 (aggregate/unpivot operations become persisted vocabulary).
//
// v2→v3 added `Operation.aggregate`; v3→v4 adds `Operation.unpivot`. Both are
// purely additive enum vocabulary changes, so older workflows decode unchanged.
// This file now pins the v3 regression specifically: a v3 package containing an
// aggregate step must still open (as v4) with a recoverable v3 backup, and the
// v1/v2 direct-migration paths must keep working.
//
// A4 note: the previous version of this file asserted `ProjectSchema.current ==
// 3` and migration targets of 3. TASK-P5-002 mandates the schema bump to 4, so
// those version expectations are updated (not weakened); the aggregate
// round-trip assertions are strengthened with the v3 backup check.

import Foundation
import XCTest
import Domain
@testable import Persistence

final class SchemaV3Tests: XCTestCase {

    private var store: ProjectStore!
    private var workdir: URL!

    override func setUpWithError() throws {
        store = ProjectStore()
        workdir = FileManager.default.temporaryDirectory
            .appendingPathComponent("dps-v3-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workdir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workdir)
    }

    private func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    // MARK: - Schema gate

    func testCurrentSchemaVersion() {
        XCTAssertEqual(ProjectSchema.current, 7)
        XCTAssertEqual(ProjectStore.schemaVersion, 7)
    }

    // MARK: - v2 → v4 migration

    func testV2PackageMigratesToV4AndKeepsRecoverableBackup() throws {
        let input = FlowNode(title: "orders.csv", kind: .input)
        let filter = FlowNode(
            title: "Paid only",
            kind: .filter,
            operation: .filter(column: "status", op: .equals, value: "paid")
        )
        let output = FlowNode(title: "Result", kind: .output)
        let workflow = WorkflowDocument(
            nodes: [input, filter, output],
            edges: [
                FlowEdge(source: input.id, target: filter.id),
                FlowEdge(source: filter.id, target: output.id)
            ]
        )

        // Authored as v2 on purpose: `save` writes the caller's manifest version.
        let package = workdir.appendingPathComponent("LegacyV2.dataprep")
        let snapshot = ProjectSnapshot(
            manifest: ProjectManifest(name: "Legacy v2", schemaVersion: 2),
            sources: [],
            workflow: workflow
        )
        try store.save(snapshot, to: package)

        let originalWorkflow = try Data(contentsOf: package.appendingPathComponent("workflow.json"))
        let originalManifest = try decoder().decode(
            ProjectManifest.self,
            from: Data(contentsOf: package.appendingPathComponent("manifest.json"))
        )
        XCTAssertEqual(originalManifest.schemaVersion, 2)

        let migrated = try store.open(at: package)
        XCTAssertEqual(migrated.manifest.schemaVersion, 7)
        XCTAssertEqual(migrated.workflow.nodes, workflow.nodes)
        XCTAssertEqual(migrated.workflow.edges, workflow.edges)
        XCTAssertTrue(migrated.sources.isEmpty)

        // Recoverable sibling backup named after the ORIGINAL version.
        let siblings = try FileManager.default.contentsOfDirectory(atPath: workdir.path)
        let backups = siblings.filter { $0.hasPrefix(".LegacyV2.dataprep.pre-migration-v2-") }
        XCTAssertEqual(backups.count, 1, "expected one pre-migration-v2 backup, got \(siblings)")
        let backup = workdir.appendingPathComponent(try XCTUnwrap(backups.first))

        let backupManifest = try decoder().decode(
            ProjectManifest.self,
            from: Data(contentsOf: backup.appendingPathComponent("manifest.json"))
        )
        XCTAssertEqual(backupManifest.schemaVersion, 2)
        XCTAssertEqual(
            try Data(contentsOf: backup.appendingPathComponent("workflow.json")),
            originalWorkflow,
            "backup must preserve the original v2 workflow byte-for-byte"
        )

        // Re-open is now a plain v4 open (no second migration, no new backup).
        let reopened = try store.open(at: package)
        XCTAssertEqual(reopened.manifest.schemaVersion, 7)
        XCTAssertEqual(reopened.workflow.nodes, workflow.nodes)
        let afterReopen = try FileManager.default.contentsOfDirectory(atPath: workdir.path)
            .filter { $0.hasPrefix(".LegacyV2.dataprep.pre-migration-") }
        XCTAssertEqual(afterReopen.count, 1)
    }

    // MARK: - v3 aggregate package → v4 (regression)

    func testV3PackageWithAggregateStillOpensAtV4WithBackup() throws {
        let input = FlowNode(title: "orders.csv", kind: .input)
        let aggregate = FlowNode(
            title: "By region",
            kind: .aggregate,
            operation: .aggregate(groupBy: ["region"], measures: [
                AggregateMeasure(function: .countStar),
                AggregateMeasure(function: .countDistinct, column: "status"),
                AggregateMeasure(function: .sum, column: "total"),
                AggregateMeasure(function: .average, column: "total"),
                AggregateMeasure(function: .min, column: "when"),
                AggregateMeasure(function: .max, column: "qty")
            ])
        )
        let output = FlowNode(title: "Result", kind: .output)
        let workflow = WorkflowDocument(
            nodes: [input, aggregate, output],
            edges: [
                FlowEdge(source: input.id, target: aggregate.id),
                FlowEdge(source: aggregate.id, target: output.id)
            ]
        )

        // Authored as v3 on purpose: this is the package an existing user has
        // on disk. v3→v4 must not change its aggregate workflow.
        let package = workdir.appendingPathComponent("AggregateV3.dataprep")
        let snapshot = ProjectSnapshot(
            manifest: ProjectManifest(name: "Aggregate v3", schemaVersion: 3),
            sources: [],
            workflow: workflow
        )
        try store.save(snapshot, to: package)

        let originalWorkflow = try Data(contentsOf: package.appendingPathComponent("workflow.json"))
        let workflowJSON = try String(contentsOf: package.appendingPathComponent("workflow.json"),
                                      encoding: .utf8)
        XCTAssertTrue(workflowJSON.contains("\"aggregate\""), "aggregate must be persisted in v3")

        let migrated = try store.open(at: package)
        XCTAssertEqual(migrated.manifest.schemaVersion, 7)
        XCTAssertEqual(migrated.workflow.nodes, workflow.nodes)
        XCTAssertEqual(migrated.workflow.edges, workflow.edges)
        let reopenedAggregate = try XCTUnwrap(
            migrated.workflow.nodes.first { $0.kind == .aggregate }
        )
        XCTAssertEqual(reopenedAggregate.operation, aggregate.operation)

        // Exactly one recoverable pre-migration-v3 backup, byte-identical.
        let backups = try FileManager.default.contentsOfDirectory(atPath: workdir.path)
            .filter { $0.hasPrefix(".AggregateV3.dataprep.pre-migration-v3-") }
        XCTAssertEqual(backups.count, 1, "expected one pre-migration-v3 backup")
        let backup = workdir.appendingPathComponent(try XCTUnwrap(backups.first))
        let backupManifest = try decoder().decode(
            ProjectManifest.self,
            from: Data(contentsOf: backup.appendingPathComponent("manifest.json"))
        )
        XCTAssertEqual(backupManifest.schemaVersion, 3)
        XCTAssertEqual(
            try Data(contentsOf: backup.appendingPathComponent("workflow.json")),
            originalWorkflow
        )

        // Re-open is a plain v4 open; no second migration.
        let reopened = try store.open(at: package)
        XCTAssertEqual(reopened.manifest.schemaVersion, 7)
        let afterReopen = try FileManager.default.contentsOfDirectory(atPath: workdir.path)
            .filter { $0.hasPrefix(".AggregateV3.dataprep.pre-migration-") }
        XCTAssertEqual(afterReopen.count, 1)
    }

    /// A v1 package (pre-P4 import settings) still migrates directly to v4 with
    /// a pre-migration-v1 backup — the v2→v3→v4 steps must not break the v1 path.
    func testV1PackageStillMigratesDirectlyToV4() throws {
        let package = workdir.appendingPathComponent("LegacyV1.dataprep", isDirectory: true)
        try FileManager.default.createDirectory(at: package, withIntermediateDirectories: true)

        let manifestJSON: [String: Any] = [
            "schemaVersion": 1,
            "projectID": UUID().uuidString,
            "name": "Legacy v1",
            "createdAt": "2026-01-01T00:00:00Z",
            "lastModified": "2026-01-01T00:00:00Z"
        ]
        let workflowJSON: [String: Any] = ["nodes": [], "edges": []]
        try JSONSerialization.data(withJSONObject: manifestJSON, options: [.sortedKeys])
            .write(to: package.appendingPathComponent("manifest.json"))
        try JSONSerialization.data(withJSONObject: [Any](), options: [.sortedKeys])
            .write(to: package.appendingPathComponent("sources.json"))
        try JSONSerialization.data(withJSONObject: workflowJSON, options: [.sortedKeys])
            .write(to: package.appendingPathComponent("workflow.json"))

        let migrated = try store.open(at: package)
        XCTAssertEqual(migrated.manifest.schemaVersion, 7)
        let backups = try FileManager.default.contentsOfDirectory(atPath: workdir.path)
            .filter { $0.hasPrefix(".LegacyV1.dataprep.pre-migration-v1-") }
        XCTAssertEqual(backups.count, 1)
    }
}
