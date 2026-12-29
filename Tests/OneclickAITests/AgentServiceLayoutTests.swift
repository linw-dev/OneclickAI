import AppKit
import SwiftUI
import Testing
@testable import OneclickAI

// Exercise the same grouped Form as the Agent tab. Its insets and automatic
// labels affect how much space is actually available to the nested editor.
@MainActor
@Test(arguments: [450, 640, 800])
func agentOverridesStayInsideTheirPane(width: Int) async throws {
    _ = NSApplication.shared
    let fixture = PreferenceFixture()
    defer { fixture.cleanUp() }
    let registry = fixture.registry()
    var service = registry.addService(kind: .openAI)
    service.isEnabled = true
    service.displayName = String(repeating: "International 供应商 ", count: 6)
    service.modelParameters[0].displayName = String(repeating: "Temperature 温度 ", count: 6)
    service.modelParameters.append(.init(key: "options.output", valueType: .string,
                                         stringValue: String(repeating: "text", count: 30)))
    registry.update(service)

    let form = Form {
        Section(tr("供应商与参数覆盖")) {
            AgentServiceBindingsSplitView(agent: .constant(AIAgent.defaults[0]))
        }
    }.formStyle(.grouped).environmentObject(registry)
    let host = NSHostingView(rootView: form)
    let frame = NSRect(x: 0, y: 0, width: width, height: 460)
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
    for rect in rects {
        #expect(rect.minX >= clip.bounds.minX && rect.maxX <= clip.bounds.maxX)
        #expect(abs(rect.maxX - rects[0].maxX) <= 1)
    }
    let split = descendants(host).compactMap { $0 as? NSSplitView }.first
    if width == 450 { #expect(split == nil) }
    if width == 800 { #expect(split != nil) }
    if let split {
        let pane = detail.convert(detail.bounds, to: split)
        #expect(pane.maxX <= split.bounds.maxX + 1)
    }
}
