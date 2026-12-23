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
        guard !tokens.isEmpty else { throw AIServiceError.message(tr("字段路径无效，请使用 data[0].text 这样的格式。")) }

        var current: Any? = root
        for token in tokens {
            guard let currentValue = current else { return nil }
            switch token {
            case .key(let key):
                guard let dictionary = currentValue as? [String: Any] else { return nil }
                current = dictionary[key]
            case .index(let index):
                guard let array = currentValue as? [Any], array.indices.contains(index) else { return nil }
                current = array[index]
            }
        }
        return current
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
        case let dictionary as [String: Any]:
            let options: JSONSerialization.WritingOptions = prettyPrinted ? [.prettyPrinted, .sortedKeys] : [.sortedKeys]
            let data = try JSONSerialization.data(withJSONObject: dictionary, options: options)
            return String(data: data, encoding: .utf8) ?? ""
        case let array as [Any]:
            let options: JSONSerialization.WritingOptions = prettyPrinted ? [.prettyPrinted, .sortedKeys] : [.sortedKeys]
            let data = try JSONSerialization.data(withJSONObject: array, options: options)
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
