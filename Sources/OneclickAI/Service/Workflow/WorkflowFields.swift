import Foundation

enum ResponseProjector {
    private enum PathToken {
        case key(String)
        case index(Int)
    }

    static func value(at path: String, in root: Any) throws -> Any? {
        let trimmedPath = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPath.isEmpty else { return root }

        let tokens = parse(path: trimmedPath)
        guard !tokens.isEmpty else { throw invalidPath }

        var current: Any? = root
        for token in tokens {
            guard let currentValue = current else { return nil }
            switch token {
            case .key(let key):
                guard let dictionary = currentValue as? NSDictionary else { return nil }
                current = try field(key, in: dictionary)
            case .index(let index):
                guard let array = currentValue as? [Any], array.indices.contains(index) else { return nil }
                current = array[index]
            }
        }
        return current
    }

    private static var invalidPath: AIServiceError {
        .message(tr("字段路径无效，请使用 data[0].text 这样的格式。"))
    }

    // JSONSerialization preserves distinct Unicode spellings. Converting to
    // [String: Any] would merge them before we could look up the exact key.
    private static func field(_ key: String, in dictionary: NSDictionary) throws -> Any? {
        if let exact = dictionary.object(forKey: key) { return exact }

        // Preserve older paths that differ only in normalization. Never guess
        // between equivalent siblings, including for an optional error field.
        var match: String?
        for case let candidate as String in dictionary.keyEnumerator() where candidate == key {
            guard match == nil else { throw invalidPath }
            match = candidate
        }
        return match.flatMap { dictionary.object(forKey: $0) }
    }

    static func canReplay(_ path: String, depth: Int) -> Bool {
        parse(path: path).count == depth
    }

    static func stringify(_ value: Any, prettyPrinted: Bool) throws -> String {
        switch value {
        case let string as String:
            return string
        case let number as NSNumber:
            if CFGetTypeID(number) == CFBooleanGetTypeID() {
                return number.boolValue ? "true" : "false"
            }
            return number.stringValue
        case _ as NSNull:
            return ""
        case is NSDictionary, is NSArray:
            let options: JSONSerialization.WritingOptions = prettyPrinted ? [.prettyPrinted, .sortedKeys] : [.sortedKeys]
            let data = try JSONSerialization.data(withJSONObject: value, options: options)
            return String(data: data, encoding: .utf8) ?? ""
        default:
            return String(describing: value)
        }
    }

    /// A syntactically valid optional error field can be absent. A malformed
    /// expression must stop execution instead of silently disabling the check.
    private static func parse(path: String) -> [PathToken] {
        var tokens = [PathToken]()
        for (position, raw) in path.split(separator: ".", omittingEmptySubsequences: false).enumerated() {
            let component = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !component.isEmpty else { return [] }
            let rawKey = component.prefix(while: { $0 != "[" })
            let key = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.contains("]"), !key.isEmpty || position == 0 else { return [] }
            if !key.isEmpty { tokens.append(.key(key)) }
            var tail = component[rawKey.endIndex...]
            while !tail.isEmpty {
                guard tail.first == "[", let end = tail.firstIndex(of: "]") else { return [] }
                let value = tail[..<end].dropFirst().trimmingCharacters(in: .whitespacesAndNewlines)
                guard value.utf8.allSatisfy({ (48...57).contains($0) }), let index = Int(value) else { return [] }
                tokens.append(.index(index))
                tail = tail[tail.index(after: end)...].drop(while: \.isWhitespace)
            }
        }
        return tokens
    }
}
