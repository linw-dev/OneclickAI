import Foundation
import OneclickReview

/// Read one user-selected file into memory. No bookmark, write handle or URL
/// is kept in the model. Report only actionable errors, without private paths.
enum DraftFile {
    enum Failure: Error, Equatable {
        case unreadable, oversized, empty, invalidText, changed, composing

        var message: String {
            switch self {
            case .unreadable: tr("无法读取所选文件。请检查访问权限，或粘贴文件内容。")
            case .oversized: tr("文件超过 128 KiB。请分段粘贴需要对比的内容。")
            case .empty: tr("文件是空的。请选择包含文本的文件。")
            case .invalidText: tr("请选择 UTF-8 纯文本文件。")
            case .changed: tr("草稿已更改，未覆盖现有内容。请重新打开文件。")
            case .composing: tr("请先完成输入法选字，再重试")
            }
        }
    }

    static func read(_ url: URL) async throws -> String {
        try Task.checkCancellation()
        guard url.isFileURL else { throw Failure.unreadable }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let limit = DraftReview.byteLimit
        do {
            let info = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard info.isRegularFile == true else { throw Failure.unreadable }
            if let size = info.fileSize, size > limit { throw Failure.oversized }
            let file = try FileHandle(forReadingFrom: url)
            defer { try? file.close() }
            // Check the actual bytes too. The file can grow after the size check.
            var data = Data()
            while let chunk = try file.read(upToCount: limit + 1 - data.count), !chunk.isEmpty {
                try Task.checkCancellation()
                data.append(chunk)
                guard data.count <= limit else { throw Failure.oversized }
            }
            guard !data.isEmpty else { throw Failure.empty }
            // Preserve the UTF-8 BOM, line endings and combining sequences.
            let text = String(decoding: data, as: UTF8.self)
            guard !data.contains(0), text.utf8.elementsEqual(data) else { throw Failure.invalidText }
            return text
        } catch let failure as Failure {
            throw failure
        } catch {
            try Task.checkCancellation()
            throw Failure.unreadable
        }
    }
}
