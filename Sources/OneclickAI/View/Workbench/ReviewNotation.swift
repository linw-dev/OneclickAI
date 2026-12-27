import Foundation
import OneclickReview

// Display-only excerpts. Keep the full draft, selectable detail, pasteboard,
// saved file and TextKit ranges byte-for-byte independent of these labels.
extension DraftReviewSheet {
    struct Excerpt {
        let visible: String
        var mark: String?
        var spoken: String { mark ?? visible }
    }

    struct Excerpts {
        let original: Excerpt
        let proposed: Excerpt
    }

    private static func code(_ scalar: Unicode.Scalar) -> String {
        String(format: "U+%04X", scalar.value)
    }

    private static func invisible(_ scalar: Unicode.Scalar) -> Bool {
        scalar.properties.isDefaultIgnorableCodePoint || scalar.properties.generalCategory == .control
    }

    // Join controls, emoji tags and variation selectors can be meaningful
    // parts of a visible character. Keep the whole character intact.
    private static func shapesText(_ scalar: Unicode.Scalar) -> Bool {
        scalar.properties.isJoinControl || scalar.properties.isVariationSelector ||
            (0xe0020...0xe007f).contains(scalar.value)
    }

    private static func describe(_ c: Character) -> String? {
        if c.isASCII, let byte = c.asciiValue, byte >= 32 && byte < 127 { return nil }
        func summary() -> String {
            // A single grapheme can fill the entire file. Keep its scale
            // visible without asking VoiceOver or layout to handle 128 KiB.
            let start = c.unicodeScalars.prefix(2).map(code).joined(separator: " ")
            return "⟨\(start)… × \(c.unicodeScalars.count)⟩"
        }
        if c.utf8.count > 128 { return summary() }
        let scalars = c.unicodeScalars
        guard scalars.contains(where: invisible) else { return nil }
        let shaped = scalars.contains { !invisible($0) }
        var label = ""
        for scalar in scalars {
            if invisible(scalar) && !(shaped && shapesText(scalar)) {
                label += "⟨" + code(scalar) + "⟩"
            } else {
                label.unicodeScalars.append(scalar)
            }
            if label.utf8.count > 128 { return summary() }
        }
        return label
    }

    static func excerpts(_ edit: DraftReview.Edit, offset: Int) -> Excerpts {
        func labels(_ old: String, _ new: String) -> Excerpts {
            var before = Excerpt(visible: old, mark: spokenMark(edit.original, offset: offset, visible: old))
            var after = Excerpt(visible: new, mark: spokenMark(edit.proposed, offset: offset, visible: new))
            // A draft can literally say “No text here” or “Space count 1”.
            // Resolve this collision after localization, on both controls.
            if before.spoken == after.spoken {
                if before.mark == nil { before.mark = tr("文字「\(old)」") }
                else if after.mark == nil { after.mark = tr("文字「\(new)」") }
                else {
                    before.mark = nil
                    after.mark = nil
                }
            }
            return Excerpts(original: before, proposed: after)
        }
        let old = visible(edit.original, offset: offset)
        let new = visible(edit.proposed, offset: offset)
        // A real middle dot can look like a space marker, and Swift equality
        // folds canonical spellings. Identify the first differing scalar on
        // both sides. Also disambiguate an otherwise invisible joiner edit.
        let collision = old == new
        if !collision {
            guard old.unicodeScalars.contains(where: invisible) || new.unicodeScalars.contains(where: invisible),
                  old.unicodeScalars.lazy.filter({ !invisible($0) })
                    .elementsEqual(new.unicodeScalars.lazy.filter({ !invisible($0) }))
            else { return labels(old, new) }
        }
        let a = edit.original.unicodeScalars, b = edit.proposed.unicodeScalars
        var i = a.startIndex, j = b.startIndex
        while i < a.endIndex, j < b.endIndex, a[i] == b[j] {
            a.formIndex(after: &i)
            b.formIndex(after: &j)
        }
        func name(_ value: String, _ scalar: Unicode.Scalar?) -> String {
            guard let scalar, collision || invisible(scalar) else { return value }
            return "⟨" + code(scalar) + "⟩ " + value
        }
        return labels(name(old, i == a.endIndex ? nil : a[i]), name(new, j == b.endIndex ? nil : b[j]))
    }

    /// Trim at word boundaries where possible. Ellipses belong only to the list.
    static func snippet(_ context: Substring, length: Int, leading: Bool) -> String {
        guard length > 0 else { return "" }
        // Do not let invisible formatting in unchanged context reverse or
        // obscure the actual edit. Joined emoji still render as a unit.
        func clean(_ part: Substring) -> String? {
            guard part.utf8.count <= 120,
                  part.allSatisfy({ c in describe(c).map { $0 == String(c) } ?? true }) else { return nil }
            return String(part)
        }
        guard context.count > length else { return clean(context) ?? "…" }
        var part = leading ? context.suffix(length) : context.prefix(length)
        let edge = leading ? part.first : part.last
        if let edge, edge.isASCII && (edge.isLetter || edge.isNumber) {
            if leading, let start = part.firstIndex(where: \.isWhitespace) {
                part = part[start...]
            } else if !leading, let end = part.lastIndex(where: \.isWhitespace) {
                part = part[..<end]
            }
        }
        guard let text = clean(part) else { return "…" }
        return leading ? "…" + text : text + "…"
    }

    private static let fragmentLimit = 48

    /// The full count matters when two different runs would both truncate to
    /// the same row of dots. Keep this description out of the selectable text.
    static func whitespaceRun(_ value: Substring) -> String? {
        guard let (first, count) = DraftReviewSession.uniformSpacing(value) else { return nil }
        if first.utf8.count > 128 { return nil }
        switch first {
        case " ": return tr("空格数 \(count)")
        case "\t": return tr("制表符数 \(count)")
        case "\u{a0}": return tr("不换行空格数 \(count)")
        case "\r\n", "\n", "\r":
            let kind = first == "\r\n" ? "CRLF" : (first == "\n" ? "LF" : "CR")
            return tr("\(kind) 换行数 \(count)")
        default: return "\(whitespaceMark(first)) × \(count)"
        }
    }

    private static func spokenMark(_ value: Substring, offset: Int, visible: String) -> String? {
        if value.isEmpty { return tr("此处没有文本") }
        guard value.first?.isWhitespace == true else { return nil }
        if let run = whitespaceRun(value) { return run }

        // Punctuation can be silent. Name short mixed runs in reading order.
        // A shared indent of four or more characters already has an offset.
        let change = String.Index(utf16Offset: offset, in: value)
        let start = value[..<change].suffix(1).startIndex
        var sample = value[start...].prefix(4)
        guard sample.allSatisfy(\.isWhitespace) else { return nil }
        let clipped = sample.endIndex != value.endIndex
        var parts = [String]()
        while let first = sample.first {
            let run = sample.prefix { $0 == first }
            guard let name = whitespaceRun(run) else { return nil }
            parts.append(name)
            sample = sample[run.endIndex...]
        }
        let names = parts.joined(separator: ", ")
        if !clipped && start == value.startIndex { return names }
        let excerpt = tr("空白片段 \(names)")
        // Keep a short marked suffix or any actual words. Don't append a
        // row of punctuation after describing the start of a long run.
        if clipped, value[start...].prefix(fragmentLimit).allSatisfy(\.isWhitespace) { return excerpt }
        return excerpt + " " + visible
    }

    private static func whitespaceMark(_ character: Character) -> String {
        switch character {
        case " ": return "·"
        case "\t": return "⇥"
        case "\r\n": return "␍↵"
        case "\r": return "⟨CR⟩"
        case "\n": return "↵"
        case "\u{a0}": return "⟨NBSP⟩"
        default:
            let scalars = character.unicodeScalars
            let sample = scalars.prefix(8).map(code).joined(separator: " ")
            return scalars.count > 8 ? "\(sample)… × \(scalars.count)" : sample
        }
    }

    /// Whitespace markers are presentation only. Saving and copying use the
    /// exact accepted slices, including tabs and original line endings.
    static func visible(_ value: Substring, offset: Int = 0) -> String {
        if value.isEmpty { return "∅" }
        var text = ""
        var fragment = value
        if offset > 0 {
            if let run = whitespaceRun(value) { return run }
            let change = String.Index(utf16Offset: offset, in: value)
            let context = value.first?.isWhitespace == true ? 1 : 4
            fragment = value[value[..<change].suffix(context).startIndex...]
            text = "…"
        }
        if let scalar = value.unicodeScalars.first, !scalar.properties.isWhitespace,
           invisible(scalar), value.utf8.count > 3 * scalar.utf8.count,
           value.unicodeScalars.allSatisfy({ $0 == scalar }) {
            return "⟨\(code(scalar))⟩ × \(value.utf8.count / scalar.utf8.count)"
        }
        let sample = fragment.prefix(fragmentLimit)
        let spaces = sample.allSatisfy(\.isWhitespace)
        if offset == 0, spaces, sample.count > 8, let summary = whitespaceRun(value) { return summary }
        // A 48-character sample can expand into thousands of spoken
        // symbols. Budget the rendered characters separately from bytes
        // so 48 ordinary emoji still fit without splitting a grapheme.
        var remaining = 144
        for character in sample {
            let label: String
            if character.isWhitespace && character.utf8.count <= 128 {
                label = spaces || character != " " ? whitespaceMark(character) : " "
            } else {
                label = describe(character) ?? String(character)
            }
            remaining -= label.count
            if remaining < 0 || text.utf8.count + label.utf8.count > 1536 { return text + "…" }
            text += label
        }
        if sample.endIndex != value.endIndex { text += "…" }
        return text
    }
}
