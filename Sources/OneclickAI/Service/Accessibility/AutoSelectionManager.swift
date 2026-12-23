import Foundation
import SwiftUI

@MainActor
final class AutoSelectionManager: ObservableObject {
    static let shared = AutoSelectionManager()

    @Published var defaultMode: AutoSelectionMode {
        didSet {
            UserDefaultsStore.shared.set(defaultMode.rawValue, for: PreferenceKeys.autoSelectionMode)
        }
    }

    @Published var assignments: [AppAutoSelectionAssignment] {
        didSet {
            UserDefaultsStore.shared.saveCodable(assignments, forKey: PreferenceKeys.autoSelectionAssignments)
        }
    }

    private init() {
        let store = UserDefaultsStore.shared
        self.defaultMode = AutoSelectionMode(
            rawValue: store.string(for: PreferenceKeys.autoSelectionMode, default: AutoSelectionMode.disabled.rawValue)
        ) ?? .disabled
        self.assignments = store.loadCodable([AppAutoSelectionAssignment].self, forKey: PreferenceKeys.autoSelectionAssignments, default: [])
    }

    func mode(for application: FrontmostApplicationInfo?) -> AutoSelectionMode {
        guard let application else {
            return defaultMode
        }
        return assignments.first(where: { $0.bundleIdentifier == application.bundleIdentifier })?.mode ?? defaultMode
    }

    func option(for preset: KnownApplicationPreset) -> AutoSelectionAppOption {
        guard let mode = assignments.first(where: { $0.bundleIdentifier == preset.bundleIdentifier })?.mode else {
            return .followGlobal
        }

        switch mode {
        case .disabled:
            return .disabled
        case .currentLine:
            return .currentLine
        case .currentParagraph:
            return .currentParagraph
        }
    }

    func setOption(_ option: AutoSelectionAppOption, for preset: KnownApplicationPreset) {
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
