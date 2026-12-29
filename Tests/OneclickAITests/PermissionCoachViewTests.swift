import AppKit
import SwiftUI
import Testing
@testable import OneclickAI

@MainActor
@Test func permissionCoachExcludesUnstableLocations() {
    for path in ["/Volumes/OneclickAI/OneclickAI.app", "/private/var/folders/tmp/AppTranslocation/abc/d/OneclickAI.app",
                 "/Applications/OneclickAI", "/Applications/OneclickAI.app/Contents/MacOS/OneclickAI"] {
        #expect(!PermissionCoachView.canOffer(URL(fileURLWithPath: path)))
    }
    #expect(PermissionCoachView.canOffer(URL(fileURLWithPath: "/Applications/OneclickAI.app")))
    #expect(PermissionCoachView.canOffer(URL(fileURLWithPath: "/Example/Applications/OneclickAI.app")))
}

private let coachKinds: [PermissionCoachKind] = [
    .accessibility(modern: false), .accessibility(modern: true), .inputMonitoring
]

@Test func inputMonitoringCoachNamesTheMatchingSettingsList() {
    let label = PermissionCoachKind.inputMonitoring.dragLabel
    #expect(label == tr("拖入「输入监控」列表"))
    let en = InterfaceLanguage.english.bundle
    #expect(String(localized: "拖入「输入监控」列表", bundle: en) == "Drag into Input Monitoring")
    #expect(String(localized: "若系统提示，请退出并重新打开 OneclickAI。", bundle: en) == "If prompted, quit and reopen OneclickAI.")
}

// Exercise AppKit's actual file writer and the path button without initiating a
// drag to another app, invoking Finder or changing the system clipboard.
@MainActor
@Test(arguments: coachKinds)
func permissionCoachOffersApplicationURLAndPlainPath(kind: PermissionCoachKind) async throws {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let app = URL(fileURLWithPath: "/Applications/OneclickAI 示例.app")
    let original = board.changeCount
    var dismissed = false
    let card = PermissionCoachView(kind: kind, granted: false, applicationURL: app,
                                   pasteboard: PasteboardManager(pasteboard: board)) { dismissed = true }
    let host = NSHostingView(rootView: card.environment(\.accessibilityEnabled, true))
    let panel = NSPanel(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    panel.isReleasedWhenClosed = false
    defer { panel.close() }
    panel.isMovableByWindowBackground = true
    panel.contentView = host
    host.layoutSubtreeIfNeeded()
    #expect(host.frame.width == 300)
    #expect(host.frame.height > 150 && host.frame.height < 500)

    func drag(in view: NSView) -> ApplicationDragSource? {
        if let drag = view as? ApplicationDragSource { return drag }
        for child in view.subviews {
            if let drag = drag(in: child) { return drag }
        }
        return nil
    }
    let source = try #require(drag(in: host))
    #expect(!source.mouseDownCanMoveWindow)
    #expect(source.acceptsFirstMouse(for: nil))
    #expect(source.frame.width > 200 && source.frame.height >= 44)
    let point = NSPoint(x: 100, y: 30)
    #expect(host.hitTest(source.convert(point, to: host.superview)) === source)
    let item = try #require(source.draggingItem(at: point))
    let writer = try #require(item.item as? NSURL)
    #expect(writer as URL == app)
    #expect(board.changeCount == original)
    try #require(board.writeObjects([writer]))
    #expect(board.types?.contains(.fileURL) == true)
    let beforeClick = board.changeCount

    func button(_ title: String) -> AnyObject? {
        host.layoutSubtreeIfNeeded()
        return (host.accessibilityChildren() ?? []).map { $0 as AnyObject }.first {
            $0.accessibilityRole?() == .button && $0.accessibilityLabel?() == title
        }
    }
    #expect(button(tr("在访达中显示")) != nil)
    let copy = try #require(button(tr("复制应用路径")))
    #expect(board.changeCount == beforeClick)
    _ = copy.accessibilityPerformPress?()
    try await waitForAppState { button(tr("已复制")) != nil }
    #expect(board.string(forType: .string) == app.path)
    #expect(!dismissed)
    let close = try #require(button(tr("关闭")))
    _ = close.accessibilityPerformPress?()
    try await waitForAppState { dismissed }
}

@MainActor
@Test(arguments: coachKinds, [false, true])
func permissionCoachHidesActionsAfterGrantOrWhenNotInstalled(kind: PermissionCoachKind, granted: Bool) {
    let url = granted ? URL(fileURLWithPath: "/Applications/OneclickAI.app") : nil
    let card = PermissionCoachView(kind: kind, granted: granted, applicationURL: url) {}
    let host = NSHostingView(rootView: card.environment(\.accessibilityEnabled, true))
    host.frame.size = host.fittingSize
    host.layoutSubtreeIfNeeded()
    let buttons = (host.accessibilityChildren() ?? []).map { $0 as AnyObject }.filter {
        $0.accessibilityRole?() == .button
    }
    #expect(buttons.compactMap { $0.accessibilityLabel?() } == [tr("关闭")])
}
