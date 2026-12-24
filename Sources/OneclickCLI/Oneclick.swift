import Foundation
import OneclickCore

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// A UTF-8 filter for shell pipes, Shortcuts and Automator. No file names,
/// credentials or selected text are accepted as command-line arguments.
@main
struct Oneclick {
    // Kept in sync with VERSION by check_cli.py. The executable runs on its own.
    static let version = "1.3.0"
    static let usage = """
    Usage: oneclick [--check] TOOL [TOOL ...] < input.txt
    Read up to 64 MiB of UTF-8 from standard input and write to standard output.
    Tools run in order, entirely offline. Use format-json on its own to protect
    spaces, line breaks and repeated values inside the document.

      --check         Write nothing. Exit 0 if unchanged or 1 if changes are needed.
      --version       Print the oneclick version.
      -h, --help      Show this help.

      join-lines      Rejoin wrapped prose. Keep paragraphs and list breaks.
      unique-lines    Keep the first occurrence of each line, in order.
      clean-spacing   Trim and collapse horizontal spaces. Keep line breaks.
      format-json     Validate and indent JSON without converting numbers.

    Examples:
      printf 'red   tea\\nred tea\\n' | oneclick clean-spacing unique-lines
      oneclick format-json < response.json > formatted.json
      oneclick --check format-json < formatted.json
    """

    static func main() {
        // Report closed pipes and file size limits as write errors, including for --help.
        signal(SIGPIPE, SIG_IGN)
        signal(SIGXFSZ, SIG_IGN)
        do {
            try run()
        } catch let issue as JSONIssue {
            fail("Invalid JSON. \(issue)", code: 65)
        } catch {
            fail("Could not read or write the text stream.", code: 74)
        }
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
        let tools = args.compactMap(TextTool.init(rawValue:))
        guard !tools.isEmpty, tools.count == args.count else {
            fail(usage, code: 64)
        }
        guard tools.count == 1 || !tools.contains(.formatJSON) else {
            fail("Run format-json on its own to keep JSON values intact.", code: 64)
        }
        guard isatty(STDIN_FILENO) == 0 else {
            fail("Pipe UTF-8 text into oneclick, or use < input.txt. Run oneclick --help for examples.", code: 64)
        }
        var input = try readInput()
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

    static func write(_ text: String) throws {
        var output = text
        try output.withUTF8 { bytes in
            try FileHandle.standardOutput.write(contentsOf: UnsafeRawBufferPointer(bytes))
        }
    }

    static func equalBytes(_ lhs: UnsafeRawBufferPointer, _ rhs: UnsafeRawBufferPointer) -> Bool {
        guard lhs.count == rhs.count else { return false }
        guard let left = lhs.baseAddress, let right = rhs.baseAddress else { return lhs.isEmpty }
        return left == right || memcmp(left, right, lhs.count) == 0
    }

    static func readInput() throws -> String {
        let handle = FileHandle.standardInput
        let limit = 64 * 1_024 * 1_024
        let chunkSize = 64 * 1_024
        func readChunk() throws -> Data? {
            #if canImport(ObjectiveC)
            // Release Foundation's temporary read buffers on each iteration.
            return try autoreleasepool { try handle.read(upToCount: chunkSize) }
            #else
            return try handle.read(upToCount: chunkSize)
            #endif
        }

        var data = Data()
        while let chunk = try readChunk(), !chunk.isEmpty {
            guard data.count <= limit - chunk.count else {
                fail("Input exceeds 64 MiB. Split the input before running oneclick.", code: 65)
            }
            data.append(chunk)
        }
        guard let input = data.withUnsafeBytes(validUTF8) else {
            fail("Expected UTF-8 text on standard input.", code: 65)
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
        try? FileHandle.standardError.write(contentsOf: Data("oneclick: \(message)\n".utf8))
        exit(code)
    }
}
