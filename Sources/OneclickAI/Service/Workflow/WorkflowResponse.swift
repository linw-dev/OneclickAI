import Foundation

enum WorkflowResponsePayload {
    case json(Any, rawText: String)
    case plainText(WorkflowTextResponse)

    static func parseJSON(from data: Data) throws -> Self {
        let value = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        // Replaying the source must preserve quotes, escapes and number spelling.
        // Only infer the encoding after Foundation has accepted the JSON.
        guard let source = String(data: data, encoding: jsonEncoding(data)) else {
            throw AIServiceError.invalidResponse
        }
        return .json(value, rawText: source)
    }

    private static func jsonEncoding(_ data: Data) -> String.Encoding {
        // Without a BOM, the first token or whitespace is ASCII. Its zero
        // bytes distinguish UTF-16 and UTF-32 even for all-ASCII documents.
        if data.starts(with: [0xff, 0xfe, 0, 0]) || data.starts(with: [0, 0, 0xfe, 0xff]) { return .utf32 }
        if data.starts(with: [0xff, 0xfe]) || data.starts(with: [0xfe, 0xff]) { return .utf16 }
        if data.starts(with: [0, 0]) { return .utf32BigEndian }
        if data.first == 0 { return .utf16BigEndian }
        if data.dropFirst().starts(with: [0, 0, 0]) { return .utf32LittleEndian }
        if data.dropFirst().first == 0 { return .utf16LittleEndian }
        return .utf8
    }

    var rawText: String {
        switch self {
        case .json(_, let rawText):
            return rawText
        case .plainText(let text):
            return text.raw
        }
    }

    func projectedOutputString(
        path: String,
        extractionMode: CustomWorkflowTextExtractionMode,
        fallbackValue: String? = nil,
        fallbackLabel: String,
        prettyPrintedObjects: Bool = true
    ) throws -> String {
        switch self {
        case .json(let responseObject, _):
            let trimmedPath = path.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedPath.isEmpty {
                if let fallbackValue {
                    return fallbackValue
                }
                return try ResponseProjector.stringify(responseObject, prettyPrinted: prettyPrintedObjects)
            }

            guard let value = try ResponseProjector.value(at: trimmedPath, in: responseObject) else {
                throw AIServiceError.message(tr("未在工作流响应中找到\(fallbackLabel)：\(trimmedPath)"))
            }
            return try ResponseProjector.stringify(value, prettyPrinted: prettyPrintedObjects)

        case .plainText(let text):
            let trimmedPath = path.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedPath.isEmpty else {
                return fallbackValue ?? text.raw
            }
            guard let value = try text.extract(
                expression: trimmedPath,
                mode: extractionMode,
                label: fallbackLabel
            ) else { throw AIServiceError.message(tr("未在纯文本响应中匹配到\(fallbackLabel)")) }
            return value
        }
    }

    func extractOptionalString(
        path: String,
        extractionMode: CustomWorkflowTextExtractionMode,
        prettyPrintedObjects: Bool
    ) throws -> String? {
        switch self {
        case .json(let responseObject, _):
            let trimmedPath = path.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedPath.isEmpty else { return nil }
            guard let value = try ResponseProjector.value(at: trimmedPath, in: responseObject) else { return nil }
            return try ResponseProjector.stringify(value, prettyPrinted: prettyPrintedObjects)
        case .plainText(let text):
            // Full-text mode hides the extraction fields. A saved error path
            // from a previous mode must not turn every response into an error.
            guard extractionMode != .fullText else { return nil }
            let trimmedPath = path.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedPath.isEmpty else { return nil }
            return try text.extract(
                expression: trimmedPath,
                mode: extractionMode,
                label: tr("错误字段")
            )
        }
    }
}

/// Scoped to one projection. A workflow with three HTML selectors parses
/// its response once and discards the DOM as soon as all fields are read.
final class WorkflowTextResponse {
    let raw: String
    private var markup: XMLDocument?

    init(_ text: String) { raw = text }

    func extract(
        expression: String,
        mode: CustomWorkflowTextExtractionMode,
        label: String
    ) throws -> String? {
        switch mode {
        case .fullText:
            return raw
        case .regex:
            return try Self.extractWithRegex(from: raw, pattern: expression, label: label)
        case .cssSelector:
            let xpath = try CSSSelectorTranslator.translateToXPath(expression)
            return try extractWithXPath(expression: xpath, sourceDescription: tr("CSS 选择器"))
        case .xpath:
            return try extractWithXPath(expression: expression, sourceDescription: "XPath")
        }
    }

    private static func extractWithRegex(
        from text: String,
        pattern: String,
        label: String
    ) throws -> String? {
        let regex: NSRegularExpression
        do {
            regex = try NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators])
        } catch {
            throw AIServiceError.message(tr("\(label)正则表达式无效，请检查语法。"))
        }

        let fullRange = NSRange(text.startIndex ..< text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: fullRange) else {
            return nil
        }

        let captureRange = match.numberOfRanges > 1 ? match.range(at: 1) : match.range
        guard captureRange.location != NSNotFound,
              let range = Range(captureRange, in: text)
        else {
            return nil
        }

        return String(text[range])
    }

    private func extractWithXPath(
        expression: String,
        sourceDescription: String
    ) throws -> String? {
        let document: XMLDocument
        if let markup {
            document = markup
        } else {
            do {
                document = try XMLDocument(xmlString: raw, options: [.documentTidyHTML, .nodeLoadExternalEntitiesNever])
                markup = document
            } catch {
                throw AIServiceError.message(tr("无法按 HTML 解析响应，请检查\(sourceDescription)和响应格式。"))
            }
        }

        let nodes: [Any]
        do {
            nodes = try document.nodes(forXPath: expression)
        } catch {
            throw AIServiceError.message(tr("\(sourceDescription)无效，请检查语法。"))
        }

        guard !nodes.isEmpty else {
            return nil
        }

        let values = nodes.compactMap { node -> String? in
            if let xmlNode = node as? XMLNode {
                // An empty element has no text to write back. Its description
                // is markup and would make an empty required field look valid.
                let stringValue = xmlNode.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
                guard let stringValue, !stringValue.isEmpty else { return nil }
                return stringValue
            }
            let text = String(describing: node).trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : text
        }

        guard !values.isEmpty else {
            return nil
        }

        return values.joined(separator: "\n")
    }
}
