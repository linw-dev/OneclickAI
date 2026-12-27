/// A change such as “9:00 AM” to “9:00 PM” can leave the digits
/// untouched. Look for a complete, explicitly labeled value around
/// a short replacement before deciding it is ordinary prose.
extension ReviewDetails {
    private enum Period { case morning, afternoon }
    private enum Kind { case clock(Period?, Substring), date, price, measure, pairedVolume }
    private struct Value {
        let kind: Kind
        let number: Substring
        let range: Range<String.Index>

        var hasZone: Bool {
            if case let .clock(_, zone) = kind { return !zone.isEmpty }
            return false
        }
    }

    private static let labelEditLimit = 96
    private typealias Change = (Range<String.Index>, Range<String.Index>, ReviewDetails)

    // Widen only across identical bytes and edits inside the value.
    // If different wording adjoins the label, keep that choice separate.
    static func markLabels(
        _ a: String, _ b: String,
        _ edits: inout [(Range<String.Index>, Range<String.Index>, ReviewDetails)]
    ) {
        func choice(_ x: Range<String.Index>, _ y: Range<String.Index>) -> Change? {
            var old = a[x], new = b[y]
            guard !old.utf8.elementsEqual(new.utf8) else { return nil }
            // A move can leave another unchanged clock at the start
            // of this fragment. Resume at its changed label, retaining
            // complete token boundaries and the exact shared bytes.
            if old.utf8.count <= 128 && new.utf8.count <= 128 {
                var l = old, r = new
                while let c = l.first, let other = r.first, c.utf8.elementsEqual(other.utf8) {
                    l.removeFirst()
                    r.removeFirst()
                    if c.isWhitespace { old = l; new = r }
                }
                while let c = old.last, c.isWhitespace, let other = new.last, c.utf8.elementsEqual(other.utf8) {
                    old.removeLast()
                    new.removeLast()
                }
            }
            return (old.startIndex..<old.endIndex, new.startIndex..<new.endIndex, [])
        }

        // Two identical amounts on different rows can align when a list
        // moves. Check the line offset before separating a clock and action
        // or deciding how to handle a unit that appears on one side.
        // Unchanged text contributes equally, even across a long document.
        var shifted: Set<String.Index>?
        func sameRow(_ position: String.Index) -> Bool {
            if let shifted { return !shifted.contains(position) }
            var offset = 0, otherRows = Set<String.Index>()
            for (x, y, _) in edits {
                if offset != 0 { otherRows.insert(x.lowerBound) }
                offset += a[x].lazy.filter(\.isNewline).count
                offset -= b[y].lazy.filter(\.isNewline).count
            }
            shifted = otherRows
            return !otherRows.contains(position)
        }

        var i = 0
        while i < edits.count {
            defer { i += 1 }
            let current = edits[i]
            let numeric = current.2 == .number
            if numeric, let (x, y) = scaleSpacing(a[current.0], b[current.1]) {
                edits[i] = (x, y, [])
                continue
            }
            if numeric, let x = unitIndex(a[current.0]), let y = unitIndex(b[current.1]),
               x.utf8.elementsEqual(y.utf8) {
                edits[i] = (current.0.lowerBound..<x.startIndex, current.1.lowerBound..<y.startIndex, [])
                continue
            }
            let prior = i > 0 && !edits[i - 1].2.isEmpty ? edits[i - 1] : nil
            guard current.2.isEmpty || numeric,
                  let (x, y, extent) = labeledChange(a[current.0], b[current.1], numeric: numeric,
                                                       after: prior, sameRow: sameRow)
            else { continue }

            // In 25°C → 25 °F the inserted space is a separate edit before
            // the shared °. Only absorb spacing inside the recognized value.
            var start = i
            while !numeric && start > 0 {
                let prior = edits[start - 1]
                guard x.lowerBound <= prior.0.lowerBound, y.lowerBound <= prior.1.lowerBound,
                      prior.2.isEmpty, a[prior.0].allSatisfy(space), b[prior.1].allSatisfy(space) else { break }
                start -= 1
            }
            guard start == 0 || (x.lowerBound >= edits[start - 1].0.upperBound && y.lowerBound >= edits[start - 1].1.upperBound)
            else { continue }
            let first = edits[start]

            var j = i
            while j + 1 < edits.count {
                let next = edits[j + 1]
                // A removed offset can end exactly at the far edge
                // of one clock. The same edit can include a new
                // sentence or a second number beyond the offset.
                let left = next.0.lowerBound, right = next.1.lowerBound
                let offset = (next.2 == .number || extent == .field && next.2.isEmpty)
                    && left <= x.upperBound && right <= y.upperBound
                    && (left < x.upperBound || right < y.upperBound)
                // The last marker in a written time can be optional
                // (八点半 → 三点). Its other side is an empty slice.
                let label = next.2.isEmpty && (left < x.upperBound && right < y.upperBound ||
                    (next.0.upperBound <= x.upperBound && next.1.upperBound <= y.upperBound))
                guard offset || label else { break }
                j += 1
            }
            guard j + 1 == edits.count ||
                    (x.upperBound <= edits[j + 1].0.lowerBound && y.upperBound <= edits[j + 1].1.lowerBound)
            else { continue }
            // A single changed dimension still belongs to the whole size,
            // even when there are too many tokens for sizeBoundaries.
            if numeric && extent == .label && i == j
                && x.lowerBound <= first.0.lowerBound && y.lowerBound <= first.1.lowerBound
                && x.upperBound >= first.0.upperBound && y.upperBound >= first.1.upperBound {
                continue
            }
            let last = edits[j]
            let startA = min(x.lowerBound, first.0.lowerBound), startB = min(y.lowerBound, first.1.lowerBound)
            let endA = max(x.upperBound, last.0.upperBound), endB = max(y.upperBound, last.1.upperBound)
            guard a[startA..<first.0.lowerBound].utf8.elementsEqual(b[startB..<first.1.lowerBound].utf8),
                  a[last.0.upperBound..<endA].utf8.elementsEqual(b[last.1.upperBound..<endB].utf8)
            else { continue }
            let prefix = choice(startA..<x.lowerBound, startB..<y.lowerBound)
            let suffix = choice(x.upperBound..<endA, y.upperBound..<endB)
            var parts = [Change]()
            if var prefix {
                if extent == .field && !first.2.isEmpty {
                    prefix.2 = inChange(a[prefix.0]).union(inChange(b[prefix.1]))
                }
                parts.append(prefix)
            }
            // A phrase can move past an unchanged value. Keep the
            // wording choices and skip the redundant number cue.
            let changed = !a[x].utf8.elementsEqual(b[y].utf8)
            if changed {
                if extent == .field, let (old, new) = scaleSpacing(a[x], b[y]) {
                    parts.append((old, new, []))
                } else {
                    parts.append((x, y, .number))
                }
            }
            if var suffix {
                if !last.2.isEmpty {
                    suffix.2 = inChange(a[suffix.0]).union(inChange(b[suffix.1]))
                }
                parts.append(suffix)
            }
            guard !parts.isEmpty else { continue }
            edits.replaceSubrange(start...j, with: parts)
            i = start
            if changed && prefix != nil { i += 1 }
        }

        // A short inline clock and the following action can change
        // together. H:mm, a space and one Han character need eight bytes.
        // Do not add a choice if the review is at its limit.
        guard edits.count < DraftReview.groupLimit,
              let id = edits.firstIndex(where: {
                  $0.2 == .number && (a.utf8[$0.0].count >= 8 || b.utf8[$0.1].count >= 8)
              }),
              let x = clockAction(a[edits[id].0]), let y = clockAction(b[edits[id].1]),
              x.time != y.time, x.verb != y.verb, a[x.time.endIndex] == b[y.time.endIndex],
              x.head.utf8.elementsEqual(y.head.utf8), x.tail.utf8.elementsEqual(y.tail.utf8),
              sameRow(x.time.startIndex) else { return }
        // A shared character can complete both actions (交 → 提交).
        let left = a.utf8[edits[id].0.upperBound..<x.verb.endIndex]
        let right = b.utf8[edits[id].1.upperBound..<y.verb.endIndex]
        guard left.elementsEqual(right), id + 1 == edits.count ||
            (x.verb.endIndex <= edits[id + 1].0.lowerBound && y.verb.endIndex <= edits[id + 1].1.lowerBound)
        else { return }
        // Another clock can be a task label, even on a differently
        // formatted row. Avoid splitting part of a possible rotation.
        for (index, edit) in edits.enumerated() where index != id {
            if edit.2.isEmpty {
                if a[edit.0].utf8.elementsEqual(y.verb.utf8) || b[edit.1].utf8.elementsEqual(x.verb.utf8) { return }
            } else if edit.2 != .number || !shortClock(a[edit.0]) || !shortClock(b[edit.1]) { return }
        }
        edits[id] = (x.time.startIndex..<x.time.endIndex, y.time.startIndex..<y.time.endIndex, .number)
        edits.insert((x.verb.startIndex..<x.verb.endIndex, y.verb.startIndex..<y.verb.endIndex, []), at: id + 1)
    }

    private static func shortClock(_ text: Substring) -> Bool {
        guard (4...5).contains(text.utf8.count) else { return false }
        var clock = Clock(rest: text)
        return clock.time(short: true) && clock.rest.isEmpty
    }

    // An unlabeled clock can be followed by a time zone, day period,
    // unit or task name. Require a known action and an object on both sides.
    private static func clockAction(_ edit: Substring)
        -> (time: Substring, verb: Substring, head: Substring, tail: Substring)? {
        guard (5...18).contains(edit.utf8.count), edit.utf8.prefix(3).contains(58),
              let window = Window(edit) else { return nil }
        let part = window.local
        guard let gap = part.firstIndex(where: space), shortClock(part[..<gap]) else { return nil }
        let before = part.base[..<part.startIndex]
        let head = before.lastIndex(where: \.isNewline).map { before[before.index(after: $0)...] } ?? before
        let tail = part.base[part.endIndex...].prefix { !$0.isNewline }
        let body = tail.last.map { ".!?。！？".contains($0) } == true ? withoutLast(tail) : tail
        // Require both ends of the line to fit well inside the local window.
        func words(_ part: Substring) -> Bool {
            part.utf8.count <= 64 && part.allSatisfy { space($0) || ($0.isLetter && !$0.isNumber) }
        }
        guard space(head.last), words(head), words(body), let last = body.last, last.isLetter else { return nil }
        let lead = withoutLast(head), start = part.index(after: gap)
        guard lead.last?.isLetter == true else { return nil }
        var end = part.endIndex
        switch part[start...] {
        case "send", "share", "submit", "deliver", "review", "post", "edit", "publish", "sign", "check":
            let object = body.split(separator: " ", maxSplits: 1)
            guard let word = lead.split(separator: " ").last, ["At", "at", "By", "by"].contains(word),
                  body.first == " ", object.count == 2,
                  ["the", "a", "an", "our", "your", "my", "this", "that"].contains(object[0]) else { return nil }
        default:
            // A time label or place name may start like an action.
            guard ["今天", "明天", "今晚", "明早", "请在", "請在", "请于", "請於"].contains(lead.suffix(2)),
                  !["时间", "時間", "日期", "时区", "時區"].contains(body.suffix(2)),
                  !"省市区區县縣镇鎮村站".contains(last) else { return nil }
            let phrase = part.base[start..<body.endIndex]
            let pair = phrase.prefix(2)
            switch pair {
            case "发送", "發送", "分享", "提交", "审核", "審核", "发布", "發布", "上传", "上傳":
                end = pair.endIndex
            default:
                guard let c = phrase.first, "发發交寄传傳写寫改审審签簽".contains(c) else { return nil }
                end = phrase.index(after: start)
            }
            guard end >= part.endIndex, phrase[end...].first?.unicodeScalars.first?.properties.isIdeographic == true
            else { return nil }
        }
        guard let x = window.restore(part.startIndex..<gap), let y = window.restore(start..<end) else { return nil }
        return (edit.base[x], edit.base[y], head, tail)
    }

    // A Han label can end on a shared character in one draft but add
    // a suffix in the other. Return the suffix to the preceding wording
    // choice only for two complete readings with compatible units.
    static func quantityAfterLabel(
        _ a: Substring, _ b: Substring, after previous: DraftReview.Change
    ) -> ReviewFields.Pair? {
        guard a.utf8.count <= labelEditLimit, b.utf8.count <= labelEditLimit, let u = a.first, let v = b.first
        else { return nil }
        let left = u == "度" || u == "量", right = v == "度" || v == "量"
        guard left != right else { return nil }
        let suffix = left ? u : v
        let gap = a.base[previous.0.upperBound..<a.startIndex]
        // A numeral next to the stem can be part of a day or list label.
        func plain(_ part: Substring) -> Bool {
            part.utf8.count <= 24 && part.unicodeScalars.last?.properties.numericType == nil &&
                part.unicodeScalars.allSatisfy { $0.properties.isIdeographic }
        }
        // Each accepted stem is one three-byte Han character. A longer
        // shared phrase could belong to two independent choices.
        let bareSide = left ? previous.1 : previous.0
        guard !bareSide.isEmpty, gap.utf8.count == 3, let stem = gap.first,
              gap.utf8.elementsEqual(b.base[previous.1.upperBound..<b.startIndex].utf8),
              plain(a.base[previous.0]), plain(b.base[previous.1]) else { return nil }

        func field(_ part: Substring) -> Range<String.Index>? {
            guard let window = Window(part), let first = window.local.first else { return nil }
            let text = window.local
            let unsigned = "+-−".contains(first) ? text.dropFirst() : text
            guard let end = numberEnd(unsigned), let value = measurement(at: unsigned[..<end], in: text),
                  case .measure = value.kind, value.range.lowerBound == text.startIndex,
                  value.range.upperBound >= text.endIndex else { return nil }
            // A parsed unit can be just the start of a formula or size.
            // Keep Markdown emphasis available at the end of a reading.
            let rest = text.base[value.range.upperBound...].drop { space($0) || $0 == "\t" }
            if let op = rest.unicodeScalars.first, "/／^×✖⋅·÷±".unicodeScalars.contains(op) || rest.hasPrefix("per ") {
                return nil
            }
            if let c = rest.first, "*xX".contains(c) || rest.hasPrefix("by ") {
                let count = rest.hasPrefix("**") || rest.hasPrefix("by ") ? 2 : 1
                if rest.dropFirst(count).drop(while: space).first?.isNumber == true { return nil }
            }
            let unit = dropLeadingSpace(text.base[end..<value.range.upperBound])
            // Rate parsing already checks the denominator. Exclude
            // acceleration, and do not pair a duration with a length.
            switch stem {
            case "温", "溫":
                guard suffix == "度", ["°C", "°F", "℃", "℉"].contains(unit) else { return nil }
            case "重":
                guard suffix == "量", ["mg", "g", "kg", "lb", "千克", "公斤", "克", "斤", "磅", "吨", "噸"].contains(unit)
                else { return nil }
            case "高", "宽", "寬", "长", "長", "厚", "深", "速":
                let numerator = dropTrailingSpace(unit.prefix { $0 != "/" && $0 != "／" })
                guard suffix == "度", (numerator.endIndex < unit.endIndex) == (stem == "速"),
                      ["mm", "cm", "m", "km", "ft", "mi", "米", "千米", "公里", "厘米", "毫米", "英里"].contains(numerator),
                      unit.last != "²" else { return nil }
            default: return nil
            }
            return window.restore(value.range)
        }
        guard let x = field(left ? a.dropFirst() : a), let y = field(right ? b.dropFirst() : b),
              !a.base[x].utf8.elementsEqual(b.base[y].utf8),
              a.base[a.endIndex..<x.upperBound].utf8.elementsEqual(b.base[b.endIndex..<y.upperBound].utf8)
        else { return nil }
        return (x, y)
    }

    // Counting even a few Characters can cross a single enormous
    // combining sequence. Keep lookaround bounded in UTF-8, then map
    // accepted ranges back onto verified boundaries of the original.
    private struct Window {
        let local: Substring
        let source: String
        let origin: String.Index

        init?(_ edit: Substring, reach: Int = 128) {
            source = edit.base
            let bytes = source.utf8
            var start = bytes[..<edit.startIndex].suffix(reach).startIndex
            var end = bytes[edit.endIndex...].prefix(reach).endIndex
            if start == bytes.startIndex && end == bytes.endIndex {
                origin = start
                local = edit
                return
            }
            while start < edit.startIndex && bytes[start] & 0xc0 == 0x80 { bytes.formIndex(after: &start) }
            while end < bytes.endIndex && bytes[end] & 0xc0 == 0x80 { bytes.formIndex(before: &end) }
            let slice = String(decoding: bytes[start..<end], as: UTF8.self)
            let a = slice.utf8.index(slice.startIndex, offsetBy: bytes[start..<edit.startIndex].count)
            let b = slice.utf8.index(a, offsetBy: edit.utf8.count)
            guard let lower = String.Index(a, within: slice), let upper = String.Index(b, within: slice) else { return nil }
            origin = start
            local = slice[lower..<upper]
        }

        func restore(_ range: Range<String.Index>) -> Range<String.Index>? {
            func point(_ index: String.Index) -> String.Index? {
                let offset = local.base.utf8[..<index].count
                let position = source.utf8.index(origin, offsetBy: offset)
                return String.Index(position, within: source)
            }
            guard let a = point(range.lowerBound), let b = point(range.upperBound) else { return nil }
            return a..<b
        }
    }

    // Ordinary word changes rarely have a number in either neighboring
    // field. Leave Unicode text to the full parser, including native digits.
    private static func nearDigits(_ edit: Substring) -> Bool {
        let bytes = edit.base.utf8
        func possible<S: Sequence>(_ region: S) -> Bool where S.Element == UInt8 {
            for byte in region {
                if byte >= 128 || (48...57).contains(byte) { return true }
                if byte < 32 { break }
            }
            return false
        }
        return possible(bytes[..<edit.startIndex].suffix(22).reversed()) || possible(bytes[edit.endIndex...].prefix(8))
    }

    // A shared width, height or unit can move within an aligned size.
    // Look up the whole figure before treating its pieces as separate
    // measurements. The window already bounds all of this work.
    private static func changedSize(_ edit: Substring) -> Range<String.Index>? {
        let text = edit.base
        let lower = text[..<edit.startIndex].suffix(60).startIndex
        for i in text[lower...].indices {
            if i > edit.startIndex { break }
            guard text[i].isNumber else { continue }
            let head = text[..<i]
            if let last = head.last {
                if isWord(last) || "./-".contains(last) { continue }
                // In “08:30 × 4 x 6 cm”, 30 is part of the time.
                if ":：".contains(last), withoutLast(head).last?.isNumber == true,
                   text[i...].dropFirst().first?.isNumber == true,
                   text[i...].dropFirst(2).first?.isNumber != true { continue }
            }
            if let size = dimension(text[i...]), size.upperBound > edit.startIndex {
                if size.upperBound < edit.endIndex, !inChange(edit[size.upperBound...]).isEmpty { return nil }
                return size
            }
        }
        return nil
    }

    // A change to the preceding number can otherwise consume part of
    // the next clock when 午 remains an anchor, e.g. “12/18 上”.
    static func clockFollowsNumber(_ gap: Substring) -> Bool {
        let text = gap.base
        guard let byte = text.utf8[gap.endIndex...].first, byte >= 0xe0,
              text.unicodeScalars[..<gap.startIndex].last.map(isDigit) == true else { return false }
        return startsChineseClock(text[gap.endIndex...].prefix(2))
    }

    static func startsChineseClock(_ prefix: Substring) -> Bool {
        guard isChinesePeriod(prefix), let window = Window(prefix) else { return false }
        let label = window.local
        if writtenClock(label) != nil { return true }
        guard let value = labeledValue(label), case .clock(.some, _) = value.kind,
              value.range.lowerBound == label.startIndex else { return false }
        return endsChineseClock(label.base[value.range.upperBound...])
    }

    // Only a full clock qualifies by itself. Look outside the slice to
    // distinguish “上午八点” from the prefix of e.g. “上午八点心”.
    static func isWrittenClock(_ text: Substring) -> Bool {
        guard (12...writtenClockByteLimit).contains(text.utf8.count),
              text.utf8.first.map({ $0 >= 0xe0 }) == true,
              isChinesePeriod(text.prefix(2)), let window = Window(text) else { return false }
        let part = window.local
        return writtenClock(part) == part.startIndex..<part.endIndex
    }

    // A building letter and a room number can be two independent
    // edits on either side of 座. Require a complete address in both
    // drafts, excluding identifiers, paths and adjacent fields.
    private static func room(_ edit: Substring) -> Range<String.Index>? {
        guard let at = edit.lastIndex(where: { $0.isASCII && $0.isUppercase }) else { return nil }
        let text = edit.base
        func boundary(_ c: Character?) -> Bool {
            guard let c else { return true }
            if c.isWhitespace || (0x3400...0x9fff).contains(c.unicodeScalars.first?.value ?? 0) { return true }
            return c.isPunctuation && !"-_/\\@.#".contains(c)
        }
        var tail = text[text.index(after: at)...]
        if let c = tail.first, "座栋棟幢".contains(c) { tail.removeFirst() }
        else if tail.prefix(2) == "号楼" || tail.prefix(2) == "號樓" { tail = tail.dropFirst(2) }
        else { return nil }
        let digits = dropLeadingSpace(tail).prefix(6).prefix { $0.unicodeScalars.first.map(isDigit) == true }
        guard (1...5).contains(digits.count), text[digits.endIndex...].first == "室" else { return nil }
        let end = text.index(after: digits.endIndex)
        let trailing = text[end...]
        let stop = trailing.first == "." && trailing.dropFirst().first?.isWhitespace != false
        guard end >= edit.endIndex, boundary(text[..<at].last), stop || boundary(trailing.first),
              inChange(edit[..<at]).isEmpty else { return nil }
        return at..<end
    }

    static func scaleToken(_ token: Substring) -> Substring? {
        guard token.utf8.count <= scaleTokenLimit, scaleMark(token.last) ||
                token.base.unicodeScalars[token.endIndex...].prefix(2).contains(where: scaleScalar),
              let window = Window(token, reach: 48),
              let field = percentage(window.local),
              let range = window.restore(field.startIndex..<field.endIndex) else { return nil }
        return token.base[range]
    }

    // The neighboring amount may be a price with its own changed
    // currency. Leave units and clock labels to their existing parsers.
    private static func adjacentAmount(_ token: Substring, bareOnly: Bool = false) -> Substring? {
        guard token.utf8.count <= scaleNumberLimit, let window = Window(token, reach: 48) else { return nil }
        let part = window.local
        let signed = part.first.map { "+-−".contains($0) } == true
        if !bareOnly, let value = measurement(at: part, in: part, includesSign: signed) {
            guard case .price = value.kind, let range = window.restore(value.range) else { return nil }
            return token.base[range]
        }
        guard bareOnly || scaleNumber(part), percentage(part, bareNumber: part) != nil else { return nil }
        return token
    }

    // Match only complete fields in a row containing percentages.
    // An omitted marker must leave exactly the same signed digits.
    static func scaleColumn(_ a: Substring, _ b: Substring) -> (Substring, Substring, Bool)? {
        if a.utf8.first == 45, b.utf8.first == 45, a.utf8.count <= 9, b.utf8.count <= 9,
           let x = orderCode(a, addingSuffix: false), let y = orderCode(b, addingSuffix: false) {
            return (x, y, false)
        }
        let left = scaleToken(a), right = scaleToken(b)
        guard let value = left ?? right else {
            guard let x = adjacentAmount(a), let y = adjacentAmount(b) else { return nil }
            return (x, y, false)
        }
        if left == nil || right == nil {
            let bare = left == nil ? a : b
            guard bare.utf8.elementsEqual(dropTrailingSpace(withoutLast(value)).utf8),
                  adjacentAmount(bare, bareOnly: true) != nil else { return nil }
        }
        return (left ?? a, right ?? b, true)
    }

    private static func percentages(_ a: Substring, _ b: Substring) -> ReviewFields.Pair? {
        func possible(_ part: Substring) -> Bool {
            let rest = part.base.unicodeScalars[part.endIndex...].prefix(2)
            return part.unicodeScalars.contains(where: scaleScalar) || rest.contains(where: scaleScalar)
        }
        guard possible(a) || possible(b), let left = Window(a, reach: 48), let right = Window(b, reach: 48)
        else { return nil }
        // If one side dropped the marker, match exactly the same signed
        // number before considering a percentage on the following field.
        func bare(_ gap: Substring, before next: Substring?, matching value: Substring, in edit: Substring) -> Substring? {
            if let next {
                if next.startIndex < gap.startIndex { return nil }
                if value.startIndex >= edit.startIndex,
                   !gap[..<next.startIndex].unicodeScalars.contains(where: isDigit) { return nil }
            }
            let number = dropTrailingSpace(withoutLast(value))
            guard let other = percentage(gap, bareNumber: number),
                  (other.startIndex < gap.startIndex) == (value.startIndex < edit.startIndex),
                  next.map({ other.endIndex <= $0.startIndex }) ?? true else { return nil }
            // When only the mark was removed ("5 %!" → "5 !"), the
            // preceding space stayed put. Avoid creating a second edit.
            if gap.isEmpty, other.endIndex < gap.startIndex, edit.count == 1, scaleMark(edit.first) {
                return gap.base[other.startIndex..<gap.startIndex]
            }
            // Replacing the mark with another symbol or unit (10 % → 10 €)
            // is not a deletion. A paired description or amount can vary.
            let rest = gap.base[other.endIndex..<gap.endIndex].drop(while: \.isWhitespace)
            if let c = rest.first {
                let money = c.unicodeScalars.first?.properties.generalCategory == .currencySymbol &&
                    dropLeadingSpace(rest.dropFirst()).first?.isNumber == true
                guard c.isLetter || c.isNumber || money,
                      value.endIndex > edit.endIndex ||
                        !edit[value.endIndex...].allSatisfy(\.isWhitespace) else { return nil }
            }
            return other
        }
        let x = percentage(left.local), y = percentage(right.local)
        let lBare = y.flatMap { bare(left.local, before: x, matching: $0, in: right.local) }
        let rBare = x.flatMap { bare(right.local, before: y, matching: $0, in: left.local) }
        guard lBare == nil || rBare == nil, let old = lBare ?? x, let new = rBare ?? y,
              !old.utf8.elementsEqual(new.utf8),
              let l = left.restore(old.startIndex..<old.endIndex), let r = right.restore(new.startIndex..<new.endIndex)
        else { return nil }
        return (l, r)
    }

    private static func scaleSpacing(_ a: Substring, _ b: Substring) -> ReviewFields.Pair? {
        guard a.utf8.count <= labelEditLimit, b.utf8.count <= labelEditLimit,
              scaleMark(a.last), a.last == b.last else { return nil }
        let left = withoutLast(a), right = withoutLast(b)
        let x = dropTrailingSpace(left), y = dropTrailingSpace(right)
        guard x.unicodeScalars.last.map(isDigit) == true, x.utf8.elementsEqual(y.utf8),
              unitBoundary(a.base[a.endIndex...]), unitBoundary(b.base[b.endIndex...]) else { return nil }
        return (x.endIndex..<left.endIndex, y.endIndex..<right.endIndex)
    }

    private static func completeField(_ a: Substring, _ b: Substring) -> ReviewFields.Pair? {
        let values = percentages(a, b)
        func possible(_ part: Substring) -> Bool { part.utf8.contains { $0 == 45 || (65...90).contains($0) } }
        guard possible(a) || possible(b),
              let x = orderCode(a, addingSuffix: b.first == "-"),
              let y = orderCode(b, addingSuffix: a.first == "-"), !x.utf8.elementsEqual(y.utf8)
        else { return values }
        // Process the first field, then resume at its remaining suffix.
        if let values, values.0.lowerBound < x.startIndex && values.1.lowerBound < y.startIndex { return values }
        return (x.startIndex..<x.endIndex, y.startIndex..<y.endIndex)
    }

    private enum Extent { case label, size, field }

    private static func labeledChange(
        _ a: Substring, _ b: Substring, numeric: Bool, after previousValue: Change?,
        sameRow: (String.Index) -> Bool
    ) -> (Range<String.Index>, Range<String.Index>, Extent)? {
        guard a.utf8.count <= labelEditLimit, b.utf8.count <= labelEditLimit,
              let first = a.first ?? b.first else { return nil }
        if !numeric && (first.isWhitespace && a.allSatisfy(space) && b.allSatisfy(space) || !nearDigits(a)) { return nil }
        if let (x, y) = completeField(a, b) { return (x, y, .field) }
        // A shared word can leave just the space before a value in
        // one edit and the last part of the new word in the other.
        if first.isWhitespace && !space(first) { return nil }
        if !numeric, let x = wholeAmount(a), let y = wholeAmount(b), x.utf8.elementsEqual(y.utf8) {
            // An entire row can lose its unit while keeping the digits.
            // Leave ambiguous volume abbreviations to paired labels.
            let from = capacityName(a), to = capacityName(b)
            if (addedOrRemovedUnit(a.base[x.endIndex..<a.endIndex], b.base[y.endIndex..<b.endIndex]) && sameRow(a.startIndex))
                || (from != nil && to != nil && from != to)
                || (measurementNames.contains(a) && measurementNames.contains(b))
                || (isCurrencyUnit(a) && isCurrencyUnit(b)) {
                return (x.startIndex..<a.endIndex, y.startIndex..<b.endIndex, .label)
            }
        }
        let size = mayContainSize(a)
        if numeric, size, let range = dimension(a), range.upperBound == a.endIndex,
           let other = dimension(b), other.upperBound == b.endIndex { return nil }
        if numeric && !size {
            // Most plain digit replacements have no unit or other word.
            guard a.utf8.contains(where: { $0 == 32 || $0 >= 128 || $0 == 47 }) ||
                  b.utf8.contains(where: { $0 == 32 || $0 >= 128 || $0 == 47 }) ||
                  a.base.utf8[a.endIndex...].prefix(18).contains(where: { $0 == 47 || $0 == 0xef || $0 == 112 }) else { return nil }
        }
        guard let left = Window(a), let right = Window(b) else { return nil }
        // Check the whole size before the unit, including “ cm” → “mm”.
        // A neighboring year or clock can already own the first digits.
        // In that case the unit can still have its own independent cue.
        if size, let x = changedSize(left.local), let y = changedSize(right.local),
           !left.local.base[x].utf8.elementsEqual(right.local.base[y].utf8),
           let old = left.restore(x), let new = right.restore(y),
           previousValue.map({ old.lowerBound >= $0.0.upperBound && new.lowerBound >= $0.1.upperBound }) ?? true {
            return (old, new, .size)
        }
        func pair() -> ReviewFields.Pair? {
            if !numeric && first.isWhitespace { return labels(left.local, right.local) }
            if let x = writtenClock(left.local), let y = writtenClock(right.local),
               !left.local.base[x].utf8.elementsEqual(right.local.base[y].utf8) { return (x, y) }
            if let x = room(left.local), let y = room(right.local),
               !left.local.base[x].utf8.elementsEqual(right.local.base[y].utf8) { return (x, y) }
            return numeric ? changedValues(left.local, right.local) : labels(left.local, right.local)
        }
        guard let (x, y) = pair(),
              let old = left.restore(x), let new = right.restore(y)
        else { return nil }
        return (old, new, .label)
    }

    // Match complete fields only inside a short pair.
    enum Reading { case measure, rate, clock }
    static func reading(_ digits: Substring) -> (kind: Reading, text: Substring)? {
        guard digits.utf8.count <= 24, digits.base.utf8.count <= 256 else { return nil }
        if let value = measurement(at: digits, in: digits) {
            let text = digits.base[value.range]
            switch value.kind {
            case .measure: return (.measure, text)
            case .price where text.contains("/") || text.contains("／"): return (.rate, text)
            default: return nil
            }
        }
        // A day period before another number needs a complete, separately
        // labeled reading in the other position. Keep a time zone with it.
        if let value = period(at: digits, han: false, matchingZone: true, paired: true),
           value.range.lowerBound == digits.startIndex { return (.clock, digits.base[value.range]) }
        var clock = Clock(rest: digits)
        guard digits.contains(":"), clock.time(short: true), clock.rest.isEmpty else { return nil }
        return (.clock, digits)
    }

    // A token alignment can join a changed unit to the following amount
    // (25 kg 18°C → 25lb 68°F), leaving part of either value unmarked.
    // Separate only a shared in-line gap following a complete reading.
    static func adjacentValues(_ a: Substring, _ b: Substring) -> ReviewFields.Pair? {
        enum Field { case measurement, time, price, date, count }
        func cut(_ edit: Substring) -> (Range<String.Index>, Field)? {
            guard (3...96).contains(edit.utf8.count),
                  edit.utf8.contains(where: { $0 == 9 || $0 == 32 || $0 == 0xc2 || $0 == 0xe2 }) else { return nil }
            func separator(_ c: Character) -> Bool { space(c) || c == "\t" }
            guard let last = edit.indices.last(where: { i in
                separator(edit[i]) && edit[edit.index(after: i)...].unicodeScalars.first.map(isDigit) == true
            }) else { return nil }
            var start = last
            while start > edit.startIndex, separator(edit[edit.index(before: start)]) { edit.formIndex(before: &start) }
            guard start > edit.startIndex, let window = Window(edit[..<start]) else { return nil }
            let gap = start..<edit.index(after: last), local = window.local, text = local.base
            let left = String(text[..<local.endIndex])
            let next = text[local.endIndex...].drop(while: separator)
            func followedByRate() -> Bool {
                guard let stop = numberEnd(next), let rate = measurement(at: next[..<stop], in: local),
                      case .price = rate.kind else { return false }
                return text[rate.range].contains("/") || text[rate.range].contains("／")
            }
            guard let digit = left.lastIndex(where: { $0.unicodeScalars.first.map(isDigit) == true }) else { return nil }
            let label = left[left.index(after: digit)...]
            if !label.isEmpty, let value = labeledValue(label), value.range.upperBound == left.endIndex {
                switch value.kind {
                case .measure: return (gap, .measurement)
                case .clock:
                    // A bare AM/PM change before another number is ambiguous.
                    guard value.hasZone || edit[..<start].unicodeScalars.contains(where: isDigit) || followedByRate()
                    else { return nil }
                    return (gap, .time)
                case .price where label.contains("/") || label.contains("／"): return (gap, .price)
                default: return nil
                }
            }
            guard label.isEmpty else { return nil }
            let first = left.lastIndex(where: \.isWhitespace).map { left.index(after: $0) } ?? left.startIndex
            var clock = Clock(rest: left[first...])
            if clock.time(short: true) && clock.rest.isEmpty { return (gap, .time) }
            // A bare count can precede a labeled price. Avoid cutting a
            // possible thousands group when its separator is a space.
            guard followedByRate() else { return nil }
            if let value = scheduledValue(left[first...]), case .date = value.kind { return (gap, .date) }
            guard left[first...].allSatisfy(\.isNumber),
                  edit[gap].contains("\t") || next.prefix(4).prefix(while: \.isNumber).count != 3 else { return nil }
            return (gap, .count)
        }
        guard let (x, left) = cut(a), let (y, right) = cut(b),
              left == right, a[x].utf8.elementsEqual(b[y].utf8) else { return nil }
        return (x, y)
    }

    // A calendar date or labeled clock can share an edit with an
    // adjacent preposition. Require a complete value in both drafts.
    private static func scheduledValue(_ digits: Substring) -> Value? {
        let text = digits.base
        if digits.contains(":") || digits.contains("：") {
            return period(at: digits, han: false, matchingZone: true)
        }
        let range: Range<String.Index>
        if digits.utf8.count == 10, let sep = digits.dropFirst(4).first, sep == "-" || sep == "/" {
            let parts = digits.split(separator: sep, omittingEmptySubsequences: false)
            guard parts.count == 3, parts[0].utf8.count == 4, parts[0].first != "0",
                  parts.allSatisfy({ $0.utf8.allSatisfy { (48...57).contains($0) } }),
                  parts[1].utf8.count == 2, (1...12).contains(Int(parts[1]) ?? 0),
                  parts[2].utf8.count == 2, (1...31).contains(Int(parts[2]) ?? 0) else { return nil }
            range = digits.startIndex..<digits.endIndex
        } else {
            guard digits.utf8.count <= 2, let date = namedDate(near: text[digits.startIndex...]) else { return nil }
            range = date
        }
        if let c = text[..<range.lowerBound].last, !space(c) && !c.isNewline && !"([“".contains(c) { return nil }
        if let c = text[range.upperBound...].first, !c.isWhitespace && !".,;)]”".contains(c) { return nil }
        return Value(kind: .date, number: digits, range: range)
    }

    // A complete value and the next words can be a single replacement.
    // Split off surrounding prose only across whitespace, never across
    // another number or link, and only for the same kind of value.
    private static func changedValues(_ a: Substring, _ b: Substring) -> ReviewFields.Pair? {
        func field(_ edit: Substring) -> Value? {
            guard let first = edit.prefix(30).firstIndex(where: { $0.unicodeScalars.first.map(isDigit) == true }) else { return nil }
            let part = edit.base[first...].prefix(25)
            guard let end = numberEnd(part) else { return nil }
            let digits = part[..<end], value: Value
            if end < part.endIndex, let reading = measurement(at: digits, in: edit), reading.range.upperBound > end {
                value = reading
            } else if let time = scheduledValue(digits) { value = time }
            else { return nil }
            if value.range.lowerBound > edit.startIndex {
                let prefix = edit[..<value.range.lowerBound]
                guard space(prefix.last), inChange(prefix).isEmpty, !prefix.contains(where: \.isNewline) else { return nil }
            }
            if value.range.upperBound < edit.endIndex {
                let rest = edit[value.range.upperBound...]
                guard rest.first?.isWhitespace == true, inChange(rest).isEmpty else { return nil }
            }
            return value
        }
        guard let x = field(a), let y = field(b) else { return nil }
        switch (x.kind, y.kind) {
        case (.price, .price), (.measure, .measure), (.clock, .clock), (.date, .date): return (x.range, y.range)
        default: return nil
        }
    }

    private static func labels(_ a: Substring, _ b: Substring) -> ReviewFields.Pair? {
        if let x = changedMonth(a), let y = changedMonth(b), x.name != y.name { return (x.range, y.range) }
        let left = labeledValue(a)
        // A zone at the edge of an edit may only be recognizable
        // with its counterpart. Other failed matches need no retry.
        if left == nil && !a.isEmpty && !a.utf8.contains(where: { (65...90).contains($0) }) { return nil }
        let right = labeledValue(b)
        // An unfamiliar short code can occupy the same slot as a known
        // zone. Never use the entire edit as the boundary. It might
        // include another field or even another line.
        func matched(_ value: Value?, in text: Substring, beside other: Value?) -> Value? {
            guard other?.hasZone == true, value?.hasZone != true else { return value }
            return labeledValue(text, matchingZone: true) ?? value
        }
        guard let x = matched(left, in: a, beside: right), let y = matched(right, in: b, beside: left),
              x.number.utf8.elementsEqual(y.number.utf8), !a.base[x.range].utf8.elementsEqual(b.base[y.range].utf8) else { return nil }
        switch (x.kind, y.kind) {
        case let (.clock(p, z), .clock(q, t)) where p != q || z != t: return (x.range, y.range)
        case (.price, .price), (.measure, .measure): return (x.range, y.range)
        case (.measure, .pairedVolume), (.pairedVolume, .measure), (.pairedVolume, .pairedVolume):
            guard let from = capacity(x), let to = capacity(y), from != to else { return nil }
            return (x.range, y.range)
        default: return nil
        }
    }

    // Only pair ambiguous labels such as l and gal with a different,
    // complete unit of volume. Leave names, paths and rates alone.
    private enum Capacity { case millilitres, litres, gallons }

    private static func capacity(_ value: Value) -> Capacity? {
        let text = value.number.base
        if let c = text[..<value.range.lowerBound].last,
           !c.isWhitespace && !":：,，([（［「『".contains(c),
           !(0x3400...0x9fff).contains(c.unicodeScalars.first?.value ?? 0) { return nil }
        let name = dropLeadingSpace(text[value.number.endIndex..<value.range.upperBound])
        let rest = text[value.range.upperBound...]
        if let c = rest.first, !c.isWhitespace && !".,;!?，。；、！？)]）］」』".contains(c) { return nil }
        let next = rest.drop(while: space)
        if next.first == "/" || next.first == "／"
            || (next.prefix(3) == "per" && space(next.dropFirst(3).first)) { return nil }
        return capacityName(name)
    }

    private enum DimensionCue { case weight, length, temperature }

    // A sentence can lose just the unit. Only widen an isolated insertion
    // or deletion next to exactly the same number in the other draft.
    static func missingUnit(_ a: Substring, _ b: Substring) -> ReviewFields.Pair? {
        guard a.isEmpty != b.isEmpty else { return nil }
        let edit = a.isEmpty ? b : a
        guard edit.utf8.count <= 14 else { return nil }
        let name = dropLeadingSpace(dropTrailingSpace(edit))
        let kind: DimensionCue
        switch name {
        case "°C", "°F", "℃", "℉": kind = .temperature
        case "kg", "mg", "g", "µg", "μg", "lb", "kilogram", "kilograms", "pound", "pounds",
             "公斤", "千克", "克", "斤", "磅", "吨", "噸": kind = .weight
        case "µm", "μm", "mm", "cm", "m", "km", "ft", "mi",
             "inch", "inches", "foot", "feet", "米", "厘米", "毫米", "公里", "千米", "英里": kind = .length
        default: return nil
        }
        guard let fullSide = Window(name) else { return nil }
        let label = fullSide.local
        guard let value = precedingReading(label), case .measure = value.kind, value.range.upperBound == label.endIndex,
              dropLeadingSpace(label.base[value.number.endIndex..<label.endIndex]).startIndex == label.startIndex
        else { return nil }
        // A single unspaced letter might be a section or seat identifier.
        guard name.utf8.count > 1 || value.number.endIndex < label.startIndex,
              let x = readingLabel(label.base[value.range], kind),
              let bareSide = Window(a.isEmpty ? a : b) else { return nil }
        let gap = bareSide.local
        let number = label.base[value.range.lowerBound..<value.number.endIndex]
        // A shared space may precede the unit on one side and follow it
        // on the other. Keep exactly the same bytes after both readings.
        let other = dropTrailingSpace(gap.base[..<gap.startIndex]).suffix(number.count)
        guard number.utf8.elementsEqual(other.utf8),
              edit[name.endIndex...].utf8.elementsEqual(gap.base[other.endIndex..<gap.startIndex].utf8)
        else { return nil }

        guard let y = readingLabel(other, kind), x.utf8.elementsEqual(y.utf8),
              let full = fullSide.restore(value.range), let bare = bareSide.restore(other.startIndex..<other.endIndex)
        else { return nil }
        return a.isEmpty ? (bare, full) : (full, bare)
    }

    // A short ASCII integer with a clear left boundary can go straight
    // to measurement parsing. Preserve the general path for other digits,
    // separators, signs, clocks and joined graphemes.
    private static func precedingReading(_ unit: Substring) -> Value? {
        let prefix = dropTrailingSpace(unit.base[..<unit.startIndex])
        let count = prefix.utf8.suffix(17).reversed().prefix { (48...57).contains($0) }.count
        if (1...16).contains(count) {
            let digits = prefix.suffix(count)
            let head = prefix[..<digits.startIndex]
            if digits.utf8.count == count,
               head.isEmpty || head.last == " " || head.last?.isNewline == true || head.last?.isLetter == true {
                return measurement(at: digits, in: unit)
            }
        }
        return labeledValue(unit)
    }

    // “Tag 145ft” can be an identifier. Look for an explicit physical
    // property, then require the same label beside the other reading.
    // Both inputs are from the existing short UTF-8 windows.
    private static func readingLabel(_ field: Substring, _ kind: DimensionCue) -> Substring? {
        let prefix = field.base[..<field.startIndex], tail = field.base[field.endIndex...]
        if let c = tail.first, !c.isNewline {
            if space(c) {
                let word = tail.dropFirst().prefix(13).prefix(while: \.isLetter)
                guard !word.isEmpty, !isReadingUnit(word), !["x", "by", "per"].contains(word.lowercased())
                else { return nil }
            } else if !".,;!?，。；！？、".contains(c) || !unitBoundary(tail) { return nil }
        }

        var head = dropTrailingSpace(prefix)
        if head.last?.isNewline != false {
            // A short standalone reading with final punctuation such as
            // “4℃。” has no surrounding words. Leave whole rows alone.
            guard head.endIndex == prefix.endIndex, let c = tail.first, ".!?。！？".contains(c),
                  tail.dropFirst().first?.isNewline != false else { return nil }
            return prefix.suffix(0)
        }
        if head.last == ":" || head.last == "：" { head = dropTrailingSpace(withoutLast(head)) }
        if let c = head.last, "为為是约約".contains(c) { head = withoutLast(head) }
        let han: [String], english: [String]
        switch kind {
        case .temperature:
            han = ["温", "溫", "温度", "溫度"]
            english = ["temperature", "temp", "thermostat", "chill", "refrigerate", "freeze", "preheat"]
        case .weight:
            han = ["重", "重量", "质量", "質量"]
            english = ["weigh", "weighs", "weighing", "weight", "mass"]
        case .length:
            han = ["高", "宽", "寬", "长", "長", "厚", "深", "高度", "宽度", "寬度", "长度", "長度",
                   "厚度", "深度", "距离", "距離", "直径", "直徑"]
            english = ["width", "height", "length", "depth", "thickness", "distance", "diameter", "span", "measures"]
        }
        if let last = head.utf8.last, last >= 128 {
            for label in han where head.hasSuffix(label) {
                return prefix[head.suffix(label.count).startIndex...]
            }
        }
        guard space(prefix.last) || prefix.last == ":" else { return nil }
        // Inspect at most the last two words. A newline ends the search.
        func lastWord(_ text: Substring) -> Substring {
            var rest = text
            while space(rest.last) { rest = withoutLast(rest) }
            let bound = rest.lastIndex { space($0) || $0.isNewline }
            return bound.map { rest[rest.index(after: $0)...] } ?? rest
        }
        let end = head.suffix(32)
        var word = lastWord(end)
        if ["is", "of", "about", "as", "at", "to"].contains(word.lowercased()) {
            word = lastWord(end[..<word.startIndex])
        }
        guard english.contains(word.lowercased()),
              word.startIndex == prefix.startIndex || prefix[..<word.startIndex].last?.isWhitespace == true else { return nil }
        return prefix[word.startIndex...]
    }

    private static func addedOrRemovedUnit(_ a: Substring, _ b: Substring) -> Bool {
        // Include any shared space between the integer and the edit.
        // More than one space could separate adjacent columns.
        let left = dropLeadingSpace(a), right = dropLeadingSpace(b)
        guard left.isEmpty != right.isEmpty else { return false }
        let name = left.isEmpty ? right : left
        return name != "gal" && name != "l" && isMeasurementUnit(name)
    }

    // Whole rows of integer quantities need no general lookaround.
    private static func wholeAmount(_ label: Substring) -> Substring? {
        let text = label.base
        // Allow “millilitres” with a narrow no-break space.
        guard label.utf8.count <= 14, text[label.endIndex...].first?.isNewline != false else { return nil }
        let head = dropTrailingSpace(text[..<label.startIndex])
        var start = head.endIndex
        while start > head.startIndex {
            let i = head.index(before: start)
            let c = head[i]
            if c.isNewline { break }
            guard c.isASCII && c.isNumber && head.utf8[i...].count <= 16 else { return nil }
            start = i
        }
        return start < head.endIndex ? head[start...] : nil
    }

    private static func capacityName(_ name: Substring) -> Capacity? {
        switch name {
        case "ml", "mL", "毫升", "milliliter", "milliliters", "millilitre", "millilitres": return .millilitres
        case "l", "L", "ℓ", "升", "公升", "liter", "liters", "litre", "litres": return .litres
        case "gal", "gallon", "gallons", "加仑", "加侖": return .gallons
        default: return nil
        }
    }

    // The weekday and month can both change with the day and year intact.
    // Require a complete written date and a different month, ignoring case
    // changes and abbreviations of the same month.
    private static func changedMonth(_ edit: Substring) -> (name: String, range: Range<String.Index>)? {
        let rest = edit.base[edit.endIndex...]
        guard edit.utf8.count >= 3, space(rest.first) || ((rest.first == "." || rest.first == ",") && space(rest.dropFirst().first))
        else { return nil }
        let label = edit.last == "." ? withoutLast(edit) : edit
        let start = label.lastIndex { !isWord($0) }.map { label.index(after: $0) } ?? label.startIndex
        let month = label[start...]
        guard isEnglishMonth(month), let full = namedDate(near: edit.base[start...]),
              full.upperBound >= edit.endIndex else { return nil }
        let tail = edit.base[full.upperBound...]
        if let c = tail.first, "-/+:".contains(c), tail.dropFirst().first?.isNumber == true { return nil }
        return (month.prefix(3).lowercased(), full)
    }

    private static func labeledValue(_ change: Substring, matchingZone: Bool = false) -> Value? {
        let text = change.base
        func decimal(_ c: Character) -> Bool { c.unicodeScalars.first.map(isDigit) == true }
        func number(at index: String.Index) -> Substring? {
            var start = index
            for _ in 0..<22 {
                guard start > text.startIndex else { break }
                let previous = text.index(before: start)
                if !decimal(text[previous]) {
                    guard let digit = text[..<previous].last, decimal(digit) else { break }
                    if text[previous] == "，" {
                        // Only cross this comma when the tokenizer accepts a grouped
                        // amount such as １，２５０．４０, never a list like １，２５.
                        let part = text[text.index(before: previous)...].prefix(6)
                        guard let end = numberEnd(part), end > previous else { break }
                    } else if !".,．٫٬:：'’\u{a0}\u{202f}".contains(text[previous]) { break }
                }
                start = previous
            }
            let body = text[start...].prefix(24)
            guard let first = body.first, decimal(first), let end = numberEnd(body), end > index else { return nil }
            if end == body.endIndex, let next = text[end...].first {
                if decimal(next) { return nil }
                if ".,．٫٬:：'’\u{a0}\u{202f}".contains(next), let digit = text[end...].dropFirst().first, decimal(digit) { return nil }
            }
            return body[..<end]
        }
        // Try the number before the edit first. A day period or a
        // currency prefix may precede the number instead.
        func value(near index: String.Index) -> Value? {
            guard let digits = number(at: index) else { return nil }
            let label: Value?
            if digits.contains(":") || digits.contains("：") {
                label = period(at: digits, han: false, matchingZone: matchingZone)
            } else if let marker = dropLeadingSpace(text[digits.endIndex...]).first, "点點时時".contains(marker) {
                label = period(at: digits, han: true, matchingZone: matchingZone) ?? measurement(at: digits, in: change)
            } else if digits.utf8.count <= 6, let c = dropLeadingSpace(text[digits.endIndex...]).first,
                      c == "a" || c == "p" || c == "A" || c == "P" {
                label = period(at: digits, han: false, matchingZone: matchingZone) ?? measurement(at: digits, in: change)
            } else {
                label = measurement(at: digits, in: change)
            }
            guard let label else { return nil }
            if change.isEmpty && label.hasZone && label.range.lowerBound == change.startIndex { return label }
            guard label.range.lowerBound < change.endIndex, label.range.upperBound > change.startIndex else { return nil }
            return label
        }
        let left = dropTrailingSpace(text[..<change.startIndex])
        if let last = left.last, !last.isWhitespace, last != ".", last != ",", last != ":",
           let hit = decimal(last) ? left.index(before: left.endIndex) : left.suffix(22).lastIndex(where: decimal),
           let previous = value(near: hit) {
            return previous
        }
        let right = dropLeadingSpace(text[change.endIndex...])
        if right.first?.isWhitespace == false, let hit = right.prefix(8).firstIndex(where: decimal) {
            return value(near: hit)
        }
        return nil
    }

    // Extend the leading-period rule only at a complete time. A filename
    // such as 上午8:00.txt and a word like 半导体 do not end a clock.
    private static func endsChineseClock(_ tail: Substring) -> Bool {
        func stop(_ rest: Substring) -> Bool {
            guard let c = rest.first else { return true }
            if c == "." { return rest.dropFirst().first?.isWhitespace != false }
            return c.isWhitespace || "，。；、！？,;!?」』”）)]".contains(c)
        }
        if stop(tail) { return true }
        return schedule(tail) && (stop(tail.dropFirst()) || stop(tail.dropFirst(2)))
    }

    private static func period(at digits: Substring, han: Bool, matchingZone: Bool, paired: Bool = false) -> Value? {
        let text = digits.base
        let reading = digits.utf8.count <= 8 && digits.utf8.allSatisfy({ $0 < 128 }) ? String(digits) :
            String(String.UnicodeScalarView(digits.unicodeScalars.map { c in
                (0xff10...0xff1a).contains(c.value) ? Unicode.Scalar(UInt8(c.value - 0xfee0)) : c
            }))
        let hour = reading.prefix { $0 != ":" }
        guard (1...2).contains(hour.utf8.count), let n = Int(hour), n < 24 else { return nil }
        let plain = !han && hour.endIndex == reading.endIndex
        var end = digits.endIndex
        if han {
            let tail = dropLeadingSpace(text[end...])
            end = tail.index(after: tail.startIndex)
            if let next = text[end...].first, next == "半" || next == "整" {
                text.formIndex(after: &end)
            } else if dropLeadingSpace(text[end...]).first?.isNumber == true {
                for unit: Character in ["分", "秒"] {
                    let part = dropLeadingSpace(text[end...]).prefix(3).prefix(while: \.isNumber)
                    if part.isEmpty { break }
                    let label = dropLeadingSpace(text[part.endIndex...])
                    guard part.count <= 2, let value = Int(part), value < 60, label.first == unit else { return nil }
                    end = label.index(after: label.startIndex)
                }
            } else if text[end...].first?.isLetter == true && !schedule(text[end...]) { return nil }
        } else if !plain {
            var clock = Clock(rest: reading[...])
            guard clock.time(short: true), clock.rest.isEmpty else { return nil }
        }
        func kind(_ word: Substring) -> Period? {
            switch word.lowercased() {
            case "am", "a.m", "a.m.", "上午", "早上", "早晨", "清晨", "凌晨": return .morning
            case "pm", "p.m", "p.m.", "下午", "中午", "晚上": return .afternoon
            default: return nil
            }
        }
        func continuesWithField(_ tail: Substring) -> Bool {
            // "9:30 AM 10:30" is ambiguous. A second explicit period
            // or complete written date resolves the first one.
            if dimension(tail) != nil { return true }
            guard !plain else { return false }
            if namedDate(near: tail) != nil { return true }
            var next = Clock(rest: tail)
            guard next.time(short: true) else { return false }
            let suffix = dropLeadingSpace(next.rest)
            return [4, 3, 2].contains { count in
                let marker = suffix.prefix(count)
                return kind(marker) != nil && suffix[marker.endIndex...].first.map(isWord) != true
            }
        }
        func value(_ start: String.Index, _ finish: String.Index, _ tag: Period?) -> Value? {
            // Retain punctuation that belongs to a recognized time
            // zone. Do not cross a line or tab into another field.
            let tail = text[finish...]
            var rest = dropLeadingSpace(tail.first == "," ? tail.dropFirst() : tail)
            if space(rest.first) { rest = rest.dropFirst() }
            let close: Character? = rest.first == "(" ? ")" : rest.first == "[" ? "]" : nil
            if close != nil { rest = rest.dropFirst() }
            var bound = finish
            if rest.startIndex > finish, let zone = zoneName(rest, allowingCode: matchingZone) {
                var end = zone.endIndex
                var offset = Clock(rest: text[end...])
                if offset.offset(short: true), offset.rest.first.map({ isWord($0) || $0 == ":" }) != true {
                    end = offset.rest.startIndex
                }
                if close == nil { bound = end }
                else if text[end...].first == close { bound = text.index(after: end) }
            }
            if bound == finish && space(text[..<start].last) {
                let before = dropTrailingSpace(text[..<start])
                let word = before.suffix(9)
                let last = word.lastIndex { !isWord($0) }.map { word.index(after: $0) } ?? word.startIndex
                if let zone = zoneName(word[last...], allowingCode: matchingZone), text[..<last].last.map(isWord) != true {
                    return Value(kind: .clock(tag, zone), number: digits, range: last..<finish)
                }
            }
            guard tag != nil || bound != finish else { return nil }
            return Value(kind: .clock(tag, text[finish..<bound]), number: digits, range: start..<bound)
        }
        let left = dropTrailingSpace(text[..<digits.startIndex])
        let right = dropLeadingSpace(text[end...])
        if (1...12).contains(n) {
            for length in [4, 3, 2] {
                let prefix = left.suffix(length), suffix = right.prefix(length)
                if !plain, let tag = kind(prefix) {
                    let before = text[..<prefix.startIndex]
                    if before.last.map({ isWord($0) || $0 == "." }) == true { continue }
                    if dropTrailingSpace(before).last?.unicodeScalars.first.map(isDigit) == true {
                        guard space(before.last), isChinesePeriod(prefix), endsChineseClock(text[end...]) else { continue }
                    }
                    if !han && text[end...].first.map(isWord) == true { return nil }
                    return value(prefix.startIndex, end, tag)
                }
                if !han, let tag = kind(suffix), !isChinesePeriod(suffix) {
                    let after = text[suffix.endIndex...]
                    let field = dropLeadingSpace(after)
                    if text[..<digits.startIndex].last.map({ isWord($0) || $0 == "." }) == true ||
                        after.first.map(isWord) == true || after.first == "@" || (!paired && plain && after.first == "\t") ||
                        (after.first == "." && after.dropFirst().first.map(isWord) == true) ||
                        (!paired && field.first?.isNumber == true && !continuesWithField(field)) { continue }
                    return value(digits.startIndex, suffix.endIndex, tag)
                }
            }
        }
        guard !plain, !han, text[..<digits.startIndex].last.map(isWord) != true else { return nil }
        return value(digits.startIndex, end, nil)
    }

    // A unit-like identifier such as kg_12 is one token. Leave a shared
    // index outside the edit only when the preceding reading stays put.
    private static func unitIndex(_ edit: Substring) -> Substring? {
        guard edit.utf8.count <= 64, edit.utf8.contains(95), let i = edit.firstIndex(of: "_"),
              measurementNames.contains(dropLeadingSpace(edit[..<i])),
              dropTrailingSpace(edit.base[..<edit.startIndex]).unicodeScalars.last.map(isDigit) == true
        else { return nil }
        let digits = edit[edit.index(after: i)...], tail = edit.base[edit.endIndex...]
        guard !digits.isEmpty, digits.unicodeScalars.allSatisfy(isDigit),
              tail.first.map({ $0.isWhitespace || $0.isPunctuation && $0 != ":" }) != false,
              unitBoundary(tail) else { return nil }
        return edit[i...]
    }

    // Used only to verify whole rows. A name like 毫克 need not
    // identify a change of scale by itself in arbitrary prose.
    static func isReadingUnit(_ suffix: Substring) -> Bool {
        guard suffix.utf8.count <= 16 else { return false }
        let name = suffix.drop(while: space)
        return isMeasurementUnit(name) || isCurrencyUnit(name)
    }

    private static func isMeasurementUnit(_ name: Substring) -> Bool {
        capacityName(name) != nil || measurementNames.contains(name) || name == "毫克"
    }

    private static let measurementNames: Set<Substring> = [
        "°C", "°F", "℃", "℉", "µm", "μm", "mm", "cm", "m", "km", "mi", "ft", "m²", "ft²", "m³", "ft³",
        "px", "pt", "pixel", "pixels", "point", "points", "inch", "inches", "foot", "feet",
        "kilogram", "kilograms", "pound", "pounds",
        "kg", "lb", "g", "mg", "µg", "μg", "L", "mL", "ml", "s", "min", "mins", "h", "W", "kW", "Wh", "kWh",
        "KB", "MB", "GB", "TB", "KiB", "MiB", "GiB", "TiB", "Mbps", "Gbps",
        "千米", "千码", "千碼", "米", "厘米", "毫米", "英里", "公里", "毫升", "公升", "升", "千克", "公斤",
        "克", "斤", "磅", "吨", "噸",
        "秒", "分钟", "分鐘", "小时", "小時", "天"
    ]

    private static func measurement(at digits: Substring, in edit: Substring, includesSign: Bool = false) -> Value? {
        let text = digits.base
        // Permit a grouped amount such as 1,250.00 but not a date,
        // version number or identifier.
        let amount = includesSign ? digits.dropFirst() : digits
        let separators = amount.filter { !$0.isNumber }
        if !separators.isEmpty {
            guard let first = separators.first, ".,．，٫٬’'\u{202f}\u{a0}".contains(first) else { return nil }
            if separators.count > 1 {
                let parts = amount.split { !$0.isNumber }
                guard first != "．", first != "٫", let leading = parts.first, leading.count <= 3,
                      parts.count == separators.count + 1, let last = separators.last,
                      separators.dropLast().allSatisfy({ $0 == first }),
                      parts.dropFirst().dropLast().allSatisfy({ $0.count == 3 }),
                      last == first ? parts.last?.count == 3 : ".,．٫".contains(last)
                else { return nil }
            }
        }
        let head = dropTrailingSpace(text[..<digits.startIndex])
        var start = digits.startIndex
        if head.last?.unicodeScalars.first?.properties.generalCategory == .currencySymbol {
            start = head.index(before: head.endIndex)
            if head.last == "$" {
                let before = head[..<start]
                for n in [2, 1] {
                    let code = before.suffix(n)
                    if dollarPrefix(code), text[..<code.startIndex].last.map(isWord) != true {
                        start = code.startIndex
                        break
                    }
                }
            }
        } else if endsInCurrency(head) {
            start = head.suffix(currencyName(head.suffix(3)) ? 3 : 2).startIndex
        } else {
            let code = head.suffix(3)
            if code.utf8.count == 3, currencyCodes.contains(String(code)),
               text[..<code.startIndex].last.map(isWord) != true { start = code.startIndex }
        }
        let prefix = start < digits.startIndex
        if let sign = text[..<start].last, "+-−".contains(sign) {
            start = text.index(before: start)
            if let prior = text[..<start].last, isWord(prior) || ")]".contains(prior) { return nil }
        }
        if !prefix, let prior = text[..<start].last, isWord(prior) || "./-".contains(prior) { return nil }
        let label = dropLeadingSpace(text[digits.endIndex...])
        let name: Substring
        if label.first?.unicodeScalars.first?.properties.generalCategory == .currencySymbol,
           dropLeadingSpace(label.dropFirst()).first?.isNumber != true { name = label.prefix(1) }
        else if label.first == "°" {
            let next = label.dropFirst().first
            name = label.prefix(next == "C" || next == "F" ? 2 : 1)
        }
        else if label.first == "℃" || label.first == "℉" { name = label.prefix(1) }
        else if label.prefix(3) == "per", space(label.dropFirst(3).first) { name = label.prefix(0) }
        else {
            let word = unitName(label)
            // In Han script there may be no space between a currency
            // or measurement and a following verb. Only take an exact
            // unit next to the digits, never the ending of a long word.
            if word.first?.isASCII == false {
                let two = word.prefix(2), three = word.prefix(3)
                if currencyName(three) { name = three }
                else if isCurrencyUnit(two) || ["千米", "千码", "千碼", "厘米", "毫米", "英里", "公里", "毫升",
                                                   "公升", "千克", "公斤", "分钟", "分鐘", "小时", "小時"].contains(two) {
                    name = two
                } else if let unit = word.first, "克斤磅吨噸".contains(unit),
                          word.prefix(1).endIndex >= edit.endIndex {
                    // A shared product name can follow a weight without a space.
                    // A changed word such as 克服 or 磅礴 must stay intact.
                    name = word.prefix(1)
                } else { name = word }
            } else { name = word }
        }
        var end = name.isEmpty ? digits.endIndex : name.endIndex
        let currency = prefix || isCurrencyUnit(name)
            || name.first?.unicodeScalars.first?.properties.generalCategory == .currencySymbol
        let separator = dropLeadingSpace(text[end...])
        var rate = false
        if let first = separator.first, first == "/" || first == "／" || (separator.prefix(3) == "per" && space(separator.dropFirst(3).first)) {
            let tail = dropLeadingSpace(separator.dropFirst(first == "p" ? 3 : 1))
            let unit = unitName(tail)
            if !unit.isEmpty, bindsUnit(unit, to: text[digits.startIndex..<end]) {
                end = unit.endIndex
                rate = true
            } else if separator.startIndex == end && tail.first?.unicodeScalars.first?.properties.generalCategory != .currencySymbol {
                return nil
            }
        }
        var kind: Kind = currency ? .price : .measure
        if !rate, currency {
            if prefix { end = digits.endIndex }
        } else if !rate && !measurementNames.contains(name) {
            guard capacityName(name) != nil else { return nil }
            if name == "gal" || name == "l" {
                let next = text[end...].drop(while: space)
                if next.first?.isLetter == true && next.prefix(3) != "of " { return nil }
            }
            kind = .pairedVolume
        }
        guard unitBoundary(text[end...]) else { return nil }
        return Value(kind: kind, number: digits, range: start..<end)
    }
}
