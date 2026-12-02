// DataPrep Studio — ExecutionTests (P3): TASK-P3-001.
// Contract tests for the deterministic MVP operations (spec §4.4–§4.6).
// All fixtures are built in memory; no file I/O.

import Foundation
import XCTest
import Domain
import DataEngine
import Execution

final class OperationExecutorTests: XCTestCase {

    // MARK: - Filter

    func testFilterEqualsOnString() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .integers("id", [1, 2, 3, 4]),
            .strings("name", ["Alice", "Bob", "Alice", "Carol"])
        ])

        let result = try await runOperation(
            .filter(column: "name", op: .equals, value: "Alice"),
            on: input,
            engine: engine
        )

        XCTAssertEqual(result.rowCount, 2)
        XCTAssertEqual(result.columnCount, 2)
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle, column: "id", equals: [1, 3])
        XCTAssertEqual(result.summary.inputRows, [4])
        XCTAssertEqual(result.summary.outputRows, 2)
        XCTAssertEqual(result.summary.rowsRemoved, 2)
    }

    func testFilterNumericGreaterThanKeepsRowOrder() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("name", ["three", "one", "two", "missing"]),
            .integers("age", [30, 10, 20, nil])
        ])

        let result = try await runOperation(
            .filter(column: "age", op: .greaterThan, value: "15"),
            on: input,
            engine: engine
        )

        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "name", equals: ["three", "two"])
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "age", equals: [30, 20])
        XCTAssertTrue(result.diagnostics.contains { $0.code == "filter.nullKeys" && $0.severity == .warning })
    }

    func testFilterIsNullVsIsEmpty() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("text", [nil, "", "x", nil])
        ])

        let nullResult = try await runOperation(
            .filter(column: "text", op: .isNull, value: ""),
            on: input,
            engine: engine
        )
        XCTAssertEqual(nullResult.rowCount, 2)
        try await assertColumnValues(String.self, engine: engine, handle: nullResult.handle,
                                     column: "text", equals: [nil, nil])

        let emptyResult = try await runOperation(
            .filter(column: "text", op: .isEmpty, value: ""),
            on: input,
            engine: engine
        )
        XCTAssertEqual(emptyResult.rowCount, 1)
        try await assertColumnValues(String.self, engine: engine, handle: emptyResult.handle,
                                     column: "text", equals: [""])

        let notNullResult = try await runOperation(
            .filter(column: "text", op: .isNotNull, value: ""),
            on: input,
            engine: engine
        )
        XCTAssertEqual(notNullResult.rowCount, 2)
        try await assertColumnValues(String.self, engine: engine, handle: notNullResult.handle,
                                     column: "text", equals: ["", "x"])
    }

    func testFilterStringOperators() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("text", ["alpha", "Beta", "alphabet", "gamma"])
        ])

        let contains = try await runOperation(
            .filter(column: "text", op: .contains, value: "alpha"),
            on: input,
            engine: engine
        )
        try await assertColumnValues(String.self, engine: engine, handle: contains.handle,
                                     column: "text", equals: ["alpha", "alphabet"])

        let starts = try await runOperation(
            .filter(column: "text", op: .startsWith, value: "al"),
            on: input,
            engine: engine
        )
        try await assertColumnValues(String.self, engine: engine, handle: starts.handle,
                                     column: "text", equals: ["alpha", "alphabet"])

        let ends = try await runOperation(
            .filter(column: "text", op: .endsWith, value: "bet"),
            on: input,
            engine: engine
        )
        try await assertColumnValues(String.self, engine: engine, handle: ends.handle,
                                     column: "text", equals: ["alphabet"])
    }

    func testFilterInvalidComparisonThrows() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [.integers("age", [10, 20])])

        await assertThrowsExecutionError({ error in
            if case .invalidComparison(let column, let value) = error {
                return column == "age" && value == "not-a-number"
            }
            return false
        }, {
            try await runOperation(
                .filter(column: "age", op: .greaterThan, value: "not-a-number"),
                on: input,
                engine: engine
            )
        })
    }

    func testFilterNullNeverEqualsEmptyString() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [.strings("text", [nil, "", "x"])])

        let result = try await runOperation(
            .filter(column: "text", op: .equals, value: ""),
            on: input,
            engine: engine
        )
        XCTAssertEqual(result.rowCount, 1)
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "text", equals: [""])
    }

    func testFilterDateAndBooleanComparisons() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .dates("day", [utcDate(2020, 1, 1), utcDate(2020, 6, 1), nil]),
            .booleans("active", [true, false, true])
        ])

        let dateResult = try await runOperation(
            .filter(column: "day", op: .greaterThan, value: "2020-03-01"),
            on: input,
            engine: engine
        )
        XCTAssertEqual(dateResult.rowCount, 1)
        try await assertColumnValues(Date.self, engine: engine, handle: dateResult.handle,
                                     column: "day", equals: [utcDate(2020, 6, 1)])

        let booleanResult = try await runOperation(
            .filter(column: "active", op: .equals, value: "yes"),
            on: input,
            engine: engine
        )
        XCTAssertEqual(booleanResult.rowCount, 2)
        try await assertColumnValues(Bool.self, engine: engine, handle: booleanResult.handle,
                                     column: "active", equals: [true, true])
    }

    // MARK: - selectColumns

    func testSelectColumnsKeepsRequestedOrder() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .integers("a", [1, 2]),
            .strings("b", ["x", "y"]),
            .decimals("c", [1.5, 2.5])
        ])

        let result = try await runOperation(
            .selectColumns(columns: ["c", "a"]),
            on: input,
            engine: engine
        )

        XCTAssertEqual(result.columnOrder, ["c", "a"])
        XCTAssertEqual(result.rowCount, 2)
        XCTAssertEqual(result.columnCount, 2)
        try await assertColumnValues(Double.self, engine: engine, handle: result.handle,
                                     column: "c", equals: [1.5, 2.5])
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "a", equals: [1, 2])
        XCTAssertEqual(result.summary.inputColumns, [3])
        XCTAssertEqual(result.summary.outputColumns, 2)
    }

    func testSelectColumnsUnknownColumnThrows() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [.strings("a", ["x"])])

        await assertThrowsExecutionError({ error in
            if case .columnNotFound(let column) = error { return column == "missing" }
            return false
        }, {
            try await runOperation(.selectColumns(columns: ["a", "missing"]), on: input, engine: engine)
        })
    }

    // MARK: - stringCleanup

    func testStringCleanupTrimCollapseLowercase() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("text", ["  hello   world  ", nil, "MiXeD"])
        ])

        let result = try await runOperation(
            .stringCleanup(column: "text", modes: [.trim, .collapseWhitespace, .lowercase]),
            on: input,
            engine: engine
        )

        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "text", equals: ["hello world", nil, "mixed"])
        XCTAssertEqual(result.summary.valuesChanged, 2)
    }

    func testStringCleanupTitleCaseIsLocaleIndependent() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [.strings("text", ["hello  wORLD", "ÉCOLE"])])

        let result = try await runOperation(
            .stringCleanup(column: "text", modes: [.titleCase]),
            on: input,
            engine: engine
        )
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "text", equals: ["Hello  World", "École"])
    }

    func testStringCleanupNonStringColumnThrows() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [.integers("n", [1, 2])])

        await assertThrowsExecutionError({ error in
            if case .invalidConfiguration = error { return true }
            return false
        }, {
            try await runOperation(.stringCleanup(column: "n", modes: [.trim]), on: input, engine: engine)
        })
    }

    // MARK: - nullHandling

    func testNullHandlingReplaceParsesTypedValue() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [.integers("n", [nil, 2, nil])])

        let result = try await runOperation(
            .nullHandling(column: "n", policy: .replace(value: "5")),
            on: input,
            engine: engine
        )

        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "n", equals: [5, 2, 5])
        XCTAssertEqual(result.summary.valuesChanged, 2)
        XCTAssertEqual(result.schema.first?.type, .integer)
    }

    func testNullHandlingReplaceInvalidValueThrows() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [.integers("n", [nil])])

        await assertThrowsExecutionError({ error in
            if case .invalidConfiguration = error { return true }
            return false
        }, {
            try await runOperation(.nullHandling(column: "n", policy: .replace(value: "abc")),
                                   on: input, engine: engine)
        })
    }

    func testNullHandlingRemoveRows() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [.integers("n", [nil, 2, nil, 4])])

        let result = try await runOperation(
            .nullHandling(column: "n", policy: .removeRows),
            on: input,
            engine: engine
        )

        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "n", equals: [2, 4])
        XCTAssertEqual(result.summary.rowsRemoved, 2)
    }

    func testNullHandlingDistinguishesNullFromEmptyString() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [.strings("text", [nil, "", "x"])])

        let replaced = try await runOperation(
            .nullHandling(column: "text", policy: .replace(value: "NA")),
            on: input,
            engine: engine
        )
        try await assertColumnValues(String.self, engine: engine, handle: replaced.handle,
                                     column: "text", equals: ["NA", "", "x"])

        let removed = try await runOperation(
            .nullHandling(column: "text", policy: .removeRows),
            on: input,
            engine: engine
        )
        try await assertColumnValues(String.self, engine: engine, handle: removed.handle,
                                     column: "text", equals: ["", "x"])
    }

    // MARK: - dedupe

    func testDedupeFirstPreservesFirstOccurrenceOrder() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .integers("id", [1, 1, 2, 1]),
            .strings("name", ["a", "a", "b", "c"])
        ])

        let result = try await runOperation(
            .dedupe(keyColumns: ["id"], keep: .first),
            on: input,
            engine: engine
        )

        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "id", equals: [1, 2])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "name", equals: ["a", "b"])
        XCTAssertEqual(result.summary.duplicateRowsRemoved, 2)
    }

    func testDedupeLastPreservesLastOccurrenceOrder() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .integers("id", [1, 1, 2, 1]),
            .strings("name", ["a", "a", "b", "c"])
        ])

        let result = try await runOperation(
            .dedupe(keyColumns: ["id"], keep: .last),
            on: input,
            engine: engine
        )

        // Survivors are the rows that hold the last occurrence of each key,
        // returned in original index order: id 2 at index 2, id 1 at index 3.
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "id", equals: [2, 1])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "name", equals: ["b", "c"])
        XCTAssertEqual(result.summary.duplicateRowsRemoved, 2)
    }

    func testDedupeEmptyKeysUsesAllColumns() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .strings("name", ["a", "b", "a"]),
            .integers("n", [1, 2, 1])
        ])

        let result = try await runOperation(
            .dedupe(keyColumns: [], keep: .first),
            on: input,
            engine: engine
        )

        XCTAssertEqual(result.rowCount, 2)
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "name", equals: ["a", "b"])
        XCTAssertEqual(result.summary.duplicateRowsRemoved, 1)
    }

    // MARK: - typeConversion

    func testTypeConversionConvertToNull() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [.strings("n", ["1", "x", "3"])])

        let result = try await runOperation(
            .typeConversion(column: "n", targetType: .integer, invalidPolicy: .convertToNull, dateFormat: nil),
            on: input,
            engine: engine
        )

        XCTAssertEqual(result.schema.first?.type, .integer)
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "n", equals: [1, nil, 3])
        XCTAssertEqual(result.summary.conversionFailures, 1)
        XCTAssertEqual(result.summary.valuesChanged, 3)
        XCTAssertTrue(result.diagnostics.contains { $0.code == "typeConversion.failures" && $0.severity == .warning })
    }

    func testTypeConversionKeepOriginalOnFailure() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [.strings("n", ["1", "x", "3"])])

        let result = try await runOperation(
            .typeConversion(column: "n", targetType: .integer, invalidPolicy: .keepOriginal, dateFormat: nil),
            on: input,
            engine: engine
        )

        XCTAssertEqual(result.schema.first?.type, .string)
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "n", equals: ["1", "x", "3"])
        XCTAssertEqual(result.summary.conversionFailures, 1)
        XCTAssertEqual(result.summary.valuesChanged, 0)
        XCTAssertTrue(result.diagnostics.contains { $0.code == "typeConversion.failures" })
    }

    func testTypeConversionKeepOriginalWithNoFailuresConvertsNormally() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [.strings("n", ["1", "2"])])

        let result = try await runOperation(
            .typeConversion(column: "n", targetType: .integer, invalidPolicy: .keepOriginal, dateFormat: nil),
            on: input,
            engine: engine
        )

        XCTAssertEqual(result.schema.first?.type, .integer)
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "n", equals: [1, 2])
        XCTAssertEqual(result.summary.conversionFailures, 0)
    }

    func testTypeConversionRejectOperationThrows() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [.strings("n", ["1", "x", "3"])])

        await assertThrowsExecutionError({ error in
            if case .conversionRejected(let column, let failures) = error {
                return column == "n" && failures == 1
            }
            return false
        }, {
            try await runOperation(
                .typeConversion(column: "n", targetType: .integer,
                                invalidPolicy: .rejectOperation, dateFormat: nil),
                on: input,
                engine: engine
            )
        })
    }

    func testTypeConversionDecimalChangesSchema() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [.strings("n", ["1.5", "2"])])

        let result = try await runOperation(
            .typeConversion(column: "n", targetType: .decimal, invalidPolicy: .convertToNull, dateFormat: nil),
            on: input,
            engine: engine
        )

        XCTAssertEqual(result.schema.first?.type, .decimal)
        try await assertColumnValues(Double.self, engine: engine, handle: result.handle,
                                     column: "n", equals: [1.5, 2.0])
        XCTAssertEqual(result.summary.conversionFailures, 0)
    }

    func testTypeConversionBooleanAndDate() async throws {
        let engine = DataEngine()
        let booleanInput = await makeHandle(engine, [.strings("flag", ["yes", "no", "maybe"])])
        let booleanResult = try await runOperation(
            .typeConversion(column: "flag", targetType: .boolean,
                            invalidPolicy: .convertToNull, dateFormat: nil),
            on: booleanInput,
            engine: engine
        )
        try await assertColumnValues(Bool.self, engine: engine, handle: booleanResult.handle,
                                     column: "flag", equals: [true, false, nil])
        XCTAssertEqual(booleanResult.summary.conversionFailures, 1)

        let dateInput = await makeHandle(engine, [.strings("day", ["2020-01-02", "02/01/2020"])])
        let dateResult = try await runOperation(
            .typeConversion(column: "day", targetType: .date,
                            invalidPolicy: .convertToNull, dateFormat: "dd/MM/yyyy"),
            on: dateInput,
            engine: engine
        )
        try await assertColumnValues(Date.self, engine: engine, handle: dateResult.handle,
                                     column: "day", equals: [utcDate(2020, 1, 2), utcDate(2020, 1, 2)])
    }

    // MARK: - splitColumn

    func testSplitColumnMissingSegmentsBecomeNull() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [.strings("name", ["a|b", "c", nil])])

        let result = try await runOperation(
            .splitColumn(column: "name", delimiter: "|", outputNames: ["first", "second"]),
            on: input,
            engine: engine
        )

        XCTAssertEqual(result.columnOrder, ["first", "second"])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "first", equals: ["a", "c", nil])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "second", equals: ["b", nil, nil])
        XCTAssertTrue(result.diagnostics.isEmpty)
    }

    func testSplitColumnExtraSegmentsWarnAndDrop() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [.strings("name", ["a|b|c"])])

        let result = try await runOperation(
            .splitColumn(column: "name", delimiter: "|", outputNames: ["first", "second"]),
            on: input,
            engine: engine
        )

        XCTAssertEqual(result.columnOrder, ["first", "second"])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "first", equals: ["a"])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "second", equals: ["b"])
        XCTAssertTrue(result.diagnostics.contains { $0.code == "splitColumn.extraSegments" && $0.severity == .warning })
    }

    func testSplitColumnEmptySegmentStaysEmptyString() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [.strings("name", ["a||c"])])

        let result = try await runOperation(
            .splitColumn(column: "name", delimiter: "|", outputNames: ["first", "second", "third"]),
            on: input,
            engine: engine
        )

        let second = try await columnValues(String.self, engine: engine, handle: result.handle, column: "second")
        XCTAssertEqual(second.first ?? nil, "")
        XCTAssertNotNil(second.first ?? nil)
    }

    func testSplitColumnReplacesColumnInPlaceOrder() async throws {
        let engine = DataEngine()
        let input = await makeHandle(engine, [
            .integers("id", [1]),
            .strings("name", ["a|b"]),
            .strings("city", ["X"])
        ])

        let result = try await runOperation(
            .splitColumn(column: "name", delimiter: "|", outputNames: ["first", "last"]),
            on: input,
            engine: engine
        )

        XCTAssertEqual(result.columnOrder, ["id", "first", "last", "city"])
        XCTAssertEqual(result.columnCount, 4)
    }

    // MARK: - join

    func testJoinInnerHonorsDuplicatesNullsAndDiagnostics() async throws {
        let engine = DataEngine()
        let left = await makeHandle(engine, [
            .integers("id", [1, 2, 3, nil]),
            .strings("name", ["L1", "L2", "L3", "LN"])
        ])
        let right = await makeHandle(engine, [
            .integers("id", [1, 1, 4, nil]),
            .strings("label", ["R1a", "R1b", "R4", "RN"])
        ])

        let result = try await runOperation(
            .join(kind: .inner, keys: [JoinKeyPair(leftColumn: "id", rightColumn: "id")]),
            on: [left, right],
            engine: engine
        )

        XCTAssertEqual(result.columnOrder, ["id", "name", "label"])
        XCTAssertEqual(result.rowCount, 2)
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "id", equals: [1, 1])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "name", equals: ["L1", "L1"])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "label", equals: ["R1a", "R1b"])

        let diagnostics = try XCTUnwrap(result.joinDiagnostics)
        XCTAssertEqual(diagnostics.leftRows, 4)
        XCTAssertEqual(diagnostics.rightRows, 4)
        XCTAssertEqual(diagnostics.matchedLeftRows, 1)
        XCTAssertEqual(diagnostics.unmatchedLeftRows, 3)
        XCTAssertEqual(diagnostics.unmatchedRightRows, 2)
        XCTAssertEqual(diagnostics.duplicateLeftKeys, 0)
        XCTAssertEqual(diagnostics.duplicateRightKeys, 1)
        XCTAssertEqual(diagnostics.outputRows, 2)
        XCTAssertFalse(diagnostics.isManyToMany)
    }

    func testJoinLeftKeepsUnmatchedRowsInLeftOrder() async throws {
        let engine = DataEngine()
        let left = await makeHandle(engine, [
            .integers("id", [1, 2, 3, nil]),
            .strings("name", ["L1", "L2", "L3", "LN"])
        ])
        let right = await makeHandle(engine, [
            .integers("id", [1, 1, 4, nil]),
            .strings("label", ["R1a", "R1b", "R4", "RN"])
        ])

        let result = try await runOperation(
            .join(kind: .left, keys: [JoinKeyPair(leftColumn: "id", rightColumn: "id")]),
            on: [left, right],
            engine: engine
        )

        XCTAssertEqual(result.rowCount, 5)
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "id", equals: [1, 1, 2, 3, nil])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "label", equals: ["R1a", "R1b", nil, nil, nil])
        let diagnostics = try XCTUnwrap(result.joinDiagnostics)
        XCTAssertEqual(diagnostics.unmatchedLeftRows, 3)
        XCTAssertEqual(diagnostics.outputRows, 5)
    }

    func testJoinKeyOmissionAndCollisionSuffix() async throws {
        let engine = DataEngine()
        let left = await makeHandle(engine, [
            .integers("id", [1]),
            .strings("name", ["left-name"])
        ])
        let right = await makeHandle(engine, [
            .integers("id", [1]),
            .strings("name", ["right-name"])
        ])

        let result = try await runOperation(
            .join(kind: .inner, keys: [JoinKeyPair(leftColumn: "id", rightColumn: "id")]),
            on: [left, right],
            engine: engine
        )

        XCTAssertEqual(result.columnOrder, ["id", "name", "name_right"])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "name", equals: ["left-name"])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "name_right", equals: ["right-name"])
    }

    func testJoinDifferentKeyNamesKeepsRightKeyColumn() async throws {
        let engine = DataEngine()
        let left = await makeHandle(engine, [.integers("id", [1])])
        let right = await makeHandle(engine, [
            .integers("user_id", [1]),
            .strings("label", ["R1"])
        ])

        let result = try await runOperation(
            .join(kind: .inner, keys: [JoinKeyPair(leftColumn: "id", rightColumn: "user_id")]),
            on: [left, right],
            engine: engine
        )

        XCTAssertEqual(result.columnOrder, ["id", "user_id", "label"])
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "user_id", equals: [1])
    }

    func testJoinManyToManyFlagAndWarning() async throws {
        let engine = DataEngine()
        let left = await makeHandle(engine, [.integers("id", [1, 1])])
        let right = await makeHandle(engine, [.integers("id", [1, 1])])

        let result = try await runOperation(
            .join(kind: .inner, keys: [JoinKeyPair(leftColumn: "id", rightColumn: "id")]),
            on: [left, right],
            engine: engine
        )

        XCTAssertEqual(result.rowCount, 4)
        let diagnostics = try XCTUnwrap(result.joinDiagnostics)
        XCTAssertEqual(diagnostics.duplicateLeftKeys, 1)
        XCTAssertEqual(diagnostics.duplicateRightKeys, 1)
        XCTAssertTrue(diagnostics.isManyToMany)
        XCTAssertTrue(result.diagnostics.contains { $0.code == "join.manyToMany" && $0.severity == .warning })
    }

    func testJoinNullKeysNeverMatch() async throws {
        let engine = DataEngine()
        let left = await makeHandle(engine, [.integers("id", [nil])])
        let right = await makeHandle(engine, [.integers("id", [nil])])

        let result = try await runOperation(
            .join(kind: .inner, keys: [JoinKeyPair(leftColumn: "id", rightColumn: "id")]),
            on: [left, right],
            engine: engine
        )

        XCTAssertEqual(result.rowCount, 0)
        let diagnostics = try XCTUnwrap(result.joinDiagnostics)
        XCTAssertEqual(diagnostics.matchedLeftRows, 0)
        XCTAssertEqual(diagnostics.unmatchedLeftRows, 1)
        XCTAssertEqual(diagnostics.unmatchedRightRows, 1)
        XCTAssertEqual(diagnostics.duplicateLeftKeys, 0)
        XCTAssertEqual(diagnostics.duplicateRightKeys, 0)
    }

    func testJoinIncompatibleKeyTypesThrows() async throws {
        let engine = DataEngine()
        let left = await makeHandle(engine, [.integers("id", [1])])
        let right = await makeHandle(engine, [.strings("id", ["1"])])

        await assertThrowsExecutionError({ error in
            if case .incompatibleJoinKey(let leftName, let rightName) = error {
                return leftName == "id" && rightName == "id"
            }
            return false
        }, {
            try await runOperation(
                .join(kind: .inner, keys: [JoinKeyPair(leftColumn: "id", rightColumn: "id")]),
                on: [left, right],
                engine: engine
            )
        })
    }

    // MARK: - union

    func testUnionMissingColumnsFilledWithNil() async throws {
        let engine = DataEngine()
        let first = await makeHandle(engine, [
            .strings("a", ["a1", "a2"]),
            .integers("b", [1, 2])
        ])
        let second = await makeHandle(engine, [
            .strings("a", ["b1"]),
            .integers("c", [9])
        ])

        let result = try await runOperation(
            .union(matchByNameExact: true),
            on: [first, second],
            engine: engine
        )

        XCTAssertEqual(result.columnOrder, ["a", "b", "c", "_source"])
        XCTAssertEqual(result.rowCount, 3)
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "a", equals: ["a1", "a2", "b1"])
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "b", equals: [1, 2, nil])
        try await assertColumnValues(Int.self, engine: engine, handle: result.handle,
                                     column: "c", equals: [nil, nil, 9])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "_source", equals: ["input_1", "input_1", "input_2"])
        XCTAssertTrue(result.diagnostics.contains { $0.code == "union.sourceColumn" && $0.severity == .warning })
        XCTAssertEqual(result.summary.rowsAdded, 1)
    }

    func testUnionTypeConflictThrows() async throws {
        let engine = DataEngine()
        let first = await makeHandle(engine, [.strings("a", ["x"])])
        let second = await makeHandle(engine, [.integers("a", [1])])

        await assertThrowsExecutionError({ error in
            if case .incompatibleUnionType(let column) = error { return column == "a" }
            return false
        }, {
            try await runOperation(.union(matchByNameExact: true), on: [first, second], engine: engine)
        })
    }

    func testUnionSourceColumnCollisionGetsSuffix() async throws {
        let engine = DataEngine()
        let first = await makeHandle(engine, [
            .strings("_source", ["original"]),
            .strings("a", ["x"])
        ])
        let second = await makeHandle(engine, [
            .strings("_source", ["original2"]),
            .strings("a", ["y"])
        ])

        let result = try await runOperation(
            .union(matchByNameExact: true),
            on: [first, second],
            engine: engine
        )

        XCTAssertEqual(result.columnOrder, ["_source", "a", "_source_2"])
        try await assertColumnValues(String.self, engine: engine, handle: result.handle,
                                     column: "_source_2", equals: ["input_1", "input_2"])
        XCTAssertTrue(result.diagnostics.contains { $0.code == "union.sourceColumn" && $0.column == "_source_2" })
    }
}
