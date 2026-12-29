import AppKit
import IOKit.hidsystem

enum InputMonitoringPermissionStatus: String, Sendable {
    case granted
    case denied
    case unknown

    var displayName: String {
        switch self {
        case .granted:
            return tr("已授权")
        case .denied:
            return tr("未授权")
        case .unknown:
            return tr("待确认")
        }
    }

    var systemImage: String {
        switch self {
        case .granted:
            return "checkmark.shield.fill"
        case .denied:
            return "exclamationmark.shield.fill"
        case .unknown:
            return "questionmark.shield"
        }
    }
}

@MainActor
final class InputMonitoringPermissionHelper {
    static let shared = InputMonitoringPermissionHelper()
    enum Action { case request, openSettings }

    private let check: @MainActor () -> InputMonitoringPermissionStatus
    private let request: @MainActor () -> Void
    private let open: @MainActor () -> Void

    init(
        check: @escaping @MainActor () -> InputMonitoringPermissionStatus = InputMonitoringPermissionHelper.systemStatus,
        request: @escaping @MainActor () -> Void = { _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent) },
        open: @escaping @MainActor () -> Void = InputMonitoringPermissionHelper.openSettings
    ) {
        self.check = check
        self.request = request
        self.open = open
    }

    func refreshStatus() -> InputMonitoringPermissionStatus { check() }

    /// macOS may suppress a repeated prompt or publish access asynchronously.
    /// Never infer a grant from the request's return value or from a drag.
    func begin(_ action: Action, showCoach: @MainActor () -> Void) -> InputMonitoringPermissionStatus {
        var status = check()
        if action == .request, status == .unknown {
            request()
            status = check()
        }
        if status != .granted { showCoach() }
        if action == .openSettings || status != .granted { open() }
        return status
    }

    private static func systemStatus() -> InputMonitoringPermissionStatus {
        switch IOHIDCheckAccess(kIOHIDRequestTypeListenEvent).rawValue {
        case kIOHIDAccessTypeGranted.rawValue: .granted
        case kIOHIDAccessTypeDenied.rawValue: .denied
        default: .unknown
        }
    }

    private static func openSettings() {
        for address in [
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_ListenEvent",
            "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent",
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension"
        ] {
            if let url = URL(string: address), NSWorkspace.shared.open(url) { return }
        }
    }
}
