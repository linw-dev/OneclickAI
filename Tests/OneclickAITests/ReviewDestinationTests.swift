import OneclickReview
import Testing
@testable import OneclickAI

@MainActor
@Test func useAsInputComparesExactBytesAgainstTheDestination() {
    let original = "Café", revision = "Cafe\u{301}"
    let local = DraftReviewSheet(input: original, result: revision, monospaced: false) { _ in }
    let compare = DraftReviewSheet(input: original, result: revision, monospaced: false,
                                   workbenchInput: revision) { _ in }
    #expect(!local.canUseAsInput(original) && local.canUseAsInput(revision))
    #expect(compare.canUseAsInput(original) && !compare.canUseAsInput(revision))
    #expect(!local.canUseAsInput("") && !compare.canUseAsInput(""))
}

@MainActor
@Test func compareNamesTheExistingDraftEvenWhenNoChangesAreAccepted() async throws {
    let old = "Call at 9:00", new = "Call at 13:30"
    let comparison = try await DraftReview.compare(old, new)
    var state = DraftReviewSession(try #require(comparison))
    let sheet = DraftReviewSheet(input: old, result: new, monospaced: false, workbenchInput: "In progress") { _ in }
    #expect(sheet.inputActionTitle == tr("替换工作台原文"))
    let preview = tr("用预览内容替换工作台原文 (⌥⌘↩)。替换后可按 ⌥⌘Z 撤销。")
    #expect(sheet.inputActionHelp(state) == preview)
    state.keepMarked()
    #expect(sheet.canUseAsInput(state.preview.text))
    #expect(sheet.inputActionHelp(state) == tr("用对比原稿替换工作台原文 (⌥⌘↩)。替换后可按 ⌥⌘Z 撤销。"))
    state.undo()
    #expect(sheet.inputActionHelp(state) == preview)
    for input in [nil, ""] as [String?] {
        let empty = DraftReviewSheet(input: old, result: new, monospaced: false, workbenchInput: input) { _ in }
        #expect(empty.inputActionTitle == tr("用作原文"))
        #expect(empty.inputActionHelp(state) == tr("用作原文 (⌥⌘↩)"))
    }
}

@MainActor
@Test func reviewingTheCurrentInputDoesNotResetThePreviousDraft() {
    let model = WorkbenchModel()
    defer { model.stop() }
    let original = "Share at 15:00"
    model.edit("Previous draft")
    model.replaceInput(with: original)
    #expect(model.openOffline(.drafts(original: original, revision: "Share at 16:00")))
    let version = model.comparison.version
    let generation = model.generation
    #expect(!model.acceptReview(original, from: version))
    #expect(model.mode == .compare && model.generation == generation && model.comparison.version == version)
    #expect(model.canRestore && !model.isRunning)
    model.select(.local)
    model.restoreInput()
    #expect(model.input == "Previous draft")
}

@MainActor
@Test func keepingOnlyTheOriginalCanReplaceADifferentWorkingDraft() async throws {
    let model = WorkbenchModel()
    defer { model.stop() }
    let draft = "草稿 · Cafe\u{301} 👩🏽‍💻\r\n", original = "Share at 15:00", revision = "Share at 16:00"
    model.edit(draft)
    #expect(model.openOffline(.drafts(original: original, revision: revision)))
    let version = model.comparison.version
    let review = try await DraftReview.compare(original, revision)
    var session = DraftReviewSession(try #require(review))
    session.keepMarked()
    #expect(session.preview.text == original)
    #expect(model.acceptReview(session.preview.text, from: version))
    #expect(model.mode == .local && model.input == original && !model.isRunning)
    model.restoreInput()
    #expect(model.input.utf8.elementsEqual(draft.utf8))
    model.select(.compare)
    #expect(model.comparison.pair.original == original && model.comparison.pair.revision == revision)
    #expect(!model.acceptReview("Late response", from: version))
    #expect(model.input.utf8.elementsEqual(draft.utf8))
}
