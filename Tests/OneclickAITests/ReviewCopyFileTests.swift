import Darwin
import Foundation
import Testing
@testable import OneclickAI

struct ReviewCopyFolder {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)

    init() throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
    }

    func item(_ name: String) -> URL { url.appendingPathComponent(name, isDirectory: false) }
    func remove() { try? FileManager.default.removeItem(at: url) }
    func names() throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: url.path).sorted() }
}

struct ReviewCopyFileTests {
    @Test func savesOnlyTheExactPrivateUTF8Copy() async throws {
        let folder = try ReviewCopyFolder()
        defer { folder.remove() }
        let file = folder.item("明天 100% #1.txt")
        let text = "\u{feff}" + String(repeating: "Cafe\u{301} 👩🏽‍💻\r\n  \t", count: 10_000) + " "
        try await ReviewCopyFile.save(text, to: file)
        #expect(try Data(contentsOf: file).elementsEqual(text.utf8))
        #expect(try folder.names() == [file.lastPathComponent])
        var info = stat()
        try #require(lstat(file.path, &info) == 0)
        #expect(info.st_mode & 0o777 == 0o600 && info.st_uid == geteuid())
        #expect(info.st_mode & S_IFMT == S_IFREG)
    }

    @Test func refusesExistingItemsAndSymlinksInTheDirectoryPath() async throws {
        let folder = try ReviewCopyFolder()
        defer { folder.remove() }
        let source = folder.item("source.txt")
        let original = Data("Private original".utf8)
        try original.write(to: source, options: .withoutOverwriting)
        let files = FileManager.default
        try files.linkItem(at: source, to: folder.item("hard"))
        try files.createSymbolicLink(at: folder.item("live"), withDestinationURL: source)
        try files.createSymbolicLink(at: folder.item("dangling"), withDestinationURL: folder.item("absent"))
        try files.createSymbolicLink(at: folder.item("alias"), withDestinationURL: folder.url)
        try files.createDirectory(at: folder.item("sub"), withIntermediateDirectories: false)
        try #require(mkfifo(folder.item("pipe").path, 0o600) == 0)
        let entries = try folder.names()
        for name in entries {
            await #expect(throws: ReviewCopyFile.Failure.exists) {
                try await ReviewCopyFile.save("new", to: folder.item(name))
            }
        }
        await #expect(throws: ReviewCopyFile.Failure.location) {
            try await ReviewCopyFile.save("new", to: folder.item("alias/sub/new.txt"))
        }
        #expect(try Data(contentsOf: source) == original)
        #expect(try folder.names() == entries)
        #expect(!files.fileExists(atPath: folder.item("sub/new.txt").path))
    }

    @Test func staleCancelledAndCompetingSavesDoNotPublishPartialFiles() async throws {
        let folder = try ReviewCopyFolder()
        defer { folder.remove() }
        let destination = folder.item("copy.txt")
        await #expect(throws: ReviewCopyFile.Failure.changed) {
            try await ReviewCopyFile.save("old", to: destination) { false }
        }
        let cancelled = Task {
            try await ReviewCopyFile.save("cancel", to: destination) {
                withUnsafeCurrentTask { $0?.cancel() }
                return true
            }
        }
        await #expect(throws: CancellationError.self) { try await cancelled.value }
        #expect(try folder.names().isEmpty)
        let other = Data("Another save".utf8)
        await #expect(throws: ReviewCopyFile.Failure.exists) {
            try await ReviewCopyFile.save("mine", to: destination) {
                do { try other.write(to: destination, options: .withoutOverwriting) }
                catch { Issue.record("The destination should still be available") }
                return true
            }
        }
        #expect(try folder.names() == ["copy.txt"])
        #expect(try Data(contentsOf: destination) == other)
    }

    @Test func acceptsSystemAliasesAndRejectsAmbiguousDestinations() throws {
        for prefix in ["/tmp", "/tmp/\u{301}study", "/var", "/var/study"] {
            let file = URL(fileURLWithPath: prefix + "/\u{301}A.txt", isDirectory: false)
            let parts = try ReviewCopyFile.destination(file)
            #expect(parts.folder == "/private" + prefix && parts.name == "\u{301}A.txt")
        }
        for value in ["file://host.invalid/test", "https://example.invalid/copy.txt",
                      "file:///tmp/A%00.txt", "file:///tmp/A%2Fcopy.txt", "file:///tmp/%2E%2E/copy",
                      "file:///tmp/", "file:///tmp/copy.txt?extra", "file:///tmp/copy.txt#fragment"] {
            let url = try #require(URL(string: value))
            #expect(throws: ReviewCopyFile.Failure.location) { try ReviewCopyFile.destination(url) }
        }
    }
}
