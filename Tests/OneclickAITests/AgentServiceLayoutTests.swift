import AppKit
import SwiftUI
import Testing
@testable import OneclickAI

// Exercise the actual editor at its available width after the page insets.
@MainActor
@Test(arguments: [450, 644, 800], [false, true])
func agentOverridesStayInsideTheirPane(width: Int, multiple: Bool) async throws {
    _ = NSApplication.shared
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let registry = fixture.registry()
    if multiple {
        let other = registry.addCustomService()
        registry.setEnabled(true, for: other.id)
    }
    var service = registry.addService(kind: .openAI)
    service.isEnabled = true
    service.displayName = String(repeating: "International 供应商 ", count: 6)
    service.modelParameters[0].displayName = String(repeating: "Temperature 温度 ", count: 6)
    service.modelParameters.append(.init(key: "options.output", valueType: .string,
                                         stringValue: String(repeating: "text", count: 30)))
    registry.update(service)

    // With two providers the preferred second provider owns the third field.
    let editor = AgentServiceBindingsSplitView(
        agent: .constant(AIAgent.defaults[0]), preferredServiceID: service.id
    ).environmentObject(registry)
    let host = NSHostingView(rootView: editor)
    let frame = NSRect(x: 0, y: 0, width: width, height: 420)
    let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    defer { window.close() }
    window.contentView = host
    window.setContentSize(frame.size)

    func descendants(_ view: NSView) -> [NSView] {
        [view] + view.subviews.flatMap { descendants($0) }
    }
    var fields: [NSTextField] = []
    try await waitForAppState {
        host.layoutSubtreeIfNeeded()
        fields = descendants(host).compactMap { $0 as? NSTextField }.filter(\.isEditable)
        return fields.count == 3 && fields.allSatisfy { $0.bounds.width > 0 }
    }
    let detail = try #require(fields.first?.enclosingScrollView)
    let clip = detail.contentView
    let rects = fields.map { $0.convert($0.bounds, to: clip) }
    #expect(rects[2].width > rects[0].width)
    for rect in rects {
        #expect(rect.minX >= clip.bounds.minX && rect.maxX <= clip.bounds.maxX)
        #expect(abs(rect.maxX - rects[0].maxX) <= 1)
    }
    let split = descendants(host).compactMap { $0 as? NSSplitView }.first
    let expectsSplit = multiple && width != 450
    #expect((split != nil) == expectsSplit)
    let paneInHost = detail.convert(detail.bounds, to: host)
    #expect(paneInHost.minX >= -1 && paneInHost.maxX <= frame.width + 1)
    if let split {
        let pane = detail.convert(detail.bounds, to: split)
        #expect(pane.maxX <= split.bounds.maxX + 1)
    }
}
