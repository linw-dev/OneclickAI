/// Different Unicode spellings can address distinct URL paths, model IDs
/// or JSON fields. Keep the exact bytes when comparing edits, saving settings
/// and rechecking a destination after capturing text.
@propertyWrapper
struct RequestString: Hashable, Sendable {
    var wrappedValue: String

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.wrappedValue.utf8.elementsEqual(rhs.wrappedValue.utf8)
    }
}

// Synthesized Codable on parameter definitions and overrides must keep
// the existing single string, including when an older app reads it.
extension RequestString: Codable {
    init(from decoder: Decoder) throws {
        wrappedValue = try decoder.singleValueContainer().decode(String.self)
    }

    func encode(to encoder: Encoder) throws {
        var field = encoder.singleValueContainer()
        try field.encode(wrappedValue)
    }
}
