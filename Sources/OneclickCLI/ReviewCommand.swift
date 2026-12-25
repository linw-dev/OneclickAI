import Foundation
import OneclickCore
import OneclickReview

extension Oneclick {
    static func review(check: Bool, keepFlagged: Bool) async throws {
        // A pair has an unambiguous order even with embedded line breaks,
        // NUL bytes or repeated text. Never echo a decoder error or an excerpt.
        let input = try readInput(limitMiB: 2)
        guard let drafts = try? JSONDecoder().decode(DraftPair.self, from: Data(input.utf8)) else {
            fail("Expected a JSON array of two strings [\"original\", \"revision\"].", code: 65)
        }
        // Foundation also accepts trailing commas and other UTF encodings.
        // Enforce the same syntax as format-json before using either string.
        _ = try TextTool.formatJSON.apply(to: input)
        let tooLarge = "Each draft must fit in 128 KiB of UTF-8."
        if check {
            guard DraftReview.supported(drafts.original, drafts.revision) else { fail(tooLarge, code: 65) }
            if !drafts.original.utf8.elementsEqual(drafts.revision.utf8) { exit(1) }
            return
        }
        guard let result = try await DraftReview.compare(drafts.original, drafts.revision) else {
            fail(tooLarge, code: 65)
        }
        if keepFlagged {
            let flagged = result.edits.filter { !$0.details.isEmpty }.map(\.id)
            try write(result.preview(rejecting: Set(flagged)).text)
        } else {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let json = try encoder.encode(ReviewReport(result))
            try write(String(decoding: json, as: UTF8.self) + "\n")
        }
    }
}

// Bound decoding to two values even if stdin contains a large array.
private struct DraftPair: Decodable {
    let original: String
    let revision: String

    init(from decoder: any Decoder) throws {
        var pair = try decoder.unkeyedContainer()
        original = try pair.decode(String.self)
        revision = try pair.decode(String.self)
        guard pair.isAtEnd else {
            throw DecodingError.dataCorruptedError(in: pair, debugDescription: "Expected exactly two drafts")
        }
    }
}

/// Use a separate, text-free schema so new fields on DraftReview cannot
/// accidentally expose draft excerpts in logs.
private struct ReviewReport: Encodable {
    struct Span: Encodable {
        let offset: Int
        let length: Int

        init(_ range: NSRange) {
            offset = range.location
            length = range.length
        }
    }

    struct Change: Encodable {
        let line: Int
        let original: Span
        let revision: Span
        let flags: [String]
    }

    let unit = "utf16"
    let grouped: Bool
    let flagged: Int
    let edits: [Change]

    init(_ result: DraftReview) {
        let revision = result.preview()
        let original = result.preview(rejecting: Set(result.edits.indices))
        grouped = result.grouped
        flagged = result.edits.count { !$0.details.isEmpty }
        edits = result.edits.map { edit in
            var flags = [String]()
            if edit.details.contains(.number) { flags.append("number") }
            if edit.details.contains(.link) { flags.append("link") }
            return Change(line: edit.line, original: Span(original.ranges[edit.id]),
                          revision: Span(revision.ranges[edit.id]), flags: flags)
        }
    }
}
