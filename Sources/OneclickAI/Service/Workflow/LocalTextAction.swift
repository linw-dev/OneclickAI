import Foundation
import OneclickCore

typealias LocalTextAction = TextTool

extension TextTool {
    var title: String {
        switch self {
        case .joinLines: tr("修复断行")
        case .uniqueLines: tr("逐行去重")
        case .cleanSpacing: tr("整理空格")
        case .formatJSON: tr("格式化 JSON")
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
            tr("""
            周五的设计评审改到下午三点，地点
            仍在一楼玻璃会议室。请在会前把
            最新的原型发给参会同事。

            Please share the updated prototype
            before Friday’s design review.
            """)
        case .uniqueLines:
            tr("访谈提纲\n原型评审\n用户测试\n访谈提纲\n发布说明\n原型评审")
        case .cleanSpacing:
            tr("   Sprint   08     /   Release notes  \n\n   已完成    搜索排序、键盘导航   和   暗色模式。   ")
        case .formatJSON:
            #"{"project":"OneclickAI","platform":"macOS","steps":["Select","Transform","Review"],"local":true}"#
        }
    }

    func transform(_ input: String) throws -> String {
        guard !input.isEmpty else { return "" }
        do {
            return try apply(to: input)
        } catch let issue as JSONIssue {
            throw AIServiceError.message(issue.userMessage)
        }
    }
}

extension JSONIssue {
    /// Convert the formatter's grapheme position to a TextKit UTF-16 range.
    /// For a trailing comma the parser points at the closing bracket, so
    /// select the comma itself, including when whitespace follows it.
    func selection(in text: String) async -> NSRange? {
        var row = 1
        var col = 1
        var previous: String.Index?
        for index in text.indices {
            if row == line && col == column {
                if reason == .trailingComma, let previous, text[previous] == "," {
                    return NSRange(previous..<text.index(after: previous), in: text)
                }
                if reason == .value, text[index].isLetter {
                    let token = text[index...].prefix { $0.isLetter || $0.isNumber || $0 == "_" }
                    return NSRange(token.startIndex..<token.endIndex, in: text)
                }
                return NSRange(index..<text.index(after: index), in: text)
            }
            let character = text[index]
            if !character.isWhitespace { previous = index }
            if character.isNewline { row += 1; col = 1 } else { col += 1 }
        }
        guard row == line && col == column else { return nil }
        return NSRange(location: text.utf16.count, length: 0)
    }

    var userMessage: String {
        let hint = switch reason {
        case .value: tr("请填写有效的 JSON 值")
        case .key: tr("属性名要用双引号包围")
        case .colon: tr("属性名后需要冒号")
        case .separator: tr("缺少逗号或配对的右括号")
        case .trailingComma: tr("请删除末尾多余的逗号")
        case .trailingInput: tr("JSON 结束后还有其他内容")
        case .string: tr("请检查字符串引号和换行转义")
        case .escape: tr("请检查转义字符或 Unicode 代理对")
        case .number: tr("数字格式有误")
        case .depth: tr("嵌套超过 512 层")
        case .expansion: tr("缩进新增空白超过 64 MiB，请分段处理")
        }
        return tr("JSON 第 \(line) 行，第 \(column) 列 · \(hint)")
    }
}
