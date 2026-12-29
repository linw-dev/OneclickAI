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
        // Editor positions use consecutive digits regardless of grouping preferences.
        return tr("JSON 第 \(String(line)) 行，第 \(String(column)) 列 · \(hint)")
    }
}
