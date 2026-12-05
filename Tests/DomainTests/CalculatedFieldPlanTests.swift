// DataPrep Studio — DomainTests (P6): TASK-P6-011 calculated-field plan.
// Spec references: DPS-SSD-001 Release 1.x; contract DEC-BRIEF-26 D1/D8/D9/D10
// (one new column, unique name, expression persisted as text, limits).

import XCTest
import Domain

final class CalculatedFieldPlanTests: XCTestCase {

    private let schema = [
        ColumnSpec(name: "qty", type: .integer),
        ColumnSpec(name: "amount", type: .decimal),
        ColumnSpec(name: "name", type: .string)
    ]

    // MARK: - Happy path

    func testPlanTrimsNameInfersTypeAndAppendsOneColumn() throws {
        let plan = try CalculatedFieldPlan.make(
            name: "  Total  ",
            expression: "[qty] * [amount]",
            inputSchema: schema
        )
        XCTAssertEqual(plan.name, "Total")
        XCTAssertEqual(plan.expression, "[qty] * [amount]")
        XCTAssertEqual(plan.outputType, .decimal)

        let output = plan.schema(inputSchema: schema)
        XCTAssertEqual(output.count, schema.count + 1)
        XCTAssertEqual(output.dropLast().map(\.name), schema.map(\.name))
        XCTAssertEqual(output.last?.name, "Total")
        XCTAssertEqual(output.last?.type, .decimal)
        XCTAssertEqual(output.last?.originalName, "Total")
        XCTAssertEqual(output.last?.nullable, true)
    }

    func testExpressionTextIsPreservedVerbatim() throws {
        // D9: the original text (not an AST) is what gets persisted.
        let text = "  LOWER([name]) & ' <' & [name] & '>'  "
        let plan = try CalculatedFieldPlan.make(
            name: "label",
            expression: text,
            inputSchema: schema
        )
        XCTAssertEqual(plan.expression, text)
    }

    func testCaseSensitiveNameCollision() throws {
        do {
            _ = try CalculatedFieldPlan.make(
                name: "amount",
                expression: "1",
                inputSchema: schema
            )
            XCTFail("Expected nameCollision")
        } catch let error as CalculatedFieldError {
            XCTAssertEqual(error, .nameCollision("amount"))
            XCTAssertEqual(error.message,
                           "A column named 'amount' already exists; choose another name.")
        }

        // Names are case-sensitive: "Amount" is a different column.
        XCTAssertNoThrow(try CalculatedFieldPlan.make(
            name: "Amount",
            expression: "1",
            inputSchema: schema
        ))
    }

    // MARK: - Name / expression validation

    func testEmptyNameIsRejected() {
        XCTAssertEqual(
            CalculatedFieldPlan.structuralError(name: "   ", expression: "1"),
            .emptyName
        )
        XCTAssertEqual(CalculatedFieldError.emptyName.message,
                       "Enter a name for the new column.")
    }

    func testEmptyExpressionIsRejected() {
        XCTAssertEqual(
            CalculatedFieldPlan.structuralError(name: "total", expression: "  \n "),
            .emptyExpression
        )
        XCTAssertEqual(CalculatedFieldError.emptyExpression.message, "Enter an expression.")
    }

    func testExpressionLengthLimit() {
        let tooLong = String(repeating: "1", count: 4_097)
        XCTAssertEqual(
            CalculatedFieldPlan.structuralError(name: "total", expression: tooLong),
            .expressionTooLong(count: 4_097, maximum: 4_096)
        )

        let atLimit = "1" + String(repeating: " ", count: 4_095)
        XCTAssertNil(CalculatedFieldPlan.structuralError(name: "total", expression: atLimit))
        XCTAssertEqual(CalculatedFieldPlan.maximumExpressionLength, 4_096)
        XCTAssertEqual(CalculatedFieldPlan.maximumDepth, 64)
    }

    func testSyntaxErrorIsWrappedWithPosition() {
        XCTAssertEqual(
            CalculatedFieldPlan.structuralError(name: "total", expression: "[qty] +"),
            .syntax(ExpressionSyntaxError("Expected a value, found end of expression",
                                          position: 7))
        )
    }

    // MARK: - Type / column validation

    func testTypeErrorIsWrapped() {
        do {
            _ = try CalculatedFieldPlan.make(
                name: "total",
                expression: "[name] + 1",
                inputSchema: schema
            )
            XCTFail("Expected a type error")
        } catch let error as CalculatedFieldError {
            XCTAssertEqual(
                error,
                .type(.invalid("'+' needs number operands; string is not a number."))
            )
            XCTAssertEqual(error.message,
                           "'+' needs number operands; string is not a number.")
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testUnknownColumnIsWrapped() {
        do {
            _ = try CalculatedFieldPlan.make(
                name: "total",
                expression: "[missing]",
                inputSchema: schema
            )
            XCTFail("Expected columnNotFound")
        } catch let error as CalculatedFieldError {
            XCTAssertEqual(error, .type(.columnNotFound("missing")))
            XCTAssertEqual(error.message, "Column not found: missing")
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    // MARK: - Node kind contract

    func testCalculatedFieldNodeKindTakesOneInput() {
        XCTAssertEqual(NodeKind.calculatedField.requiredInputCount, 1)
        XCTAssertTrue(NodeKind.calculatedField.mayHaveIncomingConnections)
        XCTAssertTrue(NodeKind.calculatedField.mayHaveOutgoingConnections)
    }
}
