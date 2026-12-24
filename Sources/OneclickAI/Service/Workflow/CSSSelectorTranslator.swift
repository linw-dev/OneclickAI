import Foundation

enum CSSSelectorTranslator {
    private enum Relation {
        case descendant
        case child
    }

    private struct Step {
        let relation: Relation
        let selector: String
    }

    static func translateToXPath(_ selector: String) throws -> String {
        let trimmedSelector = selector.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSelector.isEmpty else {
            throw AIServiceError.message(tr("CSS 选择器不能为空"))
        }

        let steps = try tokenize(trimmedSelector)
        guard !steps.isEmpty else {
            throw AIServiceError.message(tr("CSS 选择器不能为空"))
        }

        var xpath = ""
        for (index, step) in steps.enumerated() {
            let segment = try translateSimpleSelector(step.selector)
            if index == 0 {
                xpath = "//\(segment)"
            } else {
                xpath += step.relation == .child ? "/\(segment)" : "//\(segment)"
            }
        }
        return xpath
    }

    private static func tokenize(_ selector: String) throws -> [Step] {
        var steps: [Step] = []
        var current = ""
        var nextRelation: Relation = .descendant
        var bracketDepth = 0
        var quote: Character?

        func flushCurrent() {
            let trimmed = current.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            steps.append(.init(relation: nextRelation, selector: trimmed))
            // A child combinator only applies to the next nonempty selector.
            nextRelation = .descendant
            current = ""
        }

        for character in selector {
            if let currentQuote = quote {
                current.append(character)
                if character == currentQuote {
                    quote = nil
                }
                continue
            }

            switch character {
            case "'", "\"":
                quote = character
                current.append(character)
            case "[":
                bracketDepth += 1
                current.append(character)
            case "]":
                bracketDepth = max(0, bracketDepth - 1)
                current.append(character)
            case ">" where bracketDepth == 0:
                flushCurrent()
                guard !steps.isEmpty, nextRelation != .child else {
                    throw AIServiceError.message(tr("暂不支持的 CSS 选择器语法：\(selector)"))
                }
                nextRelation = .child
            default:
                if character.isWhitespace, bracketDepth == 0 {
                    flushCurrent()
                } else {
                    current.append(character)
                }
            }
        }

        flushCurrent()
        guard nextRelation != .child else {
            throw AIServiceError.message(tr("暂不支持的 CSS 选择器语法：\(selector)"))
        }
        return steps
    }

    private static func translateSimpleSelector(_ selector: String) throws -> String {
        var scanner = selector[...]
        var tag = "*"
        var predicates: [String] = []

        if let first = scanner.first, first != ".", first != "#", first != "[" {
            let tagText = consume(
                while: { character in
                    character != "." && character != "#" && character != "["
                },
                from: &scanner
            )
            if !tagText.isEmpty {
                tag = tagText
            }
        }

        while let first = scanner.first {
            switch first {
            case ".":
                scanner.removeFirst()
                let className = consumeIdentifier(from: &scanner)
                guard !className.isEmpty else {
                    throw AIServiceError.message(tr("CSS 选择器中的 class 不能为空"))
                }
                predicates.append(
                    "contains(concat(' ', normalize-space(@class), ' '), \(escapeForXPathLiteral(" \(className) ")))"
                )
            case "#":
                scanner.removeFirst()
                let identifier = consumeIdentifier(from: &scanner)
                guard !identifier.isEmpty else {
                    throw AIServiceError.message(tr("CSS 选择器中的 id 不能为空"))
                }
                predicates.append("@id=\(escapeForXPathLiteral(identifier))")
            case "[":
                let attributeSelector = try consumeAttributeSelector(from: &scanner)
                predicates.append(attributeSelector)
            default:
                throw AIServiceError.message(tr("暂不支持的 CSS 选择器语法：\(selector)"))
            }
        }

        if predicates.isEmpty {
            return tag
        }
        return "\(tag)[\(predicates.joined(separator: " and "))]"
    }

    private static func consumeIdentifier(from scanner: inout Substring) -> String {
        consume(
            while: { character in
                character.isLetter || character.isNumber || character == "-" || character == "_" || character == ":"
            },
            from: &scanner
        )
    }

    private static func consumeAttributeSelector(from scanner: inout Substring) throws -> String {
        guard scanner.first == "[" else {
            throw AIServiceError.message(tr("CSS 属性选择器格式错误"))
        }
        scanner.removeFirst()

        let attributeName = consumeIdentifier(from: &scanner)
        guard !attributeName.isEmpty else {
            throw AIServiceError.message(tr("CSS 属性选择器缺少属性名"))
        }

        while scanner.first?.isWhitespace == true {
            scanner.removeFirst()
        }

        guard let first = scanner.first else {
            throw AIServiceError.message(tr("CSS 属性选择器未闭合"))
        }

        if first == "]" {
            scanner.removeFirst()
            return "@\(attributeName)"
        }

        guard first == "=" else {
            throw AIServiceError.message(tr("当前仅支持 `[attr]` 或 `[attr=value]` 形式的 CSS 选择器"))
        }
        scanner.removeFirst()

        while scanner.first?.isWhitespace == true {
            scanner.removeFirst()
        }

        guard let value = try consumeAttributeValue(from: &scanner) else {
            throw AIServiceError.message(tr("CSS 属性选择器缺少属性值"))
        }

        while scanner.first?.isWhitespace == true {
            scanner.removeFirst()
        }

        guard scanner.first == "]" else {
            throw AIServiceError.message(tr("CSS 属性选择器未闭合"))
        }
        scanner.removeFirst()
        return "@\(attributeName)=\(escapeForXPathLiteral(value))"
    }

    private static func consumeAttributeValue(from scanner: inout Substring) throws -> String? {
        guard let first = scanner.first else { return nil }
        if first == "'" || first == "\"" {
            scanner.removeFirst()
            var result = ""
            while let character = scanner.first {
                scanner.removeFirst()
                if character == first {
                    return result
                }
                result.append(character)
            }
            throw AIServiceError.message(tr("CSS 属性选择器中的引号未闭合"))
        }

        return consume(
            while: { !$0.isWhitespace && $0 != "]" },
            from: &scanner
        )
    }

    private static func consume(
        while predicate: (Character) -> Bool,
        from scanner: inout Substring
    ) -> String {
        var result = ""
        while let character = scanner.first, predicate(character) {
            scanner.removeFirst()
            result.append(character)
        }
        return result
    }

    private static func escapeForXPathLiteral(_ text: String) -> String {
        if !text.contains("'") {
            return "'\(text)'"
        }
        if !text.contains("\"") {
            return "\"\(text)\""
        }

        let parts = text.split(separator: "'", omittingEmptySubsequences: false).map { "'\($0)'" }
        return "concat(\(parts.joined(separator: ", \"'\", ")))"
    }
}
