import AppKit
import OneclickReview
import SwiftUI
import Testing
@testable import OneclickAI

@MainActor
private func withReviewControls(
    _ sheet: DraftReviewSheet, _ state: DraftReviewSession, _ edit: DraftReview.Edit,
    check: (AnyObject, AnyObject) throws -> Void
) throws {
    let row = sheet.choice(edit, state: state).frame(width: 340).environment(\.accessibilityEnabled, true)
    let host = NSHostingView(rootView: row)
    host.frame.size = host.fittingSize
    host.layoutSubtreeIfNeeded()
    let items = (host.accessibilityChildren() ?? []).map { $0 as AnyObject }
    let button = try #require(items.first { $0.accessibilityRole?() == .button })
    let checkbox = try #require(items.first { $0.accessibilityRole?() == .checkBox })
    try check(button, checkbox)
}

@MainActor
@Test func repeatedEditsHaveDistinctNavigationTargetsAndSeparateChoiceStates() async throws {
    let input = Array(repeating: "Discount at 15:00", count: 4).joined(separator: " and ") + "."
    let result = input.replacingOccurrences(of: "15:00", with: "16:00")
    let comparison = try await DraftReview.compare(input, result)
    let review = try #require(comparison)
    try #require(review.edits.count == 4)
    let sheet = DraftReviewSheet(input: input, result: result, monospaced: false) { _ in }
    var session = DraftReviewSession(review)
    for keep in [false, true] {
        session.chooseAll(!keep)
        session.select(0)
        var names = Set<String>()
        for edit in review.edits {
            try withReviewControls(sheet, session, edit) { button, checkbox in
                let label = try #require(button.accessibilityLabel?())
                let decision: String? = button.accessibilityValue?()
                let checked: NSNumber? = checkbox.accessibilityValue?()
                #expect(label.contains(tr("定位第 \(edit.id + 1) 处改动，第 \(String(edit.line)) 行")))
                #expect(label.contains("15:00") && label.contains("16:00") && label.contains(tr("数字")))
                #expect(decision == (keep ? tr("已保留原文") : tr("已采用改动")))
                #expect(button.isAccessibilitySelected?() == (edit.id == session.focus))
                #expect(checked?.boolValue == !keep)
                names.insert(label)
            }
        }
        #expect(names.count == review.edits.count)
    }
}

@MainActor
@Test func reviewControlsDescribeEmptyTextAndWhitespaceWithoutRelyingOnSymbols() async throws {
    let cases = [
        (" ", "\t", tr("空格数 \(1)"), tr("制表符数 \(1)")),
        ("\r\n", "\n", tr("\("CRLF") 换行数 \(1)"), tr("\("LF") 换行数 \(1)")),
        ("", "now", tr("此处没有文本"), "now"),
        ("now", "", "now", tr("此处没有文本"))
    ]
    for (input, result, before, after) in cases {
        let comparison = try await DraftReview.compare(input, result)
        let review = try #require(comparison)
        let edit = try #require(review.edits.first)
        let sheet = DraftReviewSheet(input: input, result: result, monospaced: false) { _ in }
        try withReviewControls(sheet, DraftReviewSession(review), edit) { button, checkbox in
            for item in [button, checkbox] {
                let label = try #require(item.accessibilityLabel?())
                #expect(label.contains(before) && label.contains(after))
            }
        }
    }
}

@MainActor
@Test func reviewNavigationDescribesTheUnbrokenLineNumberInALongDraft() async throws {
    let prefix = String(repeating: "Notes\r\n", count: 2015)
    let old = prefix + "Workshop at 15:00."
    let new = prefix + "Workshop at 16:00."
    let comparison = try await DraftReview.compare(old, new)
    let review = try #require(comparison)
    let edit = try #require(review.edits.first)
    #expect(edit.line == 2016)
    let sheet = DraftReviewSheet(input: old, result: new, monospaced: false) { _ in }
    try withReviewControls(sheet, DraftReviewSession(review), edit) { button, _ in
        let label = try #require(button.accessibilityLabel?())
        #expect(label.contains("2016"))
    }
}

@MainActor
@Test func reviewControlsNameMixedWhitespaceInOrderNearTheChange() async throws {
    let space = tr("空格数 \(1)"), tab = tr("制表符数 \(1)"), nbsp = tr("不换行空格数 \(1)")
    let lf = tr("\("LF") 换行数 \(1)"), crlf = tr("\("CRLF") 换行数 \(1)")
    let indent = String(repeating: " \t", count: 8_192)
    let mixed = String(repeating: "\t ", count: 8_192)
    let cases = [
        ("A \tB", "A\t B", "\(space), \(tab)", "\(tab), \(space)"),
        ("A\r\n\nB", "A\n\r\nB", "\(crlf), \(lf)", "\(lf), \(crlf)"),
        ("A\u{a0}\tB", "A\t\u{a0}B", "\(nbsp), \(tab)", "\(tab), \(nbsp)"),
        (indent + "\t", indent + " ", tr("制表符数 \(2)"), "\(tab), \(space)"),
        (indent, mixed, "\(space), \(tab), \(space), \(tab)", "\(tab), \(space), \(tab), \(space)")
    ]
    for (input, result, before, after) in cases {
        let comparison = try await DraftReview.compare(input, result)
        let review = try #require(comparison)
        let edit = try #require(review.edits.first)
        let sheet = DraftReviewSheet(input: input, result: result, monospaced: true) { _ in }
        try withReviewControls(sheet, DraftReviewSession(review), edit) { button, checkbox in
            for item in [button, checkbox] {
                let label = try #require(item.accessibilityLabel?())
                let first = try #require(label.range(of: before))
                let second = try #require(label.range(of: after))
                #expect(first.upperBound <= second.lowerBound)
                #expect(!label.contains("·⇥·⇥·⇥"))
                #expect(label.utf8.count < 400)
            }
        }
        #expect(review.preview().text.utf8.elementsEqual(result.utf8))
        #expect(review.preview(rejecting: [0]).text.utf8.elementsEqual(input.utf8))
    }
}

@MainActor
@Test func reviewControlsDistinguishLiteralTextFromAnIdenticalDescription() async throws {
    for (word, mark) in [(tr("此处没有文本"), ""), (tr("空格数 \(1)"), " ")] {
        let literal = tr("文字「\(word)」")
        #expect(literal == (InterfaceLanguage.current == .english ? "Literal text “\(word)”" : "文字「\(word)」"))
        for (input, result) in [(word, mark), (mark, word)] {
            let comparison = try await DraftReview.compare(input, result)
            let review = try #require(comparison)
            let edit = try #require(review.edits.first)
            let sheet = DraftReviewSheet(input: input, result: result, monospaced: false) { _ in }
            try withReviewControls(sheet, DraftReviewSession(review), edit) { button, checkbox in
                for item in [button, checkbox] {
                    let label = try #require(item.accessibilityLabel?())
                    #expect(label.contains(literal))
                    #expect(label.replacingOccurrences(of: literal, with: "").contains(word))
                }
            }
        }
    }
}
