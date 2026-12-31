import AppKit
import SwiftUI
import Testing
@testable import OneclickAI

private struct InputExample: View {
    @ViewState private var address = "https://example.invalid/" + String(repeating: "example/", count: 30)
    @ViewState private var secret = ""

    var body: some View {
        VStack(spacing: 12) {
            SettingsTextField("URL", text: $address)
            SettingsFieldRow("API Key", symbol: "key") {
                SecureField("API Key", text: $secret).settingsInput()
            }
            SettingsTextField("Locked", text: .constant("")).disabled(true)
        }
        .padding(16)
    }
}

@MainActor
private func withInputExample(_ check: (NSWindow, [NSTextField]) async throws -> Void) async throws {
    _ = NSApplication.shared
    let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 654, height: 192),
                          styleMask: [.titled, .resizable, .nonactivatingPanel], backing: .buffered, defer: false)
    window.hidesOnDeactivate = false
    window.isReleasedWhenClosed = false
    defer { window.close() }
    let host = NSHostingView(rootView: InputExample())
    window.contentView = host
    func fields(_ view: NSView) -> [NSTextField] {
        if let field = view as? NSTextField { return [field] }
        return view.subviews.flatMap { fields($0) }
    }
    try await waitForAppState {
        host.layoutSubtreeIfNeeded()
        return fields(host).filter { $0.bounds.width > 0 }.count == 3
    }
    let inputs = fields(host).sorted { $0.convert($0.bounds, to: nil).midY > $1.convert($1.bounds, to: nil).midY }
    try #require(inputs.count == 3)
    try await check(window, inputs)
}

@MainActor
@Test func settingsFieldsExpandWithWindowAndStayAligned() async throws {
    try await withInputExample { window, fields in
        let host = try #require(window.contentView)
        let first = fields[0]
        let key = fields[1]
        #expect(key is NSSecureTextField)
        let width = first.bounds.width
        #expect(width > 400 && width < host.bounds.width - SettingsFieldMetrics.labelWidth)
        #expect(abs(first.convert(NSPoint.zero, to: host).x - key.convert(NSPoint.zero, to: host).x) < 1)
        #expect(abs(width - key.bounds.width) < 1)
        let enlarged = NSSize(width: host.bounds.width + 240, height: host.bounds.height)
        window.setContentSize(enlarged)
        try await waitForAppState {
            host.layoutSubtreeIfNeeded()
            return first.bounds.width >= width + 239
        }
        #expect(abs(first.bounds.width - key.bounds.width) < 1)
        #expect(key.window === window)
    }
}

@MainActor
@Test(.enabled(if: ProcessInfo.processInfo.environment["ONECLICK_MENU_WINDOW"] == "1"))
func settingsFieldsNativeWindow() async throws {
    try await withInputExample { window, fields in
        window.makeKeyAndOrderFront(nil)
        try await waitForAppState { window.isKeyWindow }
        let address = fields[0]
        let key = fields[1]
        #expect(window.makeFirstResponder(address))
        try await waitForAppState { address.currentEditor() != nil }
        let editor = try #require(address.currentEditor() as? NSTextView)
        editor.setSelectedRange(NSRange(location: 8, length: 7))
        let originalWidth = address.bounds.width
        window.setContentSize(NSSize(width: 924, height: 192))
        try await waitForAppState { address.bounds.width > originalWidth }
        #expect(address.currentEditor() === editor)
        #expect(editor.selectedRange() == NSRange(location: 8, length: 7))
        let tab = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, characters: "\t", charactersIgnoringModifiers: "\t", isARepeat: false, keyCode: 48))
        window.sendEvent(tab)
        try await waitForAppState { key.currentEditor() != nil }

        // Dispatch only inside the fixture window, without using the system event tap.
        @MainActor func clickPadding(_ field: NSTextField) throws {
            let rect = field.convert(field.bounds, to: nil)
            let point = field === address ? NSPoint(x: rect.minX - 5, y: rect.midY)
                                         : NSPoint(x: rect.midX, y: rect.midY + 14)
            for type: NSEvent.EventType in [.leftMouseDown, .leftMouseUp] {
                let event = try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
                window.sendEvent(event)
            }
        }
        try clickPadding(address)
        try await waitForAppState { address.currentEditor() != nil }
        try clickPadding(key)
        try await waitForAppState { key.currentEditor() != nil }
        #expect(!fields[2].isEnabled)
        try clickPadding(fields[2])
        #expect(fields[2].currentEditor() == nil)
    }
}
