// DataPrep Studio — Domain: expression tokenizer (P6, TASK-P6-011).
// DEC-BRIEF-26 (RATIFIED 2026-12-06), grammar §2.
//
// Lexical rules:
//   - whitespace is insignificant
//   - INTEGER: ASCII digits (no sign; unary minus is an operator)
//   - DECIMAL: digits '.' digits (no exponent, no thousands separator)
//   - STRING: '...' with '' as the escaped single quote
//   - COLUMN: [name]; the first ] closes and the name is kept verbatim
//   - keywords AND OR NOT IS TRUE FALSE NULL are case-insensitive
//   - everything else that starts like a word is a function identifier
//
// Errors always carry a 0-based character offset (D7).

import Foundation

enum ExpressionKeyword: String, CaseIterable, Equatable {
    case and = "AND"
    case or = "OR"
    case not = "NOT"
    case isKeyword = "IS"
    case `true` = "TRUE"
    case `false` = "FALSE"
    case `null` = "NULL"

    init?(word: String) {
        guard let match = Self.allCases.first(where: {
            $0.rawValue.caseInsensitiveCompare(word) == .orderedSame
        }) else { return nil }
        self = match
    }
}

enum ExpressionTokenKind: Equatable {
    case integer(Int)
    case decimal(Double)
    case string(String)
    case column(String)
    case keyword(ExpressionKeyword)
    case identifier(String)

    case plus, minus, star, slash, ampersand
    case equal, notEqual, less, lessEqual, greater, greaterEqual
    case leftParen, rightParen, comma
    case end
}

struct ExpressionToken: Equatable {
    let kind: ExpressionTokenKind
    let position: Int

    /// Human-readable token used in parser messages.
    var description: String {
        switch kind {
        case .integer(let value):
            return "\(value)"
        case .decimal(let value):
            return String(value)
        case .string:
            return "a text literal"
        case .column(let name):
            return "[\(name)]"
        case .keyword(let keyword):
            return keyword.rawValue
        case .identifier(let name):
            return name
        case .plus: return "'+'"
        case .minus: return "'-'"
        case .star: return "'*'"
        case .slash: return "'/'"
        case .ampersand: return "'&'"
        case .equal: return "'='"
        case .notEqual: return "'<>'"
        case .less: return "'<'"
        case .lessEqual: return "'<='"
        case .greater: return "'>'"
        case .greaterEqual: return "'>='"
        case .leftParen: return "'('"
        case .rightParen: return "')'"
        case .comma: return "','"
        case .end: return "end of expression"
        }
    }
}

enum ExpressionTokenizer {

    static func tokenize(_ source: String) throws -> [ExpressionToken] {
        let characters = Array(source)
        var tokens: [ExpressionToken] = []
        var index = 0

        while index < characters.count {
            let character = characters[index]

            if character.isWhitespace {
                index += 1
                continue
            }

            let start = index

            switch character {
            case "'":
                let (value, next) = try readString(characters, from: start)
                tokens.append(ExpressionToken(kind: .string(value), position: start))
                index = next

            case "[":
                let (name, next) = try readColumn(characters, from: start)
                tokens.append(ExpressionToken(kind: .column(name), position: start))
                index = next

            case "(":
                tokens.append(ExpressionToken(kind: .leftParen, position: start))
                index += 1
            case ")":
                tokens.append(ExpressionToken(kind: .rightParen, position: start))
                index += 1
            case ",":
                tokens.append(ExpressionToken(kind: .comma, position: start))
                index += 1
            case "+":
                tokens.append(ExpressionToken(kind: .plus, position: start))
                index += 1
            case "-":
                tokens.append(ExpressionToken(kind: .minus, position: start))
                index += 1
            case "*":
                tokens.append(ExpressionToken(kind: .star, position: start))
                index += 1
            case "/":
                tokens.append(ExpressionToken(kind: .slash, position: start))
                index += 1
            case "&":
                tokens.append(ExpressionToken(kind: .ampersand, position: start))
                index += 1
            case "=":
                tokens.append(ExpressionToken(kind: .equal, position: start))
                index += 1
            case "<":
                if index + 1 < characters.count, characters[index + 1] == ">" {
                    tokens.append(ExpressionToken(kind: .notEqual, position: start))
                    index += 2
                } else if index + 1 < characters.count, characters[index + 1] == "=" {
                    tokens.append(ExpressionToken(kind: .lessEqual, position: start))
                    index += 2
                } else {
                    tokens.append(ExpressionToken(kind: .less, position: start))
                    index += 1
                }
            case ">":
                if index + 1 < characters.count, characters[index + 1] == "=" {
                    tokens.append(ExpressionToken(kind: .greaterEqual, position: start))
                    index += 2
                } else {
                    tokens.append(ExpressionToken(kind: .greater, position: start))
                    index += 1
                }

            default:
                if isASCIIDigit(character) {
                    let (kind, next) = try readNumber(characters, from: start)
                    tokens.append(ExpressionToken(kind: kind, position: start))
                    index = next
                } else if isIdentifierStart(character) {
                    let (word, next) = readWord(characters, from: start)
                    if let keyword = ExpressionKeyword(word: word) {
                        tokens.append(ExpressionToken(kind: .keyword(keyword), position: start))
                    } else {
                        tokens.append(ExpressionToken(kind: .identifier(word), position: start))
                    }
                    index = next
                } else {
                    throw ExpressionSyntaxError(
                        "Unexpected character '\(character)'",
                        position: start
                    )
                }
            }
        }

        tokens.append(ExpressionToken(kind: .end, position: characters.count))
        return tokens
    }

    // MARK: - Readers

    private static func readNumber(
        _ characters: [Character],
        from start: Int
    ) throws -> (ExpressionTokenKind, Int) {
        var index = start
        while index < characters.count, isASCIIDigit(characters[index]) {
            index += 1
        }

        var isDecimal = false
        if index + 1 < characters.count,
           characters[index] == ".",
           isASCIIDigit(characters[index + 1]) {
            isDecimal = true
            index += 1
            while index < characters.count, isASCIIDigit(characters[index]) {
                index += 1
            }
        }

        let text = String(characters[start..<index])
        if isDecimal {
            guard let value = Double(text), value.isFinite else {
                throw ExpressionSyntaxError("Decimal literal is out of range", position: start)
            }
            return (.decimal(value), index)
        }
        guard let value = Int(text) else {
            throw ExpressionSyntaxError("Integer literal is out of range", position: start)
        }
        return (.integer(value), index)
    }

    private static func readString(
        _ characters: [Character],
        from start: Int
    ) throws -> (String, Int) {
        var index = start + 1
        var value = ""

        while index < characters.count {
            let character = characters[index]
            if character == "'" {
                // '' inside the literal is an escaped quote (D4).
                if index + 1 < characters.count, characters[index + 1] == "'" {
                    value.append("'")
                    index += 2
                    continue
                }
                return (value, index + 1)
            }
            value.append(character)
            index += 1
        }

        throw ExpressionSyntaxError("Unterminated text literal (missing closing quote)", position: start)
    }

    private static func readColumn(
        _ characters: [Character],
        from start: Int
    ) throws -> (String, Int) {
        var index = start + 1
        while index < characters.count {
            if characters[index] == "]" {
                let name = String(characters[(start + 1)..<index])
                guard !name.isEmpty else {
                    throw ExpressionSyntaxError(
                        "Column reference is empty; write a column name between [ and ]",
                        position: start
                    )
                }
                return (name, index + 1)
            }
            index += 1
        }
        throw ExpressionSyntaxError(
            "Unterminated column reference (missing ']')",
            position: start
        )
    }

    private static func readWord(
        _ characters: [Character],
        from start: Int
    ) -> (String, Int) {
        var index = start
        while index < characters.count, isIdentifierPart(characters[index]) {
            index += 1
        }
        return (String(characters[start..<index]), index)
    }

    // MARK: - Character classes

    private static func isASCIIDigit(_ character: Character) -> Bool {
        character.isASCII && character.isNumber
    }

    private static func isIdentifierStart(_ character: Character) -> Bool {
        guard character.isASCII else { return false }
        return character.isLetter || character == "_"
    }

    private static func isIdentifierPart(_ character: Character) -> Bool {
        isIdentifierStart(character) || isASCIIDigit(character)
    }
}
