import Foundation
import NaturalLanguage

extension PreparedSelection {
    /// Language is metadata for history and workflow templates. Neither the
    /// local tools nor the Agent's messages need a language prediction.
    var detectedLanguage: String {
        guard !text.isEmpty else { return "und" }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(String(text.prefix(768)))
        return recognizer.dominantLanguage?.rawValue ?? "und"
    }
}

struct SelectionPreprocessor: Sendable {
    static let maximumAgentCharacters = 12_000
    static let lengthWarning = tr("选区超过 12,000 字符，请分段处理")

    func prepare(_ text: String) -> PreparedSelection {
        guard text.unicodeScalars.contains(where: { !CharacterSet.whitespacesAndNewlines.contains($0) }) else {
            return .init(text: "", segments: [], wasNormalized: false, shouldIgnore: true, ignoreReason: tr("选中文本为空"))
        }

        // Preserve code indentation, paragraph breaks, and literal URLs. Only a
        // standalone identifier is eligible for word splitting.
        let candidate = text.utf8.count <= 256 ? text.trimmingCharacters(in: .whitespacesAndNewlines) : text
        let normalization = normalizeIdentifierLikeText(candidate)
        let input = normalization.wasNormalized ? normalization.text : text
        let tooLong = Self.exceedsAgentLimit(input)
        let punctuationOnly = !tooLong && input.unicodeScalars.allSatisfy {
            CharacterSet.punctuationCharacters.contains($0) || CharacterSet.whitespacesAndNewlines.contains($0)
        }
        return .init(
            text: input,
            segments: normalization.segments,
            wasNormalized: normalization.wasNormalized,
            shouldIgnore: tooLong || punctuationOnly,
            ignoreReason: tooLong ? Self.lengthWarning : (punctuationOnly ? tr("选区仅包含标点") : nil)
        )
    }

    static func exceedsAgentLimit(_ text: String) -> Bool {
        let limit = maximumAgentCharacters
        // Both code-unit counts are upper bounds on user-perceived characters.
        // Most Chinese paragraphs fit in one UTF-16 unit per character. Keep
        // the UTF-16 scan bounded even for a paste spanning an entire document.
        let bytes = text.utf8.count
        guard bytes > limit else { return false }
        if bytes <= 3 * limit, text.utf16.count <= limit { return false }
        // Combining marks and emoji require counting actual grapheme clusters.
        return text.index(text.startIndex, offsetBy: limit + 1, limitedBy: text.endIndex) != nil
    }

    private func normalizeIdentifierLikeText(_ text: String) -> (text: String, segments: [String], wasNormalized: Bool) {
        guard text.looksLikeIdentifier else {
            return (text, [], false)
        }

        var normalized = text.replacingOccurrences(of: "_", with: " ")
        normalized = normalized.replacingOccurrences(of: "-", with: " ")
        normalized = normalized.replacingOccurrences(of: #"([a-z0-9])([A-Z])"#, with: "$1 $2", options: .regularExpression)
        normalized = normalized.replacingOccurrences(of: #"([A-Z]+)([A-Z][a-z])"#, with: "$1 $2", options: .regularExpression)
        let segments = normalized.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard segments.count > 1 else { return (text, [], false) }
        return (segments.joined(separator: " "), segments, true)
    }
}

private extension String {
    var looksLikeIdentifier: Bool {
        guard utf8.count <= 256, let first, first.isASCII && first.isLetter else { return false }
        return allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-") } &&
            contains { $0.isUppercase || $0 == "_" || $0 == "-" }
    }
}
