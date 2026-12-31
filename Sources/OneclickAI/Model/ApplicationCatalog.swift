import Foundation

struct KnownApplicationPreset: Identifiable, Codable, Hashable, Sendable {
    var id: String { bundleIdentifier }
    var displayName: String
    var bundleIdentifier: String
    var appPath: String?

    init(displayName: String, bundleIdentifier: String, appPath: String? = nil) {
        self.displayName = displayName
        self.bundleIdentifier = bundleIdentifier
        self.appPath = appPath
    }
}

enum ApplicationCatalog {
    // Migration only. Old builds wrote this entire list even if no rules were set.
    static let legacyPresets: [KnownApplicationPreset] = [
        .init(displayName: tr("微信"), bundleIdentifier: "com.tencent.xinWeChat"),
        .init(displayName: "Google Chrome", bundleIdentifier: "com.google.Chrome"),
        .init(displayName: "Safari", bundleIdentifier: "com.apple.Safari"),
        .init(displayName: "VS Code", bundleIdentifier: "com.microsoft.VSCode"),
        .init(displayName: "Cursor", bundleIdentifier: "com.todesktop.230313mzl4w4u92"),
        .init(displayName: "Xcode", bundleIdentifier: "com.apple.dt.Xcode"),
        .init(displayName: "TextEdit", bundleIdentifier: "com.apple.TextEdit"),
        .init(displayName: "Notes", bundleIdentifier: "com.apple.Notes"),
    ]

    static func isUntouchedLegacyList(_ apps: [KnownApplicationPreset]) -> Bool {
        guard apps.count == legacyPresets.count else { return false }
        // Language may have changed since the older version saved the presets.
        let normalized = apps.map { app in
            guard app.id == "com.tencent.xinWeChat", ["微信", "WeChat"].contains(app.displayName) else { return app }
            return KnownApplicationPreset(displayName: tr("微信"), bundleIdentifier: app.id, appPath: app.appPath)
        }
        return Set(normalized) == Set(legacyPresets)
    }
}

/// Captures exactly the apps shown at confirmation time. A nil or empty bundle
/// identifier represents a global shortcut and must never be removed here.
struct ApplicationRuleScope {
    private let identifiers: Set<String>

    init(_ applications: [KnownApplicationPreset]) {
        identifiers = Set(applications.map(\.id).filter { !$0.isEmpty })
    }

    func includes(_ bundleIdentifier: String?) -> Bool {
        guard let bundleIdentifier else { return false }
        return identifiers.contains(bundleIdentifier)
    }
}
