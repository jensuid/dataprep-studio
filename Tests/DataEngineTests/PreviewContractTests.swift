// DataPrep Studio — P2-002 preview-contract tests (spec §3.5, §4.3).
// Covers: bounded pagination + column projection, stable row identity,
// filter null semantics, typed filters, search, stable preview-only sorting,
// and determinism of the documented filter → search → sort → page order.

import Foundation
import TabularData
import XCTest
@testable import DataEngine
import Domain

final class PreviewContractTests: XCTestCase {

    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PreviewContractTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        return dir
    }

    private func writeTempFile(_ content: String, name: String = "preview.csv") throws -> URL {
        let dir = try makeTempDir()
        let url = dir.appendingPathComponent(name)
        try content.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private let fixtureCSV = """
    id,name,score,city
    1,Alice,9.5,Paris
    2,bob,7.0,London
    3,Carol,8.5,Paris
    4,,6.5,Tokyo
    5,Eve,10.0,
    """

    private func makeEngine() -> DataEngine { DataEngine() }

    private func importFixture(_ engine: DataEngine) async throws -> ResultHandle {
        let url = try writeTempFile(fixtureCSV)
        let (handle, _) = try await engine.importCSV(url: url, config: CSVImportConfig())
        return handle
    }

    // MARK: - Projection + identity

    func testProjectionPreservesRequestedOrderAndRowIdentity() async throws {
        let engine = makeEngine()
        let handle = try await importFixture(engine)
        let query = PreviewQuery(
            projection: PreviewProjection(["city", "id"]),
            offset: 0,
            limit: 3
        )
        let page = try await engine.preview(handle: handle, query: query)

        XCTAssertEqual(page.columns, ["city", "id"])
        XCTAssertEqual(page.totalRows, 5)
        XCTAssertEqual(page.rowIDs, [0, 1, 2])
        XCTAssertEqual(page.rows.first, ["Paris", "1"])
        XCTAssertEqual(page.limit, 3)
    }

    func testUnknownProjectionColumnThrows() async throws {
        let engine = makeEngine()
        let handle = try await importFixture(engine)
        do {
            _ = try await engine.preview(
                handle: handle,
                query: PreviewQuery(projection: PreviewProjection(["nope"]))
            )
            XCTFail("Expected columnNotFound")
        } catch let error as EngineError {
            guard case .columnNotFound("nope") = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        }
    }

    func testDuplicateProjectionColumnThrows() async throws {
        let engine = makeEngine()
        let handle = try await importFixture(engine)
        do {
            _ = try await engine.preview(
                handle: handle,
                query: PreviewQuery(projection: PreviewProjection(["id", "id"]))
            )
            XCTFail("Expected invalidOperation")
        } catch let error as EngineError {
            guard case .invalidOperation = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        }
    }

    // MARK: - Filtering

    func testFilterEqualsExcludesNullsWhileIsNullFindsThem() async throws {
        let engine = makeEngine()
        let handle = try await importFixture(engine)

        let equalsBob = try await engine.preview(
            handle: handle,
            query: PreviewQuery(filters: [PreviewFilter(column: "name", op: .equals, value: "bob")])
        )
        XCTAssertEqual(equalsBob.totalRows, 1)
        XCTAssertEqual(equalsBob.rowIDs, [1])

        let notEqualsAlice = try await engine.preview(
            handle: handle,
            query: PreviewQuery(filters: [PreviewFilter(column: "name", op: .notEquals, value: "Alice")])
        )
        // bob, Carol, Eve — the null name does not match notEquals.
        XCTAssertEqual(notEqualsAlice.totalRows, 3)
        XCTAssertEqual(notEqualsAlice.rowIDs, [1, 2, 4])

        let nullNames = try await engine.preview(
            handle: handle,
            query: PreviewQuery(filters: [PreviewFilter(column: "name", op: .isNull)])
        )
        XCTAssertEqual(nullNames.totalRows, 1)
        XCTAssertEqual(nullNames.rowIDs, [3])
    }

    func testEmptyStringIsDistinctFromNullInFilters() async throws {
        let url = try writeTempFile("id,name\n1,\n2,Alice\n")
        let engine = makeEngine()
        let (handle, _) = try await engine.importCSV(
            url: url,
            config: CSVImportConfig(emptyStringPolicy: .emptyString)
        )

        let empty = try await engine.preview(
            handle: handle,
            query: PreviewQuery(filters: [PreviewFilter(column: "name", op: .isEmpty)])
        )
        XCTAssertEqual(empty.rowIDs, [0])

        let null = try await engine.preview(
            handle: handle,
            query: PreviewQuery(filters: [PreviewFilter(column: "name", op: .isNull)])
        )
        XCTAssertEqual(null.totalRows, 0)
    }

    func testNumericFilterUsesTypedComparison() async throws {
        let engine = makeEngine()
        let handle = try await importFixture(engine)

        let greaterThanEight = try await engine.preview(
            handle: handle,
            query: PreviewQuery(filters: [PreviewFilter(column: "score", op: .greaterThan, value: "8")])
        )
        XCTAssertEqual(greaterThanEight.rowIDs, [0, 2, 4])

        let equalSeven = try await engine.preview(
            handle: handle,
            query: PreviewQuery(filters: [PreviewFilter(column: "score", op: .equals, value: "7.0")])
        )
        XCTAssertEqual(equalSeven.rowIDs, [1])

        let lessThanSeven = try await engine.preview(
            handle: handle,
            query: PreviewQuery(filters: [PreviewFilter(column: "score", op: .lessThan, value: "7")])
        )
        XCTAssertEqual(lessThanSeven.rowIDs, [3])
    }

    func testFilterValueUsesConfiguredDecimalSeparator() async throws {
        let url = try writeTempFile("id;score\n1;9,5\n2;7,0\n")
        let engine = makeEngine()
        let config = CSVImportConfig(delimiter: ";", decimalSeparator: ",")
        let (handle, _) = try await engine.importCSV(url: url, config: config)

        let page = try await engine.preview(
            handle: handle,
            query: PreviewQuery(filters: [PreviewFilter(column: "score", op: .equals, value: "9,5")])
        )
        XCTAssertEqual(page.rowIDs, [0])
    }

    func testStringOperatorOnNumericColumnIsRejected() async throws {
        let engine = makeEngine()
        let handle = try await importFixture(engine)
        do {
            _ = try await engine.preview(
                handle: handle,
                query: PreviewQuery(filters: [PreviewFilter(column: "score", op: .contains, value: "9")])
            )
            XCTFail("Expected invalidOperation")
        } catch let error as EngineError {
            guard case .invalidOperation = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        }
    }

    func testOrderingOperatorOnBooleanIsRejected() async throws {
        let url = try writeTempFile("flag\ntrue\nfalse\n")
        let engine = makeEngine()
        let (handle, _) = try await engine.importCSV(url: url, config: CSVImportConfig())
        do {
            _ = try await engine.preview(
                handle: handle,
                query: PreviewQuery(filters: [PreviewFilter(column: "flag", op: .greaterThan, value: "true")])
            )
            XCTFail("Expected invalidOperation")
        } catch let error as EngineError {
            guard case .invalidOperation = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        }
    }

    // MARK: - Search

    func testSearchIsCaseInsensitiveAcrossProjectedColumns() async throws {
        let engine = makeEngine()
        let handle = try await importFixture(engine)

        let page = try await engine.preview(
            handle: handle,
            query: PreviewQuery(search: PreviewSearch(query: "PAR"))
        )
        XCTAssertEqual(page.rowIDs, [0, 2])

        let namesOnly = try await engine.preview(
            handle: handle,
            query: PreviewQuery(search: PreviewSearch(query: "e", columnNames: ["name"]))
        )
        // Alice, Eve — Carol has no 'e'? "Carol" has no e; bob no.
        XCTAssertEqual(namesOnly.rowIDs, [0, 4])
    }

    // MARK: - Sorting

    func testSortIsDirectionalAndNullsSortLast() async throws {
        let engine = makeEngine()
        let handle = try await importFixture(engine)

        let byScoreDescending = try await engine.preview(
            handle: handle,
            query: PreviewQuery(sort: PreviewSort(column: "score", direction: .descending))
        )
        XCTAssertEqual(byScoreDescending.rowIDs, [4, 0, 2, 1, 3])

        let byCityAscending = try await engine.preview(
            handle: handle,
            query: PreviewQuery(
                projection: PreviewProjection(["city"]),
                sort: PreviewSort(column: "city", direction: .ascending)
            )
        )
        // London, Paris (stable: rows 0 then 2), Tokyo, then the null city.
        XCTAssertEqual(byCityAscending.rowIDs, [1, 0, 2, 3, 4])
        XCTAssertEqual(byCityAscending.rows.map { $0[0] }, ["London", "Paris", "Paris", "Tokyo", ""])
    }

    func testSortTiesKeepSourceOrderAndDoNotMutateDataset() async throws {
        let url = try writeTempFile("k,v\n1,5\n2,5\n3,5\n4,4\n")
        let engine = makeEngine()
        let (handle, _) = try await engine.importCSV(url: url, config: CSVImportConfig())

        let sorted = try await engine.preview(
            handle: handle,
            query: PreviewQuery(sort: PreviewSort(column: "v", direction: .ascending))
        )
        XCTAssertEqual(sorted.rowIDs, [3, 0, 1, 2])

        // A plain preview still returns the stored order.
        let plain = try await engine.preview(handle: handle, offset: 0, limit: 10)
        XCTAssertEqual(plain.rowIDs, [0, 1, 2, 3])
        XCTAssertEqual(plain.rows.map { $0[0] }, ["1", "2", "3", "4"])
    }

    // MARK: - Pagination + bounds

    func testPaginationUsesFilteredTotalAndStableIDs() async throws {
        let engine = makeEngine()
        let handle = try await importFixture(engine)

        let page = try await engine.preview(
            handle: handle,
            query: PreviewQuery(
                filters: [PreviewFilter(column: "city", op: .equals, value: "Paris")],
                offset: 1,
                limit: 1
            )
        )
        XCTAssertEqual(page.totalRows, 2)
        XCTAssertEqual(page.rowIDs, [2])
        XCTAssertEqual(page.rows.first?.first, "3")

        let beyond = try await engine.preview(
            handle: handle,
            query: PreviewQuery(
                filters: [PreviewFilter(column: "city", op: .equals, value: "Paris")],
                offset: 5,
                limit: 5
            )
        )
        XCTAssertEqual(beyond.totalRows, 2)
        XCTAssertEqual(beyond.rows, [])
        XCTAssertEqual(beyond.rowIDs, [])
    }

    func testPreviewLimitIsBoundedByEngineConfiguration() async throws {
        let engine = DataEngine(maxPreviewRows: 3)
        let handle = try await importFixture(engine)
        let page = try await engine.preview(handle: handle, offset: 0, limit: 100)
        XCTAssertEqual(page.limit, 3)
        XCTAssertEqual(page.rows.count, 3)
        XCTAssertEqual(page.totalRows, 5)
    }

    func testInvalidPaginationIsRejected() async throws {
        let engine = makeEngine()
        let handle = try await importFixture(engine)

        for query in [PreviewQuery(offset: -1), PreviewQuery(limit: 0)] {
            do {
                _ = try await engine.preview(handle: handle, query: query)
                XCTFail("Expected invalidOperation for \(query)")
            } catch let error as EngineError {
                guard case .invalidOperation = error else {
                    return XCTFail("Unexpected error: \(error)")
                }
            }
        }
    }

    func testCombinedQueryIsDeterministic() async throws {
        let engine = makeEngine()
        let handle = try await importFixture(engine)

        let query = PreviewQuery(
            projection: PreviewProjection(["id", "name"]),
            filters: [PreviewFilter(column: "city", op: .isNotNull)],
            search: PreviewSearch(query: "a"),
            sort: PreviewSort(column: "id", direction: .descending),
            offset: 0,
            limit: 10
        )
        let first = try await engine.preview(handle: handle, query: query)
        let second = try await engine.preview(handle: handle, query: query)

        XCTAssertEqual(first, second)
        // Paris/London/Tokyo rows with 'a' in id/name: Alice, Carol (Paris), Tokyo row name null.
        XCTAssertEqual(first.rowIDs, [2, 0])
        XCTAssertEqual(first.totalRows, 2)
    }

    // MARK: - TASK-P6-006: precomputed keys keep the exact contract

    func testPrecomputedKeysMatchHandComputedFilterSearchSort() async throws {
        let engine = makeEngine()
        var frame = DataFrame()
        frame.append(column: Column<Int>(name: "n", contents: [3, nil, 1, 3, 2, nil]))
        frame.append(column: Column<String>(name: "s", contents: ["b", "A", "a", nil, "B", "a"]))
        frame.append(column: Column<Double>(name: "d", contents: [1.5, 2.5, nil, 0.5, 1.5, 3.0]))
        let handle = await engine.storeDataset(
            frame: frame,
            schema: [
                ColumnSpec(name: "n", type: .integer),
                ColumnSpec(name: "s", type: .string),
                ColumnSpec(name: "d", type: .decimal)
            ],
            columnOrder: ["n", "s", "d"]
        )

        // filter n > 1 → rows 0,3,4; search "b" → 0,4; sort s asc: "B"(4) < "b"(0).
        let combined = try await engine.preview(handle: handle, query: PreviewQuery(
            filters: [PreviewFilter(column: "n", op: .greaterThan, value: "1")],
            search: PreviewSearch(query: "b"),
            sort: PreviewSort(column: "s", direction: .ascending),
            offset: 0,
            limit: 10
        ))
        XCTAssertEqual(combined.totalRows, 2)
        XCTAssertEqual(combined.rowIDs, [4, 0])

        // Full sort by s asc: case-insensitive first, raw case as tie-break,
        // then source order; NULL always last.
        let sorted = try await engine.preview(handle: handle, query: PreviewQuery(
            sort: PreviewSort(column: "s", direction: .ascending),
            offset: 0,
            limit: 10
        ))
        XCTAssertEqual(sorted.rowIDs, [1, 2, 5, 4, 0, 3])

        // Numeric descending with NULLs last and ties in source order.
        let numeric = try await engine.preview(handle: handle, query: PreviewQuery(
            sort: PreviewSort(column: "n", direction: .descending),
            offset: 0,
            limit: 10
        ))
        XCTAssertEqual(numeric.rowIDs, [0, 3, 4, 2, 1, 5])
    }

    func testDateFilterAndSortUseTypedValues() async throws {
        let engine = makeEngine()
        let first = Date(timeIntervalSince1970: 1_000)
        let second = Date(timeIntervalSince1970: 2_000)
        let third = Date(timeIntervalSince1970: 3_000)
        var frame = DataFrame()
        frame.append(column: Column<Date>(name: "when", contents: [second, nil, third, first]))
        frame.append(column: Column<Int>(name: "id", contents: [0, 1, 2, 3]))
        let handle = await engine.storeDataset(
            frame: frame,
            schema: [
                ColumnSpec(name: "when", type: .date),
                ColumnSpec(name: "id", type: .integer)
            ],
            columnOrder: ["when", "id"]
        )

        // The date filter constant is parsed once; comparison stays typed.
        let filtered = try await engine.preview(handle: handle, query: PreviewQuery(
            filters: [PreviewFilter(
                column: "when",
                op: .greaterThanOrEqual,
                value: "1970-01-01T00:33:20Z"
            )],
            sort: PreviewSort(column: "when", direction: .descending),
            offset: 0,
            limit: 10
        ))
        XCTAssertEqual(filtered.rowIDs, [2, 0])
        XCTAssertEqual(filtered.totalRows, 2)
    }
}

