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
