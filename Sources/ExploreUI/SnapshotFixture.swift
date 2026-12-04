// DataPrep Studio — Explore (P2): deterministic fixtures for UI snapshots/tests.
//
// Realistic order-data shape (not lorem ipsum) with the three cell statuses the
// grid must distinguish, malformed rows for the skip policy, and quoted vs
// unquoted nulls for the DEC-BRIEF-13 literal rule.

import Foundation
import DataEngine

public enum SnapshotFixture {

    public struct Paths {
        public let orders: URL
        public let returns: URL
        public let customers: URL
    }

    /// Realistic JSON order data (TASK-P5-008-UI evidence): nested object /
    /// array columns, integers beyond Int64, mixed kinds, ISO datetimes — the
    /// three JSON warning surfaces the addendum frames show.
    public static func ordersJSONString(rows: Int = 240) -> String {
        var objects: [String] = []
        objects.reserveCapacity(rows)
        let statuses = ["paid", "paid", "refunded", "pending"]
        for i in 1...rows {
            let customer: String
            switch i % 4 {
            case 0: customer = "null"
            case 1: customer = "{" + "\"id\": \(5_000 + i), \"name\": \"customer_\(i)\", \"tier\": \"\(["standard", "plus", "pro"][i % 3])\"" + "}"
            case 2: customer = "{" + "\"id\": \(5_000 + i), \"name\": \"customer_\(i)\", \"tags\": [\"new\", \"return\"]" + "}"
            default: customer = "{" + "\"id\": \(5_000 + i), \"name\": \"customer_\(i)\"" + "}"
            }
            // Integers beyond Int64 (max 9223372036854775807) in every row:
            // 9223372036854775808…9223372036854775817.
            let eventRef = "92233720368547758" + String(format: "%02d", 8 + (i % 10))
            let label: String
            switch i % 3 {
            case 0: label = "\"web\""
            case 1: label = String(1 + i % 40)
            default: label = "true"
            }
            objects.append(
                "{" + [
                    "\"order_id\": \(100_000 + i)",
                    "\"placed_at\": \"2026-11-02T09:\(String(format: "%02d", i % 60)):00Z\"",
                    "\"customer\": \(customer)",
                    "\"amount\": \(decimal(i, 37))",
                    "\"event_ref\": \(eventRef)",
                    "\"label\": \(label)",
                    "\"status\": \"\(statuses[i % statuses.count])\"",
                ].joined(separator: ", ") + "}"
            )
        }
        return "[\n" + objects.joined(separator: ",\n") + "\n]\n"
    }

    public static func writeOrdersJSON(to directory: URL, rows: Int = 240) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("orders.json")
        try ordersJSONString(rows: rows).write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    /// Write the three fixtures into `directory` and return their URLs.
    public static func writeAll(to directory: URL, orderRows: Int = 8_000) throws -> Paths {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let orders = directory.appendingPathComponent("orders.csv")
        let returns = directory.appendingPathComponent("returns_2025.csv")
        let customers = directory.appendingPathComponent("customers.csv")
        try ordersCSV(rows: orderRows).write(to: orders, atomically: true, encoding: .utf8)
        try returnsCSV(rows: 5_500).write(to: returns, atomically: true, encoding: .utf8)
        try customersCSV(rows: 180).write(to: customers, atomically: true, encoding: .utf8)
        return Paths(orders: orders, returns: returns, customers: customers)
    }

    /// Effective import config used for `orders.csv` in the snapshots/tests.
    public static var ordersConfig: CSVImportConfig {
        var config = CSVImportConfig()
        config.dateFormats = ["yyyy-MM-dd", "yyyy-MM-dd HH:mm:ss"]
        config.malformedRowPolicy = .skip
        // "n/a" in items fails integer conversion → `.invalid(original:)` cells.
        config.columnTypeOverrides = ["items": .integer]
        config.invalidValuePolicy = .convertToNull
        return config
    }

    public static var returnsConfig: CSVImportConfig {
        var config = CSVImportConfig()
        config.dateFormats = ["yyyy-MM-dd"]
        config.malformedRowPolicy = .skip
        config.previewRowLimit = DesignTokens.Preview.previewRowLimit
        return config
    }

    public static var customersConfig: CSVImportConfig {
        var config = CSVImportConfig()
        config.dateFormats = ["yyyy-MM-dd"]
        return config
    }

    /// Quick profile configuration that actually samples the 8k fixture so the
    /// UI shows `sampled` (small threshold only for evidence; engine default is
    /// 100k/10k and remains unchanged).
    public static var sampledProfiling: ProfilingConfiguration {
        ProfilingConfiguration(quickRowThreshold: 100, quickSampleSize: 2_000)
    }

    // MARK: - CSV generation

    public static func ordersCSV(rows: Int) -> String {
        var lines: [String] = ["order_id,customer_id,total,status,discount,items,order_date,note,city,channel,priority,updated_at"]
        lines.reserveCapacity(rows + 1)
        let notes = ["gift wrap", "expedite", "\"\"", "", "\"NA\"", "call before"]
        let statuses = ["paid", "paid", "paid", "refunded", "pending"]
        for i in 1...rows {
            // Malformed row: one column short, skipped and counted by policy.
            if i % 997 == 0 {
                lines.append("\(100_000 + i),\(5_000 + (i * 13) % 480),\(decimal(i, 37)),paid,0.10,\(1 + i % 12),\(day(offset: i * 7)),gift wrap,city_\(i % 40),web,low")
                continue
            }
            let total = decimal(i, 37)
            let status = statuses[i % statuses.count]
            let discount: String
            if i % 11 == 0 {
                discount = "NA"                       // unquoted token → NULL
            } else if i % 7 == 0 {
                discount = ""                         // unquoted empty → NULL (.missing)
            } else {
                discount = ["0.00", "0.05", "0.10", "0.15"][i % 4]
            }
            let items = i % 37 == 0 ? "unknown" : String(1 + i % 12)
            let note = notes[i % notes.count]
            let priority = ["low", "med", "high"][i % 3]
            lines.append(
                "\(100_000 + i),\(5_000 + (i * 13) % 480),\(total),\(status),\(discount),\(items),\(day(offset: i * 7)),\(note),city_\(i % 40),\(["web", "store", "partner"][i % 3]),\(priority),2026-11-30 \(String(format: "%02d:%02d", i % 24, i % 60)):00"
            )
        }
        return lines.joined(separator: "\n") + "\n"
    }

    public static func returnsCSV(rows: Int) -> String {
        var lines: [String] = ["return_id,order_id,reason,status,amount,requested_on,resolved_on,agent,region,channel,note"]
        lines.reserveCapacity(rows + 1)
        let reasons = ["damaged", "wrong item", "late", "changed mind"]
        let statuses = ["open", "approved", "rejected", "closed"]
        for i in 1...rows {
            let requested = day(offset: i * 3)
            lines.append(
                "\(900_000 + i),\(100_000 + i),\(reasons[i % reasons.count]),\(statuses[i % statuses.count]),\(decimal(i, 19)),\(requested),\(day(offset: i * 3 + 4)),agent_\(i % 17),region_\(i % 6),\(["web", "store"][i % 2]),\(i % 9 == 0 ? "\"\"" : "customer note")"
            )
        }
        return lines.joined(separator: "\n") + "\n"
    }

    public static func customersCSV(rows: Int) -> String {
        var lines: [String] = ["customer_id,name,email,region,signup_date,tier,active,lifetime_value"]
        lines.reserveCapacity(rows + 1)
        for i in 1...rows {
            lines.append(
                "\(5_000 + i),customer_\(i),customer\(i)@example.com,region_\(i % 6),\(day(offset: i * 11)),\(["standard", "plus", "pro"][i % 3]),\(i % 5 == 0 ? "false" : "true"),\(decimal(i, 731))"
            )
        }
        return lines.joined(separator: "\n") + "\n"
    }

    // MARK: - Helpers

    private static func decimal(_ index: Int, _ multiplier: Int) -> String {
        let cents = (index * multiplier) % 199_999
        return String(format: "%d.%02d", cents / 100, cents % 100)
    }

    private static func day(offset: Int) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        let base = calendar.date(from: DateComponents(year: 2026, month: 1, day: 1)) ?? Date()
        let date = calendar.date(byAdding: .day, value: offset % 334, to: base) ?? base
        return dayFormatter.string(from: date)
    }

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}
