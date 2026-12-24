import Foundation

extension ReviewDetails {
    // Only spaces used inside a value. A tab or a line break can introduce a new field.
    private static func space(_ c: Character?) -> Bool {
        c == " " || c == "\u{a0}" || c == "\u{202f}"
    }

    private static func dropTrailingSpace(_ text: Substring) -> Substring {
        space(text.last) ? text.dropLast() : text
    }

    static func dropLeadingSpace(_ text: Substring) -> Substring {
        space(text.first) ? text.dropFirst() : text
    }

    // Read at most two decimal digits per field. Look past the selected
    // slice because an unchanged 点, 分 or 秒 may be just outside its range.
    static func clockStart(_ value: Substring) -> String.Index? {
        func decimal(_ c: Character) -> Bool { c.unicodeScalars.first.map(isDigit) == true }
        func valid(_ digits: Substring, below limit: Int) -> Bool {
            guard (1...2).contains(digits.count) else { return false }
            var number = 0
            for character in digits {
                guard let digit = character.wholeNumberValue, digit < 10 else { return false }
                number = number * 10 + digit
            }
            return number < limit
        }
        func digits(before end: String.Index) -> Substring {
            let body = dropTrailingSpace(value.base[..<end]).suffix(3)
            if let stop = body.lastIndex(where: { !decimal($0) }) { return body[body.index(after: stop)...] }
            return body
        }
        func previous(_ field: Substring, after markers: String) -> Substring? {
            let head = dropTrailingSpace(value.base[..<field.startIndex])
            guard let last = head.last, markers.contains(last) else { return nil }
            return digits(before: head.index(before: head.endIndex))
        }
        let hours = "点點时時"
        // 9点半 → 2点整, including insertion or removal of the final marker.
        if value.isEmpty || value.first == "半" || value.first == "整",
           let hour = previous(value, after: hours), valid(hour, below: 24) { return hour.startIndex }

        // The same digits can move from minutes to seconds. If alignment
        // retained those digits, a change can start on the field separator
        // or at an empty insertion point immediately next to them.
        let start: String.Index
        let focus = dropLeadingSpace(value.base[value.startIndex...])
        if let c = focus.first, !c.isASCII, hours.contains(c) || c == "分" || c == "秒" {
            start = digits(before: focus.startIndex).startIndex
        } else if value.isEmpty, let c = focus.first, decimal(c) {
            start = focus.startIndex
        } else {
            guard let index = value.prefix(8).firstIndex(where: decimal) else { return nil }
            start = index
        }
        let time = value.base[start...]
        let first = time.prefix(3).prefix(while: decimal)
        let rest = time[first.endIndex...]
        if rest.first == ":" || rest.first == "：" {
            let minutes = rest.dropFirst().prefix(3).prefix(while: decimal)
            guard minutes.count == 2, valid(first, below: 24), valid(minutes, below: 60) else { return nil }
            return first.startIndex
        }
        let suffix = dropLeadingSpace(rest)
        guard let marker = suffix.first else { return nil }
        var field = first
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
                let minutes = tail.prefix(3).prefix(while: decimal)
                guard valid(minutes, below: 60), dropLeadingSpace(tail[minutes.endIndex...]).first == "分" else { return nil }
            }
        }
        return valid(field, below: 24) ? field.startIndex : nil
    }

    // A shared °, scale or slash can leave half of a changed unit outside
    // the number decision. Match the notation in both drafts, never arbitrary words.
    static func bindsUnit(_ current: Substring, to previous: Substring) -> Bool {
        let value = dropLeadingSpace(current), prior = dropTrailingSpace(previous)
        guard let first = value.first, prior.endIndex < value.startIndex else { return false }
        let gap = dropTrailingSpace(dropLeadingSpace(value.base[prior.endIndex..<value.startIndex]))
        guard gap.utf8.count <= 12 else { return false }
        let tail = value.base[value.startIndex...]
        // Use the same word boundary as the tokenizer. “Fête” is not °F.
        func symbol() -> Substring {
            tail.prefix(4).prefix {
                ($0.unicodeScalars.first?.value ?? 0) < 0x2000 && ($0.isLetter || $0.isNumber || $0 == "_")
            }
        }
        if first == "C" || first == "F" {
            return gap == "°" && symbol().count == 1 && prior.last?.isNumber == true
        }
        if gap.last == "/" {
            let head = dropTrailingSpace(value.base[..<gap.endIndex].dropLast()).suffix(8)
            guard let end = head.lastIndex(where: { !$0.isLetter }) else { return false }
            let digits = dropTrailingSpace(head[...end])
            guard digits.endIndex > prior.startIndex, digits.endIndex <= prior.endIndex,
                  digits.last?.isNumber == true else { return false }
            let numerator = head[head.index(after: end)...]
            switch symbol() {
            case "s", "min", "h", "s²", "h²": return ["mm", "cm", "m", "km", "ft", "mi"].contains(numerator)
            case "mL", "dL", "L", "kg": return ["ng", "µg", "μg", "mg", "g", "kg"].contains(numerator)
            default: return false
            }
        }
        guard ["万", "萬", "亿", "億"].contains(gap), prior.last?.isNumber == true else { return false }
        switch tail.prefix(2) {
        case "美元", "美金", "欧元", "歐元", "英镑", "英鎊", "日元", "港元",
             "港币", "港幣", "澳元", "加元", "韩元", "韓元", "新元": return true
        default: return tail.hasPrefix("人民币") || tail.hasPrefix("人民幣")
        }
    }
}
