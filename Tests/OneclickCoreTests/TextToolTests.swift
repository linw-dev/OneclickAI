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

@Test func singleLinesAndMarksPreserveExactUTF8() throws {
    let single = String(repeating: "A🍵e\u{301}", count: 4_096)
    for tool in [TextTool.uniqueLines, .joinLines, .cleanSpacing] {
        #expect(try tool.apply(to: single).utf8.elementsEqual(single.utf8))
    }
    for mark in ["\u{301}", "\u{20e3}", "\u{200c}", "\u{200d}", "\u{1f3fb}", "\u{93e}"] {
        #expect(try TextTool.cleanSpacing.apply(to: "A " + mark + "  B") == "A B")
    }
    let accents = String(repeating: "\n\u{301}", count: 3_200)
    let joined = "甲" + String(repeating: "\u{301}", count: 3_200) + "next"
    #expect(try TextTool.joinLines.apply(to: "甲" + accents + "\nnext").utf8.elementsEqual(joined.utf8))
    let boundary = String(repeating: "a", count: 16_383)
    let text = boundary + "\r\n" + boundary + "\u{2029}"
    #expect(try TextTool.uniqueLines.apply(to: text) == boundary + "\n")
    #expect(try TextTool.cleanSpacing.apply(to: text) == boundary + "\n" + boundary + "\n")
}

@Test func joiningHonorsUnicodePunctuationAndNumberedLists() throws {
    for (input, expected) in [
        ("A\n\u{037e}B", "A\u{037e}B"),
        ("A\n,\u{301} B", "A ,\u{301} B"),
        ("A\n-\u{fe0f} item", "A -\u{fe0f} item"),
        ("A\n☐ item\n٣) next\n一、最后", "A\n☐ item\n٣) next\n一、最后"),
    ] {
        #expect(try TextTool.joinLines.apply(to: input).utf8.elementsEqual(expected.utf8))
    }
}

@Test func lineEndConnectorsMustBeWholeGraphemes() throws {
    // The Unicode Prepend character U+0600 binds to the next character.
    for (raw, expected) in [
        ("item-\nname/\nfile", "item-name/file"),
        ("item\u{0600}-\nname\u{0600}/\nfile", "item\u{0600}- name\u{0600}/ file"),
        ("起点A-\nname/\nfile", "起点A-name/file"),
        ("👩🏽‍💻-\nname🌱/\nfile", "👩🏽‍💻-name🌱/file"),
        ("item—\nname—\nfile", "item—name—file"),
        ("item—\u{301}\nname—\u{fe0f}\nfile", "item—\u{301} name—\u{fe0f} file"),
        ("name\u{0600}—\nfile", "name\u{0600}— file")
    ] {
        #expect(try TextTool.joinLines.apply(to: raw).utf8.elementsEqual(expected.utf8))
    }
}

@Test func longRunsOfMarksStayWithTheListMarkerOrPunctuation() throws {
    let marks = String(repeating: "\u{301}", count: 16_385)
    for prefix in ["1. ", "1、", "٣) ", ",", "\u{037e}"] {
        let text = prefix + marks + "tail"
        #expect(try TextTool.joinLines.apply(to: "Lead\n" + text).utf8.elementsEqual(("Lead " + text).utf8))
    }
}

@Test func listMarkersAndTheirSpacesMustBeWholeGraphemes() throws {
    let lists = ["- todo", "* done", "☐ task", "• 内容", "‣ title", "42. now", "23) next", "1、开会"]
    let prose = [
        "-", "-\u{200d} todo", "*\u{fe0f} done", "☐ \u{fe0f}task", "• \u{200d}text", "‣\tword",
        "12. \u{301}yes", "13) \u{20e3}title", "1、\u{301}内容", "12.\u{3000}item", "1)", "3.14", "2026-12-26"
    ]
    for (items, separator) in [(lists, "\n"), (prose, " ")] {
        for item in items {
            let input = "Lead\r\n   " + item + "\t "
            let expected = "Lead" + separator + item
            #expect(try TextTool.joinLines.apply(to: input).utf8.elementsEqual(expected.utf8))
        }
    }
}

@Test func fullWidthListStartsNeedConsecutiveTitledRows() throws {
    for gap in ["\n", "\r\n", "\r", "\u{b}", "\u{c}", "\u{85}", "\u{2028}", "\u{2029}"] {
        for items in [
            ["１）灯光", "２）收音", "３）座位"],
            ["０９．入场", "1０．演示", "１１．退场"],
            ["٣． First", "４． Second", "五． Last"]
        ] {
            let rows = items.map { "\u{3000}" + $0 + "\t " }
            let raw = (["清单"] + rows).joined(separator: gap)
            let expected = (["清单"] + items).joined(separator: "\n")
            #expect(try TextTool.joinLines.apply(to: raw).utf8.elementsEqual(expected.utf8))
        }
    }
    let spaces = String(repeating: " \u{3000}", count: 16_385)
    let a = "安排\r\n１）灯光" + spaces + "\r\n" + spaces + "２）座位"
    #expect(try TextTool.joinLines.apply(to: a) == "安排\n１）灯光\n２）座位")
    let paragraphs = "旧页（图\n\n１）灯光\n２）座位\n\n１．开场\n２．散场"
    #expect(try TextTool.joinLines.apply(to: paragraphs) == paragraphs)
}

@Test func wideListsAtParagraphStartsAllowThreeFourByteDigits() throws {
    // The third mathematical digit ends at byte 12, immediately before the delimiter.
    for rows in ["𝟘𝟘𝟙）开场\n𝟘𝟘𝟚）收尾", "𝟙𝟚𝟛．开场\n𝟙𝟚𝟜．收尾", "0𝟘𝟙）开场\n２）收尾"] {
        for prefix in ["", "旧页（图\n\n"] {
            let text = prefix + rows
            let joined = try TextTool.joinLines.apply(to: text)
            #expect(joined.utf8.elementsEqual(text.utf8))
            #expect(try TextTool.joinLines.apply(to: joined).utf8.elementsEqual(text.utf8))
        }
    }
    let marked = "材料\n\n１️⃣）开场\n２）收尾"
    let expected = "材料\n\n１️⃣）开场２）收尾"
    #expect(try TextTool.joinLines.apply(to: marked).utf8.elementsEqual(expected.utf8))
}

@Test func completeWordsBeginningWithANumberCanHeadTasksAfterFullWidthParentheses() throws {
    for title in ["三脚架", "一键登录", "二维码", "万年筆", "二段階認証"] {
        let lines = "器材清单\n１）" + title + "\n２）照明\n３）声卡"
        #expect(try TextTool.joinLines.apply(to: lines).utf8.elementsEqual(lines.utf8))
    }
    for items in [
        "１．三元\n２．五元", "３．五公斤\n４．六公斤", "１）三五\n２）六七",
        "１）①号门\n２）②号门", "１）三\u{0301}件\n２）两件"
    ] {
        let raw = "确认\n" + items
        let expected = raw.replacingOccurrences(of: "\n", with: "")
        #expect(try TextTool.joinLines.apply(to: raw).utf8.elementsEqual(expected.utf8))
    }
}

@Test func joiningAHeadingTwicePreservesItsListAndWrappedReferences() throws {
    for (raw, expected) in [
        ("要交的材\n料\n１）申请材料\n２）身份证明", "要交的材料\n１）申请材料\n２）身份证明"),
        ("要交的材\n料\n１．申请材料\n２．身份证明", "要交的材料\n１．申请材料\n２．身份证明"),
        ("旧资料（说明\n图\n１）是灯光\n２）是座位", "旧资料（说明图１）是灯光２）是座位"),
        ("旧资料（说明\n\n１）灯光\n２）座位", "旧资料（说明\n\n１）灯光\n２）座位"),
        ("正文见图\n１．详细构造如图\n２．下文略。", "正文见图１．详细构造如图２．下文略。"),
        ("把“机位\n１）左”和“机位\n２）右”标好。", "把“机位１）左”和“机位２）右”标好。")
    ] {
        let first = try TextTool.joinLines.apply(to: raw)
        #expect(first.utf8.elementsEqual(expected.utf8))
        #expect(try TextTool.joinLines.apply(to: first).utf8.elementsEqual(first.utf8))
    }
}

@Test func wrappedReferencesAndDecimalsRemainProse() throws {
    for body in [
        "１．灯光", "１）说明\n３）座位", "２）收音\n１）说明", "１．库\n２）服务",
        "１．甲\n２．乙\n３．", "１．１４\n２．１５", "１．pdf\n２．txt", "１．ｍｄ\n２．ｍｄ",
        "１）\u{301}开场\n２）收尾", "１． \u{fe0f}First\n２． Last", "１️⃣）开场\n２）收尾",
        "１）注释\n２）\u{200d}参考", "图（附表\n１）尺寸和（附图\n２）颜色",
        "第一张编号为\n１．甲，第二张编号为\n２．乙。"
    ] {
        let text = "请看\n" + body
        let expected = text.replacingOccurrences(of: "\n", with: "")
        #expect(try TextTool.joinLines.apply(to: text).utf8.elementsEqual(expected.utf8))
    }
}

@Test func numericListPrefixesPreserveKeycapsCombiningMarksAndMixedDigits() throws {
    for n in [1_023, 1_024, 1_025] {
        let input = "Lead\n" + String(repeating: "𝟙", count: n) + "3️⃣) next"
        #expect(try TextTool.joinLines.apply(to: input).utf8.elementsEqual(input.utf8))
    }
    for count in [0, 1, 7, 8, 15, 16, 16_383, 16_384, 16_385] {
        let digits = String(repeating: "8", count: count)
        for suffix in ["1️⃣) item", "1２. first", "1三、next", "1\u{301}. note", "1、"] {
            let input = "Lead\n" + digits + suffix
            #expect(try TextTool.joinLines.apply(to: input).utf8.elementsEqual(input.utf8))
        }
        let id = digits + "1件"
        #expect(try TextTool.joinLines.apply(to: "Lead\n" + id) == "Lead " + id)
    }
}

@Test func joiningRepeatedMarksKeepsTheOriginalGraphemeBase() throws {
    let input = "甲" + String(repeating: "\n\u{301}", count: 3_200) + "\nEnglish\nword\n\nend"
    let expected = "甲" + String(repeating: "\u{301}", count: 3_200) + "English word\n\nend"
    #expect(try TextTool.joinLines.apply(to: input).utf8.elementsEqual(expected.utf8))
    for mark in ["\u{93e}", "\u{200d}", "\u{1f3fb}", "\u{f870}"] {
        let base = "甲" + mark
        let expected = base + (base.count == 1 ? "" : " ") + "next"
        #expect(try TextTool.joinLines.apply(to: "甲\n" + mark + "\nnext") == expected)
    }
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

@Test(arguments: TextTool.allCases) func cancelledToolsSkipWork(_ tool: TextTool) async {
    let task = Task<String, Error> {
        while !Task.isCancelled { await Task.yield() }
        return try tool.apply(to: "[null]")
    }
    task.cancel()
    await #expect(throws: CancellationError.self) { _ = try await task.value }
}

@Test func mixedScriptListDelimitersAndTheFollowingSpacesKeepTheirMarks() throws {
    for number in ["1二", "٢３", "3️⃣", "⑷", "Ⅻ"] {
        for suffix in [". First", ") Second", "、第三"] {
            let input = "Lead\n" + number + suffix
            #expect(try TextTool.joinLines.apply(to: input).utf8.elementsEqual(input.utf8))
        }
        for suffix in [". \u{301}First", ")\u{fe0f} Next", "、\u{301}third", ".\u{a0}line", "． Next"] {
            let row = number + suffix
            let actual = try TextTool.joinLines.apply(to: "Lead\n" + row)
            #expect(actual.utf8.elementsEqual(("Lead " + row).utf8))
        }
    }
}
