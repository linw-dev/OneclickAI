import Foundation

enum PreferenceKeys {
    // Preserve the on-disk marker so upgrading doesn’t repeat first-launch guidance.
    static let didLaunch = "oneclickai.didOpenWorkbench"
    static let agents = "oneclickai.agents"
    static let customWorkflows = "oneclickai.customWorkflows"
    static let workflowShortcutAssignments = "oneclickai.workflowShortcutAssignments"
    static let disabledGlobalWorkflowAssignments = "oneclickai.disabledGlobalWorkflowAssignments"
    static let managedApplications = "oneclickai.managedApplications"
    static let autoSelectionAssignments = "oneclickai.autoSelectionAssignments"
    static let appShortcutAssignments = "oneclickai.appShortcutAssignments"
    static let agentShortcutAssignments = "oneclickai.agentShortcutAssignments"
    static let disabledGlobalAgentAssignments = "oneclickai.disabledGlobalAgentAssignments"
    static let preferredAppAgentAssignments = "oneclickai.preferredAppAgentAssignments"
    static let resultHandlingAssignments = "oneclickai.resultHandlingAssignments"
    static let serviceConfigs = "oneclickai.serviceConfigs"
    static let recordHistory = "oneclickai.recordHistory"
    static let historyRecords = "oneclickai.historyRecords"
    static let shortcutMode = "oneclickai.shortcutMode"
    static let appearancePreference = "oneclickai.appearancePreference"
    static let autoApplyReplacement = "oneclickai.autoApplyReplacement"
    static let autoSelectionMode = "oneclickai.autoSelectionMode"
    static let defaultResultHandlingMode = "oneclickai.defaultResultHandlingMode"
    static let resultFloatingDisplayDuration = "oneclickai.resultFloatingDisplayDuration"
    static let resultWindowPositionMode = "oneclickai.resultWindowPositionMode"
    static let pinResultWindowWhenDisplayed = "oneclickai.pinResultWindowWhenDisplayed"
    static let resultWindowMaxHeightPercentage = "oneclickai.resultWindowMaxHeightPercentage"
    static let resultKeyboardFirst = "oneclickai.resultKeyboardFirst"
    static let resultWindowActionLayout = "oneclickai.resultWindowActionLayout"
    static let resultWindowExpandGroupsByDefault = "oneclickai.resultWindowExpandGroupsByDefault"
    static let resultWindowLastFrame = "oneclickai.resultWindowLastFrame"
    static let useParallelServiceRace = "oneclickai.useParallelServiceRace"
    static let parallelServiceMaxConcurrency = "oneclickai.parallelServiceMaxConcurrency"
    static let showAgentIcons = "oneclickai.showAgentIcons"
    static let statusMenuTrendRange = "oneclickai.statusMenuTrendRange"
    static let statusMenuTrendMetric = "oneclickai.statusMenuTrendMetric"
    static let statusMenuChartStyle = "oneclickai.statusMenuChartStyle"
}

@MainActor
final class UserDefaultsStore {
    static let shared = UserDefaultsStore()

    private let defaults: UserDefaults
    private let encoder = UserDefaultsStore.makeEncoder()
    private let decoder = JSONDecoder()

    nonisolated static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        decoder.dateDecodingStrategy = .iso8601
        // A stored preset or earlier record does not imply a choice to replace
        // text or record the next action. Honor explicit settings, including the
        // old replacement switch, and persist the same fallback across launches.
        if defaults.object(forKey: PreferenceKeys.defaultResultHandlingMode) == nil {
            let replace = (defaults.object(forKey: PreferenceKeys.autoApplyReplacement) as? Bool) ?? false
            let mode: AIResultHandlingMode = replace ? .replaceSelection : .showFloatingPanel
            defaults.set(mode.rawValue, forKey: PreferenceKeys.defaultResultHandlingMode)
        }
        if defaults.object(forKey: PreferenceKeys.recordHistory) == nil {
            defaults.set(false, forKey: PreferenceKeys.recordHistory)
        }
        if defaults.object(forKey: PreferenceKeys.resultFloatingDisplayDuration) == nil {
            let existingSetup = [PreferenceKeys.serviceConfigs, PreferenceKeys.agents, PreferenceKeys.historyRecords,
                                 PreferenceKeys.agentShortcutAssignments, PreferenceKeys.customWorkflows]
                .contains { defaults.object(forKey: $0) != nil }
            defaults.set(existingSetup ? 6.0 : 0.0, forKey: PreferenceKeys.resultFloatingDisplayDuration)
        }
        defaults.register(defaults: [
            PreferenceKeys.shortcutMode: ShortcutMode.fnKey.rawValue,
            PreferenceKeys.appearancePreference: AppearancePreference.system.rawValue,
            PreferenceKeys.autoSelectionMode: AutoSelectionMode.disabled.rawValue,
            PreferenceKeys.resultWindowPositionMode: ResultWindowPositionMode.mouseRight.rawValue,
            PreferenceKeys.pinResultWindowWhenDisplayed: false,
            PreferenceKeys.resultWindowMaxHeightPercentage: ResultWindowMaxHeightOption.percent60.rawValue,
            PreferenceKeys.resultWindowActionLayout: ResultWindowActionLayout.followMouse.rawValue,
            PreferenceKeys.resultKeyboardFirst: false,
            PreferenceKeys.resultWindowExpandGroupsByDefault: true,
            PreferenceKeys.useParallelServiceRace: false,
            PreferenceKeys.parallelServiceMaxConcurrency: 2,
            PreferenceKeys.showAgentIcons: true,
            PreferenceKeys.statusMenuTrendRange: StatusMenuTrendRange.days7.rawValue,
            PreferenceKeys.statusMenuTrendMetric: StatusMenuTrendMetric.invocations.rawValue,
            PreferenceKeys.statusMenuChartStyle: StatusMenuChartStyle.line.rawValue,
        ])
    }

    func loadCodable<T: Codable>(_ type: T.Type, forKey key: String, default fallback: T) -> T {
        guard let data = defaults.data(forKey: key),
              let value = try? decoder.decode(type, from: data) else {
            return fallback
        }
        return value
    }

    // Existing credential-bearing preferences must never be overwritten on a decode error.
    func readConfiguration<T: Decodable>(_ type: T.Type, forKey key: String) throws -> T? {
        guard defaults.object(forKey: key) != nil else { return nil }
        guard let data = defaults.data(forKey: key) else { throw CredentialError.damagedPreferences }
        return try decoder.decode(type, from: data)
    }

    func saveCodable<T: Codable>(_ value: T, forKey key: String) {
        guard let data = try? encoder.encode(value) else { return }
        defaults.set(data, forKey: key)
    }

    func string(for key: String, default fallback: String) -> String {
        defaults.string(forKey: key) ?? fallback
    }

    func bool(for key: String, default fallback: Bool) -> Bool {
        defaults.object(forKey: key) == nil ? fallback : defaults.bool(forKey: key)
    }

    func integer(for key: String, default fallback: Int) -> Int {
        defaults.object(forKey: key) == nil ? fallback : defaults.integer(forKey: key)
    }

    func set(_ value: String, for key: String) {
        defaults.set(value, forKey: key)
    }

    func set(_ value: Bool, for key: String) {
        defaults.set(value, forKey: key)
    }

    func set(_ value: Int, for key: String) {
        defaults.set(value, forKey: key)
    }

    func set(_ value: Data, for key: String) {
        defaults.set(value, forKey: key)
    }

    func removeValue(for key: String) {
        defaults.removeObject(forKey: key)
    }
}
