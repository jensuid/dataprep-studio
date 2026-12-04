// DataPrep Studio — Data Engine (P5-008): JSON top-level key order.
//
// `JSONSerialization` returns dictionaries, which lose key order. The export
// contract writes the dataset's column order (DEC-BRIEF-22), so the importer
// needs the order that is actually in the file to make JSON → export → import a
// faithful round-trip. This is a small, read-only scanner over already-validated
// JSON: it only records the key order of top-level array objects and skips
// values. It never produces values and never handles malformed input on its own
// (JSONSerialization validates first); any scan failure makes the caller fall
// back to deterministic alphabetical order.

import Foundation

/// Extracts the key order of each object in a top-level JSON array.
internal enum JSONKeyOrder {

    /// One entry per top-level array element: the object's keys in source
    /// order, or an empty array for a non-object element. Returns `nil` when the
    /// scanner cannot follow the document (caller falls back to sorted keys).
    static func topLevelKeyOrder(in text: String) -> [[String]]? {
        var scanner = Scanner(scalars: Array(text.unicodeScalars))
        do {
            return try scanner.scanDocument()
        } catch {
            return nil
        }
    }

    private struct Scanner {
        let scalars: [UnicodeScalar]
        var index = 0

        var peek: UnicodeScalar? {
            index < scalars.count ? scalars[index] : nil
        }

        var next: UnicodeScalar? {
            index + 1 < scalars.count ? scalars[index + 1] : nil
        }

        @discardableResult
        mutating func advance() -> UnicodeScalar? {
            guard index < scalars.count else { return nil }
            defer { index += 1 }
            return scalars[index]
        }

        mutating func skipWhitespace() {
            while let scalar = peek, scalar == " " || scalar == "\n" || scalar == "\r" || scalar == "\t" {
                index += 1
            }
        }

        mutating func expect(_ scalar: UnicodeScalar) throws {
            skipWhitespace()
            guard self.advance() == scalar else {
                throw ScanError.unexpected
            }
        }

        mutating func scanDocument() throws -> [[String]] {
            try expect("[")
            var elements: [[String]] = []
            skipWhitespace()
            if peek == "]" {
                _ = advance()
                return elements
            }
            while true {
                skipWhitespace()
                if peek == "{" {
                    elements.append(try scanObject(recordKeys: true))
                } else {
                    try skipValue()
                    elements.append([])
                }
                skipWhitespace()
                if peek == "," {
                    _ = advance()
                    continue
                }
                if peek == "]" {
                    _ = advance()
                    break
                }
                throw ScanError.unexpected
            }
            return elements
        }

        mutating func scanObject(recordKeys: Bool) throws -> [String] {
            try expect("{")
            var keys: [String] = []
            skipWhitespace()
            if peek == "}" {
                _ = advance()
                return keys
            }
            while true {
                skipWhitespace()
                let key = try scanString()
                if recordKeys { keys.append(key) }
                try expect(":")
                try skipValue()
                skipWhitespace()
                if peek == "," {
                    _ = advance()
                    continue
                }
                if peek == "}" {
                    _ = advance()
                    break
                }
                throw ScanError.unexpected
            }
            return keys
        }

        mutating func skipValue() throws {
            skipWhitespace()
            guard let scalar = peek else { throw ScanError.unexpected }
            if scalar == "{" {
                _ = try scanObject(recordKeys: false)
            } else if scalar == "[" {
                try skipArray()
            } else if scalar == "\"" {
                _ = try scanString()
            } else {
                skipLiteral()
            }
        }

        mutating func skipArray() throws {
            try expect("[")
            skipWhitespace()
            if peek == "]" {
                _ = advance()
                return
            }
            while true {
                try skipValue()
                skipWhitespace()
                if peek == "," {
                    _ = advance()
                    continue
                }
                if peek == "]" {
                    _ = advance()
                    break
                }
                throw ScanError.unexpected
            }
        }

        mutating func skipLiteral() {
            while let scalar = peek {
                if scalar == "," || scalar == "]" || scalar == "}" ||
                    scalar == " " || scalar == "\n" || scalar == "\r" || scalar == "\t" {
                    break
                }
                index += 1
            }
        }

        mutating func scanString() throws -> String {
            guard peek == "\"" else { throw ScanError.unexpected }
            _ = advance()
            var output = String.UnicodeScalarView()
            while let scalar = advance() {
                if scalar == "\"" {
                    return String(output)
                }
                if scalar != "\\" {
                    output.append(scalar)
                    continue
                }
                guard let escape = advance() else { throw ScanError.unexpected }
                switch escape {
                case "\"": output.append("\"")
                case "\\": output.append("\\")
                case "/": output.append("/")
                case "b": output.append("\u{08}")
                case "f": output.append("\u{0C}")
                case "n": output.append("\n")
                case "r": output.append("\r")
                case "t": output.append("\t")
                case "u":
                    let value = try scanHex4()
                    if value >= 0xD800, value <= 0xDBFF,
                       peek == "\\", next == "u" {
                        _ = advance()
                        _ = advance()
                        let low = try scanHex4()
                        if low >= 0xDC00, low <= 0xDFFF {
                            let combined = 0x10000
                                + ((value - 0xD800) << 10)
                                + (low - 0xDC00)
                            output.append(UnicodeScalar(combined) ?? "\u{FFFD}")
                        } else {
                            output.append("\u{FFFD}")
                            if let scalar = UnicodeScalar(low) { output.append(scalar) }
                        }
                    } else if let scalar = UnicodeScalar(value) {
                        output.append(scalar)
                    } else {
                        output.append("\u{FFFD}")
                    }
                default:
                    throw ScanError.unexpected
                }
            }
            throw ScanError.unexpected
        }

        mutating func scanHex4() throws -> UInt32 {
            var value: UInt32 = 0
            for _ in 0..<4 {
                guard let scalar = advance(), let digit = Self.hexValue(scalar) else {
                    throw ScanError.unexpected
                }
                value = value << 4 | UInt32(digit)
            }
            return value
        }

        static func hexValue(_ scalar: UnicodeScalar) -> Int? {
            switch scalar.value {
            case 0x30...0x39: return Int(scalar.value - 0x30)
            case 0x41...0x46: return Int(scalar.value - 0x41 + 10)
            case 0x61...0x66: return Int(scalar.value - 0x61 + 10)
            default: return nil
            }
        }
    }

    private enum ScanError: Error {
        case unexpected
    }
}
