import Foundation
import OneclickCore
import OneclickReview

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

extension Oneclick {
    private enum ReviewMode { case report, keep, checkBytes, checkFlags }
    private enum Export: String { case text = ".txt", page = ".html" }

    // Parse the complete request before reading stdin or opening either input.
    // Keep argv indices so an output need not round-trip through a Swift String.
    private static func reviewArguments(
        check: Bool, options: ArraySlice<String>
    ) -> (mode: ReviewMode, output: Int?, firstFile: Int?) {
        let flagged = options.contains("--flagged")
        let keep = options.contains("--keep-flagged")
        let page = options.contains("--html")
        let text = options.contains("--output")
        let lateCheck = options.contains("--check")
        func invalid(_ hint: String, files: Bool = false) -> Never {
            let command: String
            if flagged { command = "--check review --flagged" }
            else if check || lateCheck { command = "--check review" }
            else if page { command = "review --html NEW.html" }
            else if text { command = "review --keep-flagged --output NEW.txt" }
            else if keep { command = "review --keep-flagged" }
            else { command = "review" }
            let input = files || options.contains("--files") ? "--files ORIGINAL REVISION" : "< drafts.json"
            fail("\(hint)\nUsage: oneclick \(command) \(input)", code: 64)
        }

        if lateCheck { invalid("Use --check once, before review.") }
        if flagged && !check { invalid("Use --flagged only with --check review.") }
        if check && (keep || page || text) { invalid("Leave out --keep-flagged, --html and --output with --check.") }
        if page && (keep || text) { invalid("Do not combine --html with --keep-flagged or --output.") }
        if text && !keep { invalid("Use --output only after --keep-flagged.") }

        var source = options
        let mode: ReviewMode
        if flagged {
            guard source.popFirst() == "--flagged" else { invalid("Put --flagged immediately after review.") }
            mode = .checkFlags
        } else if keep {
            guard source.popFirst() == "--keep-flagged" else { invalid("Put --keep-flagged immediately after review.") }
            mode = .keep
        } else {
            mode = check ? .checkBytes : .report
        }
        var output: Int?
        if page || text {
            let flag = page ? "--html" : "--output"
            let suffix = (page ? Export.page : .text).rawValue
            guard source.popFirst() == flag else {
                invalid(page ? "Put --html immediately after review." : "Put --output immediately after --keep-flagged.")
            }
            output = source.startIndex
            guard let name = source.popFirst(), name.utf8.first != 0x2d, name.lowercased().hasSuffix(suffix)
            else { invalid("Use a new \(suffix) file. For a leading dash, use ./-name\(suffix).") }
        }

        if source.isEmpty { return (mode, output, nil) }
        if let flag = source.first, flag != "--files", flag.hasPrefix("--") {
            invalid("Unknown or repeated review option. Run oneclick --help.")
        }
        guard source.popFirst() == "--files", source.count == 2 else {
            invalid("Use --files with two paths, original first. Quote paths with spaces.", files: true)
        }
        guard source.allSatisfy({ !$0.isEmpty && $0.utf8.first != 0x2d }) else {
            invalid("Supply both paths. For a name starting with a dash, use ./-name.")
        }
        return (mode, output, source.startIndex)
    }

    private static func oversizedDraft(_ role: String) -> String {
        "The \(role) draft exceeds 128 KiB of UTF-8."
    }

    static func review(check: Bool, options: ArraySlice<String>) async throws {
        let args = reviewArguments(check: check, options: options)
        let drafts: DraftPair
        if let first = args.firstFile {
            drafts = DraftPair(original: readDraft(at: first, role: "original"),
                               revision: readDraft(at: first + 1, role: "revision"))
        } else {
            // A pair has an unambiguous order even with embedded line breaks,
            // NUL bytes or repeated text. Never echo a decoder error or excerpt.
            let input = try readInput(
                limitMiB: 2, guidance: "Use --files ORIGINAL REVISION (128 KiB each).",
                terminal: "Pipe [\"original\",\"revision\"] as JSON or use --files ORIGINAL REVISION."
            )
            guard let pair = try? JSONDecoder().decode(DraftPair.self, from: Data(input.utf8)) else {
                fail("Expected a JSON array of two strings [\"original\", \"revision\"].", code: 65)
            }
            // Foundation also accepts trailing commas and other UTF encodings.
            _ = try TextTool.formatJSON.apply(to: input)
            drafts = pair
        }
        func tooLarge() -> Never {
            let role = drafts.original.utf8.count > DraftReview.byteLimit ? "original" : "revision"
            fail(oversizedDraft(role), code: 65)
        }
        if args.mode == .checkBytes {
            guard DraftReview.supported(drafts.original, drafts.revision) else { tooLarge() }
            if !drafts.original.utf8.elementsEqual(drafts.revision.utf8) { exit(1) }
            return
        }
        guard let result = try await DraftReview.compare(drafts.original, drafts.revision) else { tooLarge() }
        if args.mode == .checkFlags {
            if result.edits.contains(where: \.isFlagged) { exit(1) }
            return
        }
        if args.mode == .keep {
            let flagged = result.edits.filter(\.isFlagged).map(\.id)
            let final = result.preview(rejecting: Set(flagged)).text
            if let index = args.output { save(final, at: index, as: .text) }
            else { try write(final) }
            return
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let report = ReviewReport(result)
        if let pageIndex = args.output {
            let page = LocalReview(original: drafts.original, revision: drafts.revision, report: report,
                                   moves: result.taskMoves.map { [$0.originalID, $0.proposedID] })
            let html = ReviewPage.document(containing: try encoder.encode(page))
            save(html, at: pageIndex, as: .page)
        } else {
            let json = try encoder.encode(report)
            try write(String(decoding: json, as: UTF8.self) + "\n")
        }
    }

    // Create only after validation, comparison and encoding have succeeded.
    // Never truncate an input file or follow an existing output symlink.
    private static func save(_ content: String, at index: Int, as format: Export) {
        let kind = format == .text ? "final text" : "review"
        let message = "Could not save. Choose a new \(format.rawValue) file in a writable folder."
        guard index > 0, index < Int(CommandLine.argc), let path = CommandLine.unsafeArgv[index] else {
            fail(message, code: 74)
        }
        let fd = open(path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, mode_t(0o600))
        guard fd >= 0 else {
            if errno == EEXIST { fail("That path already exists. Choose a new \(format.rawValue) file.", code: 74) }
            fail(message, code: 74)
        }
        let failed = "Error writing the \(kind). Check the file before retrying."
        do {
            try write(content, to: fd)
            guard fsync(fd) == 0 else { throw POSIXError(.EIO) }
        } catch {
            // Only touch our descriptor. The path may now name a different file.
            _ = ftruncate(fd, 0)
            _ = close(fd)
            fail(failed, code: 74)
        }
        guard close(fd) == 0 else { fail(failed, code: 74) }
    }

    // Argument slices preserve argv indices. Use the exact path bytes a caller
    // supplied, even if a file name cannot round-trip through a Swift String.
    private static func readDraft(at index: Int, role: String) -> String {
        let excess = oversizedDraft(role)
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

private extension DraftReview.Edit {
    var isFlagged: Bool { !details.isEmpty }
}

/// Only --html can encode the two drafts. No file names or absolute paths.
private struct LocalReview: Encodable {
    let original: String
    let revision: String
    let report: ReviewReport
    let moves: [[Int]]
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
        flagged = result.edits.count(where: \.isFlagged)
        edits = result.edits.map { edit in
            var flags = [String]()
            if edit.details.contains(.number) { flags.append("number") }
            if edit.details.contains(.link) { flags.append("link") }
            return Change(line: edit.line, original: Span(original.ranges[edit.id]),
                          revision: Span(revision.ranges[edit.id]), flags: flags)
        }
    }
}
