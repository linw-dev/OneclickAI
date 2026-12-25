import Foundation
import OneclickCore
import OneclickReview

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

extension Oneclick {
    static func review(check: Bool, options: ArraySlice<String>) async throws {
        let keepFlagged = options.first == "--keep-flagged"
        guard !keepFlagged || !check else { fail(usage, code: 64) }
        let source = keepFlagged ? options.dropFirst() : options
        let tooLarge = "Each draft must fit in 128 KiB of UTF-8."
        let drafts: DraftPair
        if source.isEmpty {
            // A pair has an unambiguous order even with embedded line breaks,
            // NUL bytes or repeated text. Never echo a decoder error or excerpt.
            let input = try readInput(limitMiB: 2)
            guard let pair = try? JSONDecoder().decode(DraftPair.self, from: Data(input.utf8)) else {
                fail("Expected a JSON array of two strings [\"original\", \"revision\"].", code: 65)
            }
            // Foundation also accepts trailing commas and other UTF encodings.
            _ = try TextTool.formatJSON.apply(to: input)
            drafts = pair
        } else {
            guard source.count == 3, source.first == "--files",
                  source.dropFirst().allSatisfy({ !$0.isEmpty && $0.utf8.first != 0x2D }) else {
                fail(usage, code: 64)
            }
            let first = source.startIndex + 1
            drafts = DraftPair(original: readDraft(at: first, role: "original", excess: tooLarge),
                               revision: readDraft(at: first + 1, role: "revision", excess: tooLarge))
        }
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

    // Argument slices preserve argv indices. Use the exact path bytes a caller
    // supplied, even if a file name cannot round-trip through a Swift String.
    private static func readDraft(at index: Int, role: String, excess: String) -> String {
        let message = "Could not read the \(role) file. Choose a readable regular file."
        guard index > 0, index < Int(CommandLine.argc), let path = CommandLine.unsafeArgv[index] else {
            fail(message, code: 74)
        }
        // Opening a named pipe in blocking mode can hang before fstat.
        let descriptor = open(path, O_RDONLY | O_CLOEXEC | O_NONBLOCK | O_NOCTTY)
        guard descriptor >= 0 else { fail(message, code: 74) }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? file.close() }
        var info = stat()
        guard fstat(descriptor, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else {
            fail(message, code: 74)
        }
        // Bound real reads independently of the reported size.
        guard info.st_size <= DraftReview.byteLimit else { fail(excess, code: 65) }
        do {
            return try readUTF8(file, limit: DraftReview.byteLimit, excess: excess,
                                invalid: "Expected UTF-8 text in the \(role) file.")
        } catch {
            fail(message, code: 74)
        }
    }
}

// Bound decoding to two values even if stdin contains a large array.
private struct DraftPair: Decodable {
    let original: String
    let revision: String

    init(original: String, revision: String) {
        self.original = original
        self.revision = revision
    }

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
