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
    static let version = "1.2.0"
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
        var args = CommandLine.arguments.dropFirst()
        if args == ["--version"] {
            print("oneclick \(version)")
            return
        }
        if args == ["--help"] || args == ["-h"] {
            print(usage)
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
        // Propagate a closed downstream pipe as an I/O error, even on Linux.
        signal(SIGPIPE, SIG_IGN)
        do {
            let input = try readInput()
            let output = try TextPipeline(tools).apply(to: input)
            if check {
                // String equality accepts canonically equivalent Unicode spellings.
                // Build hooks need byte equality, including the exact line endings.
                if !output.utf8.elementsEqual(input.utf8) { exit(1) }
                return
            }
            // Do not add a trailing newline or emit partial JSON on failure.
            try FileHandle.standardOutput.write(contentsOf: Data(output.utf8))
        } catch let issue as JSONIssue {
            fail("Invalid JSON. \(issue)", code: 65)
        } catch {
            fail("Could not read or write the text stream.", code: 74)
        }
    }

    static func readInput() throws -> String {
        var data = Data()
        let limit = 64 * 1_024 * 1_024
        while let chunk = try FileHandle.standardInput.read(upToCount: 64 * 1_024), !chunk.isEmpty {
            guard data.count <= limit - chunk.count else {
                fail("Input exceeds 64 MiB. Split the input before running oneclick.", code: 65)
            }
            data.append(chunk)
        }
        // Foundation's Data decoder may silently strip a UTF-8 BOM on macOS.
        // Round-trip validation also works with the macOS 13 Swift runtime.
        let input = String(decoding: data, as: UTF8.self)
        guard input.utf8.elementsEqual(data) else {
            fail("Expected UTF-8 text on standard input.", code: 65)
        }
        return input
    }

    static func fail(_ message: String, code: Int32) -> Never {
        try? FileHandle.standardError.write(contentsOf: Data("oneclick: \(message)\n".utf8))
        exit(code)
    }
}
