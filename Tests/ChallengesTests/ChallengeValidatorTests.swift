// DataPrep Studio — ChallengesTests (P5): TASK-P5-006.
//
// The validator is tested against the real Execution engine and the real
// fixture files. A pass is proved by running a correct flow; failures are
// proved by changing one value/kind/row (not by mocking the validator).

import Foundation
import XCTest
import Domain
import DataEngine
import Execution
@testable import Challenges

final class ChallengeValidatorTests: XCTestCase {

    private var workdir: URL!
    private var engine: DataEngine!
    private var execution: ExecutionEngine!

    override func setUpWithError() throws {
        workdir = FileManager.default.temporaryDirectory
            .appendingPathComponent("dps-challenges-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workdir, withIntermediateDirectories: true)
        engine = DataEngine(memoryBudgetBytes: 128 * 1024 * 1024, maxPreviewRows: 200)
        execution = ExecutionEngine(dataEngine: engine)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workdir)
    }

    // MARK: - Fixture parity (Q-C1 / Phase 0 honesty)

    func testDirtyFixtureMatchesPhase0Bytes() throws {
        let repository = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // ChallengesTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // repo root
        let fixture = repository.appendingPathComponent("spikes/fixtures/dirty.csv")
        let expected = try String(contentsOf: fixture, encoding: .utf8)
        XCTAssertEqual(ChallengeFixtures.dirtyCSV(), expected,
                       "generated dirty.csv must be byte-identical to the Phase 0 fixture")

        // The challenge loader repairs the 976 malformed duplicate lines to
        // their first five fields: 20,000 valid rows, 19,024 ids.
        let repaired = ChallengeFixtures.dirtyChallengeCSV()
            .split(separator: "\n", omittingEmptySubsequences: true)
        XCTAssertEqual(repaired.count, 20_001, "header + 20,000 data rows")
        XCTAssertEqual(repaired.filter { $0.split(separator: ",", omittingEmptySubsequences: false).count != 5 }.count, 0)
        let ids = Set(repaired.dropFirst().map { $0.split(separator: ",")[0] })
        XCTAssertEqual(ids.count, 19_024)
    }

    func testMonthlyExpenseFixtureIs12x14WithExactTotals() throws {
        let repository = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let fixture = repository.appendingPathComponent("spikes/fixtures/monthly_expenses.csv")
        let csv = try String(contentsOf: fixture, encoding: .utf8)
        XCTAssertEqual(ChallengeFixtures.monthlyExpensesCSV(), csv,
                       "checked-in monthly fixture must match the generator")

        let lines = csv.split(separator: "\n", omittingEmptySubsequences: true)
        XCTAssertEqual(lines.count, 13, "header + 12 data rows")
        let header = lines[0].split(separator: ",")
        XCTAssertEqual(header.count, 14, "12 months + expense_id + team")
        XCTAssertEqual(header[0], "expense_id")
        XCTAssertEqual(header[1], "team")

        // Sum each month column in cents (exact 2dp, no tolerance).
        var totals = [Int](repeating: 0, count: 12)
        for line in lines.dropFirst() {
            let columns = line.split(separator: ",")
            XCTAssertEqual(columns.count, 14)
            for month in 0..<12 {
                let text = columns[2 + month]
                let parts = text.split(separator: ".")
                let cents = Int(parts[0])! * 100 + Int(parts[1])!
                totals[month] += cents
            }
        }
        XCTAssertEqual(totals, ChallengeFixtures.monthTotalsCents)
        XCTAssertEqual(totals.reduce(0, +), 7_645_822)
    }

    // MARK: - C1

    func testRetailChallengePassesWithCorrectFlow() async throws {
        let challenge = try XCTUnwrap(ChallengeCatalog.challenge(id: "retail-clean"))
        let report = try await runRetailFlow(challenge: challenge, swapCleanupAndDedupe: false)
        XCTAssertTrue(report.allPassed, failedSummary(report))
        XCTAssertEqual(report.totalCount, 6)
    }

    /// Output-only: two different valid step orders produce the same table and
    /// therefore the same pass. Nothing in the validator reads step order.
    func testRetailChallengeOrderIndependence() async throws {
        let challenge = try XCTUnwrap(ChallengeCatalog.challenge(id: "retail-clean"))
        let first = try await runRetailFlow(challenge: challenge, swapCleanupAndDedupe: false)
        let second = try await runRetailFlow(challenge: challenge, swapCleanupAndDedupe: true)
        XCTAssertTrue(first.allPassed, failedSummary(first))
        XCTAssertTrue(second.allPassed, failedSummary(second))
        XCTAssertEqual(first.checks.map(\.passed), second.checks.map(\.passed))
    }

    func testRetailChallengeFailsWhenDateIsNotConverted() async throws {
        let challenge = try XCTUnwrap(ChallengeCatalog.challenge(id: "retail-clean"))
        let handle = try await importFirstDataset(of: challenge)
        let cleanup = try await execution.executeOperation(
            .stringCleanup(column: "category", modes: [.trim, .lowercase]),
            on: handle, nodeID: UUID()
        )
        let dedupe = try await execution.executeOperation(
            .dedupe(keyColumns: ["id"], keep: .first),
            on: cleanup.handle, nodeID: UUID()
        )
        let num = try await execution.executeOperation(
            .typeConversion(column: "num", targetType: .decimal,
                            invalidPolicy: .convertToNull, dateFormat: nil),
            on: dedupe.handle, nodeID: UUID()
        )

        let report = ChallengeValidator.validate(
            snapshot: try await execution.snapshot(for: num),
            challenge: challenge
        )
        XCTAssertFalse(report.allPassed)
        let dates = try XCTUnwrap(report.checks.first { $0.id == "dates" })
        XCTAssertFalse(dates.passed)
        XCTAssertTrue(dates.actual.contains("string"), "actual: \(dates.actual)")
    }

    /// Negative control for the repaired fixture: without dedupe the table is
    /// 20,000 rows, so row count and unique-id checks must fail.
    func testRetailChallengeFailsWithoutDedupe() async throws {
        let challenge = try XCTUnwrap(ChallengeCatalog.challenge(id: "retail-clean"))
        let handle = try await importFirstDataset(of: challenge)
        let cleanup = try await execution.executeOperation(
            .stringCleanup(column: "category", modes: [.trim, .lowercase]),
            on: handle, nodeID: UUID()
        )
        let num = try await execution.executeOperation(
            .typeConversion(column: "num", targetType: .decimal,
                            invalidPolicy: .convertToNull, dateFormat: nil),
            on: cleanup.handle, nodeID: UUID()
        )
        let date = try await execution.executeOperation(
            .typeConversion(column: "date", targetType: .date,
                            invalidPolicy: .convertToNull, dateFormat: "d/M/yyyy"),
            on: num.handle, nodeID: UUID()
        )
        let report = ChallengeValidator.validate(
            snapshot: try await execution.snapshot(for: date),
            challenge: challenge
        )
        XCTAssertFalse(report.allPassed)
        let row = try XCTUnwrap(report.checks.first { $0.id == "row-count" })
        XCTAssertFalse(row.passed)
        XCTAssertEqual(row.actual, "20,000")
        let unique = try XCTUnwrap(report.checks.first { $0.id == "unique-ids" })
        XCTAssertFalse(unique.passed)
    }

    func testRetailChallengeFailsWhenCategoryIsNotNormalised() async throws {
        let challenge = try XCTUnwrap(ChallengeCatalog.challenge(id: "retail-clean"))
        let handle = try await importFirstDataset(of: challenge)
        let dedupe = try await execution.executeOperation(
            .dedupe(keyColumns: ["id"], keep: .first),
            on: handle, nodeID: UUID()
        )
        let num = try await execution.executeOperation(
            .typeConversion(column: "num", targetType: .decimal,
                            invalidPolicy: .convertToNull, dateFormat: nil),
            on: dedupe.handle, nodeID: UUID()
        )
        let date = try await execution.executeOperation(
            .typeConversion(column: "date", targetType: .date,
                            invalidPolicy: .convertToNull, dateFormat: "d/M/yyyy"),
            on: num.handle, nodeID: UUID()
        )
        let report = ChallengeValidator.validate(
            snapshot: try await execution.snapshot(for: date),
            challenge: challenge
        )
        let category = try XCTUnwrap(report.checks.first { $0.id == "category-values" })
        XCTAssertFalse(category.passed)
        XCTAssertTrue(category.actual.contains("APPLE 0") || category.actual.contains("apple 0"),
                      "actual should show the untrimmed distribution: \(category.actual)")
    }

    // MARK: - C2

    func testOrdersCustomersPassesWithLeftJoin() async throws {
        let challenge = try XCTUnwrap(ChallengeCatalog.challenge(id: "orders-customers"))
        let report = try await runOrdersFlow(challenge: challenge, kind: .left)
        XCTAssertTrue(report.allPassed, failedSummary(report))
    }

    func testOrdersCustomersFailsWithRightOrFullJoin() async throws {
        let challenge = try XCTUnwrap(ChallengeCatalog.challenge(id: "orders-customers"))
        let right = try await runOrdersFlow(challenge: challenge, kind: .right)
        XCTAssertFalse(right.allPassed)
        XCTAssertEqual(right.checks.first { $0.id == "row-count" }?.actual, "180")

        let full = try await runOrdersFlow(challenge: challenge, kind: .full)
        XCTAssertFalse(full.allPassed)
        XCTAssertEqual(full.checks.first { $0.id == "row-count" }?.actual, "427")
    }

    // MARK: - C3

    func testMonthlyExpensesPassesWithUnpivotAndAggregate() async throws {
        let challenge = try XCTUnwrap(ChallengeCatalog.challenge(id: "monthly-expenses"))
        let report = try await runMonthlyFlow(challenge: challenge, aggregate: true)
        XCTAssertTrue(report.allPassed, failedSummary(report))
    }

    func testMonthlyExpensesFailsWithoutAggregate() async throws {
        let challenge = try XCTUnwrap(ChallengeCatalog.challenge(id: "monthly-expenses"))
        let report = try await runMonthlyFlow(challenge: challenge, aggregate: false)
        XCTAssertFalse(report.allPassed)
        XCTAssertEqual(report.checks.first { $0.id == "month-rows" }?.actual, "144")
    }

    // MARK: - Flow helpers

    private func importFirstDataset(of challenge: GuidedChallenge) async throws -> ResultHandle {
        let dataset = try XCTUnwrap(challenge.datasets.first)
        let urls = try ChallengeFixtures.write(challenge, to: workdir)
        let url = try XCTUnwrap(urls[dataset.fileName])
        let imported = try await engine.importCSV(url: url, config: dataset.config)
        return imported.result.handle
    }

    private func runRetailFlow(challenge: GuidedChallenge,
                               swapCleanupAndDedupe: Bool) async throws -> ChallengeValidationReport {
        var handle = try await importFirstDataset(of: challenge)
        let steps: [Domain.Operation]
        if swapCleanupAndDedupe {
            steps = [
                .dedupe(keyColumns: ["id"], keep: .first),
                .stringCleanup(column: "category", modes: [.trim, .lowercase]),
                .typeConversion(column: "num", targetType: .decimal,
                                invalidPolicy: .convertToNull, dateFormat: nil),
                .typeConversion(column: "date", targetType: .date,
                                invalidPolicy: .convertToNull, dateFormat: "d/M/yyyy")
            ]
        } else {
            steps = [
                .stringCleanup(column: "category", modes: [.trim, .lowercase]),
                .dedupe(keyColumns: ["id"], keep: .first),
                .typeConversion(column: "num", targetType: .decimal,
                                invalidPolicy: .convertToNull, dateFormat: nil),
                .typeConversion(column: "date", targetType: .date,
                                invalidPolicy: .convertToNull, dateFormat: "d/M/yyyy")
            ]
        }
        var result: NodeExecutionResult?
        for step in steps {
            result = try await execution.executeOperation(step, on: handle, nodeID: UUID())
            handle = try XCTUnwrap(result?.handle)
        }
        let snapshot = try await execution.snapshot(for: try XCTUnwrap(result))
        return ChallengeValidator.validate(snapshot: snapshot, challenge: challenge)
    }

    private func runOrdersFlow(challenge: GuidedChallenge,
                               kind: JoinKind) async throws -> ChallengeValidationReport {
        let urls = try ChallengeFixtures.write(challenge, to: workdir)
        let ordersDataset = challenge.datasets[0]
        let customersDataset = challenge.datasets[1]
        let orders = try await engine.importCSV(
            url: try XCTUnwrap(urls[ordersDataset.fileName]),
            config: ordersDataset.config
        )
        let customers = try await engine.importCSV(
            url: try XCTUnwrap(urls[customersDataset.fileName]),
            config: customersDataset.config
        )
        let joined = try await execution.executeOperation(
            .join(kind: kind, keys: [JoinKeyPair(leftColumn: "customer_id",
                                                 rightColumn: "customer_id")]),
            on: [orders.result.handle, customers.result.handle],
            nodeID: UUID()
        )
        let snapshot = try await execution.snapshot(for: joined)
        return ChallengeValidator.validate(snapshot: snapshot, challenge: challenge)
    }

    private func runMonthlyFlow(challenge: GuidedChallenge,
                                aggregate: Bool) async throws -> ChallengeValidationReport {
        let handle = try await importFirstDataset(of: challenge)
        let unpivot = try await execution.executeOperation(
            .unpivot(columns: ChallengeFixtures.monthColumns,
                     nameColumn: "month",
                     valueColumn: "amount"),
            on: handle, nodeID: UUID()
        )
        if aggregate {
            let aggregated = try await execution.executeOperation(
                .aggregate(groupBy: ["month"], measures: [
                    AggregateMeasure(function: .sum, column: "amount"),
                    AggregateMeasure(function: .count, column: "amount")
                ]),
                on: unpivot.handle, nodeID: UUID()
            )
            let snapshot = try await execution.snapshot(for: aggregated)
            return ChallengeValidator.validate(snapshot: snapshot, challenge: challenge)
        }
        let snapshot = try await execution.snapshot(for: unpivot)
        return ChallengeValidator.validate(snapshot: snapshot, challenge: challenge)
    }

    private func failedSummary(_ report: ChallengeValidationReport) -> String {
        report.checks.filter { !$0.passed }
            .map { "\($0.title): expected \($0.expected), actual \($0.actual)" }
            .joined(separator: "\n")
    }
}
