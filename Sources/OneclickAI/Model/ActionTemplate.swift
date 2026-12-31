import Foundation

/// A separately versioned interchange format. Never encode an AIAgent or
/// CustomWorkflow here, even after clearing its current sensitive fields.
struct ActionTemplate: Codable, Hashable, Sendable {
    static let byteLimit = 256 * 1_024
    enum Kind: String, Codable, Sendable { case ai, http }

    enum Failure: Error {
        case size, version, invalid, file
    }

    let name: String
    @RequestString private(set) var text: String
    let http: HTTP?
    var kind: Kind { http == nil ? .ai : .http }

    struct HTTP: Hashable, Sendable {
        let method: CustomWorkflowHTTPMethod
        let input: CustomWorkflowRequestBodyMode
        let output: CustomWorkflowResponseBodyMode
        let extraction: CustomWorkflowTextExtractionMode
        @RequestString var display: String
        @RequestString var write: String
        @RequestString var error: String
    }

    init(agent: AIAgent) {
        name = agent.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? tr("未命名 Agent") : agent.name
        text = agent.systemPrompt
        http = nil
    }

    init(workflow: CustomWorkflow) {
        name = workflow.resolvedName
        text = workflow.requestBodyTemplate
        http = HTTP(method: workflow.httpMethod, input: workflow.requestBodyMode,
                    output: workflow.responseBodyMode, extraction: workflow.responseTextExtractionMode,
                    display: workflow.responseDisplayPath, write: workflow.responseApplyPath, error: workflow.responseErrorPath)
    }

    func makeAgent() -> AIAgent? {
        guard kind == .ai else { return nil }
        var action = AIAgent(id: UUID(), name: name, systemPrompt: text, temperatureEnabled: false,
                             temperature: 0.2, maxTokensEnabled: false, maxTokens: 1024)
        action.useOnly([], among: [])
        action.outputMode = .showFloatingPanel
        return action
    }

    func makeWorkflow() -> CustomWorkflow? {
        guard let http else { return nil }
        var action = CustomWorkflow(name: name, httpMethod: http.method, requestBodyMode: http.input,
                                    responseBodyMode: http.output, responseTextExtractionMode: http.extraction,
                                    requestBodyTemplate: text, responseDisplayPath: http.display,
                                    responseApplyPath: http.write, responseErrorPath: http.error)
        action.outputMode = .showFloatingPanel
        return action
    }

    // A dynamic key makes unknown fields visible to the decoder. A fixed
    // CodingKeys enum silently discards fields such as endpointURL or apiKey.
    private struct Field: CodingKey, ExpressibleByStringLiteral {
        let stringValue: String
        var intValue: Int? { nil }
        init(stringLiteral value: String) { stringValue = value }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { return nil }
    }

    private func validate() throws {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw Failure.invalid }
        let fields = [name, text, http?.display ?? "", http?.write ?? "", http?.error ?? ""]
        guard fields.reduce(0, { $0 + $1.utf8.count }) <= Self.byteLimit else { throw Failure.size }
    }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: Field.self)
        guard try fields.decode(Int.self, forKey: "version") == 1 else { throw Failure.version }
        let type = try fields.decode(Kind.self, forKey: "type")
        let keys = Set(fields.allKeys.map(\.stringValue))
        let common: Set<String> = ["type", "version", "name"]
        name = try fields.decode(String.self, forKey: "name")
        switch type {
        case .ai:
            guard keys == common.union(["systemPrompt"]) else { throw Failure.invalid }
            text = try fields.decode(String.self, forKey: "systemPrompt")
            http = nil
        case .http:
            guard keys == common.union(["method", "requestBodyMode", "requestBodyTemplate", "responseBodyMode",
                                         "responseTextExtractionMode", "responseDisplayPath", "responseApplyPath",
                                         "responseErrorPath"]) else { throw Failure.invalid }
            text = try fields.decode(String.self, forKey: "requestBodyTemplate")
            http = try HTTP(method: fields.decode(CustomWorkflowHTTPMethod.self, forKey: "method"),
                            input: fields.decode(CustomWorkflowRequestBodyMode.self, forKey: "requestBodyMode"),
                            output: fields.decode(CustomWorkflowResponseBodyMode.self, forKey: "responseBodyMode"),
                            extraction: fields.decode(CustomWorkflowTextExtractionMode.self, forKey: "responseTextExtractionMode"),
                            display: fields.decode(String.self, forKey: "responseDisplayPath"),
                            write: fields.decode(String.self, forKey: "responseApplyPath"),
                            error: fields.decode(String.self, forKey: "responseErrorPath"))
        }
        try validate()
    }

    func encode(to encoder: Encoder) throws {
        try validate()
        var fields = encoder.container(keyedBy: Field.self)
        try fields.encode(1, forKey: "version")
        try fields.encode(kind, forKey: "type")
        try fields.encode(name, forKey: "name")
        guard let http else {
            try fields.encode(text, forKey: "systemPrompt")
            return
        }
        try fields.encode(http.method, forKey: "method")
        try fields.encode(http.input, forKey: "requestBodyMode")
        try fields.encode(text, forKey: "requestBodyTemplate")
        try fields.encode(http.output, forKey: "responseBodyMode")
        try fields.encode(http.extraction, forKey: "responseTextExtractionMode")
        try fields.encode(http.display, forKey: "responseDisplayPath")
        try fields.encode(http.write, forKey: "responseApplyPath")
        try fields.encode(http.error, forKey: "responseErrorPath")
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(self)
        guard data.count <= Self.byteLimit else { throw Failure.size }
        return data
    }

    static func decode(_ data: Data) throws -> Self {
        guard data.count <= byteLimit else { throw Failure.size }
        do { return try JSONDecoder().decode(Self.self, from: data) }
        catch let failure as Failure { throw failure }
        catch { throw Failure.invalid }
    }

    static func read(_ url: URL) throws -> Self {
        guard url.isFileURL else { throw Failure.file }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let info = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard info.isRegularFile == true else { throw Failure.file }
        guard (info.fileSize ?? 0) <= byteLimit else { throw Failure.size }
        // Enforce the cap again while reading in case the file changed.
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var data = Data()
        while let bytes = try file.read(upToCount: byteLimit + 1 - data.count), !bytes.isEmpty {
            data.append(bytes)
            guard data.count <= byteLimit else { throw Failure.size }
        }
        return try decode(data)
    }
}
