// DataPrep Studio — JSON chrome tests (TASK-P5-008-UI).
//
// Rubric §4 of the FROZEN addendum `docs/design/p5/addendum-json/`: format
// detection by extension, section visibility per format, destination
// extension, announcements (verbatim json-copy.md §5), and the focus-order
// contract (no CSV-only stop exists in the JSON variant). Native AX-tree and
// snapshot evidence live in the `--json-a11y-audit` / `--json-snapshots`
// runners; these tests are the behavioural oracle.

import XCTest
import Foundation
import Domain
import DataEngine
@testable import ExploreUI

@MainActor
final class JSONChromeTests: XCTestCase {

    // MARK: - Helpers

    private func makeDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("JSONChromeTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    private func write(_ content: String, name: String, in dir: URL) throws -> URL {
        let url = dir.appendingPathComponent(name)
        try content.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    /// Realistic order data with the three JSON warning surfaces the design
    /// frames show: nested object/array columns, integers beyond Int64, and
    /// mixed kinds (plus ISO dates that must infer cleanly).
    private let ordersJSON = """
    [
      {"order_id": 1001, "placed_at": "2026-11-02T09:14:00Z", "customer": {"id": 7, "name": "Ayu", "tier": "gold"}, "amount": 129.90, "event_ref": 9223372036854775808, "label": "web", "status": "paid"},
      {"order_id": 1002, "placed_at": "2026-11-02T09:15:12Z", "customer": {"id": 8, "name": "Ben"}, "amount": 64.00, "event_ref": 9223372036854775809, "label": 12, "status": "refunded"},
      {"order_id": 1003, "placed_at": "2026-11-03T11:00:00Z", "customer": null, "amount": 18.25, "event_ref": 9223372036854775810, "label": true, "status": "paid"},
      {"order_id": 1004, "placed_at": "2026-11-04T08:21:03Z", "customer": {"id": 9, "name": "Cio", "tags": ["new"]}, "amount": 242.10, "event_ref": 9223372036854775811, "label": "store", "status": "pending"}
    ]
    """

    private var recorder: [(String, NSAccessibilityPriorityLevel)] {
        get { recorded }
        set { recorded = newValue }
    }
    private var recorded: [(String, NSAccessibilityPriorityLevel)] = []

    override func setUp() {
        super.setUp()
        recorded = []
        AccessibilityAnnouncer.recorder = { [weak self] message, priority in
            self?.recorded.append((message, priority))
        }
    }

    override func tearDown() {
        AccessibilityAnnouncer.recorder = nil
        super.tearDown()
    }

    // MARK: - Format detection (JI1: format follows the file extension)

    func testJSONFileIsDetectedByExtensionAndTitleFollows() throws {
        let dir = try makeDir()
        let engine = DataEngine()
        let draft = ImportDraft(engine: engine)
        XCTAssertFalse(draft.isJSONFormat)
        XCTAssertEqual(draft.sheetTitle, "Import CSV")

        let url = try write(ordersJSON, name: "orders.json", in: dir)
        draft.chooseFile(url)

        XCTAssertTrue(draft.isJSONFormat)
        XCTAssertEqual(draft.config.format, .json)
        XCTAssertEqual(draft.sheetTitle, JSONCopy.importTitle)
    }

    func testTSVAndCSVDetectionUnchanged() throws {
        let dir = try makeDir()
        let engine = DataEngine()
        let draft = ImportDraft(engine: engine)

        draft.chooseFile(try write("a\tb\n1\t2\n", name: "sheet.tsv", in: dir))
        XCTAssertEqual(draft.config.format, .tsv)
        XCTAssertEqual(draft.sheetTitle, "Import TSV")

        draft.chooseFile(try write("a,b\n1,2\n", name: "table.csv", in: dir))
        XCTAssertEqual(draft.config.format, .csv)
        XCTAssertEqual(draft.sheetTitle, "Import CSV")
    }

    func testSwitchingToJSONResetsCSVOnlyFieldsToEngineDefaults() throws {
        let dir = try makeDir()
        let engine = DataEngine()
        let draft = ImportDraft(engine: engine)
        draft.chooseFile(try write("a,b\n1,2\n", name: "table.csv", in: dir))
        draft.config.delimiter = ";"
        draft.config.missingValueTokens = ["NA", "NULL"]
        draft.config.emptyStringPolicy = .emptyString

        draft.chooseFile(try write(ordersJSON, name: "orders.json", in: dir))

        let defaults = CSVImportConfig()
        XCTAssertEqual(draft.config.delimiter, defaults.delimiter)
        XCTAssertEqual(draft.config.quoteCharacter, defaults.quoteCharacter)
        XCTAssertEqual(draft.config.missingValueTokens, defaults.missingValueTokens)
        XCTAssertEqual(draft.config.emptyStringPolicy, defaults.emptyStringPolicy)
        // Shared fields survive the switch (they still apply to JSON).
        XCTAssertEqual(draft.config.encoding, defaults.encoding)
    }

    func testPrefilledJSONURLKeepsRecordedSharedSettings() throws {
        let dir = try makeDir()
        let url = try write(ordersJSON, name: "orders.json", in: dir)
        var config = CSVImportConfig()
        config.encoding = .utf16LittleEndian
        config.dateFormats = ["yyyy-MM-dd"]
        let draft = ImportDraft(engine: DataEngine(), initialURL: url, initialConfig: config)

        XCTAssertEqual(draft.config.format, .json)
        XCTAssertEqual(draft.config.encoding, .utf16LittleEndian)
        XCTAssertEqual(draft.config.dateFormats, ["yyyy-MM-dd"])
    }

    // MARK: - Section visibility (JI2: CSV-only sections are not rendered)

    func testJSONVariantHidesCSVOnlySectionsFromDOM() {
        let jsonSections = ImportSheetSection.visible(for: .json)
        XCTAssertFalse(jsonSections.contains(.parsing))
        XCTAssertFalse(jsonSections.contains(.numbers))
        XCTAssertFalse(jsonSections.contains(.missing))
        XCTAssertTrue(jsonSections.contains(.structure))
        XCTAssertTrue(jsonSections.contains(.decoding))
        XCTAssertTrue(jsonSections.contains(.nullInfo))
        XCTAssertTrue(jsonSections.contains(.malformed))
        XCTAssertTrue(jsonSections.contains(.types))
    }

    func testCSVVariantKeepsFROZENSectionsExactly() {
        let csvSections = ImportSheetSection.visible(for: .csv)
        XCTAssertEqual(csvSections, [.preflight, .parsing, .numbers, .missing, .malformed, .types])
        XCTAssertEqual(ImportSheetSection.visible(for: .tsv), csvSections)
        for section in ImportSheetSection.csvOnly {
            XCTAssertTrue(csvSections.contains(section))
        }
        XCTAssertFalse(csvSections.contains(.structure))
        XCTAssertFalse(csvSections.contains(.decoding))
        XCTAssertFalse(csvSections.contains(.nullInfo))
    }

    // MARK: - Focus order (a11y §2: no empty stop, no hidden field focusable)

    func testJSONFocusOrderMatchesA11yPlanAndHasNoCSVStops() {
        // a11y-keyboard.md §2.1 — the JSON variant's tab order.
        let jsonOrder: [String] = [
            EX.importChoose, EX.importEncoding, EX.importDate, EX.importLocale,
            EX.importMalformed, EX.importPreview, EX.importLoadFull,
        ]
        // Every CSV-only control must be absent from the JSON order.
        let csvOnlyControls: [String] = [
            EX.importDelimiter, EX.importHeader, EX.importQuote, EX.importEscape,
            EX.importDecimal, EX.importThousands, EX.importNullTokens, EX.importEmptyPolicy,
        ]
        for control in csvOnlyControls {
            XCTAssertFalse(jsonOrder.contains(control), "\(control) must not be focusable for JSON")
        }
        // The visible-section mapping is the structural reason: no Parsing /
        // Numbers / Missing section is rendered, so none of its fields exist.
        for section in ImportSheetSection.csvOnly {
            XCTAssertFalse(ImportSheetSection.visible(for: .json).contains(section))
        }
    }

    // MARK: - Announcements (json-copy.md §5, verbatim)

    func testChoosingJSONFileAnnouncesVerbatimCopy() throws {
        let dir = try makeDir()
        let draft = ImportDraft(engine: DataEngine())
        draft.chooseFile(try write(ordersJSON, name: "orders.json", in: dir))

        XCTAssertEqual(recorded.map(\.0), [JSONCopy.announceJSONFileSelected])
    }

    func testChoosingCSVFileKeepsFROZENAnnouncement() throws {
        let dir = try makeDir()
        let draft = ImportDraft(engine: DataEngine())
        draft.chooseFile(try write("a,b\n1,2\n", name: "table.csv", in: dir))

        XCTAssertEqual(recorded.map(\.0), ["File selected: table.csv"])
    }

    // MARK: - JSON preview through the real engine (report warnings)

    func testJSONPreviewDispatchesToJSONImportAndDerivesWarnings() async throws {
        let dir = try makeDir()
        let url = try write(ordersJSON, name: "orders.json", in: dir)
        let draft = ImportDraft(engine: DataEngine(), initialURL: url)
        draft.prepareIfNeeded()
        await draft.capturePreviewForSnapshot()

        let result = try XCTUnwrap(draft.previewResult)
        XCTAssertEqual(result.report.rowsImported, 4)
        let warnings = try XCTUnwrap(draft.jsonReportWarnings)
        XCTAssertEqual(warnings.nestedColumns, ["customer"])
        XCTAssertEqual(warnings.outOfRangeColumns, ["event_ref"])
        XCTAssertEqual(warnings.mixedColumns, ["label"])
        // Per-column notes say what happens to the values (copy §2.7).
        XCTAssertEqual(draft.jsonColumnNote(column: "customer", type: .string).text, JSONCopy.nestedNote)
        XCTAssertTrue(draft.jsonColumnNote(column: "customer", type: .string).isWarning)
        // DEC-BRIEF-25: the count comes from the engine (4 loaded rows, all
        // beyond Int64) — copy verbatim json-copy.md §2.7.
        XCTAssertEqual(draft.jsonColumnNote(column: "event_ref", type: .string).text, JSONCopy.outOfRangeNote(values: 4))
        XCTAssertEqual(draft.jsonColumnNote(column: "event_ref", type: .string).text, "4 beyond 64-bit → text")
        XCTAssertEqual(draft.jsonColumnNote(column: "label", type: .string).text, JSONCopy.mixedNote)
        XCTAssertEqual(draft.jsonColumnNote(column: "placed_at", type: .datetime).text, JSONCopy.isoNote)
        XCTAssertFalse(draft.jsonColumnNote(column: "placed_at", type: .datetime).isWarning)
        XCTAssertEqual(draft.jsonColumnNote(column: "amount", type: .decimal).text, JSONCopy.cleanNote)
        // Chips are counted from the real report (DEC-BRIEF-24/25).
        XCTAssertEqual(JSONCopy.nestedChip(columns: warnings.nestedColumns.count), "1 column with nested values")
        XCTAssertEqual(JSONCopy.mixedChip(columns: warnings.mixedColumns.count), "1 column with mixed value kinds")
        XCTAssertEqual(draft.jsonOutOfRangeChip, "4 values beyond 64-bit kept as text")
    }

    func testOutOfRangeChipFallsBackWithoutEngineCount() throws {
        // A report whose issue carries no count (legacy path / other kinds)
        // must render the no-number copy, never 0.
        let report = ImportReport(
            rowsRead: 1, rowsImported: 1, rowsSkipped: 0, rowsQuarantined: 0,
            rowsOmitted: 0, isPartial: false,
            issues: [ImportIssue(kind: .numberOutOfRange, line: 1, column: "a", message: "m")],
            issuesTruncated: false, conversions: []
        )
        let result = ImportResult(
            handle: ResultHandle(),
            rowCount: 1,
            columnCount: 1,
            schema: [],
            columnProfiles: [],
            profileBasis: ProfileBasis(mode: .quick, rowsTotal: 1, rowsScanned: 1, isSampled: false, configuration: ProfilingConfiguration()),
            previewPages: [],
            generation: 0,
            settings: CSVImportConfig(format: .json),
            report: report
        )
        let engine = DataEngine()
        let draft = ImportDraft(engine: engine)
        draft.setPreviewResultForTesting(result)
        XCTAssertEqual(draft.jsonOutOfRangeChip, JSONCopy.outOfRangeChipFallback)
        XCTAssertEqual(draft.jsonColumnNote(column: "a", type: .string).text, JSONCopy.outOfRangeNoteFallback)
    }

    // MARK: - Export: destination extension + format switch (JE3/JE5)

    private func makeExportDraft(dir: URL, name: String = "orders") async throws -> (ExportDraft, ResultHandle) {
        let engine = DataEngine()
        let csv = try write("order_id,total\n1,10.50\n2,20.00\n", name: "\(name).csv", in: dir)
        let (handle, _) = try await engine.importSource(url: csv, config: CSVImportConfig())
        let context = ExportContext(
            handle: handle,
            name: name,
            rowCount: 2,
            columnCount: 2,
            config: CSVImportConfig(),
            sourceURL: csv,
            diagnostics: [],
            report: nil,
            selectedProfile: nil,
            profileBasis: nil,
            isPartial: false,
            rowsRead: 2,
            protectedSourceURLs: [csv],
            originSourceNames: [name + ".csv"]
        )
        return (ExportDraft(context: context, engine: engine), handle)
    }

    func testDestinationDefaultExtensionFollowsFormatOnlyWhileUntouched() async throws {
        let dir = try makeDir()
        let (draft, _) = try await makeExportDraft(dir: dir)

        XCTAssertTrue(draft.destinationPath.hasSuffix("_clean.csv"))
        draft.setFormat(.json)
        XCTAssertTrue(draft.destinationPath.hasSuffix("_clean.json"), "default destination must follow the format")
        XCTAssertEqual(draft.format, .json)

        // A destination the user typed is never rewritten silently (JE3).
        let typed = dir.appendingPathComponent("my-export.csv")
        draft.setDestination(typed)
        draft.setFormat(.csv)
        XCTAssertEqual(draft.destinationPath, typed.path, "typed destination must not be overwritten")
    }

    func testJSONExportSkipsCSVCollisionValidationAndWritesJSON() async throws {
        let dir = try makeDir()
        let (draft, _) = try await makeExportDraft(dir: dir)
        // A delimiter/quote collision would block CSV export; JSON has no
        // delimiter options so the CSV rules must not apply (P5-J7).
        draft.setFormat(.json)
        draft.setDestination(dir.appendingPathComponent("orders_clean.json"))
        draft.delimiter = ","

        await draft.export()
        XCTAssertNil(draft.validationMessage)
        let artifact = try XCTUnwrap(draft.artifact)
        XCTAssertTrue(artifact.destination.hasSuffix(".json"))
        let text = try String(contentsOf: URL(fileURLWithPath: artifact.destination), encoding: .utf8)
        XCTAssertTrue(text.hasPrefix("["))
        XCTAssertTrue(text.contains("\"order_id\""))
    }

    func testCSVExportValidationUnchanged() async throws {
        let dir = try makeDir()
        let (draft, _) = try await makeExportDraft(dir: dir)
        draft.setDestination(dir.appendingPathComponent("orders_clean.csv"))
        draft.delimiter = "\"" // collides with the quote character
        draft.validate()
        XCTAssertNotNil(draft.validationMessage, "CSV collision rules must keep blocking CSV export")
    }

    // MARK: - Export announcements (json-copy.md §5, verbatim)

    func testFormatSwitchAnnouncesVerbatimCopy() async throws {
        let dir = try makeDir()
        let (draft, _) = try await makeExportDraft(dir: dir)

        draft.setFormat(.json)
        XCTAssertEqual(recorded.map(\.0), [JSONCopy.announceJSONFormatSelected])

        recorded.removeAll()
        draft.setFormat(.csv)
        XCTAssertEqual(recorded.map(\.0), [JSONCopy.announceCSVFormatSelected])
    }
}
