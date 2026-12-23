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
final class InputMonitoringPermissionHelper: ObservableObject {
    static let shared = InputMonitoringPermissionHelper()

    @Published private(set) var status: InputMonitoringPermissionStatus = .unknown

    private init() {
        status = refreshStatus()
    }

    @discardableResult
    func refreshStatus() -> InputMonitoringPermissionStatus {
        let accessType = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent)
        let resolvedStatus: InputMonitoringPermissionStatus

        switch accessType.rawValue {
        case kIOHIDAccessTypeGranted.rawValue:
            resolvedStatus = .granted
        case kIOHIDAccessTypeDenied.rawValue:
            resolvedStatus = .denied
        default:
            resolvedStatus = .unknown
        }

        status = resolvedStatus
        return resolvedStatus
    }

    @discardableResult
    func requestPermission() -> Bool {
        let granted = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
        status = refreshStatus()
        return granted
    }

    func openInputMonitoringSettings() {
        let candidates = [
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_ListenEvent",
            "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent",
        ]

        for rawValue in candidates {
            guard let url = URL(string: rawValue) else { continue }
            if NSWorkspace.shared.open(url) {
                return
            }
        }
    }
}
