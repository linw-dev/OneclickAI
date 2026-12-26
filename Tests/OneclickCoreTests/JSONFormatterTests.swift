import Foundation
import OneclickCore
import Testing

@Test func formatJSONPreservesNumericLexemesDuplicateKeysAndEscapes() throws {
    let raw = #"{"a":1e9000,"a":-0.000123456789123456789E-2000,"b":["\uD83D\uDE80","\\uD83D",null,true,false,{},[]]}"#
    let result = try TextTool.formatJSON.apply(to: "\u{feff}" + raw)
    #expect(result.utf8.elementsEqual(#"""
    {
      "a": 1e9000,
      "a": -0.000123456789123456789E-2000,
      "b": [
        "\uD83D\uDE80",
        "\\uD83D",
        null,
        true,
        false,
        {},
        []
      ]
    }
    """#.utf8))
    #expect(try TextTool.formatJSON.apply(to: result) == result)
    let string = "\"\u{0301}𝛼🙂,[]\u{2028}\""
    #expect(try TextTool.formatJSON.apply(to: string).utf8.elementsEqual(string.utf8))
}

@Test func invalidJSONDoesNotEchoTheDocument() {
    for raw in [
        "", "  ", "null 0", "nil", "truefalse", "[] x", "{", "[]]", "{]", "}", "[,1]", "[1,]", "{a:1}",
        #"{"" "v"}"#, #"{"a":}"#, #"{"a":4,}"#, #"["secret" "text"]"#, "\"no\nnewline\"",
        #""\q""#, #""\uAB""#, #""\u00X0""#, #""\uD800""#, #""\uD800\uD800""#, #""\uDE80""#,
        "0.", "0e", "0e-", "1e+-2", "01", "-01", "+1", ".5", "-", "NaN", "1e1.1", "Infinity",
        "[1 2]", "[false,true,]", "\u{a0}42", "\u{0000}[]", "[//no\n1]", "\u{feff}\u{feff}null",
    ] {
        do {
            _ = try TextTool.formatJSON.apply(to: raw)
            Issue.record("Accepted invalid JSON \(raw.debugDescription)")
        } catch let issue as JSONIssue {
            #expect(issue.line >= 1 && issue.column >= 1)
            #expect(!issue.description.contains("secret"))
        } catch { Issue.record("Unexpected error \(error)") }
    }
}

@Test func JSONDiagnosticsCountGraphemesAndWindowsNewlines() throws {
    do {
        _ = try TextTool.formatJSON.apply(to: "{\r\n  \"🍵e\u{301}\" 42}")
        Issue.record("Expected a missing colon")
    } catch let issue as JSONIssue {
        #expect(issue.reason == .colon && issue.line == 2 && issue.column == 8)
    }
    let deepest = String(repeating: "[", count: 512) + String(repeating: "]", count: 512)
    _ = try TextTool.formatJSON.apply(to: deepest)
    #expect(throws: JSONIssue.self) { try TextTool.formatJSON.apply(to: "[" + deepest + "]") }
}

@Test func JSONDiagnosticsHandleLongLinesAndUnicodeBreaks() throws {
    let samples: [(String, JSONIssue.Reason, Int, Int)] = [
        ("{\r\n  \"line\u{85}one\u{2028}two\u{2029}👩🏽‍💻e\u{301}\" 42}", .colon, 5, 5),
        ("[\r\n" + String(repeating: "  true,\r\n", count: 4_096) + "  \"🍵e\u{301}\"?]", .separator, 4_098, 7),
        ("\"" + String(repeating: "🍵e\u{301}", count: 5_000) + "\"\u{301}", .trailingInput, 1, 10_003),
    ]
    for (input, reason, line, column) in samples {
        do {
            _ = try TextTool.formatJSON.apply(to: input)
            Issue.record("Expected an invalid JSON diagnostic")
        } catch let issue as JSONIssue {
            #expect(issue.reason == reason && issue.line == line && issue.column == column)
        }
    }
}

@Test func JSONStringChecksEveryByteOfAnOrdinaryRun() throws {
    for length in 0...23 {
        let prefix = "\"" + String(repeating: "x", count: length)
        let suffix = "abcdefghij\""
        for escaped in [#"\n"#, #"\""#, #"\\"#, #"\uD83D\uDE80"#, "👩🏽‍💻", "a\u{301}"] {
            let raw = prefix + escaped + suffix
            #expect(try TextTool.formatJSON.apply(to: raw).utf8.elementsEqual(raw.utf8))
        }
        for byte in UInt8(0)...31 {
            do {
                _ = try TextTool.formatJSON.apply(to: prefix + String(UnicodeScalar(byte)) + suffix)
                Issue.record("Expected a control character error")
            } catch let issue as JSONIssue {
                #expect(issue.reason == .string && issue.utf8Offset == prefix.utf8.count)
            }
        }
        #expect(throws: JSONIssue.self) { try TextTool.formatJSON.apply(to: prefix + "\\q" + suffix) }
        #expect(throws: JSONIssue.self) { try TextTool.formatJSON.apply(to: prefix + "\"" + suffix) }
    }
}

@Test func JSONKeepsEscapesWhenWordScanningResumes() throws {
    for pad in 0...24 {
        let gap = String(repeating: "x", count: pad)
        for group in [#"\r\n"#, #"\\\"\/"#, #"\uD83D\ude80\t\n"#, String(repeating: #"\t"#, count: 10)] {
            let value = "\"" + gap + group + "报告📝e\u{301}" + gap + group + " #] 保留原拼写\""
            let source = "{" + value + ":1e500," + value + ":" + value + "}"
            let expected = "{\n  " + value + ": 1e500,\n  " + value + ": " + value + "\n}"
            let result = try TextTool.formatJSON.apply(to: source)
            #expect(result.utf8.elementsEqual(expected.utf8))
        }
    }
}

@Test func JSONFindsTheFirstInvalidByteAfterEscapes() throws {
    for pad in 0...23 {
        let line = "🔎e\u{301}" + #"\r\n"# + String(repeating: "z", count: 32) + #"\uD83D\uDE80"# +
            String(repeating: "a", count: pad)
        let source = "[\r\n\"注\u{2028}" + line
        func check(_ bad: String, after count: Int, reason: JSONIssue.Reason) throws {
            do {
                _ = try TextTool.formatJSON.apply(to: source + bad)
                Issue.record("Expected an invalid string")
            } catch let issue as JSONIssue {
                #expect(issue.reason == reason)
                #expect(issue.utf8Offset == source.utf8.count + count)
                #expect(issue.utf16Offset == source.utf16.count + count)
                #expect(issue.line == 3 && issue.column == line.count + count + 1)
            }
        }
        for byte in UInt8(0)...31 {
            try check(String(UnicodeScalar(byte)) + " #]abcdefgh\"]", after: 0, reason: .string)
        }
        try check(#"\qabcdefgh"]"#, after: 1, reason: .escape)
        try check(#"\uD800\uDC0X"]"#, after: 11, reason: .escape)
        try check(#"\r\n\uDFFF"]"#, after: 10, reason: .escape)
        try check(#"\uD800\"#, after: 7, reason: .escape)
        try check("\"#abcdefg]", after: 1, reason: .separator)
    }
}

@Test func JSONLayoutReuseRequiresIdenticalBytesAndACompleteRoot() throws {
    let quoted = "\"" + String(repeating: "e\u{301}中📎", count: 4_096) + "\""
    for value in [quoted, "1.00E-92", "true", "false", "null"] {
        for raw in [value, "\u{feff}" + value, " " + value + "\n", value + "\t"] {
            #expect(try TextTool.formatJSON.apply(to: raw).utf8.elementsEqual(value.utf8))
        }
        #expect(throws: JSONIssue.self) { try TextTool.formatJSON.apply(to: value + "0?") }
    }
    let pretty = "{\n  \"p\": " + quoted + "\n}"
    for input in [pretty, "{\r  \"p\": " + quoted + "\n}", "{\n  \"p\": " + quoted + "\r}",
                  "\u{feff}{\"p\":" + quoted + "  }", "{\"p\":" + quoted + "}\r\n\t  "] {
        #expect(input.utf8.count == pretty.utf8.count)
        #expect(try TextTool.formatJSON.apply(to: input).utf8.elementsEqual(pretty.utf8))
    }
}

@Test func JSONDiagnosticsHandleBreaksAcrossByteBoundaries() {
    for pad in 0...15 {
        let spaces = String(repeating: " ", count: pad)
        for separator in ["\u{85}", "\u{2028}", "\u{2029}", "\u{85}\u{2028}\u{2029}"] {
            for tail in ["", "a", "👩🏽‍💻e\u{301}", "abcdefghijk"] {
                let prefix = "[" + spaces + "\r\n\"🍵" + separator + tail + "\""
                do {
                    _ = try TextTool.formatJSON.apply(to: prefix + "?]")
                    Issue.record("Expected a separator error")
                } catch let issue as JSONIssue {
                    #expect(issue.reason == .separator && issue.line == 2 + separator.count)
                    #expect(issue.column == tail.count + 2)
                    #expect(issue.utf8Offset == prefix.utf8.count && issue.utf16Offset == prefix.utf16.count)
                } catch { Issue.record("Unexpected error") }
            }
        }
    }
}

@Test func standardJSONRoundTrips() throws {
    for index in 0..<64 {
        let sample: [String: Any] = [
            "value": index % 2 == 0, "number": -index,
            "items": ["line\n\ttest", "🐦‍🔥", #"text\,:"[]"#, "\u{0001}", "第 \(index) 项"],
            "nested": ["null": NSNull(), "array": [1, 2, index]] as [String: Any],
        ]
        let data = try JSONSerialization.data(withJSONObject: sample, options: [.sortedKeys])
        let pretty = try TextTool.formatJSON.apply(to: String(decoding: data, as: UTF8.self))
        let output = try JSONSerialization.jsonObject(with: Data(pretty.utf8))
        #expect(try JSONSerialization.data(withJSONObject: output, options: [.sortedKeys]) == data)
        #expect(try TextTool.formatJSON.apply(to: pretty).utf8.elementsEqual(pretty.utf8))
    }
}

@Test func diagnosticsKeepExactByteAndUTF16OffsetsWithoutIncludingContent() {
    for prefix in [
        "", " ", "\u{feff}", "[", "[\r\n", "\"a\"", "{\"🔐\": ", "[\"e\u{301}\",",
        "\u{feff}[\r\n\"👩🏽‍💻\",\t", "[\"秘密\u{85}\u{2028}\u{2029}💬\",\n",
        "[\n" + String(repeating: "\"a💬中é\",\r\n", count: 2000),
    ] {
        for suffix in ["", "?", "秘密"] {
            if prefix == "\"a\"" && suffix.isEmpty { continue }
            do {
                _ = try TextTool.formatJSON.apply(to: prefix + suffix)
                Issue.record("Expected invalid JSON")
            } catch let issue as JSONIssue {
                #expect(issue.utf8Offset == prefix.utf8.count)
                #expect(issue.utf16Offset == prefix.utf16.count)
                #expect(!issue.description.contains("秘密"))
            } catch { Issue.record("Unexpected error") }
        }
    }
}
