import AppKit
import Foundation

@MainActor
final class ManagedApplicationsStore: ObservableObject {
    static let shared = ManagedApplicationsStore()

    @Published var managedApplications: [KnownApplicationPreset] {
        didSet {
            UserDefaultsStore.shared.saveCodable(managedApplications, forKey: PreferenceKeys.managedApplications)
        }
    }

    @Published private(set) var installedApplications: [KnownApplicationPreset] = []
    @Published private(set) var isLoadingInstalledApplications = false

    private var hasLoadedInstalledApplications = false

    private init() {
        let fallback = Self.makeFallbackManagedApplications()
        managedApplications = UserDefaultsStore.shared.loadCodable(
            [KnownApplicationPreset].self,
            forKey: PreferenceKeys.managedApplications,
            default: fallback
        )
        if managedApplications.isEmpty {
            managedApplications = fallback
        }
        normalizeManagedApplications()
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
        guard !managedApplications.contains(where: { $0.bundleIdentifier == application.bundleIdentifier }) else {
            return
        }
        managedApplications.append(application)
        normalizeManagedApplications()
    }

    func remove(_ application: KnownApplicationPreset) {
        managedApplications.removeAll { $0.bundleIdentifier == application.bundleIdentifier }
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

    private func normalizeManagedApplications() {
        managedApplications = managedApplications
            .removingDuplicates(by: \.bundleIdentifier)
            .sorted { lhs, rhs in
                lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
            }
    }

    private static func makeFallbackManagedApplications() -> [KnownApplicationPreset] {
        let store = UserDefaultsStore.shared
        let selectionAssignments = store.loadCodable([AppAutoSelectionAssignment].self, forKey: PreferenceKeys.autoSelectionAssignments, default: [])
        let shortcutAssignments = store.loadCodable([AppShortcutAssignment].self, forKey: PreferenceKeys.appShortcutAssignments, default: [])
        let agentShortcutAssignments = store.loadCodable([AgentShortcutAssignment].self, forKey: PreferenceKeys.agentShortcutAssignments, default: [])
        let workflowShortcutAssignments = store.loadCodable([WorkflowShortcutAssignment].self, forKey: PreferenceKeys.workflowShortcutAssignments, default: [])
        let resultHandlingAssignments = store.loadCodable([AppResultHandlingAssignment].self, forKey: PreferenceKeys.resultHandlingAssignments, default: [])

        var result = Dictionary(uniqueKeysWithValues: ApplicationCatalog.commonApplications.map { ($0.bundleIdentifier, $0) })

        for assignment in selectionAssignments {
            result[assignment.bundleIdentifier] = .init(
                displayName: assignment.applicationName,
                bundleIdentifier: assignment.bundleIdentifier
            )
        }

        for assignment in shortcutAssignments {
            result[assignment.bundleIdentifier] = .init(
                displayName: assignment.applicationName,
                bundleIdentifier: assignment.bundleIdentifier
            )
        }

        for assignment in agentShortcutAssignments where !(assignment.bundleIdentifier?.isEmpty ?? true) {
            guard let bundleIdentifier = assignment.bundleIdentifier else { continue }
            result[bundleIdentifier] = .init(
                displayName: assignment.applicationName ?? bundleIdentifier,
                bundleIdentifier: bundleIdentifier
            )
        }

        for assignment in workflowShortcutAssignments where !(assignment.bundleIdentifier?.isEmpty ?? true) {
            guard let bundleIdentifier = assignment.bundleIdentifier else { continue }
            result[bundleIdentifier] = .init(
                displayName: assignment.applicationName ?? bundleIdentifier,
                bundleIdentifier: bundleIdentifier
            )
        }

        for assignment in resultHandlingAssignments {
            result[assignment.bundleIdentifier] = .init(
                displayName: assignment.applicationName,
                bundleIdentifier: assignment.bundleIdentifier
            )
        }

        return result.values.sorted {
            $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
        }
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
