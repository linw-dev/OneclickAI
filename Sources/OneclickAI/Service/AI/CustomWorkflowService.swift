import Foundation

struct CustomWorkflowPreviewResult: Sendable {
    var requestBodyText: String
    var displayText: String
    var applyText: String
    var errorText: String?
    var rawResponseText: String

    /// Live and offline previews use the same write-back rules as execution.
    func validateForExecution() throws {
        if let error = errorText?.trimmingCharacters(in: .whitespacesAndNewlines),
           !error.isEmpty && error != "false" && error != "0" {
            throw AIServiceError.message(tr("工作流返回了错误字段，已停止写回。请在工作流设置中检查响应。"))
        }
        guard !applyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !displayText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AIServiceError.emptyResponse
        }
    }
}

extension CustomWorkflow {
    var requiresFullText: Bool {
        requestBodyTemplate.range(
            of: #"\{\{\s*selection\s*\.\s*full(?:Text|JSON)\b"#, options: .regularExpression
        ) != nil
    }
}

/// Strip the AX element and window geometry before leaving the main actor.
private struct WorkflowInput: Sendable {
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

final class CustomWorkflowService: Sendable {
    private let workflow: CustomWorkflow
    private let session: URLSession
    private let vault: CredentialVault

    init(
        workflow: CustomWorkflow,
        session: URLSession? = nil,
        vault: CredentialVault = .shared
    ) {
        self.workflow = workflow
        self.vault = vault
        self.session = session ?? (workflow.allowsInsecureTLS ? Self.insecureSession : HTTPTransport.shared)
    }

    @MainActor
    func execute(selection: SelectionSnapshot) async throws -> AIServiceExecutionResult {
        let preview = try await preview(selection: selection)
        try preview.validateForExecution()
        return .init(
            displayText: preview.displayText,
            applyText: preview.applyText,
            service: .workflowPlaceholder(for: workflow),
            rawText: preview.rawResponseText
        )
    }

    @MainActor
    func renderRequestBody(selection: SelectionSnapshot) throws -> String {
        try renderedRequestBody(selection: WorkflowInput(selection, workflow: workflow)).text
    }

    typealias MappingFailure = @MainActor @Sendable (_ request: String, _ response: String) -> Void

    @MainActor
    func preview(selection: SelectionSnapshot, onMappingFailure: MappingFailure? = nil) async throws -> CustomWorkflowPreviewResult {
        try await performPreview(input: WorkflowInput(selection, workflow: workflow), onMappingFailure: onMappingFailure)
    }

    /// Evaluate a user-supplied response with the production template and
    /// projections. No endpoint, saved headers or network access is needed.
    @MainActor
    func simulate(selection: SelectionSnapshot, response: String) async throws -> CustomWorkflowPreviewResult {
        try await performSimulation(input: WorkflowInput(selection, workflow: workflow), response: response)
    }

    @MainActor
    func localRequestBody(selection: SelectionSnapshot) async throws -> String {
        try await prepareLocalBody(WorkflowInput(selection, workflow: workflow))
    }

    private func prepareLocalBody(_ input: WorkflowInput) async throws -> String {
        try Task.checkCancellation()
        return try renderedRequestBody(selection: input).text
    }

    private func performSimulation(input: WorkflowInput, response: String) async throws -> CustomWorkflowPreviewResult {
        try Task.checkCancellation()
        guard response.utf8.count <= HTTPTransport.bodyLimit else { throw HTTPTransport.responseTooLarge }
        let body = try renderedRequestBody(selection: input)
        return try project(body: body.text, data: Data(response.utf8))
    }

    private func performPreview(input: WorkflowInput, onMappingFailure: MappingFailure?) async throws -> CustomWorkflowPreviewResult {
        try Task.checkCancellation()
        let renderedRequestBody = try renderedRequestBody(selection: input)
        let saved = try await vault.values(workflow.references, for: workflow.trimmedEndpointURL, in: .workflows)
        try Task.checkCancellation()
        let request = try makeRequest(bodyData: renderedRequestBody.data, saved: saved)
        let data = try await HTTPTransport.readBody(for: request, in: session) { http in
            guard (200..<300).contains(http.statusCode) else {
                throw AIServiceError.httpError(http.statusCode, tr("请检查工作流地址、请求格式和鉴权配置。"))
            }
        }
        do {
            return try project(body: renderedRequestBody.text, data: data)
        } catch {
            // Only an explicit test may inspect a successful HTTP response that
            // could not be projected. Error pages and live actions never reach it.
            try Task.checkCancellation()
            if let onMappingFailure {
                await onMappingFailure(renderedRequestBody.text, String(decoding: data, as: UTF8.self))
            }
            throw error
        }
    }

    private func project(body: String, data: Data) throws -> CustomWorkflowPreviewResult {
        try Task.checkCancellation()
        let responsePayload = try parseResponsePayload(from: data)
        let rawText = responsePayload.rawText
        let projectedErrorText = try responsePayload.extractOptionalString(
            path: workflow.responseErrorPath,
            extractionMode: workflow.responseTextExtractionMode,
            prettyPrintedObjects: false
        )

        let displayText = try responsePayload.projectedOutputString(
            path: workflow.responseDisplayPath,
            extractionMode: workflow.responseTextExtractionMode,
            fallbackLabel: tr("显示字段")
        )
        let applyText = try responsePayload.projectedOutputString(
            path: workflow.responseApplyPath,
            extractionMode: workflow.responseTextExtractionMode,
            fallbackValue: displayText,
            fallbackLabel: tr("写回字段"),
            prettyPrintedObjects: false
        )

        return .init(
            requestBodyText: body,
            displayText: displayText,
            applyText: applyText,
            errorText: projectedErrorText?.nonEmpty,
            rawResponseText: rawText
        )
    }

    private func renderedRequestBody(selection: WorkflowInput) throws -> (data: Data, text: String) {
        let rendered = try RequestTemplateRenderer.render(
            template: workflow.requestBodyTemplate,
            context: RequestTemplateContext.make(
                selection: selection,
                workflow: workflow
            ),
            mode: workflow.requestBodyMode
        )
        guard workflow.httpMethod != .get || rendered.data.isEmpty else {
            throw AIServiceError.message(tr("GET 请求不能携带请求体，请清空模板或改用 POST。"))
        }
        return rendered
    }

    private func makeRequest(bodyData: Data, saved: [UUID: String]) throws -> URLRequest {
        let endpoint = workflow.trimmedEndpointURL
        guard !endpoint.isEmpty else {
            throw AIServiceError.message(tr("当前工作流尚未填写请求 URL"))
        }
        let url = try HTTPTransport.endpoint(endpoint)

        var request = URLRequest(url: url)
        request.httpMethod = workflow.httpMethod.rawValue
        request.timeoutInterval = 120
        request.setValue(workflow.responseBodyMode.acceptHeader, forHTTPHeaderField: "Accept")

        if !bodyData.isEmpty {
            request.httpBody = bodyData
            request.setValue(workflow.requestBodyMode.contentType, forHTTPHeaderField: "Content-Type")
        }

        for header in workflow.customHeaders {
            let headerName = header.trimmedName
            guard !headerName.isEmpty else { continue }
            let value = header.credential.flatMap { saved[$0.id] } ?? header.trimmedValue
            guard !value.isEmpty else { throw AIServiceError.message(tr("请先保存自定义请求头的值，或移除该请求头。")) }
            try HTTPTransport.validateHeader(name: headerName, value: value)
            request.setValue(value, forHTTPHeaderField: headerName)
        }

        return request
    }

    private func parseResponsePayload(from data: Data) throws -> WorkflowResponsePayload {
        switch workflow.responseBodyMode {
        case .json:
            do {
                let responseObject = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
                return .json(
                    responseObject,
                    rawText: rawResponseText(from: data, responseObject: responseObject)
                )
            } catch {
                throw AIServiceError.message(tr("工作流当前按 JSON 解析响应，但返回内容不是合法 JSON。若目标接口返回 HTML / 文本，请把“响应解析方式”改成“纯文本 / HTML”。"))
            }
        case .plainText:
            return .plainText(String(decoding: data, as: UTF8.self))
        }
    }

    private func rawResponseText(from data: Data, responseObject: Any) -> String {
        if let text = String(data: data, encoding: .utf8),
           !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return text
        }
        return (try? ResponseProjector.stringify(responseObject, prettyPrinted: true)) ?? ""
    }

    private static let insecureSession = HTTPTransport.makeSession(delegate: InsecureTLSURLSessionDelegate())
}

private enum WorkflowResponsePayload {
    case json(Any, rawText: String)
    case plainText(String)

    var rawText: String {
        switch self {
        case .json(_, let rawText):
            return rawText
        case .plainText(let text):
            return text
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
                return fallbackValue ?? text
            }
            guard let value = try PlainTextResponseExtractor.extract(
                from: text,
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
            return try PlainTextResponseExtractor.extract(
                from: text,
                expression: trimmedPath,
                mode: extractionMode,
                label: tr("错误字段")
            )
        }
    }
}

private final class InsecureTLSURLSessionDelegate: EndpointDelegate, @unchecked Sendable {
    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let trust = challenge.protectionSpace.serverTrust
        else {
            completionHandler(.performDefaultHandling, nil)
            return
        }

        completionHandler(.useCredential, URLCredential(trust: trust))
    }
}

private enum RequestTemplateContext {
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

private enum RequestTemplateRenderer {
    private static let placeholderRegex = try! NSRegularExpression(pattern: #"\{\{\s*([^}]+?)\s*\}\}"#)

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

private enum PlainTextResponseExtractor {
    static func extract(
        from text: String,
        expression: String,
        mode: CustomWorkflowTextExtractionMode,
        label: String
    ) throws -> String? {
        switch mode {
        case .fullText:
            return text
        case .regex:
            return try extractWithRegex(from: text, pattern: expression, label: label)
        case .cssSelector:
            let xpath = try CSSSelectorTranslator.translateToXPath(expression)
            return try extractWithXPath(from: text, expression: xpath, label: label, sourceDescription: tr("CSS 选择器"))
        case .xpath:
            return try extractWithXPath(from: text, expression: expression, label: label, sourceDescription: "XPath")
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

    private static func extractWithXPath(
        from text: String,
        expression: String,
        label: String,
        sourceDescription: String
    ) throws -> String? {
        let document: XMLDocument
        do {
            document = try XMLDocument(xmlString: text, options: [.documentTidyHTML, .nodeLoadExternalEntitiesNever])
        } catch {
            throw AIServiceError.message(tr("无法按 HTML 解析响应，请检查\(sourceDescription)和响应格式。"))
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
                let stringValue = xmlNode.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
                if let stringValue, !stringValue.isEmpty {
                    return stringValue
                }
                let description = xmlNode.description.trimmingCharacters(in: .whitespacesAndNewlines)
                return description.isEmpty ? nil : description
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

private enum CSSSelectorTranslator {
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
                nextRelation = .child
            default:
                if character.isWhitespace, bracketDepth == 0 {
                    flushCurrent()
                    if nextRelation != .child {
                        nextRelation = .descendant
                    }
                } else {
                    current.append(character)
                }
            }
        }

        flushCurrent()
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

private enum ResponseProjector {
    private enum PathToken {
        case key(String)
        case index(Int)
    }

    static func value(at path: String, in root: Any) throws -> Any? {
        let trimmedPath = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPath.isEmpty else { return root }

        let tokens = parse(path: trimmedPath)
        guard !tokens.isEmpty else { throw AIServiceError.message(tr("字段路径无效，请使用 data[0].text 这样的格式。")) }

        var current: Any? = root
        for token in tokens {
            guard let currentValue = current else { return nil }
            switch token {
            case .key(let key):
                guard let dictionary = currentValue as? [String: Any] else { return nil }
                current = dictionary[key]
            case .index(let index):
                guard let array = currentValue as? [Any], array.indices.contains(index) else { return nil }
                current = array[index]
            }
        }
        return current
    }

    static func stringify(_ value: Any, prettyPrinted: Bool) throws -> String {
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
        case let dictionary as [String: Any]:
            let options: JSONSerialization.WritingOptions = prettyPrinted ? [.prettyPrinted, .sortedKeys] : [.sortedKeys]
            let data = try JSONSerialization.data(withJSONObject: dictionary, options: options)
            return String(data: data, encoding: .utf8) ?? ""
        case let array as [Any]:
            let options: JSONSerialization.WritingOptions = prettyPrinted ? [.prettyPrinted, .sortedKeys] : [.sortedKeys]
            let data = try JSONSerialization.data(withJSONObject: array, options: options)
            return String(data: data, encoding: .utf8) ?? ""
        default:
            return String(describing: value)
        }
    }

    /// A syntactically valid optional error field can be absent. A malformed
    /// expression must stop execution instead of silently disabling the check.
    private static func parse(path: String) -> [PathToken] {
        var tokens = [PathToken]()
        for (position, raw) in path.split(separator: ".", omittingEmptySubsequences: false).enumerated() {
            let component = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !component.isEmpty else { return [] }
            let rawKey = component.prefix(while: { $0 != "[" })
            let key = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.contains("]"), !key.isEmpty || position == 0 else { return [] }
            if !key.isEmpty { tokens.append(.key(key)) }
            var tail = component[rawKey.endIndex...]
            while !tail.isEmpty {
                guard tail.first == "[", let end = tail.firstIndex(of: "]") else { return [] }
                let value = tail[..<end].dropFirst().trimmingCharacters(in: .whitespacesAndNewlines)
                guard value.utf8.allSatisfy({ (48...57).contains($0) }), let index = Int(value) else { return [] }
                tokens.append(.index(index))
                tail = tail[tail.index(after: end)...].drop(while: \.isWhitespace)
            }
        }
        return tokens
    }
}

extension AIServiceConfig {
    static func workflowPlaceholder(for workflow: CustomWorkflow) -> AIServiceConfig {
        let url = URL(string: workflow.trimmedEndpointURL)
        let host = url?.host?.trimmingCharacters(in: .whitespacesAndNewlines)
        return .init(
            id: workflow.id,
            providerKind: .openAI,
            displayName: host?.isEmpty == false ? host! : workflow.resolvedName,
            baseURL: workflow.trimmedEndpointURL,
            apiKey: "",
            model: "workflow",
            isEnabled: true,
            priority: 0,
            supportsStructuredOutput: false,
            streamResponses: false,
            apiKeyHeaderName: "Authorization",
            apiKeyPrefix: "Bearer ",
            modelParameters: []
        )
    }
}

private extension String {
    var nonEmpty: String? {
        trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : self
    }
}
