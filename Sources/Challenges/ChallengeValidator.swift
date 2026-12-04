// DataPrep Studio — Challenges (P5): TASK-P5-006 output-only validator.
//
// Reads only `Execution.ResultSnapshot` + the challenge's declarative checks.
// It cannot see the graph, node names, chosen operations or click history, so
// two different step orders that produce the same table pass identically.

import Foundation
import Domain
import Execution

public enum ChallengeValidator {

    public static func validate(snapshot: ResultSnapshot,
                                challenge: GuidedChallenge) -> ChallengeValidationReport {
        let results = challenge.checks.map { check in
            evaluate(check: check, snapshot: snapshot)
        }
        return ChallengeValidationReport(
            challengeID: challenge.id,
            checks: results,
            evaluatedRows: snapshot.rowCount,
            evaluatedColumns: snapshot.columnCount
        )
    }

    // MARK: - Checks

    private static func evaluate(check: ChallengeCheck,
                                 snapshot: ResultSnapshot) -> ChallengeCheckResult {
        var actualParts: [String] = []
        var passed = true
        for assertion in check.assertions {
            let outcome = evaluate(assertion: assertion, snapshot: snapshot)
            actualParts.append(outcome.text)
            if !outcome.passed { passed = false }
        }
        return ChallengeCheckResult(
            id: check.id,
            title: check.title,
            expected: check.expected,
            actual: actualParts.joined(separator: " · "),
            passed: passed
        )
    }

    private struct Outcome {
        let text: String
        let passed: Bool
    }

    private static func failure(_ text: String) -> Outcome {
        Outcome(text: text, passed: false)
    }

    private static func evaluate(assertion: ChallengeAssertion,
                                 snapshot: ResultSnapshot) -> Outcome {
        switch assertion {
        case .rowCount(let expected):
            return Outcome(text: formatted(snapshot.rowCount),
                           passed: snapshot.rowCount == expected)

        case .columnCount(let expected):
            return Outcome(text: formatted(snapshot.columnCount),
                           passed: snapshot.columnCount == expected)

        case .columnNameCount(let name, let expected):
            let count = snapshot.columnNames.filter { $0 == name }.count
            return Outcome(text: "\(name) ×\(count)", passed: count == expected)

        case .columnNames(let expected):
            let actual = snapshot.columnNames
            return Outcome(text: actual.joined(separator: ", "), passed: actual == expected)

        case .columnType(let column, let expected):
            guard let index = snapshot.columnIndex(named: column) else {
                return failure("missing column \(column)")
            }
            let actual = snapshot.columns[index].type
            return Outcome(text: actual.rawValue, passed: actual == expected)

        case .unique(let column, let expectedDistinct):
            guard let index = snapshot.columnIndex(named: column) else {
                return failure("missing column \(column)")
            }
            let values = snapshot.rows.map { $0[index] }
            let nulls = values.filter(\.isNull).count
            let distinct = Set(values.filter { !$0.isNull }.map(\.displayString)).count
            let passed = nulls == 0 && distinct == expectedDistinct
                && distinct == snapshot.rowCount
            return Outcome(text: "\(formatted(distinct)) distinct", passed: passed)

        case .distinctCount(let column, let expected):
            guard let index = snapshot.columnIndex(named: column) else {
                return failure("missing column \(column)")
            }
            let distinct = Set(snapshot.rows.map { $0[index] }
                .filter { !$0.isNull }
                .map(\.displayString)).count
            return Outcome(text: "\(formatted(distinct)) distinct", passed: distinct == expected)

        case .nonNullCount(let column, let expected):
            guard let index = snapshot.columnIndex(named: column) else {
                return failure("missing column \(column)")
            }
            let count = snapshot.rows.filter { !$0[index].isNull }.count
            return Outcome(text: "\(formatted(count)) non-NULL", passed: count == expected)

        case .nullCount(let column, let expected):
            guard let index = snapshot.columnIndex(named: column) else {
                return failure("missing column \(column)")
            }
            let count = snapshot.rows.filter { $0[index].isNull }.count
            return Outcome(text: "\(formatted(count)) NULL", passed: count == expected)

        case .allNullCounts(let columns, let expected):
            guard columns.allSatisfy({ snapshot.columnIndex(named: $0) != nil }) else {
                let missing = columns.filter { snapshot.columnIndex(named: $0) == nil }
                return failure("missing columns \(missing.joined(separator: ", "))")
            }
            let counts = columns.map { name -> Int in
                let index = snapshot.columnIndex(named: name)!
                return snapshot.rows.filter { $0[index].isNull }.count
            }
            if Set(counts) == [expected] {
                return Outcome(text: "\(formatted(expected)) NULL in each of \(columns.count) columns",
                               passed: true)
            }
            let detail = zip(columns, counts)
                .map { "\($0) \(formatted($1))" }
                .joined(separator: " · ")
            return Outcome(text: detail, passed: false)

        case .rowsAllNull(let columns, let expected):
            let indices = columns.compactMap { snapshot.columnIndex(named: $0) }
            guard indices.count == columns.count else {
                return failure("missing columns \(columns.joined(separator: ", "))")
            }
            let count = snapshot.rows.filter { row in
                indices.allSatisfy { row[$0].isNull }
            }.count
            return Outcome(text: "\(formatted(count)) rows with all \(columns.count) NULL",
                           passed: count == expected)

        case .valueCounts(let column, let expected):
            guard let index = snapshot.columnIndex(named: column) else {
                return failure("missing column \(column)")
            }
            var counts: [String: Int] = [:]
            for row in snapshot.rows where !row[index].isNull {
                counts[row[index].displayString, default: 0] += 1
            }
            let passed = counts == expected
            let text = expectedOrderedKeys(expected)
                .map { "\($0) \(formatted(counts[$0] ?? 0))" }
                .joined(separator: " · ")
            return Outcome(text: text, passed: passed)

        case .orderedValues(let column, let expected):
            guard let index = snapshot.columnIndex(named: column) else {
                return failure("missing column \(column)")
            }
            let actual = snapshot.rows.map { $0[index] }
                .filter { !$0.isNull }
                .map(\.displayString)
            let text = actual.count > 6
                ? actual.prefix(3).joined(separator: " · ") + " … " + actual.suffix(2).joined(separator: " · ")
                : actual.joined(separator: " · ")
            return Outcome(text: text, passed: actual == expected)

        case .decimalSum(let column, let expectedCents):
            guard let index = snapshot.columnIndex(named: column) else {
                return failure("missing column \(column)")
            }
            var cents = 0
            var invalid = 0
            for row in snapshot.rows where !row[index].isNull {
                if let value = centsValue(row[index]) {
                    cents += value
                } else {
                    invalid += 1
                }
            }
            let passed = invalid == 0 && cents == expectedCents
            return Outcome(text: "sum " + centsText(cents)
                           + (invalid > 0 ? " · \(invalid) non-numeric" : ""),
                           passed: passed)

        case .keySet(let column, let expected):
            guard let index = snapshot.columnIndex(named: column) else {
                return failure("missing column \(column)")
            }
            let keys = snapshot.rows.map { $0[index] }
            let nulls = keys.filter(\.isNull).count
            let actual = Set(keys.filter { !$0.isNull }.map(\.displayString))
            let missing = expected.subtracting(actual).count
            let extra = actual.subtracting(expected).count
            let passed = missing == 0 && extra == 0 && nulls == 0
            let text: String
            if passed {
                text = "all \(formatted(expected.count)) ids present"
            } else {
                text = "\(formatted(actual.count)) ids · \(missing) missing · \(extra) extra"
                    + (nulls > 0 ? " · \(formatted(nulls)) NULL" : "")
            }
            return Outcome(text: text, passed: passed)

        case .groupCounts(let groupBy, let countColumn, let expectedPerGroup):
            guard let groupIndex = snapshot.columnIndex(named: groupBy),
                  let countIndex = snapshot.columnIndex(named: countColumn)
            else {
                return failure("missing column \(groupBy) or \(countColumn)")
            }
            var counts: [String: Int] = [:]
            for row in snapshot.rows {
                guard !row[groupIndex].isNull else { continue }
                let key = row[groupIndex].displayString
                if let value = integerValue(row[countIndex]) {
                    counts[key] = (counts[key] ?? 0) + value
                }
            }
            let passed = !counts.isEmpty && counts.values.allSatisfy { $0 == expectedPerGroup }
            return Outcome(text: passed ? "\(expectedPerGroup) in each of \(counts.count) groups"
                                        : counts.values.sorted().map(formatted).joined(separator: " · "),
                           passed: passed)

        case .groupSums(let groupBy, let valueColumn, let expectedCents):
            guard let groupIndex = snapshot.columnIndex(named: groupBy),
                  let valueIndex = snapshot.columnIndex(named: valueColumn)
            else {
                return failure("missing column \(groupBy) or \(valueColumn)")
            }
            var sums: [String: Int] = [:]
            for row in snapshot.rows {
                guard !row[groupIndex].isNull else { continue }
                let key = row[groupIndex].displayString
                if let cents = centsValue(row[valueIndex]) {
                    sums[key, default: 0] += cents
                }
            }
            let passed = sums == expectedCents
            let text = expectedOrderedKeys(expectedCents)
                .map { "\(centsText(sums[$0] ?? 0))" }
                .joined(separator: " · ")
            return Outcome(text: text, passed: passed)

        case .groupOrder(let column, let expected):
            guard let index = snapshot.columnIndex(named: column) else {
                return failure("missing column \(column)")
            }
            var order: [String] = []
            for row in snapshot.rows where !row[index].isNull {
                let value = row[index].displayString
                if order.last != value { order.append(value) }
            }
            return Outcome(text: order.joined(separator: " · "), passed: order == expected)
        }
    }

    // MARK: - Values

    private static func centsValue(_ cell: ResultCell) -> Int? {
        switch cell {
        case .integer(let number): return number * 100
        case .decimal(let number):
            guard number.isFinite else { return nil }
            return Int((number * 100).rounded())
        default: return nil
        }
    }

    private static func integerValue(_ cell: ResultCell) -> Int? {
        switch cell {
        case .integer(let number): return number
        case .decimal(let number):
            guard number.isFinite else { return nil }
            return Int(number.rounded())
        default: return nil
        }
    }

    private static func expectedOrderedKeys(_ dictionary: [String: Int]) -> [String] {
        // Stable display order: month columns first (catalog order), otherwise
        // the dictionary's key order (Swift dictionaries keep insertion order
        // for the literals used here).
        let known = ChallengeFixtures.monthColumns
        let months = known.filter { dictionary[$0] != nil }
        if months.count == dictionary.count { return months }
        return dictionary.keys.sorted()
    }

    // MARK: - Formatting

    static func formatted(_ value: Int) -> String {
        let digits = String(abs(value))
        var grouped: [String] = []
        var index = digits.endIndex
        while index > digits.startIndex {
            let start = digits.index(index, offsetBy: -3, limitedBy: digits.startIndex)
                ?? digits.startIndex
            grouped.insert(String(digits[start..<index]), at: 0)
            index = start
        }
        return (value < 0 ? "-" : "") + grouped.joined(separator: ",")
    }

    static func centsText(_ cents: Int) -> String {
        let sign = cents < 0 ? "-" : ""
        let absolute = abs(cents)
        return sign + formatted(absolute / 100)
            + "." + String(format: "%02d", absolute % 100)
    }
}
