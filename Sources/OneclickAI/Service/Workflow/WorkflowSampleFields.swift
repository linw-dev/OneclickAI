import Foundation

/// Discover paths, never values. The picker is optional, so its memory, depth
/// and menu size stay small even when a live response is reused as a sample.
enum WorkflowSampleFields {
    static let inputLimit = 256 * 1_024
    static let pathLimit = 48

    static func paths(in sample: String) async -> [String] {
        guard !Task.isCancelled, !sample.isEmpty, sample.utf8.count <= inputLimit,
              let root = try? JSONSerialization.jsonObject(with: Data(sample.utf8)) else { return [] }
        var paths = [String]()

        func visit(_ object: Any, path: String, depth: Int) {
            guard paths.count < pathLimit, depth <= 12, path.utf8.count <= 192, !Task.isCancelled else { return }
            if !path.isEmpty { paths.append(path) }

            if let dictionary = object as? [String: Any] {
                for key in dictionary.keys.sorted() {
                    guard !Task.isCancelled, paths.count < pathLimit else { return }
                    // Do not suggest lossy or ambiguous keys. Paths use "." and
                    // "[n]" as operators and trim whitespace at each boundary.
                    guard !key.isEmpty, key.utf8.count <= 128,
                          !key.contains(where: { ".[]".contains($0) }),
                          key == key.trimmingCharacters(in: .whitespacesAndNewlines),
                          key.rangeOfCharacter(from: .controlCharacters) == nil,
                          let value = dictionary[key] else { continue }
                    visit(value, path: path.isEmpty ? key : path + "." + key, depth: depth + 1)
                }
            } else if let array = object as? [Any] {
                for (index, value) in array.prefix(3).enumerated() {
                    visit(value, path: path + "[\(index)]", depth: depth + 1)
                }
            }
        }
        visit(root, path: "", depth: 0)
        return Task.isCancelled ? [] : paths
    }
}
