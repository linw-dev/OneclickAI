import AppKit
import SwiftUI
import Testing
@testable import OneclickAI

@MainActor
@Test func inputNameFollowsSampleProvenanceEvenForIdenticalBytes() throws {
    let model = WorkbenchModel()
    defer { model.stop() }
    let workbench = WorkbenchView(model: model)
    let scroll = NativeTextPane.makeScrollView()
    let view = try #require(scroll.documentView as? NSTextView)
    let title = tr("原文")
    let example = model.input
    workbench.inputEditorPane.apply(to: scroll)
    let selection = NSRange(location: 3, length: 2)
    view.setSelectedRange(selection)
    #expect(view.accessibilityLabel() == tr("\(title)（示例）"))
    model.replaceInput(with: example)
    workbench.inputEditorPane.apply(to: scroll)
    #expect(view.accessibilityLabel() == title)
    model.useExample()
    workbench.inputEditorPane.apply(to: scroll)
    #expect(view.accessibilityLabel() == tr("\(title)（示例）"))
    #expect(view.string.utf8.elementsEqual(example.utf8) && view.selectedRange() == selection)
}

@MainActor
@Test func setupReadinessIsAValueAndDoesNotSelectAnAction() throws {
    let model = WorkbenchModel()
    defer { model.stop() }
    let workbench = WorkbenchView(model: model)
    let title = tr("辅助功能")
    for ready in [false, true] {
        let link = workbench.setupLink(title, ready: ready) {}
        let host = NSHostingView(rootView: link.environment(\.accessibilityEnabled, true))
        host.frame.size = host.fittingSize
        host.layoutSubtreeIfNeeded()
        let items = (host.accessibilityChildren() ?? []).map { $0 as AnyObject }
        let button = try #require(items.first { $0.accessibilityRole?() == .button })
        let status: String? = button.accessibilityValue?()
        #expect(button.accessibilityLabel?() == title)
        #expect(status == (ready ? tr("已配置") : tr("待配置")))
        #expect(button.isAccessibilitySelected?() == false)
    }
}
