import Foundation
import Security

enum CredentialError: LocalizedError {
    case unavailable(OSStatus)
    case missing
    case changedDestination
    case migrationRequired
    case damagedPreferences
    case verificationFailed

    var errorDescription: String? {
        switch self {
        case .unavailable(let status): tr("无法访问登录钥匙串（\(status)）。请解锁钥匙串或允许访问后重试。")
        case .missing: tr("钥匙串中找不到已保存的凭据，请重新保存。")
        case .changedDestination: tr("请求地址的域名、协议或端口已更改。请确认新地址后重新保存凭据。")
        case .migrationRequired: tr("请先在设置中将旧版凭据迁移至钥匙串。")
        case .damagedPreferences: tr("无法读取已有配置。原数据已保留。请核对应用版本和备份，修复后重新打开 OneclickAI。")
        case .verificationFailed: tr("钥匙串写入后校验失败，请重试。")
        }
    }
}

/// The public preference contains only an opaque ID and the origin chosen by the user.
/// The Keychain copy also checks the origin, even if the preference is edited externally.
struct CredentialReference: Codable, Hashable, Sendable {
    let id: UUID
    let origin: String?

    init(id: UUID = UUID(), endpoint: String) {
        self.id = id
        origin = Self.origin(of: endpoint)
    }

    func matches(_ endpoint: String) -> Bool {
        origin != nil && origin == Self.origin(of: endpoint)
    }

    private static func origin(of endpoint: String) -> String? {
        guard let url = try? HTTPTransport.endpoint(endpoint),
              let scheme = url.scheme?.lowercased(), let host = url.host?.lowercased() else { return nil }
        return "\(scheme)://\(host):\(url.port ?? (scheme == "https" ? 443 : 80))"
    }
}

protocol CredentialBackend: Sendable {
    func read(account: String) throws -> Data?
    func write(_ data: Data?, account: String) throws
}

private struct LoginKeychain: CredentialBackend {
    let service = (Bundle.main.bundleIdentifier ?? "com.oneclickai.development") + ".credentials"

    private func query(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: false,
        ]
    }

    func read(account: String) throws -> Data? {
        var request = query(account)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw CredentialError.unavailable(status) }
        guard let data = result as? Data else { throw CredentialError.verificationFailed }
        return data
    }

    func write(_ data: Data?, account: String) throws {
        var request = query(account)
        guard let data else {
            let status = SecItemDelete(request as CFDictionary)
            if status != errSecSuccess && status != errSecItemNotFound {
                throw CredentialError.unavailable(status)
            }
            return
        }
        let update = [kSecValueData as String: data]
        var status = SecItemUpdate(request as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            request[kSecValueData as String] = data
            request[kSecAttrLabel as String] = "OneclickAI · " + account
            status = SecItemAdd(request as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw CredentialError.unavailable(status) }
    }
}

/// Serializes read-modify-write and keeps blocking Security calls off the main actor.
/// One item per category permits atomic multi-header updates and a single migration prompt.
actor CredentialVault {
    static let shared = CredentialVault(backend: LoginKeychain())
    enum Category: String, Sendable { case providers, workflows }

    private struct Entry: Codable, Equatable {
        let origin: String?
        // Treat a discarded write as a failure even when the old value
        // and the replacement have canonically equivalent spelling.
        @RequestString var value: String
    }

    private let backend: any CredentialBackend
    init(backend: any CredentialBackend) { self.backend = backend }

    private func entries(_ category: Category) throws -> [String: Entry] {
        guard let data = try backend.read(account: category.rawValue) else { return [:] }
        return try JSONDecoder().decode([String: Entry].self, from: data)
    }

    func values(_ references: [CredentialReference], for endpoint: String, in category: Category) throws -> [UUID: String] {
        guard !references.isEmpty else { return [:] }
        guard references.allSatisfy({ $0.matches(endpoint) }) else { throw CredentialError.changedDestination }
        let saved = try entries(category)
        var values: [UUID: String] = [:]
        for reference in references {
            guard let entry = saved[reference.id.uuidString] else { throw CredentialError.missing }
            guard entry.origin == reference.origin else { throw CredentialError.changedDestination }
            values[reference.id] = entry.value
        }
        return values
    }

    func update(_ category: Category, saving: [CredentialReference: String] = [:],
                removing: [CredentialReference] = []) throws {
        guard !saving.isEmpty || !removing.isEmpty else { return }
        var saved = try entries(category)
        for reference in removing { saved.removeValue(forKey: reference.id.uuidString) }
        for (reference, value) in saving {
            saved[reference.id.uuidString] = Entry(origin: reference.origin, value: value)
        }
        let data = saved.isEmpty ? nil : try JSONEncoder().encode(saved)
        try backend.write(data, account: category.rawValue)
        guard try entries(category) == saved else { throw CredentialError.verificationFailed }
    }
}
