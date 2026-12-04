// DataPrep Studio — PersistenceTests (P5): TASK-P5-002 schema v4.
// Spec references: DPS-SSD-001 §8.1 (schema version, migration, recoverable
// backup), §4.7 (unpivot operation becomes persisted vocabulary).
//
// v3→v4 adds `Operation.unpivot`. A v4 package containing an unpivot step must
// round-trip exactly, and a v3 package (including aggregate) must still open as
// v4 — the v3 regression lives in SchemaV3Tests. v1→v4 and v2→v4 are covered
// there as well.

import Foundation
import XCTest
import Domain
@testable import Persistence

final class SchemaV4Tests: XCTestCase {

    private var store: ProjectStore!
    private var workdir: URL!

    override func setUpWithError() throws {
        store = ProjectStore()
        workdir = FileManager.default.temporaryDirectory
            .appendingPathComponent("dps-v4-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workdir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workdir)
    }

    // MARK: - Schema gate

    func testCurrentSchemaIsV5() {
        XCTAssertEqual(ProjectSchema.current, 5)
        XCTAssertEqual(ProjectStore.schemaVersion, 5)
    }

    // MARK: - v4 unpivot round-trip

    func testV4PackageRoundTripsUnpivotOperation() throws {
        let input = FlowNode(title: "wide.csv", kind: .input)
        let unpivot = FlowNode(
            title: "Months to rows",
            kind: .unpivot,
            operation: .unpivot(
                columns: ["jan", "feb", "mar"],
                nameColumn: "month",
                valueColumn: "amount"
            )
        )
        let output = FlowNode(title: "Result", kind: .output)
        let workflow = WorkflowDocument(
            nodes: [input, unpivot, output],
            edges: [
                FlowEdge(source: input.id, target: unpivot.id),
                FlowEdge(source: unpivot.id, target: output.id)
            ]
        )

        let package = workdir.appendingPathComponent("UnpivotV4.dataprep")
        let snapshot = ProjectSnapshot(
            manifest: ProjectManifest(name: "Unpivot v4"),
            sources: [],
            workflow: workflow
        )
        try store.save(snapshot, to: package)

        let workflowJSON = try String(
            contentsOf: package.appendingPathComponent("workflow.json"),
            encoding: .utf8
        )
        XCTAssertTrue(workflowJSON.contains("\"unpivot\""), "unpivot must be persisted in v4")

        let reopened = try store.open(at: package)
        XCTAssertEqual(reopened.manifest.schemaVersion, 5)
        XCTAssertEqual(reopened.workflow.nodes, workflow.nodes)
        XCTAssertEqual(reopened.workflow.edges, workflow.edges)
        let reopenedUnpivot = try XCTUnwrap(
            reopened.workflow.nodes.first { $0.kind == .unpivot }
        )
        XCTAssertEqual(reopenedUnpivot.operation, unpivot.operation)
        XCTAssertEqual(reopenedUnpivot.operation, .unpivot(
            columns: ["jan", "feb", "mar"],
            nameColumn: "month",
            valueColumn: "amount"
        ))

        // No migration backup for a package authored at the current version.
        let backups = try FileManager.default.contentsOfDirectory(atPath: workdir.path)
            .filter { $0.contains("pre-migration") }
        XCTAssertTrue(backups.isEmpty, "unexpected migration backup: \(backups)")
    }

    /// A v4 package may mix operations from both P5 engine cards; v4 is their
    /// common persisted vocabulary.
    func testV4PackageRoundTripsAggregateAndUnpivotTogether() throws {
        let input = FlowNode(title: "wide.csv", kind: .input)
        let aggregate = FlowNode(
            title: "By region",
            kind: .aggregate,
            operation: .aggregate(groupBy: ["region"], measures: [
                AggregateMeasure(function: .countStar)
            ])
        )
        let unpivot = FlowNode(
            title: "Months to rows",
            kind: .unpivot,
            operation: .unpivot(
                columns: ["jan", "feb"],
                nameColumn: "month",
                valueColumn: "amount"
            )
        )
        let output = FlowNode(title: "Result", kind: .output)
        let workflow = WorkflowDocument(
            nodes: [input, aggregate, unpivot, output],
            edges: [
                FlowEdge(source: input.id, target: aggregate.id),
                FlowEdge(source: aggregate.id, target: unpivot.id),
                FlowEdge(source: unpivot.id, target: output.id)
            ]
        )

        let package = workdir.appendingPathComponent("MixedV4.dataprep")
        try store.save(ProjectSnapshot(
            manifest: ProjectManifest(name: "Mixed v4"),
            sources: [],
            workflow: workflow
        ), to: package)

        let reopened = try store.open(at: package)
        XCTAssertEqual(reopened.manifest.schemaVersion, 5)
        XCTAssertEqual(reopened.workflow.nodes, workflow.nodes)
    }
}
