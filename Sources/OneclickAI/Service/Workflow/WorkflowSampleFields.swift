import Foundation

/// Discover paths, never values. The picker is optional, so its memory, depth
/// and menu size stay small even when a live response is reused as a sample.
enum WorkflowSampleFields {
    static let inputLimit = 256 * 1_024
    static let pathLimit = 48
    private static let reserved = CharacterSet.controlCharacters.union(CharacterSet(charactersIn: ".[]"))

    static func paths(in sample: String) async -> [String] {
        guard !Task.isCancelled, !sample.isEmpty, sample.utf8.count <= inputLimit,
              let root = try? JSONSerialization.jsonObject(with: Data(sample.utf8)) else { return [] }
        var paths = [String]()

        func visit(_ object: Any, path: String, depth: Int) {
            guard paths.count < pathLimit, depth <= 12, path.utf8.count <= 192, !Task.isCancelled else { return }
            if !path.isEmpty {
                // An adjacent combining mark can absorb a separator into a
                // single Character. Only offer paths the projector can split.
                guard ResponseProjector.canReplay(path, depth: depth) else { return }
                paths.append(path)
            }

            if let dictionary = object as? NSDictionary {
                let keys = dictionary.allKeys.compactMap { $0 as? String }.sorted()
                for (index, key) in keys.enumerated() {
                    guard !Task.isCancelled, paths.count < pathLimit else { return }
                    // SwiftUI picker tags use String equality. Omit both
                    // spellings if two distinct JSON keys would share a tag.
                    guard !key.isEmpty, key.utf8.count <= 128,
                          index == 0 || keys[index - 1] != key,
                          index + 1 == keys.count || keys[index + 1] != key,
                          key.rangeOfCharacter(from: reserved) == nil,
                          key == key.trimmingCharacters(in: .whitespacesAndNewlines),
                          let value = dictionary.object(forKey: key) else { continue }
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
