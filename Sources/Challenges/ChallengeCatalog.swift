// DataPrep Studio — Challenges (P5): TASK-P5-006 curated challenge catalog.
//
// Copy is the FROZEN addendum's copy deck (flow-copy.md / challenge-content.md).
// C1/C2 use the Phase 0 fixtures; C3 uses the owner-approved 12 × 14 data-only
// `monthly_expenses.csv` (Q-C1), so it is a real challenge, not a pending row.

import Foundation
import Domain
import DataEngine

public enum ChallengeCatalog {

    public static let all: [GuidedChallenge] = [
        retailClean,
        ordersCustomers,
        monthlyExpenses
    ]

    public static func challenge(id: String) -> GuidedChallenge? {
        all.first { $0.id == id }
    }

    // MARK: - Configs

    /// The repaired challenge export: 20,000 valid rows (the Phase 0 malformed
    /// duplicate lines are written as their 5-column duplicate row), mixed date
    /// formats stay strings until the user converts the column, and `N/A` is a
    /// NULL token.
    public static var dirtyConfig: CSVImportConfig {
        var config = CSVImportConfig()
        // The loader repairs the 976 malformed duplicate lines to 5 columns
        // (same row values), so `.fail` guarantees no malformed line slips
        // through and the 20,000-row starting table is real.
        config.malformedRowPolicy = .fail
        config.dateFormats = []
        return config
    }

    /// Same replayable config as the workspace order fixture (`items` override
    /// keeps the invalid-cell path honest).
    public static var ordersConfig: CSVImportConfig {
        var config = CSVImportConfig()
        config.dateFormats = ["yyyy-MM-dd", "yyyy-MM-dd HH:mm:ss"]
        config.malformedRowPolicy = .skip
        config.columnTypeOverrides = ["items": .integer]
        config.invalidValuePolicy = .convertToNull
        return config
    }

    public static var customersConfig: CSVImportConfig {
        var config = CSVImportConfig()
        config.dateFormats = ["yyyy-MM-dd"]
        return config
    }

    public static var monthlyExpensesConfig: CSVImportConfig {
        CSVImportConfig()
    }

    // MARK: - C1

    private static var retailClean: GuidedChallenge {
        let firstOccurrenceIDs = ChallengeFixtures.dirtyFirstOccurrenceIDs()
        return GuidedChallenge(
            id: "retail-clean",
            number: 1,
            title: "Clean the retail orders",
            datasetSummary: "dirty.csv · 20,000 × 5",
            objective: "Turn the messy retail export into a clean table: trim and normalise category, remove duplicate ids, convert num and date, and keep missing values as NULL.",
            expectedSummary: "19,024 rows × 5 columns · only apple and banana · 6,394 NULL dates · 1,938 NULL amounts",
            hints: [
                "The same fruit is written three ways: APPLE, Apple, and \"  apple  \". Trim the spaces, then lowercase.",
                "976 rows repeat an earlier id. Deduplicate on id and keep the first occurrence.",
                "Leave the 6,394 empty dates and 1,938 \"N/A\" amounts as NULL. Do not fill them with today or 0."
            ],
            checks: [
                ChallengeCheck(
                    id: "row-count",
                    title: "Row count",
                    expected: "19,024",
                    assertions: [.rowCount(19_024)]
                ),
                ChallengeCheck(
                    id: "unique-ids",
                    title: "Unique ids",
                    expected: "19,024 distinct",
                    assertions: [.unique(column: "id", expectedDistinct: 19_024)]
                ),
                ChallengeCheck(
                    id: "category-values",
                    title: "Category values",
                    expected: "apple 14,336 · banana 4,688",
                    assertions: [.valueCounts(column: "category",
                                              expected: ["apple": 14_336, "banana": 4_688])]
                ),
                ChallengeCheck(
                    id: "amounts",
                    title: "Amounts",
                    expected: "decimal · 1,938 NULL · sum 849,040.38",
                    assertions: [
                        .columnType(column: "num", type: .decimal),
                        .nullCount(column: "num", expected: 1_938),
                        .decimalSum(column: "num", expectedCents: 84_904_038)
                    ]
                ),
                ChallengeCheck(
                    id: "dates",
                    title: "Dates",
                    expected: "date · 6,394 NULL",
                    assertions: [
                        .columnType(column: "date", type: .date),
                        .nullCount(column: "date", expected: 6_394)
                    ]
                ),
                ChallengeCheck(
                    id: "rows-kept",
                    title: "Rows kept",
                    expected: "all 19,024 first-occurrence ids",
                    assertions: [.keySet(column: "id", expected: firstOccurrenceIDs)]
                )
            ],
            datasets: [
                ChallengeDataset(fileName: "dirty.csv",
                                 displayName: "dirty.csv · 20,000 rows × 5 columns",
                                 nodeTitle: "dirty.csv",
                                 config: dirtyConfig)
            ]
        )
    }

    // MARK: - C2

    private static var ordersCustomers: GuidedChallenge {
        let orderIDs = Set((100_001...100_400).map(String.init))
        let rightColumns = ["name", "email", "region", "signup_date", "tier", "active", "lifetime_value"]
        return GuidedChallenge(
            id: "orders-customers",
            number: 2,
            title: "Match orders to customers",
            datasetSummary: "orders_400 + customers · 400 × 12 · 180 × 8",
            objective: "Left-join every order to its customer. Keep all 400 orders, leave customer columns NULL when no customer matches, and keep customers with no orders out of the result.",
            expectedSummary: "400 rows × 19 columns · 153 matched orders · 247 orders with NULL customer fields · 27 customers with no orders excluded",
            hints: [
                "A left join keeps every row from the left input, even when no customer matches.",
                "customer_id exists on both sides; the right copy is dropped on collision. Other name collisions would get _right.",
                "247 orders have no customer. Those seven customer columns must be NULL, not empty strings. The 27 customers with no orders stay out."
            ],
            checks: [
                ChallengeCheck(
                    id: "row-count",
                    title: "Row count",
                    expected: "400",
                    assertions: [.rowCount(400)]
                ),
                ChallengeCheck(
                    id: "output-columns",
                    title: "Output columns",
                    expected: "19 · customer_id appears once",
                    assertions: [
                        .columnCount(19),
                        .columnNameCount(name: "customer_id", expected: 1)
                    ]
                ),
                ChallengeCheck(
                    id: "matched-orders",
                    title: "Matched orders",
                    expected: "153 rows with customer name",
                    assertions: [.nonNullCount(column: "name", expected: 153)]
                ),
                ChallengeCheck(
                    id: "unmatched-orders",
                    title: "Unmatched orders",
                    expected: "247 rows · name, email, region, signup_date, tier, active, lifetime_value are NULL",
                    assertions: [
                        .allNullCounts(columns: rightColumns, expected: 247),
                        .rowsAllNull(columns: rightColumns, expected: 247)
                    ]
                ),
                ChallengeCheck(
                    id: "orders-kept",
                    title: "Orders kept",
                    expected: "all 400 order_id values, no duplicates",
                    assertions: [.keySet(column: "order_id", expected: orderIDs)]
                ),
                ChallengeCheck(
                    id: "right-only-customers",
                    title: "Right-only customers",
                    expected: "400 distinct customer_id; no 27 right-only rows",
                    assertions: [.distinctCount(column: "customer_id", expected: 400)]
                )
            ],
            datasets: [
                ChallengeDataset(fileName: "orders_400.csv",
                                 displayName: "orders_400.csv · 400 × 12",
                                 nodeTitle: "orders_400.csv",
                                 config: ordersConfig),
                ChallengeDataset(fileName: "customers.csv",
                                 displayName: "customers.csv · 180 × 8",
                                 nodeTitle: "customers.csv",
                                 config: customersConfig)
            ]
        )
    }

    // MARK: - C3

    private static var monthlyExpenses: GuidedChallenge {
        let expectedSums = Dictionary(uniqueKeysWithValues:
            zip(ChallengeFixtures.monthColumns, ChallengeFixtures.monthTotalsCents))
        return GuidedChallenge(
            id: "monthly-expenses",
            number: 3,
            title: "Turn monthly expenses into a tidy table",
            datasetSummary: "monthly_expenses.csv · 12 × 14",
            objective: "Unpivot the twelve month columns into month and amount, then aggregate the long table to one row per month with the total and the number of expenses.",
            expectedSummary: "144 long rows → 12 rows × 3 columns · jan_2025…dec_2025 · 12 expenses per month · sum_amount matches the fixture",
            hints: [
                "Unpivot only the twelve month columns. Keep expense_id and team as identifiers.",
                "Name the new columns month and amount. All twelve columns are decimal, so the value column stays decimal — no type warning.",
                "Aggregate the long table by month with sum(amount) and count(amount). Months keep first-appearance order, jan_2025 → dec_2025."
            ],
            checks: [
                ChallengeCheck(
                    id: "month-rows",
                    title: "Month rows",
                    expected: "12",
                    assertions: [.rowCount(12)]
                ),
                ChallengeCheck(
                    id: "output-columns",
                    title: "Output columns",
                    expected: "month (string) · sum_amount (decimal) · count_amount (integer)",
                    assertions: [
                        .columnNames(["month", "sum_amount", "count_amount"]),
                        .columnType(column: "month", type: .string),
                        .columnType(column: "sum_amount", type: .decimal),
                        .columnType(column: "count_amount", type: .integer)
                    ]
                ),
                ChallengeCheck(
                    id: "months",
                    title: "Months",
                    expected: "jan_2025 … dec_2025, first-appearance order",
                    assertions: [
                        .groupOrder(column: "month", expected: ChallengeFixtures.monthColumns),
                        .orderedValues(column: "month", expected: ChallengeFixtures.monthColumns)
                    ]
                ),
                ChallengeCheck(
                    id: "expense-count",
                    title: "Expense count",
                    expected: "12 every month",
                    assertions: [.groupCounts(groupBy: "month",
                                              countColumn: "count_amount",
                                              expectedPerGroup: 12)]
                ),
                ChallengeCheck(
                    id: "monthly-totals",
                    title: "Monthly totals",
                    expected: "7,197.87 · 6,336.80 · 5,855.60 · 6,612.44 · 5,173.99 · 6,527.40 · 6,791.99 · 6,777.22 · 4,848.54 · 5,389.59 · 7,194.70 · 7,752.08",
                    assertions: [.groupSums(groupBy: "month",
                                            valueColumn: "sum_amount",
                                            expectedCents: expectedSums)]
                ),
                ChallengeCheck(
                    id: "grand-total",
                    title: "Grand total",
                    expected: "76,458.22 (no missing values)",
                    assertions: [.decimalSum(column: "sum_amount", expectedCents: 7_645_822)]
                )
            ],
            datasets: [
                ChallengeDataset(fileName: "monthly_expenses.csv",
                                 displayName: "monthly_expenses.csv · 12 × 14",
                                 nodeTitle: "monthly_expenses.csv",
                                 config: monthlyExpensesConfig)
            ]
        )
    }
}
