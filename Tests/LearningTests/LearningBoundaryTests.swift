// DataPrep Studio — LearningTests (P5): TASK-P5-003 persistence boundary.
// Q7: learning state is session-only. The learning layer does not bump the
// project schema; snapshot shape is unchanged, and Learning value types are not
// Codable. (Current schema is v8 since TASK-P6-011; this test pins whatever
// `ProjectSchema.current` is.)
//
// This is a contract test, not a migration test: P5-003 must NOT add a schema
// field or bump the version. P5-001/P5-002 own v3/v4.

import Foundation
import XCTest
import Domain
import Persistence
import Learning

final class LearningBoundaryTests: XCTestCase {

    func testProjectSchemaStaysAtCurrentVersion() {
        // The learning layer never owns a schema bump (v8 comes from P6-011).
        XCTAssertEqual(ProjectSchema.current, 8)
        let manifest = ProjectManifest(name: "P5 boundary")
        XCTAssertEqual(manifest.schemaVersion, 8)
    }

    func testProjectSnapshotShapeHasNoLearningFields() throws {
        let snapshot = ProjectSnapshot(
            manifest: ProjectManifest(name: "P5 boundary"),
            sources: [],
            workflow: WorkflowDocument(nodes: [
                FlowNode(title: "Aggregate", kind: .aggregate, operation: .aggregate(
                    groupBy: ["region"],
                    measures: [AggregateMeasure(function: .countStar)]
                )),
                FlowNode(title: "Unpivot", kind: .unpivot, operation: .unpivot(
                    columns: ["jan"],
                    nameColumn: "name",
                    valueColumn: "value"
                ))
            ])
        )

        XCTAssertEqual(Mirror(reflecting: snapshot).children.compactMap(\.label),
                       ["manifest", "sources", "workflow"])
        XCTAssertEqual(Mirror(reflecting: snapshot.manifest).children.compactMap(\.label),
                       ["schemaVersion", "projectID", "name", "createdAt", "lastModified"])
        XCTAssertEqual(Mirror(reflecting: snapshot.workflow).children.compactMap(\.label),
                       ["nodes", "edges"])

        // No learning vocabulary leaks into the persisted JSON.
        let json = try XCTUnwrap(String(data: encodedJSON(snapshot), encoding: .utf8))
        XCTAssertFalse(json.lowercased().contains("learning"))
        XCTAssertFalse(json.lowercased().contains("learner"))
        XCTAssertFalse(json.lowercased().contains("dismiss"))
        XCTAssertTrue(json.contains("\"schemaVersion\":8"))

        // The snapshot still round-trips with both P5 operations (no schema
        // change, no new field).
        let decoded = try JSONDecoder().decode(ProjectSnapshot.self, from: encodedJSON(snapshot))
        XCTAssertEqual(decoded, snapshot)
    }

    func testLearningValueTypesAreNotCodable() {
        let state = LearningState(
            isLearnerModeEnabled: true,
            dismissedConceptCardIDs: ["concept.aggregate"],
            dismissedHintIDs: ["hint/x"]
        )
        let card = ConceptCardCatalog.aggregate
        let hint = QualityHintMapper.hint(for: QualityDiagnostic(
            code: "aggregate.emptyInput",
            severity: .info,
            message: "empty"
        ))

        // Runtime conformance check: these values cannot be encoded into a
        // project package or a recovery file.
        XCTAssertFalse(state is any Codable)
        XCTAssertFalse(card is any Codable)
        XCTAssertFalse(hint is any Codable)
        XCTAssertFalse(isCodableType(LearningState.self))
        XCTAssertFalse(isCodableType(ConceptCard.self))
        XCTAssertFalse(isCodableType(QualityHint.self))
        XCTAssertFalse(isCodableType(QualityDiagnostic.self))

        // And the project types remain Codable (sanity check that the test is
        // actually distinguishing the two groups).
        XCTAssertTrue(isCodableType(ProjectSnapshot.self))
        XCTAssertTrue(isCodableType(WorkflowDocument.self))
        XCTAssertTrue(isCodableType(Domain.Operation.self))
    }

    func testLearningStateReopenSurvivesNoProjectMapping() {
        // A session state can be recreated empty after relaunch: nothing in the
        // project package carries dismissals (Q7). This documents the intended
        // loss of dismissals across launches.
        var state = LearningState(isLearnerModeEnabled: true)
        state.dismissConceptCard(id: "concept.aggregate")
        state.dismissHint(id: "hint/x")
        let relaunched = LearningState(isLearnerModeEnabled: true)
        XCTAssertTrue(relaunched.dismissedConceptCardIDs.isEmpty)
        XCTAssertTrue(relaunched.dismissedHintIDs.isEmpty)
        XCTAssertNotEqual(state, relaunched)
    }
}

/// Runtime Codable-metatype check without a compile-time "always true" warning.
private func isCodableType<T>(_ type: T.Type) -> Bool {
    (type as Any) is any Codable.Type
}
