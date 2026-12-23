import AppKit
import SwiftUI

/// SwiftUI Text inside a ScrollView measures the complete result to find its
/// height. TextKit can lay out visible paragraphs while retaining full selection.
struct LongResultView: NSViewRepresentable {
    let text: String
    let monospaced: Bool

    func makeNSView(context: Context) -> NSScrollView { Self.makeScrollView() }

    static func makeScrollView() -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.drawsBackground = false
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        guard let view = scroll.documentView as? NSTextView else { return scroll }
        view.isRichText = false
        view.isEditable = false
        view.isSelectable = true
        view.drawsBackground = false
        view.usesFindBar = true
        view.textContainerInset = NSSize(width: 13, height: 16)
        view.textContainer?.widthTracksTextView = true
        view.layoutManager?.allowsNonContiguousLayout = true
        view.setAccessibilityLabel(tr("结果"))
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 5
        view.defaultParagraphStyle = paragraph
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) { apply(to: scroll) }

    func apply(to scroll: NSScrollView) {
        guard let view = scroll.documentView as? NSTextView else { return }
        let font = monospaced ? NSFont.monospacedSystemFont(ofSize: 15, weight: .regular)
                              : NSFont.systemFont(ofSize: 15)
        if view.font != font { view.font = font }
        guard !view.string.utf8.elementsEqual(text.utf8) else { return }
        view.string = text
        view.setSelectedRange(NSRange(location: 0, length: 0))
        view.scrollToBeginningOfDocument(nil)
    }
}
