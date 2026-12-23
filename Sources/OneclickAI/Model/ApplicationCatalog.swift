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
    static let commonApplications: [KnownApplicationPreset] = [
        .init(displayName: tr("微信"), bundleIdentifier: "com.tencent.xinWeChat"),
        .init(displayName: "Google Chrome", bundleIdentifier: "com.google.Chrome"),
        .init(displayName: "Safari", bundleIdentifier: "com.apple.Safari"),
        .init(displayName: "VS Code", bundleIdentifier: "com.microsoft.VSCode"),
        .init(displayName: "Cursor", bundleIdentifier: "com.todesktop.230313mzl4w4u92"),
        .init(displayName: "Xcode", bundleIdentifier: "com.apple.dt.Xcode"),
        .init(displayName: "TextEdit", bundleIdentifier: "com.apple.TextEdit"),
        .init(displayName: "Notes", bundleIdentifier: "com.apple.Notes"),
    ]
}
