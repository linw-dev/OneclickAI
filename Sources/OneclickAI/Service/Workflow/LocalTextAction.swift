import Foundation

/// Deterministic tools that never construct a network request.
enum LocalTextAction: String, CaseIterable, Identifiable, Sendable {
    case joinLines, uniqueLines, cleanSpacing, formatJSON

    var id: Self { self }

    var title: String {
        switch self {
        case .joinLines: "修复断行"
        case .uniqueLines: "逐行去重"
        case .cleanSpacing: "整理空格"
        case .formatJSON: "格式化 JSON"
        }
    }

    var icon: String {
        switch self {
        case .joinLines: "text.alignleft"
        case .uniqueLines: "list.bullet"
        case .cleanSpacing: "textformat.size"
        case .formatJSON: "curlybraces"
        }
    }

    var example: String {
        switch self {
        case .joinLines:
            """
            周五的设计评审改到下午三点，地点
            仍在一楼玻璃会议室。请在会前把
            最新的原型发给参会同事。

            Please share the updated prototype
            before Friday’s design review.
            """
        case .uniqueLines:
            "访谈提纲\n原型评审\n用户测试\n访谈提纲\n发布说明\n原型评审"
        case .cleanSpacing:
            "   Sprint   08     /   Release notes  \n\n   已完成    搜索排序、键盘导航   和   暗色模式。   "
        case .formatJSON:
            #"{"project":"OneclickAI","platform":"macOS","steps":["Select","Transform","Review"],"local":true}"#
        }
    }

    func transform(_ input: String) throws -> String {
        guard !input.isEmpty else { return "" }
        if self == .formatJSON { return try Self.prettyJSON(input) }
        let lines = input.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        switch self {
        case .joinLines:
            var result = ""
            var paragraphBreak = false
            for (i, line) in lines.enumerated() {
                if i.isMultiple(of: 256) { try Task.checkCancellation() }
                let next = line.trimmingCharacters(in: .whitespaces)
                guard !next.isEmpty else {
                    paragraphBreak = true
                    continue
                }
                if let last = result.last, let first = next.first {
                    if paragraphBreak { result.append("\n\n") }
                    else if Self.isListItem(next) { result.append("\n") }
                    else if Self.needsSeparator(last, first) { result.append(" ") }
                }
                result.append(next)
                paragraphBreak = false
            }
            return result
        case .uniqueLines:
            var seen = Set<Substring>()
            return lines.filter { seen.insert($0).inserted }.joined(separator: "\n")
        case .cleanSpacing:
            return lines.map { line in
                line.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            }.joined(separator: "\n")
        case .formatJSON:
            return try Self.prettyJSON(input)
        }
    }

    private static func isListItem(_ line: String) -> Bool {
        if ["- ", "* ", "• ", "☐ ", "‣ "].contains(where: line.hasPrefix) { return true }
        let number = line.prefix(while: \.isNumber)
        guard !number.isEmpty else { return false }
        let rest = line.dropFirst(number.count)
        return rest.hasPrefix(". ") || rest.hasPrefix(") ") || rest.hasPrefix("、")
    }

    private static func needsSeparator(_ last: Character, _ first: Character) -> Bool {
        if "-/—（「《【".contains(last) || ".,!?;:，。！？；：、）」》】".contains(first) { return false }
        func isCJK(_ character: Character) -> Bool {
            guard let code = character.unicodeScalars.first?.value else { return false }
            switch code {
            case 0x2E80...0x9FFF, 0xAC00...0xD7AF, 0xF900...0xFAFF, 0xFF00...0xFFEF, 0x20000...0x323AF: return true
            default: return false
            }
        }
        return !isCJK(last) && !isCJK(first)
    }

    /// Validate with Foundation, then change only insignificant whitespace.
    /// Re-encoding would reorder keys and could round large JSON numbers.
    private static func prettyJSON(_ input: String) throws -> String {
        guard (try? JSONSerialization.jsonObject(with: Data(input.utf8), options: [.fragmentsAllowed])) != nil else {
            throw AIServiceError.message("JSON 格式有误，请检查引号、逗号和括号。")
        }
        // JSON's structural characters are ASCII bytes. Character iteration would
        // combine an opening quote and a leading combining mark into a single token.
        var output = [UInt8]()
        output.reserveCapacity(input.utf8.count)
        var depth = 0
        var quoted = false
        var escaped = false
        var previous: UInt8 = 0
        let space = UInt8(ascii: " ")
        let quote = UInt8(ascii: "\"")
        let comma = UInt8(ascii: ",")
        for (offset, byte) in input.utf8.enumerated() {
            if offset.isMultiple(of: 16_384) { try Task.checkCancellation() }
            if quoted {
                output.append(byte)
                if escaped { escaped = false }
                else if byte == UInt8(ascii: "\\") { escaped = true }
                else if byte == quote { quoted = false }
                previous = byte
                continue
            }
            if byte <= space { continue }
            let opens = previous == UInt8(ascii: "{") || previous == UInt8(ascii: "[")
            let closes = byte == UInt8(ascii: "}") || byte == UInt8(ascii: "]")
            if closes {
                guard depth > 0, previous != comma else {
                    throw AIServiceError.message("请移除 JSON 末尾多余的逗号。")
                }
                depth -= 1
            }
            if (opens && !closes) || previous == comma || (closes && !opens) {
                output.append(10)
                output.append(contentsOf: repeatElement(space, count: depth * 2))
            }
            output.append(byte)
            if byte == UInt8(ascii: "{") || byte == UInt8(ascii: "[") { depth += 1 }
            if byte == UInt8(ascii: ":") { output.append(space) }
            if byte == quote { quoted = true }
            previous = byte
        }
        return String(decoding: output, as: UTF8.self)
    }
}
