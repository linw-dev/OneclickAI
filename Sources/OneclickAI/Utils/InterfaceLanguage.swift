import Foundation

/// Keep the language fixed for a window session. Existing user-defined names,
/// prompts, templates and saved history are never rewritten by a locale change.
enum InterfaceLanguage: String, Sendable {
    case system, english = "en", simplifiedChinese = "zh-Hans"

    static let preferenceKey = "oneclickai.interfaceLanguage"
    static let selection = InterfaceLanguage(rawValue: UserDefaults.standard.string(forKey: preferenceKey) ?? "") ?? .system
    static let current = selection.resolve(preferences: Locale.preferredLanguages)
    static let resources = current.bundle

    func resolve(preferences: [String]) -> InterfaceLanguage {
        guard self == .system else { return self }
        for entry in preferences {
            switch entry.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first {
            case "zh": return .simplifiedChinese
            case "en": return .english
            default: continue
            }
        }
        return .english
    }

    var bundle: Bundle {
        let base = Bundle.oneclick
        let name = base.localizations.first { $0.lowercased() == rawValue.lowercased() } ?? rawValue
        if let url = base.url(forResource: name, withExtension: "lproj"), let localized = Bundle(url: url) {
            return localized
        }
        return base
    }
}

/// Native localization preserves typed substitutions and keeps user text out
/// of lookup keys. Chinese source literals provide the development fallback.
func tr(_ message: String.LocalizationValue) -> String {
    String(localized: message, bundle: InterfaceLanguage.resources)
}
