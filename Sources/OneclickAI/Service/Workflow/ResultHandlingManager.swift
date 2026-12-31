import Foundation
import SwiftUI

@MainActor
final class ResultHandlingManager: ObservableObject {
    static let shared = ResultHandlingManager()

    @Published var defaultMode: AIResultHandlingMode {
        didSet {
            UserDefaultsStore.shared.set(defaultMode.rawValue, for: PreferenceKeys.defaultResultHandlingMode)
        }
    }

    @Published var assignments: [AppResultHandlingAssignment] {
        didSet {
            UserDefaultsStore.shared.saveCodable(assignments, forKey: PreferenceKeys.resultHandlingAssignments)
        }
    }

    private init() {
        let defaultModeRaw = UserDefaultsStore.shared.string(for: PreferenceKeys.defaultResultHandlingMode, default: "")
        self.defaultMode = AIResultHandlingMode(rawValue: defaultModeRaw) ?? .showFloatingPanel

        self.assignments = UserDefaultsStore.shared.loadCodable(
            [AppResultHandlingAssignment].self,
            forKey: PreferenceKeys.resultHandlingAssignments,
            default: []
        )
    }

    func mode(for application: FrontmostApplicationInfo?) -> AIResultHandlingMode {
        guard let application else {
            return defaultMode
        }
        return assignments.first(where: { $0.bundleIdentifier == application.bundleIdentifier })?.mode ?? defaultMode
    }

    func option(for preset: KnownApplicationPreset) -> AIResultHandlingAppOption {
        guard let mode = assignments.first(where: { $0.bundleIdentifier == preset.bundleIdentifier })?.mode else {
            return .followGlobal
        }

        switch mode {
        case .replaceSelection:
            return .replaceSelection
        case .copyResult:
            return .copyResult
        case .appendAfterSelection:
            return .appendAfterSelection
        case .showFloatingPanel:
            return .showFloatingPanel
        }
    }

    func setOption(_ option: AIResultHandlingAppOption, for preset: KnownApplicationPreset) {
        if let resolvedMode = option.resolvedMode {
            if let index = assignments.firstIndex(where: { $0.bundleIdentifier == preset.bundleIdentifier }) {
                assignments[index].mode = resolvedMode
                assignments[index].applicationName = preset.displayName
            } else {
                assignments.append(
                    .init(
                        applicationName: preset.displayName,
                        bundleIdentifier: preset.bundleIdentifier,
                        mode: resolvedMode
                    )
                )
            }
        } else {
            removeAssignment(for: preset)
        }
    }

    func removeAssignment(for preset: KnownApplicationPreset) {
        assignments.removeAll { $0.bundleIdentifier == preset.bundleIdentifier }
    }
}
