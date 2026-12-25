import Foundation

/// Require a complete time before treating a Han numeral as a clock.
/// The standalone recognizer receives a window with the adjacent words.
extension ReviewDetails {
    // e.g. 上午十一点五十九分, with at most nine three-byte characters.
    static let writtenClockByteLimit = 27

    private static func writtenSuffix(_ text: Substring) -> String.Index? {
        guard let first = text.first else { return nil }
        if "半整钟鐘".contains(first) { return text.index(after: text.startIndex) }
        let quarter = text.prefix(2)
        if quarter == "一刻" || quarter == "三刻" { return quarter.endIndex }
        guard let end = text.prefix(4).firstIndex(of: "分") else { return nil }
        let minute = text[..<end]
        guard let last = minute.last else { return nil }
        let digit = "一二三四五六七八九".contains(last)
        switch minute.count {
        case 1: // 五分, 两分, 十分
            guard digit || "两兩十".contains(first) else { return nil }
        case 2: // 零五分, 十五分, 二十分
            guard ("零〇十".contains(first) && digit) || ("二三四五".contains(first) && last == "十")
            else { return nil }
        case 3: // 二十一分 … 五十九分
            guard "二三四五".contains(first), minute.dropFirst().first == "十", digit else { return nil }
        default: return nil
        }
        return text.index(after: end)
    }

    // 点心, 整理, 钟表 and 分数 are words. Only allow a complete
    // clock before a stop, a parenthetical note or a scheduling phrase.
    private static func endsWrittenClock(_ tail: Substring) -> Bool {
        func stop(_ text: Substring) -> Bool {
            guard let c = text.first else { return true }
            return c.isWhitespace || "，。；、！？,;!?」』”）)".contains(c)
        }
        if stop(tail) || schedule(tail) { return true }
        if tail.first == "（" || tail.first == "(" {
            let close: Character = tail.first == "（" ? "）" : ")"
            guard let end = tail.prefix(32).firstIndex(of: close),
                  !tail[..<end].contains(where: \.isNewline) else { return false }
            return stop(tail[tail.index(after: end)...])
        }
        if tail.first == "在" { return tail.dropFirst().first?.isLetter == true }
        switch tail.prefix(2) {
        case "到岗", "到崗", "入场", "入場", "开场", "開場", "散场", "散場",
             "开门", "開門", "关门", "關門", "发车", "發車", "上班", "下班", "上课", "上課", "下课", "下課":
            return stop(tail.dropFirst(2))
        default: return false
        }
    }

    static func writtenClock(_ edit: Substring) -> Range<String.Index>? {
        guard edit.utf8.count <= writtenClockByteLimit,
              edit.utf8.first.map({ $0 >= 0xe0 }) ?? true else { return nil }
        let text = edit.base
        // An edit can start in the period or in the last minute digit.
        // A preceding word such as 地点 may contain its own 点.
        let left = text[..<edit.startIndex].suffix(5).startIndex
        let right = text[edit.startIndex...].prefix(5).endIndex
        for point in text[left..<right].indices where text[point] == "点" || text[point] == "點" {
            let head = text[..<point]
            let last = head.suffix(2)
            let hour = ["十一", "十二"].contains(last) ? last : head.suffix(1)
            guard let digit = hour.first, "一二三四五六七八九十两兩".contains(digit) else { continue }
            let period = text[..<hour.startIndex].suffix(2)
            guard isChinesePeriod(period), period.startIndex <= edit.startIndex else { continue }
            if let c = text[..<period.startIndex].last, isWord(c) || "/\\@_.".contains(c) { continue }
            let next = text.index(after: point)
            let end = writtenSuffix(text[next...]) ?? next
            guard end >= edit.endIndex, endsWrittenClock(text[end...]) else { continue }
            return period.startIndex..<end
        }
        return nil
    }

    /// A written hour next to the same information in digits, as in
    /// “下午三点半（15:30）”. Keep both representations in one decision.
    static func writtenHour(before digits: Substring, endingAt end: String.Index) -> String.Index? {
        let head = dropTrailingSpace(digits.base[..<digits.startIndex])
        guard let open = head.last, open == "（" || open == "(",
              digits[end...].first == (open == "（" ? "）" : ")") else { return nil }
        let label = dropTrailingSpace(withoutLast(head)).suffix(11)
        guard let point = label.lastIndex(where: { "点點时時".contains($0) }) else { return nil }
        func numeral(_ c: Character) -> Bool { "一二三四五六七八九十两兩零〇".contains(c) }
        let minutes = label[label.index(after: point)...]
        if !minutes.isEmpty && writtenSuffix(minutes) != minutes.endIndex {
            // A paired numeric time can disambiguate other spellings
            // (e.g. 零零分) that would be too loose on their own.
            guard minutes.last == "分", (2...4).contains(minutes.count),
                  withoutLast(minutes).allSatisfy(numeral) else { return nil }
        }
        let prefix = label[..<point]
        let start = prefix.lastIndex { !numeral($0) }.map { prefix.index(after: $0) } ?? prefix.startIndex
        guard (1...3).contains(prefix[start...].count) else { return nil }
        let period = prefix[..<start].suffix(2)
        return isChinesePeriod(period) ? period.startIndex : start
    }
}
