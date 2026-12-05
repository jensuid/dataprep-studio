// DataPrep Studio — PersistenceTests (P5-008): schema v6.
// Spec references: DPS-SSD-001 §8.1 (schema version, migration, recoverable
// backup), §4.2 (import vocabulary); owner DEC-BRIEF-22.
//
// v5→v6 adds JSON as persisted source/import vocabulary: `SourceFormat.json`
// and `ImportConfiguration.nestedValuePolicy`. The change is additive: a v5
// package has CSV/TSV sources only and decodes unchanged, is rewritten as v6,
// and keeps a recoverable `.pre-migration-v5-*` sibling backup.
//
// A4 note (TASK-P6-002): assertions that used to pin the *current* schema to 6
// now expect 7 (schema v7 adds pivot vocabulary). The v5/v6 migration fixtures
// and backup contents are unchanged.

import Foundation
import XCTest
import Domain
@testable import Persistence

final class SchemaV6Tests: XCTestCase {

    private var store: ProjectStore!
    private var workdir: URL!

    override func setUpWithError() throws {
        store = ProjectStore()
        workdir = FileManager.default.temporaryDirectory
            .appendingPathComponent("dps-v6-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workdir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workdir)
    }

    func testCurrentSchemaIsV7() {
        XCTAssertEqual(ProjectSchema.current, 8)
        XCTAssertEqual(ProjectStore.schemaVersion, 8)
    }

    // MARK: - v6 JSON vocabulary round-trip

    func testV6PackageRoundTripsJSONSourceAndNestedPolicy() throws {
        let jsonURL = workdir.appendingPathComponent("orders.json")
        try "[{\"id\":1}]".write(to: jsonURL, atomically: true, encoding: .utf8)
        let source = SourceReference(
            path: jsonURL,
            displayName: "orders.json",
            importConfiguration: ImportConfiguration(
                format: .json,
                encoding: "UTF-8",
                malformedRowPolicy: .skipWithCount,
                columnTypeOverrides: ["id": .integer],
                previewRowLimit: 500,
                nestedValuePolicy: .compactJSONString
            )
        )
        let input = FlowNode(id: source.id, title: "orders.json", kind: .input)
        let output = FlowNode(title: "Result", kind: .output)
        let workflow = WorkflowDocument(
            nodes: [input, output],
            edges: [FlowEdge(source: input.id, target: output.id)]
        )

        let package = workdir.appendingPathComponent("JSONV6.dataprep")
        try store.save(ProjectSnapshot(
            manifest: ProjectManifest(name: "JSON v6"),
            sources: [source],
            workflow: workflow
        ), to: package)

        let sourcesJSON = try String(
            contentsOf: package.appendingPathComponent("sources.json"),
            encoding: .utf8
        )
        XCTAssertTrue(sourcesJSON.contains("\"json\""), "JSON source format must persist")
        XCTAssertTrue(sourcesJSON.contains("\"compactJSONString\""),
                      "nested value policy must persist")

        let reopened = try store.open(at: package)
        XCTAssertEqual(reopened.manifest.schemaVersion, 8)
        XCTAssertEqual(reopened.sources, [source])
        XCTAssertEqual(reopened.workflow, workflow)

        // No migration backup for a package authored at v6.
        let backups = try FileManager.default.contentsOfDirectory(atPath: workdir.path)
            .filter { $0.contains("pre-migration") }
        XCTAssertTrue(backups.isEmpty, "unexpected migration backup: \(backups)")
    }

    func testNestedPolicyDefaultsWhenKeyIsAbsent() throws {
        // A hand-written/older v6-era import block without the new key must
        // still decode; the default is the owner-decided compact policy.
        let json = """
        {
          "format": "json",
          "delimiter": ",",
          "hasHeaderRow": true,
          "encoding": "UTF-8",
          "nullTokens": [],
          "treatsEmptyStringsAsNull": false,
          "malformedRowPolicy": "fail",
          "emptyStringPolicy": "missing",
          "quoteCharacter": "\\"",
          "decimalSeparator": ".",
          "dateFormats": [],
          "invalidValuePolicy": "convertToNull",
          "columnTypeOverrides": {}
        }
        """
        let decoder = ProjectStore.makeDecoder()
        let config = try decoder.decode(ImportConfiguration.self, from: Data(json.utf8))
        XCTAssertEqual(config.format, .json)
        XCTAssertEqual(config.nestedValuePolicy, .compactJSONString)
    }

    // MARK: - v5 → v6 migration

    func testV5PackageMigratesToV6WithRecoverableBackup() throws {
        let csvURL = workdir.appendingPathComponent("orders.csv")
        try "id,status\n1,paid\n".write(to: csvURL, atomically: true, encoding: .utf8)
        let source = SourceReference(
            path: csvURL,
            displayName: "orders.csv",
            importConfiguration: ImportConfiguration(format: .csv)
        )
        let input = FlowNode(id: source.id, title: "orders.csv", kind: .input)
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

        // Authored as v5: what an existing user has on disk.
        let package = workdir.appendingPathComponent("LegacyV5.dataprep")
        try store.save(ProjectSnapshot(
            manifest: ProjectManifest(name: "Legacy v5", schemaVersion: 5),
            sources: [source],
            workflow: workflow
        ), to: package)

        let originalSources = try Data(contentsOf: package.appendingPathComponent("sources.json"))
        let originalWorkflow = try Data(contentsOf: package.appendingPathComponent("workflow.json"))

        let migrated = try store.open(at: package)
        XCTAssertEqual(migrated.manifest.schemaVersion, 8)
        XCTAssertEqual(migrated.sources, [source])
        XCTAssertEqual(migrated.workflow, workflow)
        XCTAssertEqual(migrated.sources.first?.importConfiguration.nestedValuePolicy,
                       .compactJSONString)

        // Exactly one recoverable pre-migration-v5 backup, byte-identical.
        let backups = try FileManager.default.contentsOfDirectory(atPath: workdir.path)
            .filter { $0.hasPrefix(".LegacyV5.dataprep.pre-migration-v5-") }
        XCTAssertEqual(backups.count, 1, "expected one pre-migration-v5 backup")
        let backup = workdir.appendingPathComponent(try XCTUnwrap(backups.first))
        let backupManifest = try ProjectStore.makeDecoder().decode(
            ProjectManifest.self,
            from: Data(contentsOf: backup.appendingPathComponent("manifest.json"))
        )
        XCTAssertEqual(backupManifest.schemaVersion, 5)
        XCTAssertEqual(
            try Data(contentsOf: backup.appendingPathComponent("sources.json")),
            originalSources
        )
        XCTAssertEqual(
            try Data(contentsOf: backup.appendingPathComponent("workflow.json")),
            originalWorkflow
        )

        // Re-open is a plain v6 open; no second migration.
        let reopened = try store.open(at: package)
        XCTAssertEqual(reopened.manifest.schemaVersion, 8)
        let afterReopen = try FileManager.default.contentsOfDirectory(atPath: workdir.path)
            .filter { $0.hasPrefix(".LegacyV5.dataprep.pre-migration-") }
        XCTAssertEqual(afterReopen.count, 1)
    }
}
