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
        if tail.first == "至" || tail.first == "到" {
            var end = dropLeadingSpace(tail.dropFirst())
            if isChinesePeriod(end.prefix(2)) { end = dropLeadingSpace(end.dropFirst(2)) }
            let hour = end.prefix(3).prefix(while: \.isNumber)
            if (1...2).contains(hour.count), let next = end[hour.endIndex...].first,
               "点點时時".contains(next) { return true }
        }
        switch tail.first {
        case "前", "后", "後", "见", "見", "到":
            guard let next = tail.dropFirst().first else { return true }
            return next.isWhitespace || next.isPunctuation
        default: return false
        }
    }

    /// A written hour next to the same information in digits, as in
    /// “下午三点半（15:30）”. Keep both representations in one decision.
    private static func writtenHour(before digits: Substring, endingAt end: String.Index) -> String.Index? {
        let head = dropTrailingSpace(digits.base[..<digits.startIndex])
        guard let open = head.last, open == "（" || open == "(",
              digits[end...].first == (open == "（" ? "）" : ")") else { return nil }
        let label = dropTrailingSpace(withoutLast(head)).suffix(11)
        guard let point = label.lastIndex(where: { "点點时時".contains($0) }) else { return nil }
        func numeral(_ c: Character) -> Bool { "一二三四五六七八九十两兩零〇".contains(c) }
        let minutes = label[label.index(after: point)...]
        if !minutes.isEmpty && minutes != "半" && minutes != "整" {
            guard minutes.last == "分", (2...4).contains(minutes.count),
                  withoutLast(minutes).allSatisfy(numeral) else { return nil }
        }
        let prefix = label[..<point]
        let start = prefix.lastIndex { !numeral($0) }.map { prefix.index(after: $0) } ?? prefix.startIndex
        guard (1...3).contains(prefix[start...].count) else { return nil }
        let period = prefix[..<start].suffix(2)
        return isChinesePeriod(period) ? period.startIndex : start
    }

    /// Find the preceding standalone clock, excluding identifiers like Ticket9:30.
    private static func clockBefore(_ head: Substring) -> String.Index? {
        let time = dropTrailingSpace(head).suffix(9)
        let start = time.lastIndex { !$0.isNumber && $0 != ":" }.map { time.index(after: $0) } ?? time.startIndex
        if let prior = head.base[..<start].last, isWord(prior) { return nil }
        var clock = Clock(rest: time[start...])
        guard clock.time(short: true), clock.rest.isEmpty else { return nil }
        return start
    }

    // An unchanged “.m.” can separate a new hour from a new time zone.
    private static func clockBeforeZone(_ zone: Substring) -> String.Index? {
        guard let letter = zone.first, letter.isASCII && letter.isUppercase else { return nil }
        switch zone.prefix(9).prefix(while: isWord) {
        case "Pacific", "Eastern", "Mountain", "Central", "UTC", "GMT", "CET", "CEST",
             "EST", "EDT", "CST", "CDT", "MST", "MDT", "PST", "PDT": break
        default: return nil
        }
        let head = dropTrailingSpace(zone.base[..<zone.startIndex])
        let period = head.suffix(head.last == "." ? 4 : 2)
        switch period.lowercased() {
        case "a.m.", "p.m.", "am", "pm": return clockBefore(head[..<period.startIndex])
        default: return nil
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
        var change = Clock(rest: offset)
        guard let start = clockBefore(head[..<zone.startIndex]), change.offset(short: true) else { return nil }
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
        let head = tail.base[..<a.startIndex]
        if let prior = head.last, ".,/+-".contains(prior), withoutLast(head).last?.isNumber == true { return nil }
        // The spelled-out weekday can change separately from the day,
        // e.g. “Monday, 1st June 2026” → “Friday, 4th June 2027”.
        if space(head.last) {
            let prefix = withoutLast(head)
            if prefix.last == "," {
                let word = withoutLast(prefix).suffix(10)
                let gap = word.lastIndex { !isWord($0) }
                let weekday = gap.map { word[word.index(after: $0)...] } ?? word
                switch weekday.lowercased() {
                case "mon", "monday", "tue", "tues", "tuesday", "wed", "wednesday", "thu", "thur", "thurs",
                     "thursday", "fri", "friday", "sat", "saturday", "sun", "sunday": return weekday.startIndex
                default: break
                }
            }
        }
        return a.startIndex
    }

    // The year may be unchanged and just outside this editing gap.
    // Look ahead no farther than a full month, ordinal, commas and spaces.
    private static func namedDate(near start: Substring) -> String.Index? {
        let bytes = start.utf8.prefix(24)
        var width = 0
        for i in bytes.indices {
            width = (48...57).contains(bytes[i]) ? width + 1 : 0
            if width == 4 {
                guard let index = String.Index(bytes.index(i, offsetBy: -3), within: start.base),
                      let date = dateEndingWithYear(start[index...]), date <= start.startIndex else { return nil }
                return date
            }
        }
        return nil
    }

    // Keep 2026 / 04 / 19 together. A slash on its own is often
    // division, a unit or a column separator. Require all three parts,
    // the same line, a four-digit year and plausible month/day values.
    private static func spacedDate(at text: Substring) -> String.Index? {
        func digits(_ value: Substring) -> Substring {
            value.prefix(5).prefix { $0.isASCII && $0.isNumber }
        }
        func previous(_ value: Substring) -> Substring? {
            var head = value.base[..<value.startIndex]
            guard space(head.last) else { return nil }
            head = withoutLast(head)
            guard head.last == "/" else { return nil }
            head = withoutLast(head)
            guard space(head.last) else { return nil }
            let part = withoutLast(head).suffix(5)
            if let index = part.lastIndex(where: { !$0.isASCII || !$0.isNumber }) {
                return part[part.index(after: index)...]
            }
            return part.utf8.count <= 4 ? part : nil
        }
        guard let prior = previous(text) else { return nil }
        let a, b, c: Substring
        if let first = previous(prior) {
            (a, b, c) = (first, prior, digits(text))
        } else {
            a = prior
            b = digits(text)
            var tail = text[b.endIndex...]
            guard space(tail.first) else { return nil }
            tail = tail.dropFirst()
            guard tail.first == "/" else { return nil }
            tail = tail.dropFirst()
            guard space(tail.first) else { return nil }
            c = digits(tail.dropFirst())
        }
        func year(_ part: Substring) -> Bool { part.utf8.count == 4 && part.first != "0" }
        func part(_ value: Substring, _ limit: Int) -> Bool {
            (1...2).contains(value.utf8.count) && (1...limit).contains(Int(value) ?? 0)
        }
        guard year(a) && part(b, 12) && part(c, 31)
            || year(c) && (part(a, 12) && part(b, 31) || part(a, 31) && part(b, 12)) else { return nil }
        let head = text.base[..<a.startIndex], tail = text.base[c.endIndex...]
        if let prior = head.last, isWord(prior) || ".,:/+-".contains(prior) { return nil }
        if let next = tail.first, isWord(next) || ".,:/+-".contains(next) && tail.dropFirst().first?.isNumber == true {
            return nil
        }
        return a.startIndex
    }

    private enum Field {
        case date(String.Index)
        case price(String.Index)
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
        if let time = clockBeforeZone(focus) { return .clock(time) }
        if let lead = focus.utf8.first, (97...122).contains(lead | 32),
           let next = focus.utf8.dropFirst().first, (97...122).contains(next | 32),
           isEnglishMonth(focus.prefix(10).prefix(while: isWord)), let date = namedDate(near: focus) {
            return .date(date)
        }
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
        let nearby = time.base.utf8[..<start]
        if nearby.suffix(4).contains(47), let date = spacedDate(at: time) { return .date(date) }
        let first = time.prefix(3).prefix(while: decimal)
        if first.utf8.count == 3, space(time.base[..<start].last),
           let date = dateEndingWithYear(time) { return .date(date) }
        let rest = time[first.endIndex...]
        if first.utf8.count == 3, nearby.last == 32,
           let amount = groupedPrice(first, through: value.endIndex) { return .price(amount) }
        if first.utf8.count < 3, let c = rest.first, c == "," || space(c) || c.isASCII && c.isLetter,
           nearby.suffix(16).contains(44),
           let date = namedDate(near: time) { return .date(date) }
        if rest.first == ":" || rest.first == "：" {
            let minutes = rest.dropFirst().prefix(3).prefix(while: decimal)
            guard minutes.count == 2, valid(first, below: 24), valid(minutes, below: 60) else { return nil }
            let head = dropTrailingSpace(value.base[..<first.startIndex])
            if head.last == "–" || head.last == "—", let begin = clockBefore(withoutLast(head)) {
                return .clock(begin)
            }
            if head.last == "(" || head.last == "（",
               let begin = writtenHour(before: time, endingAt: minutes.endIndex) { return .clock(begin) }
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
        if marker == "分", valid(field, below: 100),
           let yuan = previous(field, after: "元圆圓", width: 16), (1...16).contains(yuan.count) {
            let next = suffix.dropFirst().first
            if next == nil || next?.isWhitespace == true || next?.isPunctuation == true {
                return .price(yuan.startIndex)
            }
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
        guard valid(field, below: 24) else { return nil }
        let head = value.base[..<field.startIndex]
        if head.last == "至" || head.last == "到",
           let firstHour = previous(value.base[head.index(before: head.endIndex)...], after: hours),
           valid(firstHour, below: 24) {
            return .clock(firstHour.startIndex)
        }
        return .clock(field.startIndex)
    }

    // Plain spaces can separate fields as well as thousands. Only
    // join complete groups of three with an explicit currency prefix.
    private static func groupedPrice(_ group: Substring, through end: String.Index) -> String.Index? {
        var tail = group.base[group.endIndex...]
        if let c = tail.first, c == "." || c == ",", tail.dropFirst().first?.isNumber == true {
            let fraction = tail.dropFirst().prefix(3).prefix { $0.isASCII && $0.isNumber }
            guard fraction.utf8.count == 2 else { return nil }
            tail = tail[fraction.endIndex...]
        }
        guard tail.startIndex == end else { return nil }
        if let c = tail.first, !c.isWhitespace {
            guard ".,;:!?。，；：！？、)]}）”’—".contains(c), tail.dropFirst().first?.isNumber != true else { return nil }
        }
        var head = group.base[..<group.startIndex]
        for _ in 0..<5 {
            guard head.last == " " else { return nil }
            let end = withoutLast(head)
            let sample = end.suffix(4)
            let prior = sample.lastIndex { !$0.isASCII || !$0.isNumber }
            let digits = prior.map { sample[sample.index(after: $0)...] } ?? sample
            guard (1...3).contains(digits.utf8.count) else { return nil }
            head = end[..<digits.startIndex]
            let prefix = dropTrailingSpace(head)
            if prefix.last?.unicodeScalars.first?.properties.generalCategory == .currencySymbol {
                return digits.startIndex
            }
            if prefix.last?.isUppercase == true {
                let code = prefix.suffix(3)
                guard code.utf8.count == 3, currencyCodes.contains(String(code)) else { return nil }
                if let c = head.base[..<code.startIndex].last, isWord(c) { return nil }
                return digits.startIndex
            }
            guard digits.utf8.count == 3 else { return nil }
        }
        return nil
    }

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

    /// Bind fields only if both drafts contain the same kind of value.
    static func fieldStarts(
        _ old: Substring, _ new: Substring, after left: Substring, _ right: Substring
    ) -> (String.Index, String.Index)? {
        guard let a = field(old), let b = field(new) else { return nil }
        switch (a, b) {
        case let (.date(x), .date(y)), let (.price(x), .price(y)):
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
