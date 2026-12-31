import Dispatch
import Foundation
import OneclickCore

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// A UTF-8 filter for shell pipes, Shortcuts and Automator. Only the
/// explicit review file options take paths. Draft text stays out of argv.
@main
struct Oneclick {
    // Kept in sync with VERSION by check_cli.py. The executable runs on its own.
    static let version = "1.9.0"
    static let usage = """
    Usage: oneclick [--check] TOOL [TOOL ...] < input.txt
           oneclick review < drafts.json
           oneclick --check review [--flagged] < drafts.json
           oneclick review --keep-flagged [--output NEW.txt] < drafts.json
           oneclick review --files ORIGINAL REVISION
           oneclick --check review [--flagged] --files ORIGINAL REVISION
           oneclick review --keep-flagged --files ORIGINAL REVISION
           oneclick review --keep-flagged --output NEW.txt --files ORIGINAL REVISION
           oneclick review --html NEW.html < drafts.json
           oneclick review --html NEW.html --files ORIGINAL REVISION

    Text tools read up to 64 MiB of UTF-8 from stdin and write to stdout.
    Tools run in order, entirely offline. Use format-json on its own to protect
    spaces, line breaks and repeated values inside the document.

      --check         No stdout. By default, exit 0 for identical bytes and
                      1 for changes. Errors exit 64 (usage), 65 (invalid input
                      or size limit) or 74 (I/O).
      --version       Print the oneclick version.
      -h, --help      Show this help.

      join-lines      Rejoin wrapped prose. Keep paragraphs and list breaks.
      unique-lines    Keep the first occurrence of each line, in order.
      clean-spacing   Trim and collapse horizontal spaces. Keep line breaks.
      format-json     Validate and indent JSON without converting numbers.

      review          Read ["original","revision"] as UTF-8 JSON (2 MiB maximum,
                      up to 128 KiB per decoded draft). Report changed ranges
                      and number or link flags in JSON without the draft text.
      --files         Read two regular UTF-8 files (128 KiB each), original
                      first. Paths may appear in process lists and shell history.
                      For names starting with a dash, use ./-name.
      --flagged       Only with --check review. Exit 1 for any number or
                      HTTP(S) link flag, 0 if none were detected. Flags can
                      miss changes. Grouped edits can include unchanged text.
      --keep-flagged  Write the revision to stdout with whole flagged edits
                      kept from the original. Flags can miss changes. Reread it.
      --output NEW.txt
                      After --keep-flagged, create a new private UTF-8 file.
                      Existing files are refused. Stdout stays empty.
                      Do not add >. The shell can erase a draft before startup.
      --html NEW.html Create a new interactive offline review. The private HTML
                      file contains both full drafts in plain form. Do not share
                      it. Use ./-review.html for a dash-prefixed name. Open the
                      page locally and save your final text separately.

    Examples:
      printf 'red   tea\\nred tea\\n' | oneclick clean-spacing unique-lines
      printf '%s' '{"n":1}' | oneclick format-json
      printf '%s' '{"n":1}' | oneclick format-json | oneclick --check format-json
      oneclick review --files original.txt revision.txt
      oneclick --check review --flagged --files original.txt revision.txt
      oneclick review --keep-flagged --output final.txt --files a.txt b.txt
      oneclick review --html review.html --files original.txt revision.txt
      printf '["Send at 15:00","Share at 16:00"]' | oneclick review
    """

    static func main() {
        // Report closed pipes and file size limits as write errors, including for --help.
        signal(SIGPIPE, SIG_IGN)
        signal(SIGXFSZ, SIG_IGN)
        do {
            try run()
        } catch {
            report(error)
        }
    }

    static func report(_ error: any Error) -> Never {
        if let issue = error as? JSONIssue {
            fail("Invalid JSON. \(issue)", code: 65)
        }
        fail("Could not read or write the text stream.", code: 74)
    }

    static func run() throws {
        var args = CommandLine.arguments.dropFirst()
        if args == ["--version"] {
            try write("oneclick \(version)\n")
            return
        }
        if args == ["--help"] || args == ["-h"] {
            try write(usage + "\n")
            return
        }
        let check = args.first == "--check"
        if check { args = args.dropFirst() }
        if args.first == "review" {
            // Only review needs a task. Let the four synchronous filters
            // and information commands complete directly on the entry thread.
            let options = args.dropFirst()
            Task {
                do {
                    try await review(check: check, options: options)
                    exit(0)
                } catch {
                    report(error)
                }
            }
            dispatchMain()
        }
        let tools = args.compactMap(TextTool.init(rawValue:))
        guard !tools.isEmpty, tools.count == args.count else {
            if args.isEmpty && !check { fail(usage, code: 64) }
            if args.contains("--flagged") {
                fail("Usage: oneclick --check review --flagged [--files ORIGINAL REVISION]", code: 64)
            }
            fail("""
            Usage: oneclick [--check] TOOL [TOOL ...] < input.txt
                   oneclick [--check] review [--files ORIGINAL REVISION]
            Run oneclick --help for all tools and review options.
            """, code: 64)
        }
        guard tools.count == 1 || !tools.contains(.formatJSON) else {
            fail("Run format-json on its own to keep JSON values intact.", code: 64)
        }
        var input = try readInput(limitMiB: 64)
        var output = try TextPipeline(tools).apply(to: input)
        if check {
            // Check exact UTF-8, including final newlines and equivalent spellings.
            let unchanged = input.withUTF8 { source in
                output.withUTF8 { result in
                    equalBytes(UnsafeRawBufferPointer(source), UnsafeRawBufferPointer(result))
                }
            }
            if !unchanged { exit(1) }
            return
        }
        // Only write a complete, successfully transformed document.
        try write(output)
    }

    static func write(_ text: String, to descriptor: Int32 = STDOUT_FILENO) throws {
        var output = text
        try output.withUTF8 { bytes in
            try writeAll(bytes, to: descriptor)
        }
    }

    static func equalBytes(_ lhs: UnsafeRawBufferPointer, _ rhs: UnsafeRawBufferPointer) -> Bool {
        guard lhs.count == rhs.count else { return false }
        guard let left = lhs.baseAddress, let right = rhs.baseAddress else { return lhs.isEmpty }
        return left == right || memcmp(left, right, lhs.count) == 0
    }

    static func readInput(
        limitMiB: Int, guidance: String = "Use a smaller UTF-8 input.",
        terminal: String = "Pipe UTF-8 text or use < input.txt. Run oneclick --help for examples."
    ) throws -> String {
        guard isatty(STDIN_FILENO) == 0 else { fail(terminal, code: 64) }
        // A write-only regular file at EOF can look empty to FileHandle.
        let flags = fcntl(STDIN_FILENO, F_GETFL)
        guard flags >= 0, flags & O_ACCMODE != O_WRONLY else { throw POSIXError(.EBADF) }
        return try readUTF8(.standardInput, limit: limitMiB * 1_024 * 1_024,
                            excess: "Input exceeds \(limitMiB) MiB. \(guidance)",
                            invalid: "Expected UTF-8 text on standard input.", nonblocking: flags & O_NONBLOCK != 0)
    }

    static func readUTF8(
        _ handle: FileHandle, limit: Int, excess: String, invalid: String, nonblocking: Bool = false
    ) throws -> String {
        // A regular file's size is only a hint for the first read. The file
        // can change, and the descriptor may start partway through it.
        let blockSize = 64 * 1_024
        var info = stat()
        var firstSize = blockSize
        let kind = fstat(handle.fileDescriptor, &info) == 0 ? info.st_mode & S_IFMT : 0
        if kind == S_IFREG, info.st_size > blockSize {
            firstSize = Int(clamping: info.st_size)
        }
        let waitForPipe = nonblocking && kind == S_IFIFO
        var data = Data()
        func readChunk() throws -> Data? {
            // Reject the first excess byte without waiting for a full chunk or EOF.
            let chunkSize = min(data.isEmpty ? firstSize : blockSize, limit - data.count + 1)
            if waitForPipe { return try readPipe(handle.fileDescriptor, count: chunkSize) }
            #if canImport(ObjectiveC)
            // Release Foundation's temporary read buffers on each iteration.
            return try autoreleasepool { try handle.read(upToCount: chunkSize) }
            #else
            return try handle.read(upToCount: chunkSize)
            #endif
        }

        while let chunk = try readChunk(), !chunk.isEmpty {
            guard data.count <= limit - chunk.count else {
                fail(excess, code: 65)
            }
            if data.isEmpty, firstSize > blockSize {
                // Reuse the large buffer to avoid a second full-size copy.
                data = chunk
            } else {
                data.append(chunk)
            }
        }
        guard let input = data.withUnsafeBytes(validUTF8) else {
            fail(invalid, code: 65)
        }
        return input
    }

    static func validUTF8(_ bytes: UnsafeRawBufferPointer) -> String? {
        // Swift's length-aware decoders keep the BOM and embedded NUL bytes.
        if #available(macOS 15, *) {
            return String(validating: bytes, as: UTF8.self)
        }
        // The macOS 13/14 fallback repairs invalid sequences. Verify its bytes.
        var input = String(decoding: bytes, as: UTF8.self)
        let exact = input.withUTF8 { equalBytes(UnsafeRawBufferPointer($0), bytes) }
        return exact ? input : nil
    }

    static func fail(_ message: String, code: Int32) -> Never {
        try? write("oneclick: \(message)\n", to: STDERR_FILENO)
        exit(code)
    }
}

// FileHandle can consume part of a pipe read and then throw EAGAIN, losing
// those bytes. Return each successful read before waiting for more data.
private func readPipe(_ descriptor: Int32, count: Int) throws -> Data? {
    var chunk = Data(count: count)
    let received = try chunk.withUnsafeMutableBytes { buffer in
        guard let base = buffer.baseAddress else { throw POSIXError(.EIO) }
        while true {
            let amount = read(descriptor, base, count)
            if amount >= 0 { return amount }
            if errno == EINTR { continue }
            guard errno == EAGAIN || errno == EWOULDBLOCK else { throw POSIXError(.EIO) }

            var target = pollfd(fd: descriptor, events: Int16(POLLIN), revents: 0)
            let status = poll(&target, 1, -1)
            if status < 0 && errno == EINTR { continue }
            // POLLHUP can arrive with queued bytes. Read again to detect EOF.
            guard status > 0, target.revents & Int16(POLLIN | POLLHUP) != 0 else { throw POSIXError(.EIO) }
        }
    }
    guard received > 0 else { return nil }
    chunk.count = received
    return chunk
}

// A nonblocking pipe may accept only a prefix or report EAGAIN. Wait for the
// reader without spinning or changing descriptor flags shared with the parent.
private func writeAll(_ bytes: UnsafeBufferPointer<UInt8>, to descriptor: Int32) throws {
    guard let base = bytes.baseAddress else { return }
    var sent = 0
    while sent < bytes.count {
        let count = write(descriptor, base + sent, bytes.count - sent)
        if count > 0 {
            sent += count
            continue
        }
        if count < 0 && errno == EINTR { continue }
        guard count < 0, errno == EAGAIN || errno == EWOULDBLOCK else { throw POSIXError(.EIO) }

        var target = pollfd(fd: descriptor, events: Int16(POLLOUT), revents: 0)
        let status = poll(&target, 1, -1)
        if status < 0 && errno == EINTR { continue }
        guard status > 0, target.revents & Int16(POLLOUT) != 0 else { throw POSIXError(.EIO) }
    }
}
