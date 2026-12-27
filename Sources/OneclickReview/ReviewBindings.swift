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

    // Leave room for the longest compact marker, three UTF-8 bytes.
    static let scaleNumberLimit = 32
    static let scaleTokenLimit = scaleNumberLimit + 3

    // A scale may be attached or separated by one ordinary, nonbreaking
    // or narrow nonbreaking space. Only inspect a short window around the edit.
    static func scaleScalar(_ c: Unicode.Scalar) -> Bool {
        c == "%" || c == "％" || c == "‰"
    }

    static func scaleMark(_ c: Character?) -> Bool {
        c == "%" || c == "％" || c == "‰"
    }

    // With many "5%" → "5 %" changes the alignment can exhaust its
    // budget or find no common token. Keep only the actual gaps after
    // proving every other scalar (including signs) stayed identical.
    static func scaleGaps(_ a: Substring, _ b: Substring) throws -> [DraftReview.Change]? {
        let left = a.unicodeScalars, right = b.unicodeScalars
        var i = left.startIndex, j = right.startIndex
        // ReviewRegion leaves a long word or URL intact. Skip shared
        // blocks, then back up to the start of a split Unicode scalar.
        if min(a.utf8.count, b.utf8.count) >= 512 {
            var before = a, after = b
            let shared = before.withUTF8 { x in after.withUTF8 { y in
                var n = 0
                while n + 512 <= min(x.count, y.count), x[n..<(n + 512)].elementsEqual(y[n..<(n + 512)]) { n += 512 }
                while n > 0, n < x.count, x[n] & 0xc0 == 0x80 { n -= 1 }
                return n
            } }
            i = a.utf8.index(i, offsetBy: shared)
            j = b.utf8.index(j, offsetBy: shared)
        }
        var gaps = [DraftReview.Change]()
        func gap(_ c: Unicode.Scalar) -> Bool { c == " " || c == "\u{a0}" || c == "\u{202f}" }
        func marker(_ text: String, _ at: String.Index) -> Bool {
            let scalars = text.unicodeScalars, end = scalars.index(after: at)
            // A digit or a space before a standalone marker and a
            // whitespace scalar after it are both character boundaries.
            if end == scalars.endIndex || scalars[end].properties.isWhitespace { return true }
            guard let p = String.Index(at, within: text), scaleMark(text[p]) else { return false }
            let tail = text[end...]
            return unitBoundary(tail) && scaleBoundary(tail.first) && !scaleMark(tail.first)
        }
        while i < left.endIndex && j < right.endIndex {
            if left[i] != right[j] {
                let old = i, new = j
                guard a.base.unicodeScalars[..<i].last.map(isDigit) == true,
                      b.base.unicodeScalars[..<j].last.map(isDigit) == true else { return nil }
                if gap(left[i]) { left.formIndex(after: &i) }
                if gap(right[j]) { right.formIndex(after: &j) }
                guard i < left.endIndex, j < right.endIndex, left[i] == right[j],
                      scaleScalar(left[i]),
                      marker(a.base, i), marker(b.base, j) else { return nil }
                if gaps.count.isMultiple(of: 1_024) { try Task.checkCancellation() }
                gaps.append((old..<i, new..<j, []))
            }
            left.formIndex(after: &i)
            right.formIndex(after: &j)
        }
        guard i == left.endIndex, j == right.endIndex, !gaps.isEmpty else { return nil }
        // Spaces inside a link can change its target. Check only the
        // token leading up to each gap. A different link, date or time
        // on the same row does not make the percentage part of a URL.
        if a.base.utf8.contains(58), a.base.utf8.contains(47) {
            var start = a.base.startIndex
            for (index, change) in gaps.enumerated() {
                if index.isMultiple(of: 1_024) { try Task.checkCancellation() }
                let head = a.base[start..<change.0.lowerBound]
                let tail = head.unicodeScalars.suffix(128)
                let boundary = tail.lastIndex(where: { $0.properties.isWhitespace }) ?? tail.startIndex
                if boundary == tail.startIndex, boundary > head.startIndex { return nil }
                let word = head.utf8[boundary...]
                if word.contains(58), word.contains(47) { return nil }
                start = change.0.upperBound
            }
        }
        return gaps
    }

    private static func scaleBoundary(_ c: Character?) -> Bool {
        guard let c else { return true }
        if c.unicodeScalars.first?.properties.isIdeographic == true { return true }
        return !c.isLetter && !c.isNumber && c != "_" &&
            c.unicodeScalars.first?.properties.generalCategory != .currencySymbol
    }

    // Removing a percent sign can leave the same number before a
    // description or the next price. Exclude operators and new units.
    private static func bareBoundary(_ rest: Substring) -> Bool {
        guard unitBoundary(rest) else { return false }
        let tail = dropLeadingSpace(rest)
        if let c = tail.first, "+-−".contains(c), rest.startIndex < tail.startIndex {
            // The next field can be a signed amount. An operator
            // separated from its operand does not qualify.
            let amount = tail.dropFirst(), unit = unitName(amount)
            return amount.unicodeScalars.first.map(isDigit) == true ||
                amount.unicodeScalars.first?.properties.generalCategory == .currencySymbol ||
                isCurrencyUnit(unit) || dollarPrefix(unit) && amount[unit.endIndex...].first == "$"
        }
        if let c = tail.first, scaleMark(c) || "+-−*/／=÷".contains(c) { return false }
        let name = unitName(tail), next = tail[name.endIndex...]
        if isCurrencyUnit(name), dropLeadingSpace(next).first?.isNumber == true { return true }
        if isReadingUnit(name) || billingUnit(name) || zoneName(name) != nil ||
            name.last == "s" && billingUnit(withoutLast(name)) { return false }
        switch name.lowercased() {
        case "mod", "am", "pm", "点", "點", "º", "gram", "grams": return false
        default: break
        }
        if dollarPrefix(name), next.first == "$" { return dropLeadingSpace(next.dropFirst()).first?.isNumber == true }
        return true
    }

    // numberEnd also accepts dates and clocks. Adjacent columns
    // need plain decimal values, including a signed exponent.
    static func scaleNumber(_ number: Substring) -> Bool {
        guard number.utf8.count <= scaleNumberLimit, let first = number.first,
              number.unicodeScalars.last.map(isDigit) == true else { return false }
        let unsigned = "+-−".contains(first) ? number.dropFirst() : number
        return unsigned.indices.allSatisfy { at in
            let c = unsigned[at]
            if c == "-" { return unsigned[..<at].last == "e" || unsigned[..<at].last == "E" }
            return c.unicodeScalars.count == 1 && !":：/年月".contains(c)
        }
    }

    static func percentage(_ edit: Substring, bareNumber: Substring? = nil) -> Substring? {
        let text = edit.base
        var start = edit.startIndex
        let prefix = dropTrailingSpace(text[..<start])
        if prefix.unicodeScalars.last.map(isDigit) == true {
            let nearby = prefix.suffix(scaleNumberLimit + 1)
            let separator = nearby.lastIndex { $0.isWhitespace && $0 != "\u{a0}" && $0 != "\u{202f}" }
            start = separator.map { prefix.index(after: $0) } ?? nearby.startIndex
        }
        for i in text[start..<edit.endIndex].indices {
            let c = text[i]
            guard isDigit(text.unicodeScalars[i]) || "+-−".contains(c) else { continue }
            let head = text[..<i]
            if let last = head.last {
                if !scaleBoundary(last) || ".-+/\\@−".contains(last) { continue }
                if ":：".contains(last) && withoutLast(head).last?.isNumber == true { continue }
            }
            guard let end = numberEnd(text[i...]) else { continue }
            if let bareNumber {
                // The edit can start just after a shared space.
                guard end >= prefix.endIndex, end <= edit.endIndex,
                      text[i..<end].utf8.elementsEqual(bareNumber.utf8), bareBoundary(text[end...]) else { continue }
                return text[i..<end]
            }
            let stop: String.Index
            if scaleMark(text[..<end].last) { stop = end }
            else {
                let rest = text[end...]
                guard space(rest.first), scaleMark(rest.dropFirst().first) else { continue }
                stop = rest.dropFirst(2).startIndex
            }
            guard stop > edit.startIndex, unitBoundary(text[stop...]), scaleBoundary(text[stop...].first),
                  !scaleMark(text[stop...].first) else { continue }
            let value = text[i..<stop]
            guard scaleNumber(dropTrailingSpace(withoutLast(value))) else { continue }
            return value
        }
        return nil
    }

    // Parse only the three supported labels. A serial can stand alone or
    // have a short, uppercase suffix. Verify both ends before widening an edit.
    private static func code(at dash: String.Index, in text: String) -> Substring? {
        let bytes = text.utf8, head = bytes[..<dash]
        let item = head.suffix(3), order = head.suffix(2)
        let label: String.Index
        if item.elementsEqual("SKU".utf8) { label = item.startIndex }
        else if order.elementsEqual("PO".utf8) || order.elementsEqual("SO".utf8) { label = order.startIndex }
        else { return nil }

        let serial = bytes[bytes.index(after: dash)...].prefix(9).prefix { (48...57).contains($0) }
        guard (2...8).contains(serial.count) else { return nil }
        var end = serial.endIndex
        if end < bytes.endIndex && bytes[end] == 45 {
            let suffix = bytes[bytes.index(after: end)...].prefix(3).prefix { (65...90).contains($0) }
            guard (1...2).contains(suffix.count), !suffix.elementsEqual("AM".utf8),
                  !suffix.elementsEqual("PM".utf8) else { return nil }
            end = suffix.endIndex
        }
        guard let start = String.Index(label, within: text), let stop = String.Index(end, within: text) else { return nil }
        let left = text[..<start].last, tail = text[stop...]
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
        return text[start..<stop]
    }

    // A shared hyphen can leave a new suffix on an old item or order
    // number. Join these early, even in a list too large for label refinement.
    static func codeEnd(_ change: Substring, after prior: Substring) -> String.Index? {
        let bytes = change.base.utf8
        guard prior.endIndex < change.startIndex, bytes[prior.endIndex] == 45,
              bytes.index(after: prior.endIndex) == change.startIndex,
              let dash = bytes[..<prior.endIndex].suffix(9).lastIndex(of: 45),
              bytes.index(after: dash) >= prior.startIndex,
              let id = code(at: dash, in: change.base), id.endIndex > change.startIndex,
              id.endIndex <= change.endIndex else { return nil }
        return id.endIndex
    }

    // A prefix or suffix change may leave no digit in the edit itself.
    // The first hyphen is at most 12 bytes behind the end of the code.
    static func orderCode(_ edit: Substring, addingSuffix: Bool) -> Substring? {
        let bytes = edit.base.utf8
        let head = bytes[..<edit.startIndex].suffix(12), tail = bytes[edit.endIndex...].prefix(1)
        for dash in bytes[head.startIndex..<tail.endIndex].indices where bytes[dash] == 45 {
            guard let id = code(at: dash, in: edit.base), id.startIndex < edit.endIndex,
                  edit.base[..<id.startIndex].last != "@", edit.base[id.endIndex...].first != "@",
                  id.endIndex > edit.startIndex || addingSuffix && id.endIndex == edit.startIndex else { continue }
            return id
        }
        return nil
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
