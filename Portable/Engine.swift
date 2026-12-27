// One dedicated Worker, one private WebAssembly instance, one comparison.
// The browser sends two bounded UTF-8 slices and receives only numeric spans.
// No user text, names or URLs are passed to the host through system calls.

// The native product uses Foundation.NSRange. Keep its UTF-16 representation
// without linking Foundation and ICU into this single-file browser target.
public struct NSRange: Sendable {
    let location: Int
    let length: Int
}

private let byteCount = 2 * DraftReview.byteLimit
// The host cannot share this linear memory with another worker. Its entire
// lifetime ends when the worker returns the result or the user cancels.
private nonisolated(unsafe) let exchange = UnsafeMutableRawBufferPointer.allocate(
    byteCount: byteCount, alignment: MemoryLayout<UInt32>.alignment
)

@c(drafts)
public func drafts() -> UnsafeMutableRawPointer {
    exchange.initializeMemory(as: UInt8.self, repeating: 0)
    return exchange.baseAddress!
}

@c(compare)
public func compare(_ before: Int32, _ after: Int32) -> Int32 {
    let a = Int(before), b = Int(after)
    let limit = 0...DraftReview.byteLimit
    guard limit.contains(a), limit.contains(b),
          let original = String(validating: exchange[..<a], as: UTF8.self),
          let revision = String(validating: exchange[a..<(a + b)], as: UTF8.self),
          let review = try? DraftReview.compareContents(original, revision) else { return -1 }

    // Wire format shared with engine.js. Two header words, six words per
    // edit and two per moved task. All fields are little-endian UInt32.
    let old = review.preview(rejecting: Set(review.edits.indices))
    let new = review.preview()
    var words: [UInt32] = [review.grouped ? 1 : 0, UInt32(review.edits.count)]
    words.reserveCapacity(2 + 8 * review.edits.count)
    for edit in review.edits {
        let x = old.ranges[edit.id], y = new.ranges[edit.id]
        words.append(contentsOf: [
            UInt32(edit.line), UInt32(x.location), UInt32(x.length),
            UInt32(y.location), UInt32(y.length), UInt32(edit.details.rawValue)
        ])
    }
    for task in review.taskMoves {
        words.append(UInt32(task.originalID))
        words.append(UInt32(task.proposedID))
    }
    return words.withUnsafeBytes { bytes in
        guard bytes.count <= exchange.count else { return -1 }
        exchange.copyMemory(from: bytes)
        return Int32(words.count)
    }
}
