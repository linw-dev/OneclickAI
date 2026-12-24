import Foundation

enum SelectionSafety {
    static func valid(_ range: CFRange, length: Int = Int.max) -> Bool {
        range.location >= 0 && range.location != NSNotFound && range.length >= 0
            && range.location <= length && range.length <= length - range.location
    }

    static func substring(_ text: String?, range: CFRange?) -> String? {
        guard let text, let range, range.length > 0 else { return nil }
        let value = text as NSString
        // AX reports UTF-16 offsets. Avoid synthesizing a replacement
        // character when an editor reports half of a surrogate pair.
        guard valid(range, length: value.length),
              !CFStringIsSurrogateLowCharacter(value.character(at: range.location)),
              !CFStringIsSurrogateHighCharacter(value.character(at: range.location + range.length - 1))
        else { return nil }
        return value.substring(with: NSRange(location: range.location, length: range.length))
    }

    static func matches(original: String, range: CFRange?, current: String?, currentRange: CFRange?) -> Bool {
        guard let current, !original.isEmpty, current.utf8.elementsEqual(original.utf8) else { return false }
        return sameRange(range, currentRange)
    }

    static func sameRange(_ range: CFRange?, _ currentRange: CFRange?) -> Bool {
        switch (range, currentRange) {
        case (nil, nil): return true
        case let (initial?, live?):
            return valid(initial) && initial.length > 0 && initial.location == live.location && initial.length == live.length
        default: return false
        }
    }
}
