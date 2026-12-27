import Darwin
import Foundation

/// Only publish a complete new file, relative to the directory the user picked.
/// No import URL, temporary path or private error detail reaches the review.
enum ReviewCopyFile {
    enum Failure: Error, Equatable {
        case exists, location, changed, write

        var message: String {
            switch self {
            case .exists: tr("同名文件已存在。请重新保存并使用其他名称。")
            case .location: tr("请选择可设置私有权限的本机文件夹，避开符号链接。")
            case .changed: tr("文本已更改。请核对当前内容后重新保存。")
            case .write: tr("请检查文件夹权限和可用空间，然后重新保存。")
            }
        }
    }

    static func destination(_ url: URL) throws -> (folder: String, name: String) {
        let path = url.path(percentEncoded: false).utf8
        guard url.isFileURL, url.baseURL == nil, ["", "localhost"].contains(url.host() ?? ""),
              url.user() == nil, url.password() == nil, url.port == nil,
              url.query() == nil, url.fragment() == nil,
              !url.path(percentEncoded: true).lowercased().contains("%2f"),
              path.first == 47, !path.contains(0), let slash = path.lastIndex(of: 47),
              path.split(separator: 47, omittingEmptySubsequences: false).dropFirst().allSatisfy({
                  !$0.isEmpty && !$0.elementsEqual(".".utf8) && !$0.elementsEqual("..".utf8)
              }) else { throw Failure.location }
        // Spell out the two system aliases without resolving user symlinks.
        var folder = String(decoding: path[..<slash], as: UTF8.self)
        if folder == "/tmp" || folder == "/var" || folder.utf8.starts(with: "/tmp/".utf8)
            || folder.utf8.starts(with: "/var/".utf8) {
            folder = "/private" + folder
        }
        let name = String(decoding: path[path.index(after: slash)...], as: UTF8.self)
        return (folder.isEmpty ? "/" : folder, name)
    }

    // Keep directory checks, writing and sync off the UI actor. Recheck
    // the live editor on that actor immediately before publishing the file.
    #if compiler(>=6.2)
    @concurrent
    #endif
    static func save(_ text: String, to url: URL,
                     whileCurrent: @MainActor @Sendable () -> Bool = { true }) async throws {
        try Task.checkCancellation()
        guard !text.isEmpty else { throw Failure.changed }
        let (folder, name) = try destination(url)
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let directory = open(folder, O_RDONLY | O_DIRECTORY | O_NOFOLLOW_ANY | O_CLOEXEC)
        guard directory >= 0 else { throw Failure.location }
        defer { close(directory) }
        var volume = statfs()
        guard fstatfs(directory, &volume) == 0, volume.f_flags & UInt32(MNT_LOCAL) != 0,
              volume.f_flags & UInt32(MNT_IGNORE_OWNERSHIP) == 0 else { throw Failure.location }
        // Reject even a dangling link. The exclusive rename below is the
        // authoritative check if something else takes the name during a save.
        var info = stat()
        guard fstatat(directory, name, &info, AT_SYMLINK_NOFOLLOW) != 0 else { throw Failure.exists }
        guard errno == ENOENT else { throw Failure.write }
        try Task.checkCancellation()

        let staging = ".oneclickai-\(UUID().uuidString).tmp"
        let flags = O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC
        let file = openat(directory, staging, flags, mode_t(0o600))
        guard file >= 0 else { throw Failure.write }
        var created = stat()
        func ownsStagingFile() -> Bool {
            var entry = stat()
            return fstatat(directory, staging, &entry, AT_SYMLINK_NOFOLLOW) == 0 &&
                entry.st_dev == created.st_dev && entry.st_ino == created.st_ino
        }
        var closed = false, published = false
        defer {
            if !closed { close(file) }
            if !published, ownsStagingFile() { unlinkat(directory, staging, 0) }
        }
        // Mode bits alone do not remove permissions inherited from a folder.
        guard fstat(file, &created) == 0, let acl = acl_init(0) else { throw Failure.location }
        defer { acl_free(UnsafeMutableRawPointer(acl)) }
        guard acl_set_fd(file, acl) == 0,
              created.st_mode & 0o777 == 0o600, created.st_uid == geteuid() else { throw Failure.location }
        var content = text
        try content.withUTF8 { bytes in
            guard let start = bytes.baseAddress else { throw Failure.write }
            var offset = 0
            while offset < bytes.count {
                try Task.checkCancellation()
                let sent = write(file, start.advanced(by: offset), min(bytes.count - offset, 128 * 1_024))
                if sent < 0, errno == EINTR { continue }
                guard sent > 0 else { throw Failure.write }
                offset += sent
            }
        }
        guard fsync(file) == 0 else { throw Failure.write }
        closed = true
        guard close(file) == 0 else { throw Failure.write }
        try Task.checkCancellation()
        guard await whileCurrent() else { throw Failure.changed }
        guard ownsStagingFile() else { throw Failure.write }
        try Task.checkCancellation()
        guard renameatx_np(directory, staging, directory, name, UInt32(RENAME_EXCL)) == 0 else {
            throw errno == EEXIST ? Failure.exists : Failure.write
        }
        published = true
    }
}
