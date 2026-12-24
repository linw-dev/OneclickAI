import AppKit
import OneclickReview
import SwiftUI
import Testing
@testable import OneclickAI

@MainActor
@Test func reviewDetailsShowCompleteSelectablePlainText() async throws {
    let old = "https://old.invalid/路径/" + String(repeating: "e\u{301}-", count: 35) + "?doc=7"
    let new = "https://new.invalid/路径/" + String(repeating: "é-", count: 35) + "?doc=8"
    for (before, after) in [(old, new), (old, ""), ("", new)] {
        let review = try await DraftReview.compare(before, after)
        let edit = try #require(review?.edits.first)
        let host = NSHostingView(rootView: ReviewDetailView(edit: edit, monospaced: false))
        host.frame.size = host.fittingSize
        host.layoutSubtreeIfNeeded()

        func fields(in view: NSView) -> [NSTextView] {
            if let text = view as? NSTextView { return [text] }
            return view.subviews.flatMap { fields(in: $0) }
        }
        let views = fields(in: host)
        let parts = [(tr("修改前"), before), (tr("修改后"), after)].filter { !$0.1.isEmpty }
        #expect(views.count == parts.count)
        for (label, value) in parts {
            let view = try #require(views.first { $0.accessibilityLabel() == label })
            #expect(view.string.utf8.elementsEqual(value.utf8))
            #expect(view.isSelectable && !view.isEditable && !view.isRichText)
            #expect(!view.isAutomaticLinkDetectionEnabled)
            let storage = try #require(view.textStorage)
            storage.enumerateAttribute(.link, in: NSRange(location: 0, length: storage.length)) { link, _, _ in
                #expect(link == nil)
            }
        }
    }
}

@MainActor
@Test func reviewChoicesLeaveBothDraftSelectionsAndUndoStacksIntact() async throws {
    let model = DraftComparison()
    model.prepare(original: "Send at 15:45", revision: "Share at 16:30")
    let host = NSHostingView(rootView: DraftComparisonView(model: model, ready: { true }, accept: { _, _ in }))
    host.frame.size = NSSize(width: 750, height: 315)
    host.layoutSubtreeIfNeeded()
    let original = try #require(model.originalEditor.view)
    let revision = try #require(model.revisionEditor.view)
    let selection = NSRange(location: 1, length: 3)
    for view in [original, revision] {
        view.insertText("!", replacementRange: NSRange(location: view.string.utf16.count, length: 0))
        view.breakUndoCoalescing()
        view.setSelectedRange(selection)
    }
    let comparison = try await DraftReview.compare(model.pair.original, model.pair.revision)
    var session = DraftReviewSession(try #require(comparison))
    session.keepMarked()
    #expect(session.preview.text == "Share at 15:45!")
    session.undo()
    #expect(session.preview.text == "Share at 16:30!")
    host.layoutSubtreeIfNeeded()
    #expect(original.selectedRange() == selection && revision.selectedRange() == selection)
    let leftUndo = try #require(original.undoManager)
    let rightUndo = try #require(revision.undoManager)
    #expect(leftUndo !== rightUndo && leftUndo.canUndo && rightUndo.canUndo)
    rightUndo.undo()
    #expect(model.pair.original == "Send at 15:45!" && model.pair.revision == "Share at 16:30")
    #expect(original.selectedRange() == selection)
    leftUndo.undo()
    host.layoutSubtreeIfNeeded()
    #expect(model.pair.original == "Send at 15:45" && model.pair.revision == "Share at 16:30")
}

@MainActor
@Test func reviewCheckboxLabelsDescribeTheChangeAndBoundLongText() async throws {
    func label(_ before: String, _ after: String) async throws -> String {
        let review = try await DraftReview.compare(before, after)
        return DraftReviewSheet.choiceLabel(try #require(review?.edits.first))
    }
    let blank = try await label("  ", "\t")
    #expect(blank.contains(tr("空格数 \(2)")) && blank.contains(tr("制表符数 \(1)")))
    let newline = try await label("\r\n", "\n")
    let before = tr("\("CRLF") 换行数 \(1)"), after = tr("\("LF") 换行数 \(1)")
    #expect(newline == tr("采用第 \(1) 处改动，修改前 \(before)，修改后 \(after)"))
    let value = "100% %lld " + String(repeating: "👩🏽‍💻", count: 48) + "tail"
    let inserted = try await label("", value)
    #expect(inserted.contains(tr("此处没有文本")) && inserted.contains(String(value.prefix(48)) + "…"))
    #expect(!inserted.contains("tail"))
}

@MainActor
@Test func reviewOnlyFocusedRowReportsSelectedAfterKeepingOriginals() async throws {
    let input = "Send by 15:00", result = "Share by 16:00"
    let comparison = try await DraftReview.compare(input, result)
    let review = try #require(comparison)
    try #require(review.edits.count == 2)
    var session = DraftReviewSession(review)
    session.chooseAll(false)
    let sheet = DraftReviewSheet(input: input, result: result, monospaced: false, useAsInput: { _ in })
    for focus in review.edits.indices {
        session.select(focus)
        for edit in review.edits {
            let row = sheet.choice(edit, state: session).frame(width: 340).environment(\.accessibilityEnabled, true)
            let host = NSHostingView(rootView: row)
            host.frame.size = host.fittingSize
            host.layoutSubtreeIfNeeded()
            let children = host.accessibilityChildren() ?? []
            let button = try #require(children.first { ($0 as AnyObject).accessibilityRole?() == .button })
            let selected = (button as AnyObject).isAccessibilitySelected?()
            #expect(selected == (edit.id == focus))
        }
    }
}
