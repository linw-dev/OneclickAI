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
            guard let text = String(data: data, encoding: .utf8) else {
                throw AIServiceError.message(tr("文本响应不是有效的 UTF-8，已停止写回。"))
            }
            return .plainText(WorkflowTextResponse(text))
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
