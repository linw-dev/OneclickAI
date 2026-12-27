import AppKit
import Testing
@testable import OneclickAI

/// The save panel is always a test double. No window is ordered on screen.
@MainActor
private final class CopyChooser {
    var sources = [ReviewSave.Source]()
    var replies = [@MainActor (ReviewSave.Choice) -> Void]()
    weak var owner: NSWindow?
    var cancellations = 0

    func present(in window: NSWindow, source: ReviewSave.Source,
                 reply: @escaping @MainActor (ReviewSave.Choice) -> Void) -> @MainActor () -> Void {
        #expect(!window.isVisible)
        owner = window
        sources.append(source)
        replies.append(reply)
        return { [weak self] in self?.cancellations += 1 }
    }
}

private extension ReviewHost {
    func buttons() -> [AnyObject] {
        host.layoutSubtreeIfNeeded()
        func collect(_ element: AnyObject) -> [AnyObject] {
            if element.accessibilityRole?() == .button { return [element] }
            return (element.accessibilityChildren?() ?? []).flatMap { collect($0 as AnyObject) }
        }
        return collect(host)
    }

    func includesSizeNotice() -> Bool {
        host.layoutSubtreeIfNeeded()
        func read(_ item: AnyObject) -> Bool {
            let text = tr("超过 128 KiB。可完整保存，再次对比时请分段。")
            if item.accessibilityLabel?() == text { return true }
            if item.accessibilityRole?() == .staticText {
                let value: String? = item.accessibilityValue?()
                if value == text { return true }
            }
            return (item.accessibilityChildren?() ?? []).contains { read($0 as AnyObject) }
        }
        return read(host)
    }

    func checkSave(_ title: String) throws {
        let items = buttons()
        let matches = items.filter { $0.accessibilityLabel?() == title }
        let button = try #require(matches.first)
        #expect(matches.count == 1)
        #expect(button.accessibilityHelp?()?.contains("⌘S") == true)
        #expect(button.isAccessibilityEnabled?() == true)
        let region = window.convertToScreen(host.convert(host.bounds, to: nil))
        let frame = try #require(button.accessibilityFrame?())
        #expect(frame.width >= 24 && region.contains(frame))
        let row = items.compactMap { $0.accessibilityFrame?() }.filter { abs($0.midY - frame.midY) < 4 }
            .sorted { $0.minX < $1.minX }
        for (left, right) in zip(row, row.dropFirst()) {
            #expect(right.minX - left.maxX >= 4)
        }
    }

    func openFinal() async throws -> NSTextView {
        try #require(try send(14, "e", [.command, .shift]))
        try await waitForAppState { self.editors().contains { $0.isEditable } }
        return try #require(editors().first { $0.isEditable })
    }

    func saved(_ url: URL, text: String, label: String) async throws {
        try await waitForAppState {
            self.buttons().contains {
                guard $0.accessibilityLabel?() == label, $0.isAccessibilityEnabled?() == true else { return false }
                let value: String? = $0.accessibilityValue?()
                return value == tr("已保存副本")
            }
        }
        #expect(try Data(contentsOf: url).elementsEqual(text.utf8))
    }
}

@MainActor
struct ReviewSaveTests {
    @Test func saveControlLabelsFitTheReviewAndFinalEditor() async throws {
        if let language = ProcessInfo.processInfo.environment["ONECLICK_DOC_LANGUAGE"] {
            UserDefaults.standard.register(defaults: [InterfaceLanguage.preferenceKey: language])
            try #require(InterfaceLanguage.current.rawValue == language)
        }
        let english = InterfaceLanguage.current == .english
        #expect(tr("保存副本…") == (english ? "Save a copy…" : "保存副本…"))
        for input in [nil, "Different draft"] as [String?] {
            let host = try await ReviewHost(workbenchInput: input)
            defer { host.close() }
            _ = try await host.reading(host.candidate)
            try host.checkSave(english ? "Save a copy of the preview…" : "保存预览副本…")
            let field = try await host.openFinal()
            field.insertText("Please ", replacementRange: NSRange())
            field.breakUndoCoalescing()
            try host.checkSave(english ? "Save a copy of the final text…" : "保存成稿副本…")
            try #require(try host.send(53, "\u{1b}", []))
            _ = try await host.reading(host.candidate)
            try host.checkSave(english ? "Save a copy of the preview…" : "保存预览副本…")
        }
    }

    @Test func mixedOutputCanExceedBothInputsAndStillSavesEveryByte() async throws {
        let left = String(repeating: "a", count: 70_000)
        let right = String(repeating: "b", count: 70_000)
        let separator = "\r\nKeep this line.\r\n"
        let mixed = left + separator + right
        let chooser = CopyChooser(), folder = try ReviewCopyFolder()
        let host = try await ReviewHost(input: left + separator + "blue",
                                        candidate: "red" + separator + right,
                                        chooseSaveLocation: chooser.present)
        defer { host.close(); folder.remove() }
        _ = try await host.reading(host.candidate)
        #expect(!host.includesSizeNotice())
        try #require(try host.send(40, "k", .command))
        _ = try await host.reading(mixed)
        #expect(host.includesSizeNotice())
        try host.checkSave(tr("保存预览副本…"))
        try #require(try host.send(1, "s", .command))
        let file = folder.item("mixed.txt")
        let reply = try #require(chooser.replies.first)
        reply(.file(file))
        try await host.saved(file, text: mixed, label: tr("保存预览副本…"))
        let field = try await host.openFinal()
        #expect(host.includesSizeNotice())
        let exact = String(repeating: "abc ", count: 32_767) + "🖼"
        field.insertText(exact, replacementRange: NSRange(location: 0, length: mixed.utf16.count))
        field.breakUndoCoalescing()
        try await waitForAppState { field.string == exact && !host.includesSizeNotice() }
        field.insertText("!", replacementRange: NSRange(location: exact.utf16.count, length: 0))
        field.breakUndoCoalescing()
        try await waitForAppState { host.includesSizeNotice() }
        try host.checkSave(tr("保存成稿副本…"))
        try #require(try host.send(1, "s", .command))
        try #require(chooser.replies.count == 2)
        let last = folder.item("final.txt")
        chooser.replies[1](.file(last))
        try await host.saved(last, text: exact + "!", label: tr("保存成稿副本…"))

        // These display identically, but use 120,000 and 140,000 UTF-8 bytes.
        let composed = String(repeating: "Café\n", count: 20_000)
        let decomposed = String(repeating: "Cafe\u{301}\n", count: 20_000)
        try #require(composed == decomposed)
        for (value, oversized) in [(composed, false), (decomposed, true), (composed, false)] {
            field.insertText(value, replacementRange: NSRange(location: 0, length: field.string.utf16.count))
            field.breakUndoCoalescing()
            try await waitForAppState { host.includesSizeNotice() == oversized }
            #expect(field.string.utf8.elementsEqual(value.utf8))
            let next = chooser.replies.count
            try #require(try host.send(1, "s", .command))
            try #require(chooser.replies.count == next + 1)
            let output = folder.item("spelling-\(next).txt")
            chooser.replies[next](.file(output))
            try await host.saved(output, text: value, label: tr("保存成稿副本…"))
        }
    }

    @Test func shortcutSavesTheFullVisibleVersionAndKeepsHandEditsIndependent() async throws {
        let chooser = CopyChooser(), folder = try ReviewCopyFolder()
        let host = try await ReviewHost(chooseSaveLocation: chooser.present)
        defer { host.close(); folder.remove() }
        _ = try await host.reading(host.candidate)
        try #require(try host.send(40, "k", .command))
        let preview = host.review.preview(rejecting: [0]).text
        #expect(preview.utf8.elementsEqual("Send the draft at 16:00.\r\nKeep 👩🏽‍💻 Cafe\u{301}.".utf8))
        let reader = try await host.reading(preview)
        try #require(host.window.makeFirstResponder(reader))
        let selection = NSRange(location: 0, length: 4)
        reader.setSelectedRange(selection)
        try #require(try host.send(1, "s", .command))
        try #require(chooser.replies.count == 1 && chooser.owner === host.window)
        #expect(chooser.sources[0].label == tr("保存预览副本…"))
        #expect(chooser.sources[0].filename == tr("OneclickAI 预览.txt"))
        for (key, value, flags) in [(1, "s", NSEvent.ModifierFlags.command), (40, "k", .command),
                                    (14, "e", [.shift, .command]), (8, "c", [.shift, .command]),
                                    (36, "\r", [.command, .option]), (53, "\u{1b}", [])] {
            try host.send(UInt16(key), value, flags)
        }
        #expect(chooser.replies.count == 1 && reader.selectedRange() == selection)
        let first = folder.item("preview.txt")
        chooser.replies[0](.file(first))
        chooser.replies[0](.file(folder.item("duplicate.txt")))
        try await host.saved(first, text: preview, label: tr("保存预览副本…"))
        #expect(reader.selectedRange() == selection)
        try #require(try host.send(6, "z", .command))
        _ = try await host.reading(host.candidate)
        try #require(try host.send(6, "Z", [.command, .shift]))
        _ = try await host.reading(preview)
        let button = try #require(host.buttons().first { $0.accessibilityLabel?() == tr("保存预览副本…") })
        let status: String? = button.accessibilityValue?()
        #expect(status != tr("已保存副本"))

        let field = try await host.openFinal()
        let note = "手改 👩🏽‍🌾 e\u{301}\r\n"
        field.insertText(note, replacementRange: NSRange())
        field.breakUndoCoalescing()
        field.setSelectedRange(NSRange(location: 0, length: 2))
        try #require(host.window.makeFirstResponder(field))
        try #require(try host.send(1, "s", .command))
        try #require(chooser.replies.count == 2)
        #expect(chooser.sources[1].label == tr("保存成稿副本…"))
        #expect(chooser.sources[1].filename == tr("OneclickAI 成稿.txt"))
        let final = folder.item("final.txt")
        chooser.replies[1](.file(final))
        try await host.saved(final, text: note + preview, label: tr("保存成稿副本…"))
        #expect(field.undoManager?.canUndo == true && field.selectedRange().length == 2)
        try #require(try host.send(53, "\u{1b}", []))
        _ = try await host.reading(preview)
        try #require(try host.send(1, "s", .command))
        try #require(chooser.replies.count == 3)
        let resumed = folder.item("resumed.txt")
        chooser.replies[2](.file(resumed))
        try await host.saved(resumed, text: preview, label: tr("保存预览副本…"))
        let edited = try await host.openFinal()
        #expect(edited.string.utf8.elementsEqual((note + preview).utf8))
        try #require(try host.send(53, "\u{1b}", []))
        _ = try await host.reading(preview)
        let returned = try #require(host.buttons().first { $0.accessibilityLabel?() == tr("保存预览副本…") })
        let returnedStatus: String? = returned.accessibilityValue?()
        #expect(returnedStatus != tr("已保存副本"))
        #expect(try folder.names() == ["final.txt", "preview.txt", "resumed.txt"])
    }

    @Test func cancellingAHandEditedCopyKeepsTheSelectionAndUndoStack() async throws {
        let chooser = CopyChooser()
        let host = try await ReviewHost(chooseSaveLocation: chooser.present)
        defer { host.close() }
        _ = try await host.reading(host.candidate)
        let field = try await host.openFinal()
        field.insertText("Revised ", replacementRange: NSRange())
        field.breakUndoCoalescing()
        let range = NSRange(location: 0, length: 7)
        field.setSelectedRange(range)
        let button = try #require(host.buttons().first { $0.accessibilityLabel?() == tr("保存成稿副本…") })
        try #require(try host.send(1, "s", .command))
        try #require(chooser.replies.count == 1)
        chooser.replies[0](.cancel)
        #expect(field.string == "Revised " + host.candidate && field.selectedRange() == range)
        field.undoManager?.undo()
        #expect(field.string.utf8.elementsEqual(host.candidate.utf8))
        try #require(try host.send(53, "\u{1b}", []))
        _ = button.accessibilityPerformPress?()
        _ = try await host.reading(host.candidate)
        #expect(chooser.replies.count == 1)
    }

    @Test func disabledStaleComposingAndEmptyEditorsCannotSave() async throws {
        final class Scope { var active = true }
        let scope = Scope(), chooser = CopyChooser(), folder = try ReviewCopyFolder()
        let disabled = try await ReviewHost(disabled: true, chooseSaveLocation: chooser.present)
        defer { disabled.close(); folder.remove() }
        _ = try await disabled.reading(disabled.candidate)
        try disabled.send(1, "s", .command)
        let host = try await ReviewHost(isCurrent: { scope.active }, chooseSaveLocation: chooser.present)
        defer { host.close() }
        _ = try await host.reading(host.candidate)
        try #require(try host.send(14, "e", [.command, .shift]))
        try host.send(1, "s", .command)
        try await waitForAppState { host.editors().contains { $0.isEditable } }
        let field = try #require(host.editors().first { $0.isEditable })
        let range = NSRange(location: NSNotFound, length: 0)
        field.setMarkedText("pin", selectedRange: NSRange(location: 3, length: 0), replacementRange: range)
        try #require(field.hasMarkedText())
        try host.send(1, "s", .command)
        #expect(field.hasMarkedText() && chooser.replies.isEmpty)
        field.insertText("拼", replacementRange: range)
        field.insertText("", replacementRange: NSRange(location: 0, length: field.string.utf16.count))
        func enabled() -> Bool? {
            host.buttons().first { $0.accessibilityLabel?() == tr("保存成稿副本…") }?.isAccessibilityEnabled?()
        }
        try await waitForAppState { enabled() == false }
        try host.send(1, "s", .command)
        #expect(field.string.isEmpty && chooser.replies.isEmpty)
        field.insertText("New", replacementRange: NSRange())
        try await waitForAppState { enabled() == true }
        try #require(try host.send(1, "s", .command))
        try #require(chooser.replies.count == 1)
        field.insertText("er", replacementRange: NSRange(location: 3, length: 0))
        chooser.replies[0](.file(folder.item("stale.txt")))
        #expect(field.string == "Newer")
        try await waitForAppState { enabled() == true }
        try #require(try host.send(1, "s", .command))
        try #require(chooser.replies.count == 2)
        scope.active = false
        chooser.replies[1](.file(folder.item("closed.txt")))
        try host.send(1, "s", .command)
        #expect(chooser.replies.count == 2 && field.string == "Newer")
        #expect(try folder.names().isEmpty)
    }

    @Test func cancellingFailureAndWindowCloseRetireTheExactRequest() async throws {
        let chooser = CopyChooser(), folder = try ReviewCopyFolder()
        let host = try await ReviewHost()
        defer { folder.remove() }
        let field = try await host.reading(host.candidate)
        let save = ReviewSave(), source = ReviewSave.Source.preview(ObjectIdentifier(field))
        func begin() {
            save.begin(source, text: host.candidate, in: field, choose: chooser.present) { true }
        }
        let original = Data("Still here".utf8)
        let file = folder.item("do-not-overwrite.txt")
        try original.write(to: file, options: .withoutOverwriting)
        begin()
        try #require(chooser.replies.count == 1)
        chooser.replies[0](.cancel)
        #expect(!save.blocksCommands && save.failure == nil)
        begin()
        try #require(chooser.replies.count == 2)
        chooser.replies[0](.file(folder.item("old.txt")))
        chooser.replies[1](.file(file))
        try await waitForAppState { save.failure != nil }
        #expect(save.failure == .exists && save.feedback.confirmed == nil)
        #expect(try Data(contentsOf: file) == original)
        #expect(field.string.utf8.elementsEqual(host.candidate.utf8))
        begin()
        #expect(chooser.replies.count == 2)
        save.failure = nil
        begin()
        try #require(chooser.replies.count == 3)
        host.close()
        #expect(chooser.cancellations == 1 && !save.blocksCommands)
        chooser.replies[2](.file(folder.item("late.txt")))
        #expect(try folder.names() == [file.lastPathComponent])
    }
}
