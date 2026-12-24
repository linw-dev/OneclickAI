import Foundation

struct CustomWorkflow: Identifiable, Codable, Hashable, Sendable {
    /// The settings store and the preview compare entire workflows for changes.
    /// Two canonically equivalent spellings can address different JSON fields.
    @propertyWrapper
    struct Expression: Hashable, Sendable {
        var wrappedValue: String

        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.wrappedValue.utf8.elementsEqual(rhs.wrappedValue.utf8)
        }
    }

    static let defaultBodyTemplate = """
    {
      "text": {{selection.processed.text}}
    }
    """

    var id: UUID
    var name: String
    var endpointURL: String
    var httpMethod: CustomWorkflowHTTPMethod
    var requestBodyMode: CustomWorkflowRequestBodyMode
    var responseBodyMode: CustomWorkflowResponseBodyMode
    var responseTextExtractionMode: CustomWorkflowTextExtractionMode
    var allowsInsecureTLS: Bool
    var customHeaders: [CustomWorkflowHeader]
    @Expression var requestBodyTemplate: String
    @Expression var responseDisplayPath: String
    @Expression var responseApplyPath: String
    @Expression var responseErrorPath: String

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case endpointURL
        case httpMethod
        case requestBodyMode
        case responseBodyMode
        case responseTextExtractionMode
        case allowsInsecureTLS
        case customHeaders
        case requestBodyTemplate
        case responseDisplayPath
        case responseApplyPath
        case responseErrorPath
        case apiKeyHeaderName
        case apiKeyHeaderPrefix
        case apiKey
    }

    init(
        id: UUID = UUID(),
        name: String,
        endpointURL: String = "",
        httpMethod: CustomWorkflowHTTPMethod = .post,
        requestBodyMode: CustomWorkflowRequestBodyMode = .json,
        responseBodyMode: CustomWorkflowResponseBodyMode = .json,
        responseTextExtractionMode: CustomWorkflowTextExtractionMode = .fullText,
        allowsInsecureTLS: Bool = false,
        customHeaders: [CustomWorkflowHeader] = [],
        requestBodyTemplate: String = CustomWorkflow.defaultBodyTemplate,
        responseDisplayPath: String = "",
        responseApplyPath: String = "",
        responseErrorPath: String = ""
    ) {
        self.id = id
        self.name = name
        self.endpointURL = endpointURL
        self.httpMethod = httpMethod
        self.requestBodyMode = requestBodyMode
        self.responseBodyMode = responseBodyMode
        self.responseTextExtractionMode = responseTextExtractionMode
        self.allowsInsecureTLS = allowsInsecureTLS
        self.customHeaders = customHeaders
        self.requestBodyTemplate = requestBodyTemplate
        self.responseDisplayPath = responseDisplayPath
        self.responseApplyPath = responseApplyPath
        self.responseErrorPath = responseErrorPath
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        endpointURL = try container.decodeIfPresent(String.self, forKey: .endpointURL) ?? ""
        httpMethod = try container.decodeIfPresent(CustomWorkflowHTTPMethod.self, forKey: .httpMethod) ?? .post
        requestBodyMode = try container.decodeIfPresent(CustomWorkflowRequestBodyMode.self, forKey: .requestBodyMode) ?? .json
        responseBodyMode = try container.decodeIfPresent(CustomWorkflowResponseBodyMode.self, forKey: .responseBodyMode) ?? .json
        responseTextExtractionMode = try container.decodeIfPresent(CustomWorkflowTextExtractionMode.self, forKey: .responseTextExtractionMode) ?? .fullText
        allowsInsecureTLS = try container.decodeIfPresent(Bool.self, forKey: .allowsInsecureTLS) ?? false
        customHeaders = try container.decodeIfPresent([CustomWorkflowHeader].self, forKey: .customHeaders) ?? []
        requestBodyTemplate = try container.decodeIfPresent(String.self, forKey: .requestBodyTemplate) ?? CustomWorkflow.defaultBodyTemplate
        responseDisplayPath = try container.decodeIfPresent(String.self, forKey: .responseDisplayPath) ?? ""
        responseApplyPath = try container.decodeIfPresent(String.self, forKey: .responseApplyPath) ?? ""
        responseErrorPath = try container.decodeIfPresent(String.self, forKey: .responseErrorPath) ?? ""

        if customHeaders.isEmpty {
            let legacyHeaderName = try container.decodeIfPresent(String.self, forKey: .apiKeyHeaderName)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let legacyHeaderPrefix = try container.decodeIfPresent(String.self, forKey: .apiKeyHeaderPrefix) ?? ""
            let legacyAPIKey = try container.decodeIfPresent(String.self, forKey: .apiKey)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            if !legacyHeaderName.isEmpty, !legacyAPIKey.isEmpty {
                customHeaders = [
                    .init(
                        name: legacyHeaderName,
                        value: legacyHeaderPrefix + legacyAPIKey
                    )
                ]
            }
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(endpointURL, forKey: .endpointURL)
        try container.encode(httpMethod, forKey: .httpMethod)
        try container.encode(requestBodyMode, forKey: .requestBodyMode)
        try container.encode(responseBodyMode, forKey: .responseBodyMode)
        try container.encode(responseTextExtractionMode, forKey: .responseTextExtractionMode)
        try container.encode(allowsInsecureTLS, forKey: .allowsInsecureTLS)
        try container.encode(customHeaders, forKey: .customHeaders)
        try container.encode(requestBodyTemplate, forKey: .requestBodyTemplate)
        try container.encode(responseDisplayPath, forKey: .responseDisplayPath)
        try container.encode(responseApplyPath, forKey: .responseApplyPath)
        try container.encode(responseErrorPath, forKey: .responseErrorPath)
    }

    var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var resolvedName: String {
        trimmedName.isEmpty ? tr("未命名工作流") : trimmedName
    }

    var trimmedEndpointURL: String {
        endpointURL.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

enum CustomWorkflowHTTPMethod: String, CaseIterable, Codable, Hashable, Sendable {
    case get = "GET"
    case post = "POST"
    case put = "PUT"
    case patch = "PATCH"
    case delete = "DELETE"

    var displayName: String {
        rawValue
    }
}

enum CustomWorkflowRequestBodyMode: String, CaseIterable, Codable, Hashable, Sendable {
    case json
    case rawText
    case formURLEncoded

    var displayName: String {
        switch self {
        case .json:
            return "JSON"
        case .rawText:
            return tr("纯文本")
        case .formURLEncoded:
            return "Form URL Encoded"
        }
    }

    var contentType: String {
        switch self {
        case .json:
            return "application/json"
        case .rawText:
            return "text/plain; charset=utf-8"
        case .formURLEncoded:
            return "application/x-www-form-urlencoded; charset=utf-8"
        }
    }
}

enum CustomWorkflowResponseBodyMode: String, CaseIterable, Codable, Hashable, Sendable {
    case json
    case plainText

    var displayName: String {
        switch self {
        case .json:
            return "JSON"
        case .plainText:
            return tr("纯文本 / HTML")
        }
    }

    var acceptHeader: String {
        switch self {
        case .json:
            return "application/json"
        case .plainText:
            return "*/*"
        }
    }
}

enum CustomWorkflowTextExtractionMode: String, CaseIterable, Codable, Hashable, Sendable {
    case fullText
    case regex
    case cssSelector
    case xpath

    var displayName: String {
        switch self {
        case .fullText:
            return tr("整段文本")
        case .regex:
            return tr("正则表达式")
        case .cssSelector:
            return tr("CSS 选择器")
        case .xpath:
            return "XPath"
        }
    }
}

struct CustomWorkflowHeader: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var name: String
    var value: String
    var credential: CredentialReference?

    private enum CodingKeys: String, CodingKey { case id, name, value, credential }

    func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        try fields.encode(id, forKey: .id)
        try fields.encode(name, forKey: .name)
        // Legacy values are read for migration only. Never serialize a secret.
        try fields.encode("", forKey: .value)
        try fields.encodeIfPresent(credential, forKey: .credential)
    }

    init(
        id: UUID = UUID(),
        name: String = "",
        value: String = ""
    ) {
        self.id = id
        self.name = name
        self.value = value
    }

    var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var trimmedValue: String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
