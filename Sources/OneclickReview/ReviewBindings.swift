import Foundation

extension ReviewDetails {
    // Only spaces used inside a value. A tab or a line break can introduce a new field.
    private static func space(_ c: Character?) -> Bool {
        c == " " || c == "\u{a0}" || c == "\u{202f}"
    }

    // Substring.dropLast() can traverse a whole draft prefix. All three
    // callers already know that the last character exists.
    private static func withoutLast(_ text: Substring) -> Substring {
        text[..<text.index(before: text.endIndex)]
    }

    private static func dropTrailingSpace(_ text: Substring) -> Substring {
        space(text.last) ? withoutLast(text) : text
    }

    static func dropLeadingSpace(_ text: Substring) -> Substring {
        space(text.first) ? text.dropFirst() : text
    }

    // Same word boundary as the tokenizer. “SKU2026” is not a year.
    static func isWord(_ c: Character) -> Bool {
        (c.unicodeScalars.first?.value ?? 0) < 0x2000 && (c.isLetter || c.isNumber || c == "_")
    }

    static func isChinesePeriod(_ text: Substring) -> Bool {
        switch text {
        case "上午", "中午", "下午", "早上", "晚上", "凌晨", "清晨", "早晨": return true
        default: return false
        }
    }

    // Do not treat every word following 点 as part of a clock (e.g. 点心).
    private static func schedule(_ tail: Substring) -> Bool {
        switch tail.prefix(2) {
        case "开会", "開會", "出发", "出發", "开始", "開始", "结束", "結束", "集合": return true
        default: break
        }
        switch tail.first {
        case "前", "后", "後", "见", "見", "到":
            guard let next = tail.dropFirst().first else { return true }
            return next.isWhitespace || next.isPunctuation
        default: return false
        }
    }

    // The shared label in "09:30 UTC+03:00" can split a time change
    // from an offset change. Require an explicit clock, zone and sign.
    private static func clockBeforeOffset(_ offset: Substring) -> String.Index? {
        let head = offset.base[..<offset.startIndex]
        let zone = dropTrailingSpace(head).suffix(3)
        guard zone.utf8.count == 3 else { return nil }
        switch zone.lowercased() {
        case "utc", "gmt": break
        default: return nil
        }
        let time = dropTrailingSpace(head[..<zone.startIndex]).suffix(9)
        let start = time.lastIndex { !$0.isNumber && $0 != ":" }.map { time.index(after: $0) } ?? time.startIndex
        if let prior = head[..<start].last, isWord(prior) { return nil }
        var clock = Clock(rest: time[start...])
        var change = Clock(rest: offset)
        guard clock.time(short: true), clock.rest.isEmpty, change.offset(short: true) else { return nil }
        if let next = change.rest.first, next.isNumber || next.isLetter || next == ":" { return nil }
        // A separated “GMT +2 kg” may be a new quantity. Do not use
        // capitalization to decide whether the following word is a unit.
        if space(head.last), !offset[..<change.rest.startIndex].contains(":") {
            let unit = dropLeadingSpace(change.rest).prefix(4).prefix(while: \.isLetter)
            switch unit.lowercased() {
            case "kg", "g", "mg", "lb", "oz", "ml", "l", "km", "m", "cm", "mm": return nil
            default: break
            }
        }
        return start
    }

    static func isEnglishMonth(_ value: Substring) -> Bool {
        guard (3...9).contains(value.utf8.count) else { return false }
        switch value.lowercased() {
        case "jan", "january", "feb", "february", "mar", "march", "apr", "april", "may", "jun", "june",
             "jul", "july", "aug", "august", "sep", "sept", "september", "oct", "october", "nov", "november",
             "dec", "december": return true
        default: return false
        }
    }

    // "January 14, 2026" → "May 14, 2027": keeping the year alone
    // would produce a third date. Require a day, a named month and a
    // four-digit year on the same line, in either month or day order.
    private static func dateEndingWithYear(_ tail: Substring) -> String.Index? {
        let year = tail.prefix(4)
        guard year.utf8.count == 4, year.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
        let rest = tail[year.endIndex...]
        if let c = rest.first, isWord(c) || c == "." && rest.dropFirst().first?.isNumber == true { return nil }

        func previous(_ end: String.Index) -> Substring? {
            var head = tail.base[..<end].suffix(13)
            guard space(head.last) else { return nil }
            head = withoutLast(head)
            if end == year.startIndex, head.last == "," { head = withoutLast(head) }
            if head.last == "." { head = withoutLast(head) }
            let cut = head.lastIndex { !isWord($0) }
            return cut.map { head[head.index(after: $0)...] } ?? head
        }
        guard let b = previous(year.startIndex), let a = previous(b.startIndex) else { return nil }
        let day = a.first?.isNumber == true ? a : b
        let month = a.first?.isNumber == true ? b : a
        guard isEnglishMonth(month) else { return nil }
        let digits = day.prefix(while: \.isNumber)
        guard (1...2).contains(digits.utf8.count), let n = Int(digits), (1...31).contains(n) else { return nil }
        if digits.endIndex < day.endIndex {
            let suffix: String
            switch n {
            case 1, 21, 31: suffix = "st"
            case 2, 22: suffix = "nd"
            case 3, 23: suffix = "rd"
            default: suffix = "th"
            }
            guard day[digits.endIndex...].lowercased() == suffix else { return nil }
        }
        if let prior = tail.base[..<a.startIndex].last, ".,/+-".contains(prior),
           withoutLast(tail.base[..<a.startIndex]).last?.isNumber == true { return nil }
        return a.startIndex
    }

    private enum Field {
        case date(String.Index)
        case clock(String.Index)
    }

    // Look past the selected slice because an unchanged field marker may
    // fall just outside the changed text. Never cross tabs or line breaks.
    private static func field(_ value: Substring) -> Field? {
        func decimal(_ c: Character) -> Bool { c.unicodeScalars.first.map(isDigit) == true }
        func valid(_ digits: Substring, below limit: Int, minimum: Int = 0) -> Bool {
            guard (1...2).contains(digits.count) else { return false }
            var number = 0
            for character in digits {
                guard let digit = character.wholeNumberValue, digit < 10 else { return false }
                number = number * 10 + digit
            }
            return minimum <= number && number < limit
        }
        func digits(before end: String.Index, width: Int = 2) -> Substring {
            let body = dropTrailingSpace(value.base[..<end]).suffix(width + 1)
            if let stop = body.lastIndex(where: { !decimal($0) }) { return body[body.index(after: stop)...] }
            return body
        }
        func previous(_ field: Substring, after markers: String, width: Int = 2) -> Substring? {
            let head = dropTrailingSpace(value.base[..<field.startIndex])
            guard let last = head.last, markers.contains(last) else { return nil }
            return digits(before: head.index(before: head.endIndex), width: width)
        }
        let hours = "点點时時"
        // 9点半 → 2点整, including insertion or removal of the final marker.
        if value.isEmpty || value.first == "半" || value.first == "整",
           let hour = previous(value, after: hours), valid(hour, below: 24) { return .clock(hour.startIndex) }

        // The same digits can move from minutes to seconds. If alignment
        // retained those digits, a change can start on the field separator
        // or at an empty insertion point immediately next to them.
        let start: String.Index
        let focus = dropLeadingSpace(value.base[value.startIndex...])
        if focus.first == "+" || focus.first == "-" || focus.first == "−",
           let time = clockBeforeOffset(focus) { return .clock(time) }
        if let c = focus.first, !c.isASCII, "点點时時分秒月日".contains(c) {
            start = digits(before: focus.startIndex).startIndex
        } else if value.isEmpty, let c = focus.first, decimal(c) {
            start = focus.startIndex
        } else {
            guard let index = value.prefix(8).firstIndex(where: decimal) else { return nil }
            start = index
        }
        let time = value.base[start...]
        let first = time.prefix(3).prefix(while: decimal)
        if first.utf8.count == 3, space(time.base[..<start].last),
           let date = dateEndingWithYear(time) { return .date(date) }
        let rest = time[first.endIndex...]
        if rest.first == ":" || rest.first == "：" {
            let minutes = rest.dropFirst().prefix(3).prefix(while: decimal)
            guard minutes.count == 2, valid(first, below: 24), valid(minutes, below: 60) else { return nil }
            return .clock(first.startIndex)
        }
        let suffix = dropLeadingSpace(rest)
        guard let marker = suffix.first else { return nil }
        var field = first
        if marker == "月" || marker == "日" {
            let tail = suffix.dropFirst()
            // 月薪 and 日元 are words. A date may run directly into 上午9点.
            guard tail.first?.isLetter != true || isChinesePeriod(tail.prefix(2)) || schedule(tail) else { return nil }
            if marker == "日" {
                guard valid(field, below: 32, minimum: 1), let month = previous(field, after: "月") else { return nil }
                field = month
            }
            guard valid(field, below: 13, minimum: 1) else { return nil }
            if let year = previous(field, after: "年", width: 4), year.count == 4 { field = year }
            let head = value.base[..<field.startIndex]
            if let c = head.last {
                if isWord(c) || c.isNumber { return nil }
                if ".,/+-".contains(c), withoutLast(head).last?.isNumber == true { return nil }
            }
            return .date(field.startIndex)
        }
        if marker == "秒" {
            guard valid(field, below: 60), let minutes = previous(field, after: "分") else { return nil }
            field = minutes
        }
        if marker == "秒" || marker == "分" {
            guard valid(field, below: 60), let hour = previous(field, after: hours) else { return nil }
            field = hour
        } else {
            guard hours.contains(marker) else { return nil }
            let tail = suffix.dropFirst()
            if let next = tail.first, !next.isWhitespace, !next.isPunctuation, next != "半", next != "整" {
                if decimal(next) {
                    let minutes = tail.prefix(3).prefix(while: decimal)
                    guard valid(minutes, below: 60),
                          dropLeadingSpace(tail[minutes.endIndex...]).first == "分" else { return nil }
                } else {
                    guard isChinesePeriod(dropTrailingSpace(value.base[..<start]).suffix(2)),
                          schedule(tail) else { return nil }
                }
            }
        }
        return valid(field, below: 24) ? .clock(field.startIndex) : nil
    }

    private static func currency(_ name: Substring) -> Bool {
        switch name {
        case "美元", "美金", "欧元", "歐元", "英镑", "英鎊", "日元", "港元",
             "港币", "港幣", "澳元", "加元", "韩元", "韓元", "新元": return true
        default: return false
        }
    }

    static func endsInCurrency(_ value: Substring) -> Bool {
        currency(value.suffix(2)) || value.hasSuffix("人民币") || value.hasSuffix("人民幣")
    }

    // A shared °, scale or slash can leave half of a changed unit outside
    // the number decision. Match the notation in both drafts, never arbitrary words.
    static func bindsUnit(_ current: Substring, to previous: Substring) -> Bool {
        let value = dropLeadingSpace(current), prior = dropTrailingSpace(previous)
        guard let first = value.first, prior.endIndex < value.startIndex else { return false }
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
        guard ["万", "萬", "亿", "億"].contains(gap) else { return false }
        return currency(tail.prefix(2)) || tail.hasPrefix("人民币") || tail.hasPrefix("人民幣")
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

    /// Bind fields only if both drafts contain the same kind of value.
    static func fieldStarts(
        _ old: Substring, _ new: Substring, after left: Substring, _ right: Substring
    ) -> (String.Index, String.Index)? {
        guard let a = field(old), let b = field(new) else { return nil }
        switch (a, b) {
        case let (.date(x), .date(y)):
            guard left.endIndex >= x, right.endIndex >= y else { return nil }
            return (x, y)
        case let (.clock(x), .clock(y)):
            func start(_ index: String.Index, in value: Substring, after prior: Substring) -> String.Index? {
                // A changed hour has already checked its day period.
                if prior.endIndex > index { return index }
                return dayPeriod(before: index, in: value.base) ?? (index < value.startIndex ? index : nil)
            }
            guard let first = start(x, in: old, after: left), let last = start(y, in: new, after: right) else { return nil }
            return (first, last)
        default: return nil
        }
    }

    private static func dayPeriod(before start: String.Index, in text: String) -> String.Index? {
        let head = text[..<start].suffix(12)
        guard let end = head.lastIndex(where: { !$0.isWhitespace || $0.isNewline }) else { return nil }
        let label = head[...end]
        let marker: Substring
        if isChinesePeriod(label.suffix(2)) {
            marker = label.suffix(2)
        } else {
            guard label.last == "." || label.last == "m" || label.last == "M" else { return nil }
            marker = label.suffix(label.last == "." ? 4 : 3)
            // Opening brackets and quotation marks can introduce a day period.
            if let prior = text[..<marker.startIndex].last, !prior.isWhitespace, prior != "\"", prior != "'" {
                guard prior.unicodeScalars.count == 1, let category = prior.unicodeScalars.first?.properties.generalCategory,
                      category == .openPunctuation || category == .initialPunctuation else { return nil }
            }
            switch marker.lowercased() {
            case "a.m.", "p.m.", "a.m", "p.m": break
            default: return nil
            }
        }
        // In "9:00 a.m. 11:00", the period belongs to the first clock.
        let prefix = text[..<marker.startIndex].suffix(12)
        if let end = prefix.lastIndex(where: { !$0.isWhitespace || $0.isNewline || $0 == "\t" }),
           let colon = prefix[...end].suffix(3).first, colon == ":" || colon == "：",
           prefix[...end].suffix(2).allSatisfy(\.isNumber) { return nil }
        return marker.startIndex
    }
}
