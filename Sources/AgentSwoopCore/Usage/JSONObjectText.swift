import Foundation

/// Minimal, byte-preserving editor for one JSON object's members.
///
/// Used to change a single member (`statusLine`) of a user's settings file without re-serializing
/// the document: every other byte, including key order, indentation and number formatting, stays
/// exactly as the user wrote it. Only strict JSON is accepted; anything else returns nil so the
/// caller falls back to manual instructions instead of guessing.
struct JSONObjectText {
    struct Member {
        let key: String
        let keyStart: Int
        let valueRange: Range<Int>
    }

    let bytes: [UInt8]
    let open: Int
    let close: Int
    let members: [Member]

    init?(_ bytes: [UInt8]) {
        self.bytes = bytes
        var scanner = Scanner(bytes: bytes)
        scanner.skipWhitespace()
        guard scanner.peek == UInt8(ascii: "{") else { return nil }
        let open = scanner.index
        scanner.index += 1
        var members: [Member] = []
        scanner.skipWhitespace()
        if scanner.peek == UInt8(ascii: "}") {
            self.open = open; close = scanner.index; self.members = []
            scanner.index += 1; scanner.skipWhitespace()
            guard scanner.index == bytes.count else { return nil }
            return
        }
        while true {
            scanner.skipWhitespace()
            guard scanner.peek == UInt8(ascii: "\"") else { return nil }
            let keyStart = scanner.index
            guard let keyEnd = scanner.skipString(),
                  let key = try? JSONSerialization.jsonObject(with: Data(bytes[keyStart..<keyEnd]), options: [.fragmentsAllowed]) as? String else { return nil }
            scanner.index = keyEnd
            scanner.skipWhitespace()
            guard scanner.peek == UInt8(ascii: ":") else { return nil }
            scanner.index += 1
            scanner.skipWhitespace()
            let valueStart = scanner.index
            guard let valueEnd = scanner.skipValue() else { return nil }
            members.append(Member(key: key, keyStart: keyStart, valueRange: valueStart..<valueEnd))
            scanner.index = valueEnd
            scanner.skipWhitespace()
            if scanner.peek == UInt8(ascii: ",") { scanner.index += 1; continue }
            guard scanner.peek == UInt8(ascii: "}") else { return nil }
            self.open = open; close = scanner.index; self.members = members
            scanner.index += 1; scanner.skipWhitespace()
            guard scanner.index == bytes.count else { return nil }
            // Duplicate keys make "the" value ambiguous; refuse rather than guess.
            guard Set(members.map(\.key)).count == members.count else { return nil }
            return
        }
    }

    func member(_ key: String) -> Member? { members.first { $0.key == key } }

    func valueText(_ member: Member) -> String { String(decoding: bytes[member.valueRange], as: UTF8.self) }

    /// Adds a member as the first one, matching the indentation of the existing first member.
    func inserting(key: String, valueText: String) -> [UInt8] {
        let keyLiteral = Self.stringLiteral(key)
        if let first = members.first {
            var lineStart = first.keyStart
            while lineStart > open + 1, bytes[lineStart - 1] == 0x20 || bytes[lineStart - 1] == 0x09 { lineStart -= 1 }
            let multiLine = lineStart > open + 1 && bytes[lineStart - 1] == 0x0A
            let indent = multiLine ? Array(bytes[lineStart..<first.keyStart]) : []
            let insertion = Array((keyLiteral + ": " + valueText + ",").utf8) + (multiLine ? [0x0A] + indent : [0x20])
            return Array(bytes[0..<first.keyStart]) + insertion + Array(bytes[first.keyStart...])
        }
        let body = Array(("\n  " + keyLiteral + ": " + valueText + "\n").utf8)
        return Array(bytes[0...open]) + body + Array(bytes[close...])
    }

    func replacingValue(of key: String, with valueText: String) -> [UInt8]? {
        guard let target = member(key) else { return nil }
        return Array(bytes[0..<target.valueRange.lowerBound]) + Array(valueText.utf8) + Array(bytes[target.valueRange.upperBound...])
    }

    func removing(_ key: String) -> [UInt8]? {
        guard let index = members.firstIndex(where: { $0.key == key }) else { return nil }
        let target = members[index]
        if members.count == 1 {
            return Array(bytes[0...open]) + [0x0A] + Array(bytes[close...])
        }
        if index + 1 < members.count {
            // Remove the member and its comma; the next member keeps its own indentation.
            return Array(bytes[0..<target.keyStart]) + Array(bytes[members[index + 1].keyStart...])
        }
        // Last member: drop the comma that follows the previous member.
        let previous = members[index - 1]
        return Array(bytes[0..<previous.valueRange.upperBound]) + Array(bytes[target.valueRange.upperBound...])
    }

    static func stringLiteral(_ value: String) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: [value], options: [.withoutEscapingSlashes])) ?? Data("[\"\"]".utf8)
        let text = String(decoding: data, as: UTF8.self)
        return String(text.dropFirst().dropLast())
    }

    private struct Scanner {
        let bytes: [UInt8]
        var index = 0
        init(bytes: [UInt8]) { self.bytes = bytes }
        var peek: UInt8? { index < bytes.count ? bytes[index] : nil }

        mutating func skipWhitespace() {
            while index < bytes.count, bytes[index] == 0x20 || bytes[index] == 0x09 || bytes[index] == 0x0A || bytes[index] == 0x0D { index += 1 }
        }

        /// Index just past the closing quote, or nil.
        func skipString() -> Int? {
            guard index < bytes.count, bytes[index] == UInt8(ascii: "\"") else { return nil }
            var cursor = index + 1
            while cursor < bytes.count {
                switch bytes[cursor] {
                case UInt8(ascii: "\\"): cursor += 2
                case UInt8(ascii: "\""): return cursor + 1
                case 0..<0x20: return nil
                default: cursor += 1
                }
            }
            return nil
        }

        /// Index just past a complete value starting at `index`, or nil.
        func skipValue() -> Int? {
            guard let first = peek else { return nil }
            switch first {
            case UInt8(ascii: "\""): return skipString()
            case UInt8(ascii: "{"), UInt8(ascii: "["):
                var depth = 0
                var cursor = index
                while cursor < bytes.count {
                    switch bytes[cursor] {
                    case UInt8(ascii: "\""):
                        var inner = Scanner(bytes: bytes); inner.index = cursor
                        guard let end = inner.skipString() else { return nil }
                        cursor = end; continue
                    case UInt8(ascii: "{"), UInt8(ascii: "["): depth += 1
                    case UInt8(ascii: "}"), UInt8(ascii: "]"):
                        depth -= 1
                        if depth == 0 { return cursor + 1 }
                    default: break
                    }
                    cursor += 1
                }
                return nil
            default:
                var cursor = index
                while cursor < bytes.count, ![0x2C, 0x7D, 0x5D, 0x20, 0x09, 0x0A, 0x0D].contains(bytes[cursor]) { cursor += 1 }
                guard cursor > index else { return nil }
                let literal = String(decoding: bytes[index..<cursor], as: UTF8.self)
                guard (try? JSONSerialization.jsonObject(with: Data(literal.utf8), options: [.fragmentsAllowed])) != nil else { return nil }
                return cursor
            }
        }
    }
}
