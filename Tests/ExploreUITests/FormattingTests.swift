// DataPrep Studio — Explore (P2) tests: formatting, validation, copy and
// accessibility labels. These are the strings the UI actually renders.

import XCTest
import Domain
import DataEngine
@testable import ExploreUI

final class FormattingTests: XCTestCase {

    func testCountsUseGrouping() {
        XCTAssertEqual(Formatters.count(248_310), "248,310")
        XCTAssertEqual(Formatters.count(0), "0")
        XCTAssertEqual(Formatters.basisCounts(10_000, 248_310), "10,000 / 248,310")
        XCTAssertEqual(Formatters.rowRange(offset: 0, shown: 100, total: 4_795), "Rows 1–100 of 4,795")
        XCTAssertEqual(Formatters.rowRange(offset: 4_700, shown: 95, total: 4_795), "Rows 4,701–4,795 of 4,795")
    }

    func testBytesAreHumanReadable() {
        XCTAssertTrue(Formatters.bytes(704_879).contains("KB") || Formatters.bytes(704_879).contains("kB"))
        XCTAssertTrue(Formatters.memory(64 * 1024 * 1024).contains("MB"))
    }

    func testDateCellsAreNormalisedForDisplayOnly() {
        XCTAssertEqual(Formatters.cellText("2026-10-30T00:00:00Z", type: .date), "2026-10-30")
        XCTAssertEqual(Formatters.cellText("2026-10-30T13:45:00Z", type: .datetime), "2026-10-30 13:45")
        XCTAssertEqual(Formatters.cellText("not a date", type: .date), "not a date")
        XCTAssertEqual(Formatters.cellText("2026-10-30T00:00:00Z", type: .string), "2026-10-30T00:00:00Z")
    }

    func testPreviewCellStatusesStayDistinct() {
        XCTAssertEqual(PreviewCell.value("paid").displayString, "paid")
        XCTAssertEqual(PreviewCell.null.displayString, "")
        XCTAssertEqual(PreviewCell.emptyString.displayString, "")
        XCTAssertEqual(PreviewCell.invalid(original: "").displayString, "<invalid>")
        XCTAssertEqual(PreviewCell.invalid(original: "unknown").displayString, "unknown")

        XCTAssertEqual(A11y.cellValueLabel(.null, column: "note", type: .string), "null")
        XCTAssertEqual(A11y.cellValueLabel(.emptyString, column: "note", type: .string), "empty string")
        XCTAssertEqual(A11y.cellValueLabel(.invalid(original: "unknown"), column: "items", type: .integer), "invalid, original unknown")
        XCTAssertEqual(A11y.cellLabel(rowID: 3, column: "total", cell: .value("210.75"), type: .decimal),
                       "Row 4, total, 210.75, decimal")
    }

    func testImportConfigSummaryShowsRecordedValues() {
        var config = CSVImportConfig()
        config.delimiter = ";"
        config.encoding = .isoLatin1
        config.quoteCharacter = "'"
        config.decimalSeparator = ","
        config.thousandsSeparator = "."
        config.dateFormats = ["dd.MM.yyyy"]
        let summary = ImportConfigSummary(config)
        XCTAssertEqual(summary.delimiterLabel, ";")
        XCTAssertEqual(summary.encodingLabel, "ISO Latin-1")
        XCTAssertEqual(summary.quoteLabel, "'")
        XCTAssertEqual(summary.quoteEscapeLabel, "' / doubled")
        XCTAssertEqual(summary.decimalThousandsLabel, ", / .")
        XCTAssertEqual(summary.dateLabel, "dd.MM.yyyy")
        XCTAssertEqual(summary.emptyFieldLabel, "null")
    }

    func testConfigValidationMirrorsEngineRules() {
        var config = CSVImportConfig()
        config.decimalSeparator = ","
        XCTAssertTrue(ConfigValidation.validate(config).contains { $0.field == .decimal })

        config = CSVImportConfig()
        config.thousandsSeparator = ";"
        XCTAssertTrue(ConfigValidation.validate(config).isEmpty)
        config.thousandsSeparator = ","
        XCTAssertTrue(ConfigValidation.validate(config).contains { $0.field == .thousands })

        config = CSVImportConfig()
        config.delimiter = ";;"
        XCTAssertTrue(ConfigValidation.validate(config).contains { $0.field == .delimiter })

        config = CSVImportConfig()
        config.delimiter = "\n"
        XCTAssertTrue(ConfigValidation.validate(config).contains { $0.field == .delimiter })
    }

    func testExportValidation() {
        XCTAssertNil(ConfigValidation.validateExport(delimiter: ",", quote: "\"", decimal: ".", thousands: nil))
        XCTAssertNotNil(ConfigValidation.validateExport(delimiter: ",", quote: "\"", decimal: ",", thousands: nil))
        XCTAssertNotNil(ConfigValidation.validateExport(delimiter: ";", quote: ";", decimal: ".", thousands: nil))
        XCTAssertNotNil(ConfigValidation.validateExport(delimiter: ",", quote: "\"", decimal: ".", thousands: "."))
        XCTAssertNotNil(ConfigValidation.validateExport(delimiter: ",", quote: "\"", decimal: "\n", thousands: nil))
    }

    func testErrorCopyIsSpecific() {
        let malformed = ErrorCopy.importError(ImportError.malformedRow(line: 4_201, expectedColumns: 12, actualColumns: 13))
        XCTAssertEqual(malformed.title, "Import stopped at line 4,201")
        XCTAssertEqual(malformed.detail, "Expected 12 columns, found 13.")

        let empty = ErrorCopy.importError(ImportError.emptyFile)
        XCTAssertEqual(empty.title, "This file is empty")

        let source = ErrorCopy.engineError(.exportWouldOverwriteSource("/tmp/orders.csv"))
        XCTAssertTrue(source.title.contains("overwrite the original source"))

        let changed = ErrorCopy.engineError(.sourceChangedOnReload("/tmp/a.csv"))
        let missing = ErrorCopy.engineError(.sourceMissingOnReload("/tmp/a.csv"))
        XCTAssertNotEqual(changed.title, missing.title)
    }

    func testProfilePresentationNeverLabelsSamplesExact() {
        let sampledStat: ProfileStatistic = .sampledValue(.decimal(0.5), sample: 10_000, total: 248_310)
        let profile = ColumnProfile(
            columnName: "discount",
            columnType: .decimal,
            missingCount: 500,
            missingPercent: 0.05,
            distinctCount: 5,
            topDistribution: nil,
            min: sampledStat,
            max: sampledStat,
            statLabel: .sampled(sample: 10_000, total: 248_310)
        )
        let basis = ProfileBasis(mode: .quick, rowsTotal: 248_310, rowsScanned: 10_000, isSampled: true, configuration: ProfilingConfiguration())
        let result = ProfileResult(profiles: [profile], basis: basis, generation: 0, fromCache: false)
        let presentation = ProfilePresentation(result)

        XCTAssertTrue(presentation.isSampled)
        XCTAssertEqual(presentation.chipText, "sampled 10,000 / 248,310")
        XCTAssertTrue(presentation.statisticText(profile.min, type: .decimal).hasPrefix("~"))
        XCTAssertEqual(presentation.missingText(profile), "500 (5.0%) of sample")
        XCTAssertEqual(presentation.distinctText(profile), "5 · sample")
        XCTAssertNil(presentation.topValues(profile), "nil distribution must not become a fake chart")
    }

    func testExactPresentationHasNoTilde() {
        let stat: ProfileStatistic = .value(.integer(0))
        let profile = ColumnProfile(
            columnName: "items",
            columnType: .integer,
            missingCount: 12_406,
            missingPercent: 0.05,
            distinctCount: 5,
            topDistribution: nil,
            min: stat,
            max: .value(.integer(12)),
            statLabel: .exact(248_310)
        )
        let basis = ProfileBasis(mode: .full, rowsTotal: 248_310, rowsScanned: 248_310, isSampled: false, configuration: ProfilingConfiguration())
        let presentation = ProfilePresentation(ProfileResult(profiles: [profile], basis: basis, generation: 0, fromCache: true))
        XCTAssertFalse(presentation.isSampled)
        XCTAssertEqual(presentation.chipText, "exact 248,310 / 248,310")
        XCTAssertEqual(presentation.statisticText(profile.min, type: .integer), "0")
        XCTAssertEqual(presentation.missingText(profile), "12,406 (5.0%)")
        XCTAssertEqual(presentation.cacheNote, "cached · generation 0")
    }

    func testTopValuesAreBoundedAndSortedByCount() {
        let profile = ColumnProfile(
            columnName: "status",
            columnType: .string,
            missingCount: 0,
            missingPercent: 0,
            distinctCount: 5,
            topDistribution: ["paid": 7_120, "refunded": 1_240, "pending": 980],
            min: .notApplicable,
            max: .notApplicable,
            statLabel: .sampled(sample: 10_000, total: 248_310)
        )
        let basis = ProfileBasis(mode: .quick, rowsTotal: 248_310, rowsScanned: 10_000, isSampled: true, configuration: ProfilingConfiguration())
        let presentation = ProfilePresentation(ProfileResult(profiles: [profile], basis: basis, generation: 0, fromCache: false))
        let values = presentation.topValues(profile)
        XCTAssertEqual(values?.count, 3)
        XCTAssertEqual(values?.first?.value, "paid")
        XCTAssertEqual(values?.first?.fraction, 1.0)
    }

    func testDiagnosticsBadgeCountsCodesNotItems() {
        let report = ImportReport(
            rowsRead: 8_000,
            rowsImported: 7_992,
            rowsSkipped: 8,
            rowsQuarantined: 0,
            rowsOmitted: 0,
            isPartial: false,
            issues: [
                ImportIssue(kind: .malformedRow, line: 997, message: "bad shape"),
                ImportIssue(kind: .malformedRow, line: 1_994, message: "bad shape"),
                ImportIssue(kind: .conversionFailed, line: 0, column: "items", message: "216 failed"),
            ],
            issuesTruncated: false,
            conversions: [ColumnConversionReport(column: "items", requestedType: .integer, appliedType: .integer, attempted: 7_992, succeeded: 7_776, failed: 216, failedExamples: ["unknown"], policy: .convertToNull)]
        )
        let diagnostics = [
            RuntimeDiagnostic(severity: .warning, code: "malformedRow", message: "bad shape"),
            RuntimeDiagnostic(severity: .warning, code: "malformedRow", message: "bad shape"),
            RuntimeDiagnostic(severity: .warning, code: "conversionFailed", message: "216 failed", column: "items"),
        ]
        let summary = DiagnosticsSummary(diagnostics: diagnostics, report: report)
        XCTAssertEqual(summary.codeCount, 2)
        XCTAssertEqual(summary.badgeText, "⚠ 2 categories")
        XCTAssertEqual(summary.categories.count, 2)
        XCTAssertEqual(summary.categories.first { $0.code == "malformedRow" }?.itemCount, 8)
        XCTAssertEqual(summary.categories.first { $0.code == "conversionFailed" }?.itemCount, 216)
        XCTAssertEqual(summary.exportWarningLine, "2 unresolved warning categories: malformedRow 8 rows skipped · conversionFailed 216.")
    }

    func testAccessibilityLabelsCarryNamesAndStates() {
        XCTAssertEqual(
            A11y.sourceLabel(name: "orders.csv", rows: 248_310, columns: 12, pinned: true, partial: false, evicted: false),
            "orders.csv, 248,310 rows, 12 columns, pinned"
        )
        XCTAssertEqual(
            A11y.sourceLabel(name: "customers.csv", rows: 180, columns: 8, pinned: false, partial: false, evicted: true),
            "customers.csv, 180 rows, 8 columns, evicted, metadata only"
        )
        XCTAssertEqual(A11y.gridLabel(name: "orders.csv", offset: 0, shown: 100, total: 4_795),
                       "Preview grid, orders.csv, rows 1 to 100 of 4,795")
        XCTAssertEqual(A11y.exportPrimaryLabel(rows: 7_992, columns: 12), "Export CSV, 7,992 rows, 12 columns")
        let basis = ProfileBasis(mode: .quick, rowsTotal: 248_310, rowsScanned: 10_000, isSampled: true, configuration: ProfilingConfiguration())
        XCTAssertEqual(A11y.profileBasisLabel(basis: basis), "Quick profile, sampled, 10,000 of 248,310 rows")
        XCTAssertEqual(A11y.progressLabel(ProfileProgress(completedColumns: 4, totalColumns: 12, fraction: 1.0 / 3.0)),
                       "4 of 12 columns, 33 percent")
    }
}
