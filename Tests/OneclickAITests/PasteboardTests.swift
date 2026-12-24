import AppKit
import Testing
@testable import OneclickAI

// All operations use disposable named pasteboards. No command is posted to another application.
@MainActor
@Test func temporaryPasteRestoresThePreferredTypeOrderAndRawPayloads() throws {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let manager = PasteboardManager(pasteboard: board)
    let empty = try #require(manager.capture())
    let stamp = try #require(manager.writeTemporary("Preview", replacing: empty))
    #expect(manager.capture() == nil)
    #expect(manager.restore(empty, ifUnchangedSince: stamp))
    #expect(board.pasteboardItems?.isEmpty == true)

    let custom = NSPasteboard.PasteboardType("org.example.custom")
    let types: [NSPasteboard.PasteboardType] = [.html, .string, .rtf, custom]
    let first = NSPasteboardItem(), second = NSPasteboardItem()
    for (item, name, order) in [(first, "First", types), (second, "Second", types.reversed())] {
        let payload: [NSPasteboard.PasteboardType: Data] = [
            .html: Data("<b>\(name)</b>".utf8), .string: Data(name.utf8),
            .rtf: Data("{\\rtf1\\ansi \\b \(name)}".utf8), custom: Data([0, UInt8(name.count), 127])
        ]
        for type in order { try #require(item.setData(payload[type]!, forType: type)) }
    }
    try #require(board.writeObjects([first, second]))
    // AppKit can add representations such as UTF-16 when it sees RTF.
    let submitted = try #require(board.pasteboardItems)
    let order = submitted.map(\.types)
    let payloads = submitted.map { item in item.types.map { item.data(forType: $0) } }
    let original = try #require(manager.capture())
    let temporary = try #require(manager.writeTemporary("Only on this Mac", replacing: original))
    #expect(board.types?.contains(.init("org.nspasteboard.TransientType")) == true)
    #expect(manager.restore(original, ifUnchangedSince: temporary))
    let restored = try #require(board.pasteboardItems)
    try #require(restored.count == 2)
    #expect(restored.map(\.types) == order)
    let contents = restored.map { item in item.types.map { item.data(forType: $0) } }
    #expect(contents == payloads)
}

@MainActor
@Test(arguments: ["concealed", "transient", "multiple", "later", "mismatch", "unavailable"])
func ambiguousClipboardChangesAreNeitherSubmittedNorOverwritten(_ scenario: String) throws {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let manager = PasteboardManager(pasteboard: board)
    try #require(board.setString("Original", forType: .string))
    let original = try #require(manager.capture())
    let item = NSPasteboardItem()
    let content = "Local 👩🏽‍💻"
    try #require(item.setString(content, forType: .string))
    if scenario == "concealed" || scenario == "transient" {
        let type = scenario == "concealed" ? "org.nspasteboard.ConcealedType" : "org.nspasteboard.TransientType"
        try #require(item.setData(Data(), forType: .init(type)))
    }
    if scenario == "later" {
        board.clearContents()
        try #require(board.setString("Earlier", forType: .string))
    }
    if scenario != "unavailable" {
        board.clearContents()
        let extra = NSPasteboardItem()
        try #require(extra.setString("Second", forType: .string))
        try #require(board.writeObjects(scenario == "multiple" ? [item, extra] : [item]))
    }
    let count = board.changeCount
    if scenario == "concealed" || scenario == "transient" { #expect(manager.capture() == nil) }
    let length = scenario == "mismatch" ? content.count : content.utf16.count
    #expect(manager.consumeSelection(replacing: original, expectedLength: length) == nil)
    #expect(board.changeCount == count)
    #expect(board.pasteboardItems?.first?.string(forType: .string) == (scenario == "unavailable" ? "Original" : content))
}

@MainActor
@Test func aFreshCopyUsesUTF16LengthAndRestoresThePreviousText() throws {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let manager = PasteboardManager(pasteboard: board)
    try #require(board.setString("Original", forType: .string))
    let selected = "Cafe\u{301}\r\n🍵"
    for length in [selected.utf16.count, nil] {
        let snapshot = try #require(manager.capture())
        board.clearContents()
        try #require(board.setString(selected, forType: .string))
        let value = try #require(manager.consumeSelection(replacing: snapshot, expectedLength: length))
        #expect(value.utf8.elementsEqual(selected.utf8))
        #expect(board.string(forType: .string) == "Original")
    }
}

@MainActor
@Test func cancelledPasteProtectsTheTargetAndRespectsSubsequentCopies() async throws {
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let manager = PasteboardManager(pasteboard: board)
    try #require(board.setString("Original", forType: .string))
    let snapshot = try #require(manager.capture())
    var sent = false
    let cancelled = Task { @MainActor in
        await manager.paste("Never", replacing: snapshot) { sent = true; return true }
    }
    cancelled.cancel()
    let attempted = await cancelled.value
    #expect(attempted == .notPosted && !sent && board.changeCount == snapshot.changeCount)

    let blocked = await manager.paste("Blocked", replacing: snapshot) { false }
    #expect(blocked == .notPosted && board.string(forType: .string) == "Original")

    for anotherCopy in [false, true] {
        let previous = try #require(manager.capture())
        var afterSend: ContinuousClock.Instant?
        let pending = Task { @MainActor in
            await manager.paste("New", replacing: previous) {
                afterSend = .now
                withUnsafeCurrentTask { $0?.cancel() }
                if anotherCopy {
                    board.clearContents()
                    board.setString("User copy", forType: .string)
                }
                return true
            }
        }
        let dispatch = await pending.value
        let start = try #require(afterSend)
        #expect(start.duration(to: .now) >= .milliseconds(200))
        #expect(dispatch == .posted(clipboardRestored: !anotherCopy))
        #expect(board.string(forType: .string) == (anotherCopy ? "User copy" : "Original"))
    }
}
