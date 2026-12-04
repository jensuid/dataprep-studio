// DataPrep Studio — Data Engine (P2): value parsing + explicit type conversion.
// Shared by import (inferred types + configured overrides) and by
// DataEngine.schemaOverride, so conversion semantics never diverge (spec §4.4).

import Foundation
import Domain

/// A converted column payload, already typed for TabularData.
enum ConvertedColumn {
    case string([String?])
    case integer([Int?])
    case decimal([Double?])
    case boolean([Bool?])
    case date([Date?])
}

/// Locale-independent parsing helpers used by inference and conversion.
enum ColumnParsing {
    /// Normalizes a numeric string to a `.`-decimal representation while
    /// validating thousands grouping. Returns nil for non-numeric input.
    static func normalizedNumber(
        _ raw: String,
        decimalSeparator: Character,
        thousandsSeparator: Character?
    ) -> String? {
        var text = raw.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }

        var sign = ""
        if let first = text.first, first == "-" || first == "+" {
            sign = String(first)
            text.removeFirst()
        }
        guard !text.isEmpty else { return nil }

        var integerPart = text
        var fractionPart: String?
        if let decimalIndex = text.lastIndex(of: decimalSeparator) {
            integerPart = String(text[..<decimalIndex])
            fractionPart = String(text[text.index(after: decimalIndex)...])
        }

        if let separator = thousandsSeparator, integerPart.contains(separator) {
            let groups = integerPart.split(separator: separator, omittingEmptySubsequences: false)
            guard groups.count >= 2,
                  let firstGroup = groups.first,
                  (1...3).contains(firstGroup.count),
                  groups.dropFirst().allSatisfy({ $0.count == 3 }),
                  groups.allSatisfy({ group in
                      !group.isEmpty && group.allSatisfy { $0.isASCII && $0.isNumber }
                  })
            else { return nil }
            integerPart = groups.joined()
        }

        guard integerPart.isEmpty || integerPart.allSatisfy({ $0.isASCII && $0.isNumber }) else {
            return nil
        }
        if let fractionPart {
            guard !fractionPart.isEmpty,
                  fractionPart.allSatisfy({ $0.isASCII && $0.isNumber })
            else { return nil }
        }
        guard !integerPart.isEmpty || fractionPart != nil else { return nil }

        let integerText = integerPart.isEmpty ? "0" : integerPart
        return sign + integerText + (fractionPart.map { "." + $0 } ?? "")
    }

    static func parseInteger(
        _ raw: String,
        decimalSeparator: Character,
        thousandsSeparator: Character?
    ) -> Int? {
        guard let normalized = normalizedNumber(
            raw,
            decimalSeparator: decimalSeparator,
            thousandsSeparator: thousandsSeparator
        ), !normalized.contains(".") else { return nil }
        return Int(normalized)
    }

    static func parseDecimal(
        _ raw: String,
        decimalSeparator: Character,
        thousandsSeparator: Character?
    ) -> Double? {
        guard let normalized = normalizedNumber(
            raw,
            decimalSeparator: decimalSeparator,
            thousandsSeparator: thousandsSeparator
        ), let value = Double(normalized), value.isFinite else { return nil }
        return value
    }

    static func parseBoolean(_ raw: String) -> Bool? {
        switch raw.trimmingCharacters(in: .whitespaces).lowercased() {
        case "true", "yes": return true
        case "false", "no": return false
        default: return nil
        }
    }

    /// Date formatters built once per import/conversion, in UTC for
    /// reproducibility across machines.
    static func makeDateFormatters(formats: [String], locale: Locale) -> [DateFormatter] {
        formats.map { format in
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.dateFormat = format
            formatter.isLenient = false
            formatter.timeZone = TimeZone(secondsFromGMT: 0)
            return formatter
        }
    }

    static func isDateTimeFormat(_ format: String) -> Bool {
        format.contains { "HhmsS".contains($0) }
    }

    static func parseDate(_ raw: String, formatters: [DateFormatter]) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        for formatter in formatters {
            if let date = formatter.date(from: trimmed) { return date }
        }
        return nil
    }

    /// Canonical text for a JSON number that the shared locale-independent
    /// parser can consume: no exponent, shortest round-trip digits, and a
    /// decimal point retained for `.decimal` values (`8.0`, never `8`).
    static func canonicalDecimalText(_ value: Double) -> String {
        var text = String(value)
        if text.lowercased().contains("e") {
            text = expandExponent(text)
        }
        return text
    }

    /// Expands Swift's scientific notation into fixed-point without losing the
    /// shortest-round-trip digits (gate N-12): `1e-05` -> `0.00001`,
    /// `1.5e+03` -> `1500`. Shared by CSV export and JSON import so a JSON
    /// number such as `1e+20` re-imports through the same parser.
    static func expandExponent(_ text: String) -> String {
        let lower = text.lowercased()
        guard let marker = lower.firstIndex(of: "e") else { return text }
        let mantissa = String(text[..<marker])
        let exponentText = String(text[lower.index(after: marker)...])
        guard let exponent = Int(exponentText) else { return text }

        var sign = ""
        var body = mantissa
        if body.hasPrefix("-") || body.hasPrefix("+") {
            sign = body.first == "-" ? "-" : ""
            body.removeFirst()
        }
        let parts = body.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        let integerDigits = String(parts[0])
        let fractionDigits = parts.count > 1 ? String(parts[1]) : ""
        let digits = integerDigits + fractionDigits
        guard !digits.isEmpty else { return text }

        let decimalPosition = integerDigits.count + exponent
        let expanded: String
        if decimalPosition <= 0 {
            expanded = "0." + String(repeating: "0", count: -decimalPosition) + digits
        } else if decimalPosition >= digits.count {
            expanded = digits + String(repeating: "0", count: decimalPosition - digits.count)
        } else {
            let split = digits.index(digits.startIndex, offsetBy: decimalPosition)
            expanded = String(digits[..<split]) + "." + String(digits[split...])
        }
        return sign + expanded
    }
}

/// Converts original string values to a requested column type, applying the
/// configured invalid-value policy and reporting exact success/failure counts.
struct ColumnConverter {
    let config: CSVImportConfig
    let decimalSeparator: Character
    private let dateFormatters: [DateFormatter]
    private let iso8601Fallback: ISO8601DateFormatter?
    private let plainDateFallback: DateFormatter?

    init(config: CSVImportConfig) {
        self.config = config
        self.decimalSeparator = config.decimalSeparator
        let locale = Locale(identifier: config.localeIdentifier ?? "en_US_POSIX")
        self.dateFormatters = ColumnParsing.makeDateFormatters(
            formats: config.dateFormats,
            locale: locale
        )

        if config.dateFormats.isEmpty {
            let iso = ISO8601DateFormatter()
            iso.timeZone = TimeZone(secondsFromGMT: 0)
            self.iso8601Fallback = iso

            let plain = DateFormatter()
            plain.locale = Locale(identifier: "en_US_POSIX")
            plain.dateFormat = "yyyy-MM-dd"
            plain.isLenient = false
            plain.timeZone = TimeZone(secondsFromGMT: 0)
            self.plainDateFallback = plain
        } else {
            self.iso8601Fallback = nil
            self.plainDateFallback = nil
        }
    }

    struct Outcome {
        let values: ConvertedColumn
        let report: ColumnConversionReport
    }

    /// Converts `rawValues` to `requestedType`.
    ///
    /// - `convertToNull`: failed values become nil (counted in the report).
    /// - `keepOriginal`: on any failure the whole column keeps its original
    ///   string values; the report records `appliedType == .string`.
    /// - `rejectOperation`: throws `ImportError.conversionRejected`.
    func convert(
        _ rawValues: [String?],
        to requestedType: ColumnType,
        column: String,
        policy: InvalidValuePolicy? = nil
    ) throws -> Outcome {
        let effectivePolicy = policy ?? config.invalidValuePolicy
        let attempted = rawValues.compactMap { $0 }.count

        if requestedType == .string {
            return Outcome(
                values: .string(rawValues),
                report: makeReport(
                    column: column,
                    requestedType: .string,
                    appliedType: .string,
                    attempted: attempted,
                    succeeded: attempted,
                    failureCount: 0,
                    failures: [],
                    policy: effectivePolicy
                )
            )
        }

        var failures: [String] = []
        var failureCount = 0
        func recordFailure(_ value: String) {
            failureCount += 1
            if failures.count < 5 { failures.append(value) }
        }

        switch requestedType {
        case .string:
            return Outcome(
                values: .string(rawValues),
                report: makeReport(
                    column: column,
                    requestedType: .string,
                    appliedType: .string,
                    attempted: attempted,
                    succeeded: attempted,
                    failureCount: 0,
                    failures: [],
                    policy: effectivePolicy
                )
            )

        case .integer:
            var output: [Int?] = []
            output.reserveCapacity(rawValues.count)
            var succeeded = 0
            for value in rawValues {
                guard let value else { output.append(nil); continue }
                if let parsed = ColumnParsing.parseInteger(
                    value,
                    decimalSeparator: decimalSeparator,
                    thousandsSeparator: config.thousandsSeparator
                ) {
                    output.append(parsed)
                    succeeded += 1
                } else {
                    output.append(nil)
                    recordFailure(value)
                }
            }
            return try finalize(
                .integer(output),
                column: column,
                requestedType: .integer,
                attempted: attempted,
                succeeded: succeeded,
                failureCount: failureCount,
                failures: failures,
                rawValues: rawValues,
                policy: effectivePolicy
            )

        case .decimal:
            var output: [Double?] = []
            output.reserveCapacity(rawValues.count)
            var succeeded = 0
            for value in rawValues {
                guard let value else { output.append(nil); continue }
                if let parsed = ColumnParsing.parseDecimal(
                    value,
                    decimalSeparator: decimalSeparator,
                    thousandsSeparator: config.thousandsSeparator
                ) {
                    output.append(parsed)
                    succeeded += 1
                } else {
                    output.append(nil)
                    recordFailure(value)
                }
            }
            return try finalize(
                .decimal(output),
                column: column,
                requestedType: .decimal,
                attempted: attempted,
                succeeded: succeeded,
                failureCount: failureCount,
                failures: failures,
                rawValues: rawValues,
                policy: effectivePolicy
            )

        case .boolean:
            var output: [Bool?] = []
            output.reserveCapacity(rawValues.count)
            var succeeded = 0
            for value in rawValues {
                guard let value else { output.append(nil); continue }
                if let parsed = ColumnParsing.parseBoolean(value) {
                    output.append(parsed)
                    succeeded += 1
                } else {
                    output.append(nil)
                    recordFailure(value)
                }
            }
            return try finalize(
                .boolean(output),
                column: column,
                requestedType: .boolean,
                attempted: attempted,
                succeeded: succeeded,
                failureCount: failureCount,
                failures: failures,
                rawValues: rawValues,
                policy: effectivePolicy
            )

        case .date, .datetime:
            var output: [Date?] = []
            output.reserveCapacity(rawValues.count)
            var succeeded = 0
            for value in rawValues {
                guard let value else { output.append(nil); continue }
                if let parsed = parseDate(value) {
                    output.append(parsed)
                    succeeded += 1
                } else {
                    output.append(nil)
                    recordFailure(value)
                }
            }
            return try finalize(
                .date(output),
                column: column,
                requestedType: requestedType,
                attempted: attempted,
                succeeded: succeeded,
                failureCount: failureCount,
                failures: failures,
                rawValues: rawValues,
                policy: effectivePolicy
            )
        }
    }

    private func parseDate(_ raw: String) -> Date? {
        if !dateFormatters.isEmpty {
            return ColumnParsing.parseDate(raw, formatters: dateFormatters)
        }
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        if let iso = iso8601Fallback?.date(from: trimmed) { return iso }
        return plainDateFallback?.date(from: trimmed)
    }

    private func makeReport(
        column: String,
        requestedType: ColumnType,
        appliedType: ColumnType,
        attempted: Int,
        succeeded: Int,
        failureCount: Int,
        failures: [String],
        policy: InvalidValuePolicy
    ) -> ColumnConversionReport {
        ColumnConversionReport(
            column: column,
            requestedType: requestedType,
            appliedType: appliedType,
            attempted: attempted,
            succeeded: succeeded,
            failed: failureCount,
            failedExamples: failures,
            policy: policy
        )
    }

    /// Applies the invalid-value policy once per column.
    private func finalize(
        _ values: ConvertedColumn,
        column: String,
        requestedType: ColumnType,
        attempted: Int,
        succeeded: Int,
        failureCount: Int,
        failures: [String],
        rawValues: [String?],
        policy: InvalidValuePolicy
    ) throws -> Outcome {
        guard failureCount > 0 else {
            return Outcome(
                values: values,
                report: makeReport(
                    column: column,
                    requestedType: requestedType,
                    appliedType: requestedType,
                    attempted: attempted,
                    succeeded: succeeded,
                    failureCount: 0,
                    failures: [],
                    policy: policy
                )
            )
        }

        switch policy {
        case .rejectOperation:
            throw ImportError.conversionRejected(
                column: column,
                failed: failureCount,
                examples: failures
            )

        case .keepOriginal:
            return Outcome(
                values: .string(rawValues),
                report: makeReport(
                    column: column,
                    requestedType: requestedType,
                    appliedType: .string,
                    attempted: attempted,
                    succeeded: succeeded,
                    failureCount: failureCount,
                    failures: failures,
                    policy: policy
                )
            )

        case .convertToNull:
            return Outcome(
                values: values,
                report: makeReport(
                    column: column,
                    requestedType: requestedType,
                    appliedType: requestedType,
                    attempted: attempted,
                    succeeded: succeeded,
                    failureCount: failureCount,
                    failures: failures,
                    policy: policy
                )
            )
        }
    }
}

/// Type inference over the full set of imported rows (spec §4.2: do not assume
/// a small sample represents the file; inference sees every imported row).
struct TypeInference {
    let decimalSeparator: Character
    let thousandsSeparator: Character?
    let dateFormatters: [DateFormatter]

    init(config: CSVImportConfig) {
        self.decimalSeparator = config.decimalSeparator
        self.thousandsSeparator = config.thousandsSeparator
        let locale = Locale(identifier: config.localeIdentifier ?? "en_US_POSIX")
        self.dateFormatters = ColumnParsing.makeDateFormatters(
            formats: config.dateFormats,
            locale: locale
        )
    }

    func infer(_ values: [String?]) -> ColumnType {
        let presentValues = values.compactMap { $0 }
        guard !presentValues.isEmpty else { return .string }

        if presentValues.allSatisfy({
            ColumnParsing.parseInteger(
                $0,
                decimalSeparator: decimalSeparator,
                thousandsSeparator: thousandsSeparator
            ) != nil
        }) {
            return .integer
        }

        if presentValues.allSatisfy({
            ColumnParsing.parseDecimal(
                $0,
                decimalSeparator: decimalSeparator,
                thousandsSeparator: thousandsSeparator
            ) != nil
        }) {
            return .decimal
        }

        if presentValues.allSatisfy({ ColumnParsing.parseBoolean($0) != nil }) {
            return .boolean
        }

        for formatter in dateFormatters {
            if presentValues.allSatisfy({
                formatter.date(from: $0.trimmingCharacters(in: .whitespaces)) != nil
            }) {
                return ColumnParsing.isDateTimeFormat(formatter.dateFormat) ? .datetime : .date
            }
        }

        return .string
    }
}
