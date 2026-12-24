import Foundation

/// Match the labels, signs and units that belong to a changed number.
extension ReviewDetails {
    private static func currency(_ name: Substring) -> Bool {
        switch name {
        case "美元", "美金", "欧元", "歐元", "英镑", "英鎊", "日元", "港元",
             "港币", "港幣", "澳元", "加元", "韩元", "韓元", "新元", "台币", "台幣", "臺幣": return true
        default: return false
        }
    }

    private static func currencyName(_ name: Substring) -> Bool {
        switch name {
        case "人民币", "人民幣", "新台币", "新台幣", "新臺幣": return true
        default: return false
        }
    }

    static func endsInCurrency(_ value: Substring) -> Bool {
        currency(value.suffix(2)) || currencyName(value.suffix(3))
    }

    // A billing period changes the meaning of the amount. Require
    // an explicit currency immediately before the number. In particular
    // a slash between independent fields need not introduce a unit.
    private static func billingUnit(_ tail: Substring, after price: Substring) -> Bool {
        guard price.last?.isNumber == true else { return false }
        switch tail.prefix(9).prefix(while: isWord) {
        case "s", "sec", "second", "min", "minute", "h", "hr", "hour", "day", "night",
             "week", "month", "year", "km", "mi", "kg", "GB", "MB": break
        default: return false
        }
        let head = price.base[..<price.endIndex].suffix(40)
        guard let i = head.lastIndex(where: { $0.isLetter || $0.unicodeScalars.first?.properties.generalCategory == .currencySymbol }) else { return false }
        if head[i].unicodeScalars.first?.properties.generalCategory != .currencySymbol {
            let code = head[...i].suffix(3)
            guard code.utf8.count == 3, currencyCodes.contains(String(code)) else { return false }
            if let prior = head.base[..<code.startIndex].last, isWord(prior) { return false }
        }
        let amount = dropLeadingSpace(head[head.index(after: i)...])
        return numberEnd(amount) == amount.endIndex
    }

    // A shared hyphen can leave a new suffix on an old item or order
    // number. Check both boundaries and stop before surrounding prose.
    static func codeEnd(_ change: Substring, after prior: Substring) -> String.Index? {
        let text = change.base, bytes = text.utf8, hyphen = UInt8(ascii: "-")
        guard prior.endIndex < change.startIndex, bytes[prior.endIndex] == hyphen,
              bytes.index(after: prior.endIndex) == change.startIndex else { return nil }
        // At most SKU, one hyphen and eight decimal digits.
        let head = bytes[..<prior.endIndex].suffix(12)
        guard let dash = head.lastIndex(of: hyphen) else { return nil }
        let serial = head[head.index(after: dash)...]
        guard serial.startIndex >= prior.startIndex, (2...8).contains(serial.count),
              serial.allSatisfy({ (48...57).contains($0) }) else { return nil }
        let item = head[..<dash].suffix(3), order = head[..<dash].suffix(2)
        let label: String.Index
        if item.elementsEqual("SKU".utf8) { label = item.startIndex }
        else if order.elementsEqual("PO".utf8) || order.elementsEqual("SO".utf8) { label = order.startIndex }
        else { return nil }
        guard let start = String.Index(label, within: text) else { return nil }
        let suffix = change.prefix(3).prefix { $0.isASCII && $0.isUppercase }
        guard (1...2).contains(suffix.utf8.count), suffix != "AM", suffix != "PM" else { return nil }
        let left = text[..<start].last, tail = text[suffix.endIndex...]
        // Keep currency symbols, operators and longer codes out. A
        // compact ID can sit right next to Han text or Markdown emphasis.
        func boundary(_ c: Character?) -> Bool {
            guard let c else { return true }
            if c == "*" { return left == "*" && tail.first == "*" }
            if c.isWhitespace || c == "|" || c == "`" { return true }
            if c.isPunctuation { return !"-_/%\\".contains(c) }
            return (0x3400...0x9fff).contains(c.unicodeScalars.first?.value ?? 0)
        }
        guard boundary(left), boundary(tail.first), left != "." else { return nil }
        if tail.first == ".", let next = tail.dropFirst().first, isWord(next) { return nil }
        return suffix.endIndex
    }

    // A shared °, scale or slash can leave half of a changed unit outside
    // the number decision. Match the notation in both drafts, never arbitrary words.
    static func bindsUnit(_ current: Substring, to previous: Substring) -> Bool {
        let value = dropLeadingSpace(current), prior = dropTrailingSpace(previous)
        guard prior.endIndex < value.startIndex else { return false }
        // Don't mistake a neighboring label, date or clock for a
        // quantity in a tab-separated row. Inspect only the last word.
        func quantity(_ part: Substring) -> Bool {
            let start = part.lastIndex(where: \.isWhitespace).map { part.index(after: $0) } ?? part.startIndex
            let word = part[start...]
            return numberEnd(word) == word.endIndex && !word.dropFirst().contains { ":：-/年月".contains($0) }
        }
        let gap = dropTrailingSpace(dropLeadingSpace(value.base[prior.endIndex..<value.startIndex]))
        guard gap.utf8.count <= 12 else { return false }
        let scale = gap.first == "\t" ? gap.drop(while: { $0 == "\t" || space($0) }) : gap
        if scale.startIndex != gap.startIndex && !quantity(prior) { return false }
        let tail = value.base[value.startIndex...]
        if ["万", "萬", "亿", "億"].contains(gap), prior.last?.isNumber == true {
            // 元 can remain unchanged when a draft replaces 万元 with 万美元.
            if tail.first == "元" {
                guard let c = tail.dropFirst().first else { return true }
                return c.isPunctuation || c.isWhitespace || c == "整"
            }
            return currency(tail.prefix(2)) || currencyName(tail.prefix(3))
        }
        guard let first = value.first else { return false }
        if gap == "per" || gap == "/", billingUnit(tail, after: prior) { return true }
        func symbol() -> Substring { tail.prefix(4).prefix(while: isWord) }
        if first == "C" || first == "F" {
            return scale == "°" && symbol().count == 1 && prior.last?.isNumber == true
        }
        if gap.last == "/" {
            let head = dropTrailingSpace(withoutLast(value.base[..<gap.endIndex])).suffix(8)
            guard let end = head.lastIndex(where: { !$0.isLetter }) else { return false }
            let numerator = head[head.index(after: end)...]
            var digits = head[...end]
            while let c = digits.last, c == "\t" || space(c) { digits = withoutLast(digits) }
            let degrees = ((numerator == "C" || numerator == "F") && digits.last == "°")
                || (numerator.isEmpty && (digits.last == "℃" || digits.last == "℉"))
            if degrees {
                digits = withoutLast(digits)
                while let c = digits.last, c == "\t" || space(c) { digits = withoutLast(digits) }
            }
            guard digits.endIndex > prior.startIndex, digits.endIndex <= prior.endIndex,
                  digits.last?.isNumber == true else { return false }
            if head[digits.endIndex...].contains("\t"), !quantity(prior[..<digits.endIndex]) { return false }
            let unit = symbol()
            let mass = ["ng", "µg", "μg", "mg", "g", "kg"].contains(numerator)
            switch unit {
            case "s", "min", "h", "s²", "h²":
                if ["B", "kB", "KB", "MB", "GB", "TB", "KiB", "MiB", "GiB", "TiB"].contains(numerator) {
                    return unit.last != "²"
                }
                return degrees || ["mm", "cm", "m", "km", "ft", "mi"].contains(numerator)
                    || (mass && unit.last != "²")
            case "mL", "dL", "L", "kg": return mass
            default: return false
            }
        }
        guard prior.last?.isNumber == true else { return false }
        if scale == "千" || scale == "千英" {
            // Keep the entire unit contiguous and exclude longer words such as 码头.
            guard gap.endIndex == value.startIndex, quantity(prior) else { return false }
            let start = scale == "千英" ? gap.index(before: gap.endIndex) : value.startIndex
            let unit = value.base[start...]
            let length: Int
            if let c = unit.first, "米码碼".contains(c) { length = 1 }
            else if ["英里", "英尺", "公尺", "海里"].contains(unit.prefix(2)) { length = 2 }
            else { return false }
            guard let after = unit.dropFirst(length).first else { return true }
            return after.isWhitespace || after.isPunctuation || after == "|" || after == "｜"
        }
        return false
    }

    // The same currency symbol or code can anchor two otherwise separate
    // edits to the sign and the digits. Join only existing decisions.
    static func joinsPrice(
        _ old: Substring, _ new: Substring, after left: Substring, _ right: Substring
    ) -> Bool {
        func endsInSign(_ slice: Substring) -> Bool {
            guard let sign = slice.last, sign == "+" || sign == "-" || sign == "−" else { return false }
            let index = slice.index(before: slice.endIndex)
            guard let prior = slice.base[..<index].last else { return true }
            // Exclude operators after an identifier, a number or a closing bracket.
            if prior.isNumber || prior == ")" || prior == "]" || prior == "_" { return false }
            return !prior.isLetter || (prior.unicodeScalars.first?.value ?? 0) >= 0x2000
        }
        // Unchanged text between decisions is identical in both drafts.
        var unit = old.base[left.endIndex..<old.startIndex]
        // A shared currency suffix can separate the label from the
        // amount in either “US$ 12” or “美元 12”.
        guard unit.utf8.count <= 7, let first = unit.first,
              first == "$" || first == "元" || first == "币" || first == "幣" || endsInSign(left) || endsInSign(right),
              let a = dropLeadingSpace(old).unicodeScalars.first,
              let b = dropLeadingSpace(new).unicodeScalars.first,
              isDigit(a), isDigit(b) else { return false }
        if first == "元" || first == "币" || first == "幣" {
            guard unit.dropFirst().allSatisfy({ $0.isWhitespace && !$0.isNewline }) else { return false }
            func currency(_ part: Substring) -> Bool {
                part.endIndex < part.base.endIndex && endsInCurrency(part.base[...part.endIndex])
            }
            return currency(left) && currency(right)
        }
        if unit.last == " " || unit.last == "\u{a0}" || unit.last == "\u{202f}" { unit.removeLast() }
        // A shared $ also separates changes to a regional label and an
        // amount, including insertion or removal of the label.
        func dollarLabel(_ part: Substring) -> Bool {
            if part.isEmpty { return true }
            let tail = part.suffix(3)
            let last = tail.lastIndex { !$0.isASCII || !$0.isUppercase }
            if let last {
                let c = tail[last]
                if c.isASCII && (c.isLetter || c.isNumber || c == "_") { return false }
                if (c == "+" || c == "-" || c == "−") && !endsInSign(tail[...last]) { return false }
            }
            let label = last.map { tail[tail.index(after: $0)...] } ?? tail
            return ["US", "CA", "AU", "NZ", "HK", "SG", "TW", "NT", "MX", "A", "C", "R", "S"].contains(label)
        }
        if first == "$", unit.dropFirst().allSatisfy({ $0.isWhitespace && !$0.isNewline }),
           dollarLabel(left), dollarLabel(right) { return true }
        guard endsInSign(left) || endsInSign(right) else { return false }
        if unit.unicodeScalars.count == 1, unit.unicodeScalars.first?.properties.generalCategory == .currencySymbol {
            return true
        }
        let dollars = unit.last == "$"
        if dollars { unit.removeLast() }
        guard (1...3).contains(unit.utf8.count), unit.utf8.allSatisfy({ (65...90).contains($0) }) else { return false }
        return dollars || (unit.utf8.count == 3 && currencyCodes.contains(String(unit)))
    }
}
