import Foundation

/// Decode a top-level transformed_text value as deltas arrive. This is a
/// presentation aid only. The complete document is still parsed independently
/// before copying, write-back or history is allowed.
struct StructuredPreview {
    private enum State {
        case prefix, object, key, escapedKey, colon, value
        case other, otherString, otherEscape
        case text, escape, digits, lowSlash, lowU
        case complete, disabled
    }

    private var state = State.prefix
    private var token = ""
    private var depth = 0
    private var high: UInt32?
    private var code: UInt32 = 0
    private var remaining = 0
    private var value = ""
    private var previews = StreamPreviewBuffer()
    private var changed = false
    private var hasReplyContent = false
    private var visibleChange = false
    private var deferredBytes: Int?

    mutating func append(_ delta: String) {
        previews.prepareAppend(to: &value)
        for character in delta.unicodeScalars {
            switch state {
            case .complete, .disabled:
                return
            case .prefix:
                if character == "{" {
                    let fence = token.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    state = fence.isEmpty || fence == "```" || fence == "```json" ? .object : .disabled
                } else if character.properties.isWhitespace,
                          token.isEmpty || token.unicodeScalars.last?.properties.isWhitespace == true {
                    // Padding can span many deltas. Keep one internal separator
                    // so whitespace cannot turn a malformed fence into a valid one.
                    continue
                } else if token.utf8.count < 64 {
                    token.unicodeScalars.append(character)
                } else {
                    state = .disabled
                }
            case .object:
                if character.properties.isWhitespace { continue }
                guard character == "\"" else { state = .disabled; return }
                token = ""
                state = .key
            case .key:
                if character == "\"" {
                    if token.contains("\\") {
                        token = (try? JSONDecoder().decode(String.self, from: Data("\"\(token)\"".utf8))) ?? ""
                    }
                    state = .colon
                } else {
                    guard token.utf8.count < 512 else { state = .disabled; return }
                    token.unicodeScalars.append(character)
                    if character == "\\" { state = .escapedKey }
                }
            case .escapedKey:
                token.unicodeScalars.append(character)
                state = .key
            case .colon:
                if character.properties.isWhitespace { continue }
                guard character == ":" else { state = .disabled; return }
                state = token == "transformed_text" ? .value : .other
            case .value:
                if character.properties.isWhitespace { continue }
                state = character == "\"" ? .text : .disabled
            case .other:
                // Unrelated fields can contain nested objects or quoted copies
                // of the envelope. Ignore everything until a top-level comma.
                switch character {
                case "\"": state = .otherString
                case "{", "[": depth += 1
                case "}", "]":
                    guard depth > 0 else { state = .disabled; return }
                    depth -= 1
                case "," where depth == 0: state = .object
                default: break
                }
            case .otherString:
                if character == "\\" { state = .otherEscape }
                if character == "\"" { state = .other }
            case .otherEscape:
                state = .otherString
            case .text:
                switch character {
                case "\"": state = .complete
                case "\\": state = .escape
                default:
                    guard character.value >= 0x20 else { state = .disabled; return }
                    emit(character)
                }
            case .escape:
                switch character {
                case "\"", "/", "\\": emit(character)
                case "b": emit("\u{08}")
                case "f": emit("\u{0c}")
                case "n": emit("\n")
                case "r": emit("\r")
                case "t": emit("\t")
                case "u": beginCode()
                default: state = .disabled
                }
            case .digits:
                let digit: UInt32
                switch character.value {
                case 48...57: digit = character.value - 48
                case 65...70: digit = character.value - 55
                case 97...102: digit = character.value - 87
                default: state = .disabled; return
                }
                code = (code << 4) | digit
                remaining -= 1
                if remaining == 0 { endCode() }
            case .lowSlash:
                state = character == "\\" ? .lowU : .disabled
            case .lowU:
                guard character == "u" else { state = .disabled; return }
                beginCode()
            }
        }
    }

    mutating func snapshot() -> String? {
        guard changed else { return nil }
        switch state {
        case .text, .complete:
            deferredBytes = nil
        case .escape, .digits, .lowSlash, .lowU:
            // Keep a single split escape from using the next frame. If every
            // fragment ends mid-escape, publish the complete scalars between
            // those boundaries. No part of a pending escape is in value.
            let previous = deferredBytes
            deferredBytes = value.utf8.count
            guard let previous, value.utf8.count > previous else { return nil }
        default:
            return nil
        }
        // Keep the partial-escape bookkeeping above, even for a marker-only
        // update. Only newly visible text should consume a preview slot.
        changed = false
        guard visibleChange else { return nil }
        visibleChange = false
        previews.didPublish(value)
        return value
    }

    private mutating func emit(_ scalar: Unicode.Scalar) {
        value.unicodeScalars.append(scalar)
        changed = true
        // Only the decoded field can establish a nonblank reply. Once it
        // does, preserve subsequent spaces and line breaks in live updates.
        if !hasReplyContent, scalar != " " { hasReplyContent = CompletionDecoder.isReplyContent(scalar) }
        if hasReplyContent, scalar != "\u{feff}" { visibleChange = true }
        state = .text
    }

    private mutating func beginCode() {
        code = 0
        remaining = 4
        state = .digits
    }

    private mutating func endCode() {
        if let high {
            guard (0xdc00...0xdfff).contains(code) else { state = .disabled; return }
            self.high = nil
            code = 0x10000 + ((high - 0xd800) << 10) + (code - 0xdc00)
        } else if (0xd800...0xdbff).contains(code) {
            high = code
            state = .lowSlash
            return
        }
        guard let scalar = Unicode.Scalar(code) else { state = .disabled; return }
        emit(scalar)
    }
}
