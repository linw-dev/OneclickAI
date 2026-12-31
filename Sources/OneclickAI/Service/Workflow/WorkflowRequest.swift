import Foundation

extension CustomWorkflow {
    var requiresFullText: Bool {
        requestBodyTemplate.range(
            of: #"\{\{\s*selection\s*\.\s*full(?:Text|JSON)\b"#, options: .regularExpression
        ) != nil
    }
}

/// Strip the AX element and window geometry before leaving the main actor.
struct WorkflowInput: Sendable {
    let rawText: String
    let fullText: String?
    let processed: PreparedSelection
    let application: FrontmostApplicationInfo

    init(_ selection: SelectionSnapshot, workflow: CustomWorkflow) {
        rawText = selection.rawText
        fullText = workflow.requiresFullText ? selection.fullText : nil
        processed = selection.processed
        application = selection.application
    }
}

enum RequestTemplateContext {
    static func make(
        selection: WorkflowInput,
        workflow: CustomWorkflow
    ) -> [String: Any] {
        let template = workflow.requestBodyTemplate
        let wantsSelection = template.range(of: #"\{\{\s*selection\s*\}\}"#, options: .regularExpression) != nil
        let wantsRawJSON = wantsSelection || template.contains("rawJSON")
        let wantsLanguage = wantsSelection || template.contains("detectedLanguage") ||
            template.range(of: #"\{\{\s*selection\s*\.\s*processed\s*\}\}"#, options: .regularExpression) != nil
        return [
            "selection": [
                "rawText": selection.rawText,
                "rawJSON": wantsRawJSON ? parseJSONObjectFragment(from: selection.rawText) : NSNull(),
                "fullText": selection.fullText as Any? ?? NSNull(),
                "fullJSON": template.contains("fullJSON") ? parseJSONObjectFragment(from: selection.fullText) : NSNull(),
                "processed": [
                    "text": selection.processed.text,
                    "detectedLanguage": wantsLanguage ? selection.processed.detectedLanguage : "und",
                    "segments": selection.processed.segments,
                    "wasNormalized": selection.processed.wasNormalized,
                ],
            ],
            "application": [
                "displayName": selection.application.displayName,
                "bundleIdentifier": selection.application.bundleIdentifier,
            ],
            "workflow": [
                "id": workflow.id.uuidString,
                "name": workflow.resolvedName,
                "url": workflow.trimmedEndpointURL,
            ],
        ]
    }

    private static func parseJSONObjectFragment(from text: String?) -> Any {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty,
              let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        else {
            return NSNull()
        }
        return object
    }
}

enum RequestTemplateRenderer {
    private static let placeholderRegex = try! NSRegularExpression(pattern: #"\{\{\s*([^}]+?)\s*\}\}"#)

    /// Use the renderer's actual token grammar. A selection wins, a caret
    /// inside a token swaps it, and an empty new editor targets its sample.
    static func insertionRange(in template: String, selection: NSRange) -> NSRange? {
        let text = template as NSString
        func isBoundary(_ offset: Int) -> Bool {
            offset == text.length || text.rangeOfComposedCharacterSequence(at: offset).location == offset
        }
        guard selection.location != NSNotFound, selection.location >= 0,
              selection.length >= 0, selection.location <= text.length,
              selection.length <= text.length - selection.location,
              isBoundary(selection.location), isBoundary(NSMaxRange(selection)) else { return nil }
        guard selection.length == 0 else { return selection }
        let full = NSRange(template.startIndex..., in: template)
        if selection.location == 0 && (template == CustomWorkflow.defaultBodyTemplate || template == CustomWorkflow.legacyBodyTemplate) {
            return placeholderRegex.firstMatch(in: template, range: full)?.range ?? selection
        }
        var result = selection
        placeholderRegex.enumerateMatches(in: template, range: full) { match, _, stop in
            guard let match else { return }
            if selection.location <= match.range.location { stop.pointee = true }
            else if selection.location < NSMaxRange(match.range) {
                result = match.range
                stop.pointee = true
            }
        }
        return result
    }

    static func render(
        template: String,
        context: [String: Any],
        mode: CustomWorkflowRequestBodyMode
    ) throws -> (data: Data, text: String) {
        let trimmedTemplate = template.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTemplate.isEmpty else {
            return (Data(), "")
        }

        let source = template as NSString
        let rendered = NSMutableString(string: template)
        let matches = placeholderRegex.matches(in: template, range: NSRange(location: 0, length: source.length))

        for match in matches.reversed() {
            let rawExpression = source.substring(with: match.range(at: 1))
            let expression = rawExpression.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let value = try ResponseProjector.value(at: expression, in: context) else {
                throw AIServiceError.message(tr("请求体模板变量不存在：\(expression)"))
            }
            let replacement = try fragment(for: value, mode: mode)
            rendered.replaceCharacters(in: match.range, with: replacement)
        }

        let renderedText = rendered as String
        guard let renderedData = (rendered as String).data(using: .utf8) else {
            throw AIServiceError.message(tr("工作流请求体模板编码失败"))
        }

        guard mode == .json else {
            return (renderedData, renderedText)
        }

        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: renderedData, options: [.fragmentsAllowed])
        } catch {
            throw AIServiceError.message(tr("工作流请求体模板渲染后不是合法 JSON，请检查占位符与引号"))
        }

        guard JSONSerialization.isValidJSONObject(object) else {
            throw AIServiceError.message(tr("工作流请求体必须是 JSON 对象或数组"))
        }
        let normalizedData = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        guard let normalizedText = String(data: normalizedData, encoding: .utf8) else {
            throw AIServiceError.message(tr("工作流请求体编码失败"))
        }
        return (normalizedData, normalizedText)
    }

    private static func fragment(
        for value: Any,
        mode: CustomWorkflowRequestBodyMode
    ) throws -> String {
        switch mode {
        case .json:
            return try jsonFragment(for: value)
        case .rawText:
            return try rawFragment(for: value)
        case .formURLEncoded:
            return try formURLEncodedFragment(for: value)
        }
    }

    private static func jsonFragment(for value: Any) throws -> String {
        let wrapper = ["value": value]
        guard JSONSerialization.isValidJSONObject(wrapper) else {
            throw AIServiceError.message(tr("请求体模板变量无法序列化为 JSON"))
        }

        let data = try JSONSerialization.data(withJSONObject: wrapper, options: [])
        guard let text = String(data: data, encoding: .utf8) else {
            throw AIServiceError.message(tr("请求体模板变量编码失败"))
        }

        let prefix = "{\"value\":"
        guard text.hasPrefix(prefix), text.hasSuffix("}") else {
            throw AIServiceError.message(tr("请求体模板变量包装失败"))
        }
        return String(text.dropFirst(prefix.count).dropLast())
    }

    private static func rawFragment(for value: Any) throws -> String {
        switch value {
        case let string as String:
            return string
        case let number as NSNumber:
            if CFGetTypeID(number) == CFBooleanGetTypeID() {
                return number.boolValue ? "true" : "false"
            }
            return number.stringValue
        case _ as NSNull:
            return ""
        default:
            return try ResponseProjector.stringify(value, prettyPrinted: false)
        }
    }

    private static func formURLEncodedFragment(for value: Any) throws -> String {
        let rawValue = try rawFragment(for: value)
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._* "))
        guard let encoded = rawValue.addingPercentEncoding(withAllowedCharacters: allowed) else {
            throw AIServiceError.message(tr("工作流表单参数编码失败"))
        }
        return encoded.replacingOccurrences(of: " ", with: "+")
    }
}
