// DataPrep Studio — PersistenceTests (P5): TASK-P5-007 schema v5.
// Spec references: DPS-SSD-001 §8.1 (schema version, migration, recoverable
// backup), §4.5 (join kinds become persisted vocabulary).
//
// v4→v5 adds `JoinKind.right` and `JoinKind.full`. The format change is
// additive: a v4 package with inner/left joins, aggregate and unpivot steps
// decodes unchanged, is rewritten as v5, and keeps a recoverable
// `.pre-migration-v4-*` sibling backup.
//
// A4 note (TASK-P5-008): the current schema advanced to v6 (JSON vocabulary), so
// this regression now asserts migration from v4 lands on the current version and
// still produces exactly one `.pre-migration-v4-*` backup. The join assertions
// are unchanged (not weakened).

import Foundation
import XCTest
import Domain
@testable import Persistence

final class SchemaV5Tests: XCTestCase {

    private var store: ProjectStore!
    private var workdir: URL!

    override func setUpWithError() throws {
        store = ProjectStore()
        workdir = FileManager.default.temporaryDirectory
            .appendingPathComponent("dps-v5-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workdir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workdir)
    }

    func testCurrentSchemaIsV6() {
        XCTAssertEqual(ProjectSchema.current, 6)
        XCTAssertEqual(ProjectStore.schemaVersion, 6)
    }

    // MARK: - v5 right/full round-trip

    func testV5PackageRoundTripsRightAndFullJoins() throws {
        let orders = FlowNode(title: "orders_400.csv", kind: .input)
        let customers = FlowNode(title: "customers.csv", kind: .input)
        let right = FlowNode(
            title: "Join customers",
            kind: .join,
            operation: .join(
                kind: .right,
                keys: [JoinKeyPair(leftColumn: "customer_id", rightColumn: "customer_id")]
            )
        )
        let full = FlowNode(
            title: "Full outer",
            kind: .join,
            operation: .join(
                kind: .full,
                keys: [JoinKeyPair(leftColumn: "order_id", rightColumn: "id")]
            )
        )
        let output = FlowNode(title: "Result", kind: .output)
        let workflow = WorkflowDocument(
            nodes: [orders, customers, right, full, output],
            edges: [
                FlowEdge(source: orders.id, target: right.id),
                FlowEdge(source: customers.id, sourcePortID: "out", target: right.id, targetPortID: "in-1"),
                FlowEdge(source: right.id, target: full.id),
                FlowEdge(source: customers.id, sourcePortID: "out", target: full.id, targetPortID: "in-1"),
                FlowEdge(source: full.id, target: output.id)
            ]
        )

        let package = workdir.appendingPathComponent("OuterJoinsV5.dataprep")
        try store.save(ProjectSnapshot(
            manifest: ProjectManifest(name: "Outer joins v5"),
            sources: [],
            workflow: workflow
        ), to: package)

        let workflowJSON = try String(
            contentsOf: package.appendingPathComponent("workflow.json"),
            encoding: .utf8
        )
        XCTAssertTrue(workflowJSON.contains("\"right\""), "right join must persist")
        XCTAssertTrue(workflowJSON.contains("\"full\""), "full join must persist")

        let reopened = try store.open(at: package)
        XCTAssertEqual(reopened.manifest.schemaVersion, 6)
        XCTAssertEqual(reopened.workflow.nodes, workflow.nodes)
        XCTAssertEqual(reopened.workflow.edges, workflow.edges)
        let reopenedJoinKinds = reopened.workflow.nodes.compactMap { node -> JoinKind? in
            if case .join(let kind, _)? = node.operation { return kind }
            return nil
        }
        XCTAssertEqual(reopenedJoinKinds, [.right, .full])

        // A package authored at the current version needs no migration backup.
        let backups = try FileManager.default.contentsOfDirectory(atPath: workdir.path)
            .filter { $0.contains("pre-migration") }
        XCTAssertTrue(backups.isEmpty, "unexpected migration backup: \(backups)")
    }

    // MARK: - v4 → v5 migration

    func testV4InnerLeftPackageMigratesToV5WithBackup() throws {
        let orders = FlowNode(title: "orders.csv", kind: .input)
        let customers = FlowNode(title: "customers.csv", kind: .input)
        let join = FlowNode(
            title: "Join customers",
            kind: .join,
            operation: .join(
                kind: .left,
                keys: [JoinKeyPair(leftColumn: "customer_id", rightColumn: "customer_id")]
            )
        )
        let unpivot = FlowNode(
            title: "Months to rows",
            kind: .unpivot,
            operation: .unpivot(columns: ["jan", "feb"], nameColumn: "month", valueColumn: "amount")
        )
        let aggregate = FlowNode(
            title: "By month",
            kind: .aggregate,
            operation: .aggregate(groupBy: ["month"], measures: [
                AggregateMeasure(function: .sum, column: "amount")
            ])
        )
        let output = FlowNode(title: "Result", kind: .output)
        let workflow = WorkflowDocument(
            nodes: [orders, customers, join, unpivot, aggregate, output],
            edges: [
                FlowEdge(source: orders.id, target: join.id),
                FlowEdge(source: customers.id, sourcePortID: "out", target: join.id, targetPortID: "in-1"),
                FlowEdge(source: join.id, target: unpivot.id),
                FlowEdge(source: unpivot.id, target: aggregate.id),
                FlowEdge(source: aggregate.id, target: output.id)
            ]
        )

        // Authored as v4: what an existing user has on disk.
        let package = workdir.appendingPathComponent("InnerLeftV4.dataprep")
        try store.save(ProjectSnapshot(
            manifest: ProjectManifest(name: "Inner/left v4", schemaVersion: 4),
            sources: [],
            workflow: workflow
        ), to: package)

        let originalWorkflow = try Data(contentsOf: package.appendingPathComponent("workflow.json"))
        let originalManifest = try Data(contentsOf: package.appendingPathComponent("manifest.json"))
        let originalSources = try Data(contentsOf: package.appendingPathComponent("sources.json"))

        let migrated = try store.open(at: package)
        XCTAssertEqual(migrated.manifest.schemaVersion, 6)
        XCTAssertEqual(migrated.workflow.nodes, workflow.nodes)
        XCTAssertEqual(migrated.workflow.edges, workflow.edges)
        let reopenedJoin = try XCTUnwrap(
            migrated.workflow.nodes.first { $0.kind == .join }
        )
        XCTAssertEqual(reopenedJoin.operation, join.operation, "inner/left semantics must not change")

        // Exactly one recoverable pre-migration-v4 backup, byte-identical.
        let backups = try FileManager.default.contentsOfDirectory(atPath: workdir.path)
            .filter { $0.hasPrefix(".InnerLeftV4.dataprep.pre-migration-v4-") }
        XCTAssertEqual(backups.count, 1, "expected one pre-migration-v4 backup")
        let backup = workdir.appendingPathComponent(try XCTUnwrap(backups.first))
        let backupManifest = try ProjectStore.makeDecoder().decode(
            ProjectManifest.self,
            from: Data(contentsOf: backup.appendingPathComponent("manifest.json"))
        )
        XCTAssertEqual(backupManifest.schemaVersion, 4)
        XCTAssertEqual(
            try Data(contentsOf: backup.appendingPathComponent("workflow.json")),
            originalWorkflow
        )
        XCTAssertEqual(
            try Data(contentsOf: backup.appendingPathComponent("manifest.json")),
            originalManifest
        )
        XCTAssertEqual(
            try Data(contentsOf: backup.appendingPathComponent("sources.json")),
            originalSources
        )

        // Re-open is a plain current-version open; no second migration.
        let reopened = try store.open(at: package)
        XCTAssertEqual(reopened.manifest.schemaVersion, 6)
        let afterReopen = try FileManager.default.contentsOfDirectory(atPath: workdir.path)
            .filter { $0.hasPrefix(".InnerLeftV4.dataprep.pre-migration-") }
        XCTAssertEqual(afterReopen.count, 1)
    }

    func testV4PackageWithoutOuterJoinsStillOpens() throws {
        let input = FlowNode(title: "orders.csv", kind: .input)
        let filter = FlowNode(
            title: "Paid only",
            kind: .filter,
            operation: .filter(column: "status", op: .equals, value: "paid")
        )
        let workflow = WorkflowDocument(
            nodes: [input, filter],
            edges: [FlowEdge(source: input.id, target: filter.id)]
        )
        let package = workdir.appendingPathComponent("PlainV4.dataprep")
        try store.save(ProjectSnapshot(
            manifest: ProjectManifest(name: "Plain v4", schemaVersion: 4),
            sources: [],
            workflow: workflow
        ), to: package)

        let migrated = try store.open(at: package)
        XCTAssertEqual(migrated.manifest.schemaVersion, 6)
        XCTAssertEqual(migrated.workflow.nodes, workflow.nodes)
    }
}
