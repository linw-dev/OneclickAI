import AppKit
import Foundation

@MainActor
final class ManagedApplicationsStore: ObservableObject {
    static let shared = ManagedApplicationsStore()

    private let store: UserDefaultsStore

    @Published private(set) var managedApplications: [KnownApplicationPreset] {
        didSet {
            store.saveCodable(managedApplications, forKey: PreferenceKeys.managedApplications)
        }
    }

    @Published private(set) var installedApplications: [KnownApplicationPreset] = []
    @Published private(set) var isLoadingInstalledApplications = false

    private var hasLoadedInstalledApplications = false

    init(store: UserDefaultsStore = .shared) {
        self.store = store
        let saved = store.loadCodable([KnownApplicationPreset].self, forKey: PreferenceKeys.managedApplications, default: [])
        let assigned = Self.applicationsWithRules(in: store)
        // Keep partial lists, customized apps and all configured rules. Only
        // suppress an untouched copy of the old automatically generated list.
        if assigned.isEmpty && ApplicationCatalog.isUntouchedLegacyList(saved) {
            managedApplications = []
        } else {
            managedApplications = (saved + assigned)
                .filter { !$0.id.isEmpty }
                .removingDuplicates(by: \.id)
                .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
        }
    }

    func refreshInstalledApplicationsIfNeeded() async {
        guard !hasLoadedInstalledApplications else { return }
        await reloadInstalledApplications()
    }

    func reloadInstalledApplications() async {
        guard !isLoadingInstalledApplications else { return }
        isLoadingInstalledApplications = true
        let scanned = await Task.detached(priority: .userInitiated) {
            Self.scanInstalledApplications()
        }.value

        // An app may have been added or removed while the file scan was running.
        let currentManaged = managedApplications
        let merged = Self.mergeInstalledWithManaged(installed: scanned, managed: currentManaged)
        installedApplications = merged
        hasLoadedInstalledApplications = true
        isLoadingInstalledApplications = false

        let byID = Dictionary(merged.map { ($0.bundleIdentifier, $0) }, uniquingKeysWith: { first, _ in first })
        let updatedManaged = currentManaged.map { byID[$0.bundleIdentifier] ?? $0 }
        if updatedManaged != currentManaged {
            managedApplications = updatedManaged
        }
    }

    func add(_ application: KnownApplicationPreset) {
        guard !application.id.isEmpty, !managedApplications.contains(where: { $0.id == application.id }) else { return }
        managedApplications = (managedApplications + [application]).sorted {
            $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
        }
    }

    func removeRules(_ scope: ApplicationRuleScope, clearAssignments: (ApplicationRuleScope) -> Void) {
        clearAssignments(scope)
        managedApplications.removeAll { scope.includes($0.id) }
    }

    func application(bundleIdentifier: String?) -> KnownApplicationPreset? {
        guard let bundleIdentifier else { return nil }
        return managedApplications.first(where: { $0.bundleIdentifier == bundleIdentifier })
    }

    func availableApplications(searchText: String = "") -> [KnownApplicationPreset] {
        let existing = Set(managedApplications.map(\.bundleIdentifier))
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return installedApplications.filter { app in
            guard !existing.contains(app.bundleIdentifier) else { return false }
            guard !query.isEmpty else { return true }
            return app.displayName.localizedCaseInsensitiveContains(query) ||
            app.bundleIdentifier.localizedCaseInsensitiveContains(query)
        }
    }

    // Some old settings contain scoped assignments without a managed-app list.
    // Include those apps in the editor so existing behavior is never hidden.
    private static func applicationsWithRules(in store: UserDefaultsStore) -> [KnownApplicationPreset] {
        var result: [KnownApplicationPreset] = []
        func include<T: Codable>(_ type: T.Type, _ key: String,
                                 _ application: (T) -> (String?, String?)) {
            for assignment in store.loadCodable([T].self, forKey: key, default: []) {
                let (bundle, name) = application(assignment)
                guard let bundle, !bundle.isEmpty else { continue }
                result.append(.init(displayName: name?.nonEmpty ?? bundle, bundleIdentifier: bundle))
            }
        }
        include(AppAutoSelectionAssignment.self, PreferenceKeys.autoSelectionAssignments) {
            ($0.bundleIdentifier, $0.applicationName)
        }
        include(AppResultHandlingAssignment.self, PreferenceKeys.resultHandlingAssignments) {
            ($0.bundleIdentifier, $0.applicationName)
        }
        include(AppShortcutAssignment.self, PreferenceKeys.appShortcutAssignments) {
            ($0.bundleIdentifier, $0.applicationName)
        }
        include(AgentShortcutAssignment.self, PreferenceKeys.agentShortcutAssignments) {
            ($0.bundleIdentifier, $0.applicationName)
        }
        include(WorkflowShortcutAssignment.self, PreferenceKeys.workflowShortcutAssignments) {
            ($0.bundleIdentifier, $0.applicationName)
        }
        include(AppPreferredAgentAssignment.self, PreferenceKeys.preferredAppAgentAssignments) {
            ($0.bundleIdentifier, $0.applicationName)
        }
        include(AppDisabledGlobalAgentAssignment.self, PreferenceKeys.disabledGlobalAgentAssignments) {
            ($0.bundleIdentifier, $0.applicationName)
        }
        include(AppDisabledGlobalWorkflowAssignment.self, PreferenceKeys.disabledGlobalWorkflowAssignments) {
            ($0.bundleIdentifier, $0.applicationName)
        }
        return result
    }

    private nonisolated static func mergeInstalledWithManaged(
        installed: [KnownApplicationPreset],
        managed: [KnownApplicationPreset]
    ) -> [KnownApplicationPreset] {
        var result = Dictionary(uniqueKeysWithValues: installed.map { ($0.bundleIdentifier, $0) })
        for app in managed where result[app.bundleIdentifier] == nil {
            result[app.bundleIdentifier] = app
        }
        return result.values.sorted {
            $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
        }
    }

    private nonisolated static func scanInstalledApplications() -> [KnownApplicationPreset] {
        let searchPaths = [
            "/Applications",
            "/Applications/Utilities",
            "/Applications/Setapp",
            "/System/Applications",
            "/System/Applications/Utilities",
            NSString(string: "~/Applications").expandingTildeInPath,
        ]

        var appsByBundleIdentifier: [String: KnownApplicationPreset] = [:]
        let fileManager = FileManager.default

        for path in searchPaths {
            let rootURL = URL(fileURLWithPath: path)
            guard fileManager.fileExists(atPath: rootURL.path) else { continue }
            guard let enumerator = fileManager.enumerator(
                at: rootURL,
                includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else {
                continue
            }

            for case let url as URL in enumerator {
                guard url.pathExtension.caseInsensitiveCompare("app") == .orderedSame else {
                    continue
                }

                guard let bundle = Bundle(url: url),
                      let bundleIdentifier = bundle.bundleIdentifier,
                      !bundleIdentifier.isEmpty
                else {
                    continue
                }

                let displayName =
                    (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .nonEmpty ??
                    (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .nonEmpty ??
                    url.deletingPathExtension().lastPathComponent

                let candidate = KnownApplicationPreset(
                    displayName: displayName,
                    bundleIdentifier: bundleIdentifier,
                    appPath: url.path
                )

                if let existing = appsByBundleIdentifier[bundleIdentifier] {
                    let shouldReplace = (existing.appPath ?? "").hasPrefix("/System/") && !candidate.appPath.orEmpty.hasPrefix("/System/")
                    if shouldReplace {
                        appsByBundleIdentifier[bundleIdentifier] = candidate
                    }
                } else {
                    appsByBundleIdentifier[bundleIdentifier] = candidate
                }
            }
        }

        return appsByBundleIdentifier.values.sorted {
            $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
        }
    }
}

private extension Array {
    func removingDuplicates<Key: Hashable>(by keyPath: KeyPath<Element, Key>) -> [Element] {
        var seen = Set<Key>()
        return filter { seen.insert($0[keyPath: keyPath]).inserted }
    }
}

private extension Optional where Wrapped == String {
    var orEmpty: String { self ?? "" }
}

private extension String {
    var nonEmpty: String? {
        isEmpty ? nil : self
    }
}
