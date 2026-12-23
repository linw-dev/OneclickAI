/// Walk UTF-8 once instead of allocating arrays of lines, words and intermediate
/// strings. Only complete UTF-8 scalars are removed. Unicode line separators
/// become LF and CRLF counts as a single break.
enum TextLines {
    static func normalizeSpaces(_ input: String) throws -> String {
        var text = input
        text.makeContiguousUTF8()
        let bytes = Array(text.utf8)
        var result = [UInt8]()
        result.reserveCapacity(bytes.count)
        var cursor = 0
        var pendingSpace = false
        var hasWord = false
        var nextCheck = 0
        while cursor < bytes.count {
            if cursor >= nextCheck {
                try Task.checkCancellation()
                nextCheck = cursor + 16_384
            }
            let byte = bytes[cursor]
            if byte > 32 && byte < 128 {
                if pendingSpace { result.append(32); pendingSpace = false }
                result.append(byte)
                hasWord = true
                cursor += 1
            } else if let width = lineBreak(bytes, at: cursor) {
                result.append(10)
                pendingSpace = false
                hasWord = false
                cursor += width
            } else if let width = space(bytes, at: cursor) {
                // Unicode Prepend marks may attach a space to the preceding
                // grapheme. A space itself may carry variation selectors or marks.
                // Follow Swift Character boundaries only where they could differ.
                let mayJoinLeft = cursor > 0 && bytes[cursor - 1] >= 128
                let mayJoinRight = cursor + width < bytes.count && bytes[cursor + width] >= 128
                if byte != 9 && (mayJoinLeft || mayJoinRight) {
                    let index = text.utf8.index(text.startIndex, offsetBy: cursor)
                    if mayJoinLeft && String.Index(index, within: text) == nil {
                        result.append(contentsOf: bytes[cursor..<(cursor + width)])
                        cursor += width
                        continue
                    }
                    cursor += mayJoinRight ? text.utf8.distance(from: index, to: text.index(after: index)) : width
                } else {
                    cursor += width
                }
                pendingSpace = hasWord
            } else {
                if pendingSpace { result.append(32); pendingSpace = false }
                result.append(byte)
                hasWord = true
                cursor += 1
            }
        }
        return String(decoding: result, as: UTF8.self)
    }

    static func unique(_ input: String) throws -> String {
        var seen = Set<Substring>()
        var result = ""
        result.reserveCapacity(input.utf8.count)
        try lines(in: input, trim: false) { line in
            // Substring keeps Swift's canonical Unicode equality (é and e + ◌́).
            guard seen.insert(line).inserted else { return }
            if seen.count > 1 { result.append("\n") }
            result.append(contentsOf: line)
        }
        return result
    }

    static func join(_ input: String) throws -> String {
        var result = ""
        result.reserveCapacity(input.utf8.count)
        var paragraphBreak = false
        try lines(in: input, trim: true) { line in
            guard let first = line.first else {
                paragraphBreak = true
                return
            }
            if let previous = result.last {
                if paragraphBreak { result.append("\n\n") }
                else if isListItem(line, first: first) { result.append("\n") }
                else if needsSeparator(previous, first) { result.append(" ") }
            }
            result.append(contentsOf: line)
            paragraphBreak = false
        }
        return result
    }

    private static func lines(in input: String, trim: Bool, visit: (Substring) -> Void) throws {
        // Force a contiguous representation once, including for NSString-backed input.
        var text = input
        text.makeContiguousUTF8()
        let bytes = Array(text.utf8)
        var start = 0, end = 0, cursor = 0
        var nextCheck = 0
        func emit() {
            let lower = text.utf8.index(text.startIndex, offsetBy: start)
            let upper = text.utf8.index(lower, offsetBy: end - start)
            visit(text[lower..<upper])
        }
        while cursor < bytes.count {
            if cursor >= nextCheck {
                try Task.checkCancellation()
                nextCheck = cursor + 16_384
            }
            if let width = lineBreak(bytes, at: cursor) {
                emit()
                cursor += width
                start = cursor
                end = cursor
            } else if trim, let width = space(bytes, at: cursor, trimZeroWidthSpace: true) {
                cursor += width
                if start == end { start = cursor; end = cursor }
            } else {
                cursor += 1
                end = cursor
            }
        }
        emit()
    }

    // Unicode newline characters recognized by Swift's Character.isNewline.
    private static func lineBreak(_ bytes: [UInt8], at i: Int) -> Int? {
        switch bytes[i] {
        case 10...12: return 1
        case 13: return i + 1 < bytes.count && bytes[i + 1] == 10 ? 2 : 1
        case 0xc2 where bytes[i + 1] == 0x85: return 2      // NEL
        case 0xe2 where bytes[i + 1] == 0x80 && (bytes[i + 2] == 0xa8 || bytes[i + 2] == 0xa9): return 3
        default: return nil
        }
    }

    // The buffer always comes from String. A leading byte guarantees that the
    // corresponding continuation bytes exist. None of them can match a lead byte.
    private static func space(_ bytes: [UInt8], at i: Int, trimZeroWidthSpace: Bool = false) -> Int? {
        switch bytes[i] {
        case 9, 32: return 1
        case 0xc2 where bytes[i + 1] == 0xa0: return 2    // U+00A0
        case 0xe1 where bytes[i + 1] == 0x9a && bytes[i + 2] == 0x80: return 3
        case 0xe2:
            let middle = bytes[i + 1], end = bytes[i + 2]
            if middle == 0x80 && (end <= 0x8a || (trimZeroWidthSpace && end == 0x8b) || end == 0xaf) { return 3 }
            if middle == 0x81 && end == 0x9f { return 3 }
            return nil
        case 0xe3 where bytes[i + 1] == 0x80 && bytes[i + 2] == 0x80: return 3
        default: return nil
        }
    }

    private static func isListItem(_ line: Substring, first: Character) -> Bool {
        switch first {
        case "-", "*", "•", "☐", "‣": return line.dropFirst().first == " "
        default: break
        }
        guard first.isNumber else { return false }
        let rest = line.drop(while: \.isNumber)
        return rest.hasPrefix(". ") || rest.hasPrefix(") ") || rest.hasPrefix("、")
    }

    private static func needsSeparator(_ last: Character, _ first: Character) -> Bool {
        if last.isASCII && first.isASCII {
            if last == "-" || last == "/" { return false }
            switch first {
            case ".", ",", "!", "?", ";", ":": return false
            default: return true
            }
        }
        if "-/—（「《【".contains(last) || ".,!?;:，。！？；：、）」》】".contains(first) { return false }
        func isCJK(_ character: Character) -> Bool {
            guard let code = character.unicodeScalars.first?.value else { return false }
            switch code {
            case 0x2E80...0x9FFF, 0xAC00...0xD7AF, 0xF900...0xFAFF, 0xFF00...0xFFEF, 0x20000...0x323AF: return true
            default: return false
            }
        }
        return !isCJK(last) && !isCJK(first)
    }
}
