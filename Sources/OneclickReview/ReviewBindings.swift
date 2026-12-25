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

    static func currencyName(_ name: Substring) -> Bool {
        switch name {
        case "人民币", "人民幣", "新台币", "新台幣", "新臺幣": return true
        default: return false
        }
    }

    static func dollarPrefix(_ code: Substring) -> Bool {
        ["US", "CA", "AU", "NZ", "HK", "SG", "TW", "NT", "MX", "A", "C", "R", "S"].contains(code)
    }

    static func isCurrencyUnit(_ name: Substring) -> Bool {
        ["元", "圆", "圓", "円"].contains(name) || currency(name) || currencyName(name)
            || (name.utf8.count == 3 && currencyCodes.contains(String(name)))
    }

    static func endsInCurrency(_ value: Substring) -> Bool {
        currency(value.suffix(2)) || currencyName(value.suffix(3))
    }

    // A slash alone can separate unrelated fields. Require a recognized
    // denominator and either a currency or a matching physical unit.
    static func unitName(_ text: Substring) -> Substring {
        // Stop at the first separator. Taking a fixed Character
        // prefix can scan a large combining sequence in the next word.
        guard let first = text.first else { return text }
        let plain = isWord(first)
        var end = text.startIndex
        for _ in 0..<13 {
            guard end < text.endIndex else { break }
            let c = text[end]
            guard plain ? isWord(c) : (c.isLetter && !isWord(c)) else { break }
            text.formIndex(after: &end)
        }
        let word = text[..<end]
        if plain { return word }
        if word.last == "起", billingUnit(withoutLast(word)) { return withoutLast(word) }
        return word
    }

    // A short label can also be the start of a path, email address
    // or file name. Leave the whole name out of the unit decision.
    static func unitBoundary(_ rest: Substring) -> Bool {
        guard let c = rest.first else { return true }
        if c == "/" || c == "／" {
            return rest.dropFirst().first?.unicodeScalars.first?.properties.generalCategory == .currencySymbol
        }
        if isWord(c) || c == "@" || c == "\\" { return false }
        // A tilde can begin a suffix (kg~notes) or a range (kg~30kg).
        if c == "~", let next = rest.dropFirst().first, isWord(next), !next.isNumber { return false }
        if ".-+#?".contains(c), let next = rest.dropFirst().first {
            return !isWord(next) && !next.isLetter && !next.isNumber
        }
        return true
    }

    private static func timeUnit(_ name: Substring) -> Bool {
        switch name {
        case "s", "sec", "second", "min", "minute", "h", "hr", "hour", "day",
             "秒", "分钟", "分鐘", "分", "时", "時", "小时", "小時", "天", "日": return true
        default: return false
        }
    }

    // Only countable events with an explicit time denominator.
    // Words following a bare slash may instead name a table column.
    private static func eventUnit(_ name: Substring) -> Bool {
        switch name {
        case "request", "requests", "call", "calls", "scan", "scans", "event", "events",
             "packet", "packets", "frame", "frames", "sample", "samples", "transaction", "transactions",
             "message", "messages", "record", "records", "query", "queries", "token", "tokens",
             "page", "pages", "word", "words", "operation", "operations", "req", "ops",
             "次", "件", "条", "條", "单", "單", "张", "張", "页", "頁", "字", "个", "個", "帧", "幀", "转", "轉":
            return true
        default: return false
        }
    }

    private static func billingUnit(_ name: Substring) -> Bool {
        switch name {
        case "night", "week", "month", "year", "session", "item", "unit", "seat", "user", "person", "guest",
             "room", "trip", "visit", "order", "page", "request", "ride", "ticket", "class",
             "parcel", "package", "shipment", "pack", "box", "course", "lesson", "entry", "vehicle", "delivery", "transaction",
             "table", "desk", "group", "participant", "account", "license", "word", "character", "token", "message",
             "km", "mi", "g", "kg", "lb", "oz", "ton", "tonne", "GB", "MB", "L", "kWh",
             "夜", "晚", "周", "週", "月", "年", "次", "件", "份", "人", "位", "个", "個",
             "场", "場", "单", "單", "趟", "台", "间", "間", "节", "節", "工时", "工時",
             "桌", "组", "組", "席", "套", "辆", "輛", "箱", "户", "戶", "账号", "帳號", "账户", "帳戶", "字",
             "公里", "千米", "公斤", "千克", "克", "斤", "磅", "吨", "噸", "升", "度", "页", "頁", "人次", "课时", "課時": return true
        default: return timeUnit(name)
        }
    }

    private static func hasCurrencyPrefix(_ price: Substring) -> Bool {
        let head = price.base[..<price.endIndex].suffix(40)
        guard let i = head.lastIndex(where: { $0.isLetter || $0.unicodeScalars.first?.properties.generalCategory == .currencySymbol }) else { return false }
        if head[i].unicodeScalars.first?.properties.generalCategory != .currencySymbol && !endsInCurrency(head[...i]) {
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
        guard gap.utf8.count <= 20 else { return false }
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
        func symbol() -> Substring { tail.prefix(4).prefix(while: isWord) }
        if first == "C" || first == "F" {
            guard scale == "°", symbol().count == 1, prior.last?.isNumber == true else { return false }
            let rest = tail.dropFirst()
            if rest.first == "/" || rest.first == "／" {
                let unit = unitName(dropLeadingSpace(rest.dropFirst()))
                return timeUnit(unit) && unitBoundary(tail[unit.endIndex...])
            }
            return unitBoundary(rest)
        }
        let slash = gap.last == "/" || gap.last == "／"
        if slash || gap.hasSuffix("per") {
            let offset = slash ? 1 : 3
            let boundary = gap.index(gap.endIndex, offsetBy: -offset)
            let head = dropTrailingSpace(value.base[..<boundary]).suffix(16)
            guard let end = head.lastIndex(where: { !$0.isLetter && $0 != "²" && $0 != "³" }) else { return false }
            let numerator = head[head.index(after: end)...]
            var digits = head[...end]
            while let c = digits.last, c == "\t" || space(c) { digits = withoutLast(digits) }
            let degrees = ((numerator == "C" || numerator == "F") && digits.last == "°")
                || (numerator.isEmpty && (digits.last == "°" || digits.last == "℃" || digits.last == "℉"))
            let symbol = numerator.isEmpty && digits.last?.unicodeScalars.first?.properties.generalCategory == .currencySymbol
            if degrees || symbol {
                digits = withoutLast(digits)
                while let c = digits.last, c == "\t" || space(c) { digits = withoutLast(digits) }
            }
            guard digits.endIndex > prior.startIndex, digits.endIndex <= prior.endIndex,
                  digits.last?.isNumber == true else { return false }
            if head[digits.endIndex...].contains("\t"), !quantity(prior[..<digits.endIndex]) { return false }
            let unit = unitName(tail)
            guard unitBoundary(tail[unit.endIndex...]) else { return false }
            if numerator.isEmpty && !degrees {
                return billingUnit(unit) && (symbol || hasCurrencyPrefix(prior[..<digits.endIndex]))
            }
            if isCurrencyUnit(numerator) { return billingUnit(unit) }
            if eventUnit(numerator) { return timeUnit(unit) }
            guard slash else { return false }
            let length = ["mm", "cm", "m", "km", "ft", "mi", "米", "千米", "公里"].contains(numerator)
            if unit == "s²" || unit == "h²" { return degrees || length }
            let mass = ["ng", "µg", "μg", "mg", "g", "kg", "lb", "t"].contains(numerator)
            if mass, ["mL", "dL", "L", "kg", "m³"].contains(unit) { return true }
            guard timeUnit(unit) else { return false }
            switch numerator {
            case "B", "kB", "KB", "MB", "GB", "TB", "KiB", "MiB", "GiB", "TiB", "bit", "kbit", "Mbit", "Gbit",
                 "µL", "μL", "mL", "ml", "cL", "dL", "L", "l", "m³", "cm³", "ft³", "升", "毫升",
                 "W", "kW", "MW", "Wh", "kWh", "MWh": return true
            default: return degrees || length || mass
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
            return dollarPrefix(label)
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
