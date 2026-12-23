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
