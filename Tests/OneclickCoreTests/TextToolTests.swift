import Foundation
import OneclickCore
import Testing

@Test func lineEndingsAndHorizontalSpaces() throws {
    let newline = ["\n", "\r\n", "\r", "\u{b}", "\u{c}", "\u{85}", "\u{2028}", "\u{2029}"]
    let spaces = "\t \u{a0}\u{1680}\u{2000}\u{200a}\u{202f}\u{205f}\u{3000}"
    for separator in newline {
        let original = spaces + "A" + spaces + "👩🏽‍💻" + spaces + separator + "B" + separator
        #expect(try TextTool.cleanSpacing.apply(to: original) == "A 👩🏽‍💻\nB\n")
        #expect(try TextTool.joinLines.apply(to: "甲" + separator + "乙" + separator + "- 计划") == "甲乙\n- 计划")
        #expect(try TextTool.uniqueLines.apply(to: "a" + separator + "a" + separator + "B") == "a\nB")
    }
}

@Test func firstSpellingAndEmptyLinesArePreserved() throws {
    let value = try TextTool.uniqueLines.apply(to: "\ne\u{301}\n\né\nÉ\nend\nend\n")
    #expect(value.utf8.elementsEqual("\ne\u{301}\nÉ\nend".utf8))
    #expect(try TextTool.uniqueLines.apply(to: "a\r\nb\r\na\r\n") == "a\nb\n")
    #expect(try TextTool.joinLines.apply(to: "   A \r\n B  \n\n\n下一行 \n文字。") == "A B\n\n下一行文字。")
    #expect(try TextTool.cleanSpacing.apply(to: "\t  A\u{200b}B  ") == "A\u{200b}B")
    #expect(try TextTool.joinLines.apply(to: "\u{200b}start\u{200b}\nend") == "start end")
    #expect(try TextTool.cleanSpacing.apply(to: "A \u{fe0f}\t B") == "A B")
    #expect(try TextTool.cleanSpacing.apply(to: "\u{0605}\u{a0}B") == "\u{0605}\u{a0}B")
    #expect(try TextTool.joinLines.apply(to: "甲\n\u{301}\nEnglish") == "甲\u{301}English")
    let bridged = NSString(string: "  甲  乙 \r\n A \t B ") as String
    #expect(try TextTool.cleanSpacing.apply(to: bridged) == "甲 乙\nA B")
}

@Test func pipelinesAreOrderedAndFailAtomically() throws {
    let input = " red   tea \nred tea\n🍵\n"
    let first = TextPipeline([.cleanSpacing, .uniqueLines])
    let second = TextPipeline([.uniqueLines, .cleanSpacing])
    #expect(try first.apply(to: input) == "red tea\n🍵\n")
    #expect(try second.apply(to: input) == "red tea\nred tea\n🍵\n")
    #expect(try TextPipeline([]).apply(to: input) == input)
    #expect(throws: JSONIssue.self) { try TextPipeline([.uniqueLines, .formatJSON]).apply(to: input) }
}

@Test func largeTransformCanBeCancelled() async {
    let task = Task<String, Error> {
        while !Task.isCancelled { await Task.yield() }
        return try TextTool.cleanSpacing.apply(to: "cancel")
    }
    task.cancel()
    await #expect(throws: CancellationError.self) { _ = try await task.value }
}
