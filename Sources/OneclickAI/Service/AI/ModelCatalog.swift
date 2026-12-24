import Foundation

/// The user's exact origin and any deployment query are preserved. No other
/// endpoints are probed if the provider does not support a model list.
enum ModelCatalog {
    static let byteLimit = 4 * 1_024 * 1_024

    static func endpoint(for config: AIServiceConfig) throws -> URL {
        let address = config.endpointURLString
        guard var parts = HTTPTransport.endpointComponents(address) else {
            throw AIServiceError.message(tr("请检查地址、协议和端口。"))
        }
        var path = parts.percentEncodedPath
        if path.hasSuffix("/") { path.removeLast() }
        guard let suffix = AIServiceConfig.completionPaths.first(where: { path.hasSuffix($0) }) else {
            throw AIServiceError.message(tr("此地址无法查询模型，请手动输入模型 ID。"))
        }
        parts.percentEncodedPath = String(path.dropLast(suffix.count)) + "/models"
        guard let url = parts.url, CredentialReference(endpoint: address).matches(url.absoluteString) else {
            throw CredentialError.changedDestination
        }
        return url
    }

    static func identifiers(in data: Data) throws -> [String] {
        guard data.count <= byteLimit else { throw HTTPTransport.responseTooLarge }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["error"] == nil || object["error"] is NSNull,
              let rows = (object["data"] ?? object["models"]) as? [Any] else {
            throw AIServiceError.message(tr("无法识别模型列表，请手动输入模型 ID。"))
        }
        var ids = Set<String>(), ambiguous = Set<String>()
        for (index, row) in rows.enumerated() {
            if index & 0xff == 0 { try Task.checkCancellation() }
            guard let entry = row as? [String: Any],
                  let id = (entry["id"] ?? entry["model"] ?? entry["name"]) as? String,
                  !id.isEmpty, id.utf8.count <= 512,
                  id.rangeOfCharacter(from: .controlCharacters) == nil,
                  id.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else { continue }
            // The picker cannot distinguish canonically equivalent labels.
            // Keep exact repeats once and never guess between different IDs.
            let item = ids.insert(id)
            if !item.inserted && !item.memberAfterInsert.utf8.elementsEqual(id.utf8) {
                ambiguous.insert(id)
            }
            guard ids.count <= 10_000 else { throw HTTPTransport.responseTooLarge }
        }
        ids.subtract(ambiguous)
        guard !ids.isEmpty else {
            throw AIServiceError.message(tr("没有可用的模型 ID。请检查权限，或手动输入。"))
        }
        return ids.sorted()
    }
}
