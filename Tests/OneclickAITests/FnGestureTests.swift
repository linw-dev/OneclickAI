import CoreGraphics
import Testing
@testable import OneclickAI

@Test func fnOnlyConsumesMatchedStandalonePressInAnEligibleApp() {
    var gesture = FnKeyGesture()
    var eligible = false
    var events: [String] = []
    gesture.onPress = { if eligible { events.append("press") }; return eligible }
    gesture.onRelease = { events.append("release") }
    gesture.onCancel = { events.append("cancel") }

    func consume(_ type: CGEventType, _ key: Int64, _ flags: CGEventFlags = []) -> Bool {
        gesture.shouldConsume(type: type, keyCode: key, flags: flags)
    }
    #expect(!consume(.flagsChanged, 63, .maskSecondaryFn))
    #expect(!consume(.flagsChanged, 63))
    eligible = true
    #expect(!consume(.flagsChanged, 63, [.maskCommand, .maskSecondaryFn]))
    #expect(!consume(.flagsChanged, 63, .maskCommand))
    #expect(!consume(.keyDown, 122, .maskSecondaryFn))
    #expect(events.isEmpty)
    #expect(consume(.flagsChanged, 63, .maskSecondaryFn))
    #expect(consume(.keyDown, 63, .maskSecondaryFn))
    #expect(consume(.flagsChanged, 63))
    #expect(events == ["press", "release"])

    events = []
    #expect(consume(.flagsChanged, 63, .maskSecondaryFn))
    #expect(!consume(.keyDown, 0, .maskSecondaryFn))
    #expect(!consume(.keyDown, 8, .maskSecondaryFn))
    #expect(consume(.flagsChanged, 63))
    #expect(events == ["press", "cancel"])
    #expect(consume(.keyDown, 63))
    gesture.reset()
    #expect(!consume(.keyUp, 63))
    #expect(events == ["press", "cancel", "press", "cancel"])
}
