#if ONECLICK_PORTABLE
import WASILibc
#else
import Foundation
#if canImport(Glibc)
import Glibc
#endif
#endif

/// Local cues for edits worth double-checking. The scanner never opens a
/// link. Matching whole tokens prevents a new host from being combined with
/// an old path, or the whole part of one price with another price's cents.
public struct ReviewDetails: OptionSet, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    /// A changed slice contains decimal digits or a recognized written Chinese clock time,
    /// or belongs to a verified cycle that moves a numbered task between fixed labels.
    public static let number = Self(rawValue: 1)
    /// A changed slice contains an HTTP or HTTPS scheme.
    public static let link = Self(rawValue: 2)

    static func inChange(_ value: Substring) -> Self {
        func scan(_ bytes: UnsafeBufferPointer<UInt8>) -> Self {
            var result = Self()
            if hasNumber(bytes, in: value) { result.insert(.number) }
            if containsScheme(bytes) { result.insert(.link) }
            return result
        }
        return value.utf8.withContiguousStorageIfAvailable(scan) ?? Array(value.utf8).withUnsafeBufferPointer(scan)
    }

    private static func hasNumber(_ bytes: UnsafeBufferPointer<UInt8>, in text: Substring) -> Bool {
        let raw = UnsafeRawBufferPointer(bytes)
        let ones: UInt64 = 0x0101_0101_0101_0101
        let high = 128 * ones
        var firstMixedBlock = bytes.count, mixedEnd = 0
        var i = 0
        while i + 8 <= bytes.count {
            let word = raw.loadUnaligned(fromByteOffset: i, as: UInt64.self)
            // Clear each high bit so addition cannot carry into its neighbor.
            // The two sums set that bit at 48 and 58 respectively. Discard
            // non-ASCII bytes, including continuations like B0 in the ° sign.
            let low = word & ~high
            let atLeastZero = low &+ (128 - 48) * ones
            let pastNine = low &+ (128 - 58) * ones
            if atLeastZero & ~pastNine & ~word & high != 0 { return true }
            if word & high != 0 {
                firstMixedBlock = min(firstMixedBlock, i)
                mixedEnd = i + 8
            }
            i += 8
        }
        for byte in bytes[i...] {
            if (48...57).contains(byte) { return true }
            if byte >= 128 {
                firstMixedBlock = min(firstMixedBlock, i)
                mixedEnd = bytes.count
            }
        }
        guard mixedEnd > 0 else { return false }
        // The surrounding blocks were entirely ASCII and digit-free, so
        // both edges of this window fall on Unicode scalar boundaries.
        let start = text.utf8.index(text.startIndex, offsetBy: firstMixedBlock)
        let end = text.utf8.index(text.endIndex, offsetBy: mixedEnd - bytes.count)
        return text.unicodeScalars[start..<end].contains(where: isDigit) || isWrittenClock(text)
    }

    // A single URL token can span a whole draft. Check the UTF-8 lead
    // bytes for %, ‰ and ％ before decoding any non-ASCII candidates.
    static func containsScaleMark(_ text: Substring) -> Bool {
        text.utf8.withContiguousStorageIfAvailable { bytes in
            guard let base = bytes.baseAddress else { return false }
            func contains(_ byte: Int32) -> Bool { memchr(base, byte, bytes.count) != nil }
            return contains(37) || (contains(0xe2) || contains(0xef)) &&
                text.unicodeScalars.contains(where: scaleScalar)
        } ?? text.unicodeScalars.contains(where: scaleScalar)
    }

    // Match linkEnd's ASCII spelling, including mixed case. Unicode
    // case folding would also accept U+017F in place of ASCII s.
    private static func containsScheme(_ bytes: UnsafeBufferPointer<UInt8>) -> Bool {
        guard bytes.count >= 7, let base = bytes.baseAddress else { return false }
        var start = 4
        let end = bytes.count - 2
        while start < end, let colon = memchr(base + start, 58, end - start) {
            let i = UnsafeRawPointer(base).distance(to: UnsafeRawPointer(colon))
            start = i + 1
            guard bytes[i + 1] == 47, bytes[i + 2] == 47 else { continue }
            let n = (bytes[i - 1] | 32) == 115 ? i - 1 : i
            if n >= 4, bytes[n - 4] | 32 == 104, bytes[n - 3] | 32 == 116,
               bytes[n - 2] | 32 == 116, bytes[n - 1] | 32 == 112 { return true }
        }
        return false
    }

    #if !ONECLICK_PORTABLE
    // The portable build snapshots these identifiers from its build host.
    static let currencyCodes = Set(Locale.Currency.isoCurrencies.map(\.identifier))
    #endif

    // Only spaces used inside a value. A tab or a line break can introduce a new field.
    static func space(_ c: Character?) -> Bool {
        c == " " || c == "\u{a0}" || c == "\u{202f}"
    }

    // Substring.dropLast() can traverse a whole draft prefix. Call
    // only when the last character is already known to exist.
    static func withoutLast(_ text: Substring) -> Substring {
        text[..<text.index(before: text.endIndex)]
    }

    static func dropTrailingSpace(_ text: Substring) -> Substring {
        space(text.last) ? withoutLast(text) : text
    }

    static func dropLeadingSpace(_ text: Substring) -> Substring {
        space(text.first) ? text.dropFirst() : text
    }

    // Same word boundary as the tokenizer. “SKU2026” is not a year.
    static func isWord(_ c: Character) -> Bool {
        (c.unicodeScalars.first?.value ?? 0) < 0x2000 && (c.isLetter || c.isNumber || c == "_")
    }

    static func isDigit(_ scalar: Unicode.Scalar) -> Bool {
        // Avoid a Unicode property lookup for ordinary prose. The first
        // non-ASCII decimal digits are Arabic-Indic digits at U+0660.
        switch scalar.value {
        case 48...57: return true
        case 0..<0x660, 0x3400...0x9fff: return false
        default: return scalar.properties.numericType == .decimal
        }
    }

    /// Recognize explicit HTTP(S) links in prose, including Unicode hosts.
    /// Keep adjacent ASCII punctuation with the address if ambiguous.
    static func linkEnd(_ tail: Substring) -> String.Index? {
        func matches(_ byte: UInt8, _ expected: UInt8) -> Bool {
            byte == expected || ((65...90).contains(byte) && byte + 32 == expected)
        }
        let prefix = tail.utf8.prefix(8)
        let schemeLength: Int
        if prefix.starts(with: "https://".utf8, by: matches) { schemeLength = 8 }
        else if prefix.starts(with: "http://".utf8, by: matches) { schemeLength = 7 }
        else { return nil }
        // ASCII whitespace, double quotes, angle brackets and backticks.
        func delimiter(_ byte: UInt8) -> Bool {
            switch byte {
            case 9...13, 32, 34, 60, 62, 96: return true
            default: return false
            }
        }
        func belongs(_ character: Character) -> Bool {
            if let byte = character.asciiValue { return !delimiter(byte) }
            if character.isLetter { return true }
            guard !character.isWhitespace else { return false }
            switch character {
            case "“", "”", "‘", "’", "「", "」", "《", "》", "（", "）", "，", "。", "；", "！", "？", "、": return false
            default: return true
            }
        }
        // A Unicode host can precede a long ASCII path. Resume the byte
        // scan after each run of whole non-ASCII characters.
        let bytes = tail.utf8
        func startsASCII(at i: String.Index) -> Bool {
            guard bytes[i] < 128 else { return false }
            let next = bytes.index(after: i)
            return next == bytes.endIndex || bytes[next] < 128
        }
        var cursor = tail.startIndex
        scan: while true {
            guard let at = bytes[cursor...].firstIndex(where: { $0 >= 128 || delimiter($0) }) else {
                return bytes.count > schemeLength ? tail.endIndex : nil
            }
            if startsASCII(at: at) {
                return bytes[..<at].count > schemeLength ? at : nil
            }
            // A combining mark can change the previous character, even a
            // delimiter. Recheck the last ASCII byte in this run if any.
            if at > cursor { cursor = bytes.index(before: at) }
            repeat {
                guard belongs(tail[cursor]) else { break scan }
                tail.formIndex(after: &cursor)
            } while cursor < tail.endIndex && !startsASCII(at: cursor)
        }
        let link = tail[..<cursor]
        guard link.utf8.count > schemeLength else { return nil }

        var end = link.endIndex
        guard end < tail.endIndex else { return end }
        if tail[end] == "。", !link.utf8.dropFirst(schemeLength).contains(47) {
            // Allow ideographic full stops in a Unicode domain. Require
            // letter labels followed by an explicit path. Do not cross a
            // sentence after a regular dotted host or an existing path.
            let host = link.dropFirst(schemeLength)
            guard host.contains(where: { !$0.isASCII }), host.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" })
            else { return end }
            var dot = end
            while tail[dot] == "。" {
                let rest = tail[tail.index(after: dot)...]
                let label = rest.prefix(63).prefix { $0.isLetter && !$0.isNumber }
                guard label.count >= 2, label.endIndex < tail.endIndex else { return end }
                dot = label.endIndex
            }
            guard tail[dot] == "/" else { return end }
            end = tail[dot...].prefix(while: belongs).endIndex
        }
        // In a path, a short full-width parenthesis followed by another
        // path component can be part of a filename. Leave prose alone.
        guard end < tail.endIndex, tail[end] == "（",
              tail.utf8[..<end].dropFirst(schemeLength).contains(47) else { return end }
        while end < tail.endIndex, tail[end] == "（" {
            let part = tail[tail.index(after: end)...].prefix(64).prefix {
                $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" || $0 == "."
            }
            guard !part.isEmpty, part.endIndex < tail.endIndex, tail[part.endIndex] == "）" else { break }
            let slash = tail.index(after: part.endIndex)
            guard slash < tail.endIndex, tail[slash] == "/" else { break }
            let next = tail.index(after: slash)
            guard next < tail.endIndex, belongs(tail[next]), tail[next] != "/" else { break }
            end = tail[next...].prefix(while: belongs).endIndex
        }
        return end
    }

    /// A changed description can share a single edit with a new link,
    /// even when the two descriptions differ in length. Split only at
    /// whitespace around a complete standalone HTTP(S) token.
    static func linkInPhrase(_ text: Substring) -> Substring? {
        func space(_ byte: UInt8) -> Bool { byte == 32 || (9...13).contains(byte) }
        let bytes = text.utf8
        // Non-ASCII White_Space scalars start with C2 or E1...E3.
        // Verify the full Character at both ends of each candidate.
        guard bytes.contains(where: { space($0) || $0 == 0xc2 || (0xe1...0xe3).contains($0) }) else { return nil }
        var link: Substring?
        var cursor = text.startIndex
        while let h = bytes[cursor...].firstIndex(where: { $0 | 32 == 104 }) {
            cursor = bytes.index(after: h)
            guard cursor < text.endIndex, bytes[cursor] | 32 == 116 else { continue }
            if h != text.startIndex {
                let prior = bytes[bytes.index(before: h)]
                // Even an ASCII space may follow a Unicode prepend character.
                guard space(prior) || prior >= 128, String.Index(h, within: text.base) != nil,
                      text[..<h].last?.isWhitespace == true else { continue }
            }
            guard let end = linkEnd(text[h...]) else { continue }
            cursor = end
            guard end == text.endIndex || text[end].isWhitespace else { continue }
            guard link == nil, h != text.startIndex || end < text.endIndex else { return nil }
            link = text[h..<end]
        }
        return link
    }

    // Parse short ASCII fields by character, keeping combining marks
    // and keycap emoji out of the clock syntax.
    struct Clock {
        var rest: Substring

        mutating func take(_ c: Character) -> Bool {
            guard rest.first == c else { return false }
            rest.removeFirst()
            return true
        }

        private mutating func digit() -> Int? {
            guard let c = rest.first?.asciiValue, (48...57).contains(c) else { return nil }
            rest.removeFirst()
            return Int(c - 48)
        }

        private mutating func number(below limit: Int, short: Bool = false) -> Bool {
            guard let tens = digit() else { return false }
            guard let ones = digit() else { return short && tens < limit }
            return tens * 10 + ones < limit
        }

        mutating func time(short: Bool) -> Bool {
            guard number(below: 24, short: short), take(":"), number(below: 60) else { return false }
            guard take(":") else { return true }
            guard number(below: 60) else { return false }
            if rest.first == ".", rest.dropFirst().first?.isNumber == true {
                rest.removeFirst()
                guard digit() != nil else { return false }
                while digit() != nil {}
            }
            return true
        }

        mutating func offset(short: Bool) -> Bool {
            guard take("+") || take("-") || take("−"), number(below: 15, short: short) else { return false }
            if take(":") || rest.first?.isNumber == true { return number(below: 60) }
            return short
        }
    }

    /// Signed values, percentages, common dates, times and decimal numbers.
    /// A separator only joins a value when it has digits on both sides.
    static func numberEnd(_ tail: Substring) -> String.Index? {
        guard !tail.isEmpty else { return nil }
        func digit(at index: String.Index) -> Bool { isDigit(tail.unicodeScalars[index]) }
        var index = tail.startIndex
        let first = tail[index]
        let signed = first == "-" || first == "+" || first == "−"
        if signed { tail.formIndex(after: &index) }
        guard index < tail.endIndex && digit(at: index) else { return nil }
        while index < tail.endIndex {
            if digit(at: index) {
                tail.formIndex(after: &index)
                continue
            }
            // Match only standalone punctuation, never part of a larger grapheme.
            guard tail[index].unicodeScalars.count == 1 else { break }
            let character = tail.unicodeScalars[index]
            switch character {
            case "%", "％", "‰": return tail.index(after: index)
            // U+F98E is canonically equivalent to 年.
            case ".", ",", ":", "/", "-", "٫", "٬", "：", "．", "\u{202f}", "\u{a0}", "年", "\u{f98e}", "月":
                let next = tail.index(after: index)
                if next < tail.endIndex && digit(at: next) {
                    // A comma after cents or before a one-digit list item
                    // separates values. Keep decimal commas and 1,234.56.
                    if character == "," {
                        let afterCents = tail[..<index].suffix(3).first == "."
                        if afterCents || tail[next...].dropFirst().first == "," { return index }
                    }
                    index = next
                    continue
                }
            case "'", "’", "，":
                // Swiss grouping marks and full-width thousands separators.
                // Leave ordinary punctuation and lists of short values alone.
                if character == "，" {
                    let last = tail[tail.index(before: index)].unicodeScalars.first
                    guard let last, (0xff10...0xff19).contains(last.value) else { return index }
                }
                var next = tail.index(after: index)
                for _ in 0..<3 {
                    guard next < tail.endIndex, digit(at: next) else { return index }
                    tail.formIndex(after: &next)
                }
                if next < tail.endIndex && digit(at: next) { return index }
                if character == "，" {
                    guard next < tail.endIndex, tail[next] == "．" || tail[next] == "." else { return index }
                }
                index = next
                continue
            case "T", "t":
                // An unchanged time can separate two changes within one
                // timestamp, e.g. a new date and a different UTC offset.
                let date = tail[..<index].utf8
                guard date.count == 10, date.enumerated().allSatisfy({ i, byte in
                    i == 4 || i == 7 ? byte == 45 : (48...57).contains(byte)
                }) else { return index }
                var clock = Clock(rest: tail[tail.index(after: index)...])
                guard clock.time(short: false) else { return index }
                let end = clock.rest.startIndex
                if clock.take("Z") || clock.take("z") || clock.offset(short: false) {
                    return clock.rest.startIndex
                }
                return end
            case "E", "e":
                var next = tail.index(after: index)
                if next < tail.endIndex && (tail[next] == "-" || tail[next] == "+" || tail[next] == "−") {
                    tail.formIndex(after: &next)
                }
                if next < tail.endIndex && digit(at: next) {
                    index = next
                    continue
                }
            default: break
            }
            break
        }
        return index
    }
}
