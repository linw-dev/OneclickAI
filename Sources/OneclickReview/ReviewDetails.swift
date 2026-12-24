import Foundation

/// Local cues for edits worth double-checking. The scanner never opens a
/// link. Matching whole tokens prevents a new host from being combined with
/// an old path, or the whole part of one price with another price's cents.
public struct ReviewDetails: OptionSet, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    /// A changed slice contains decimal digits.
    public static let number = Self(rawValue: 1)
    /// A changed slice contains an HTTP or HTTPS scheme.
    public static let link = Self(rawValue: 2)

    static func inChange(_ value: Substring) -> Self {
        var result = Self()
        if value.unicodeScalars.contains(where: isDigit) {
            result.insert(.number)
        }
        if value.utf8.contains(58), value.utf8.contains(47),
           value.range(of: "https://", options: .caseInsensitive) != nil ||
           value.range(of: "http://", options: .caseInsensitive) != nil {
            result.insert(.link)
        }
        return result
    }

    static let currencyCodes = Set(Locale.Currency.isoCurrencies.map(\.identifier))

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
        func belongs(_ character: Character) -> Bool {
            // ASCII whitespace, double quotes, angle brackets and backticks.
            if let byte = character.asciiValue {
                switch byte {
                case 9...13, 32, 34, 60, 62, 96: return false
                default: return true
                }
            }
            guard !character.isWhitespace else { return false }
            switch character {
            case "“", "”", "‘", "’", "「", "」", "《", "》", "（", "）", "，", "。", "；", "！", "？", "、": return false
            default: return true
            }
        }
        let link = tail.prefix(while: belongs)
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
