import AppKit
import ApplicationServices
import Testing
@testable import OneclickAI

// Supply all AX decisions locally. These tests never inspect or change the user's grants.
struct AccessibilityPermissionTests {
    private let scoped = AccessibilityTrust.scoped(option: "target", all: "every-editor")
    private let editor = "org.example.Editor"
    private let promptKey = "AXTrustedCheckOptionPrompt"

    @Test func runtimeSupportsInstalledSystem() {
        if #available(macOS 27.3, *) {
            #expect(AccessibilityHelper.supportsTargetedAccess)
        } else {
            #expect(!AccessibilityHelper.supportsTargetedAccess)
        }
    }

    @Test func selectedEditorsAreCheckedIndividuallyAndRecheckedAfterRevocation() {
        var granted: Set<String> = [editor]
        func check(_ target: AccessibilityTrust.Target) -> Bool {
            scoped.check(target) { options in
                #expect(options[promptKey] == nil)
                guard let id = options["target"] as? String else { return !granted.isEmpty }
                return granted.contains(id)
            }
        }
        #expect(check(.any))
        #expect(!check(.all))
        #expect(check(.application(editor)))
        #expect(!check(.application("org.example.Other")))
        granted = ["org.example.Other"]
        #expect(check(.any))
        #expect(!check(.application(editor)))
        #expect(check(.application("org.example.Other")))
    }

    @Test func explicitRequestOnlyAsksForTheSelectedEditor() {
        var requested = [String]()
        let immediate = scoped.check(.application(editor), prompt: true) { options in
            #expect(options[promptKey] as? Bool == true)
            if let target = options["target"] as? String { requested.append(target) }
            return false
        }
        #expect(!immediate)
        #expect(requested == [editor])
        let all = scoped.check(.all) { options in
            #expect(options["target"] as? String == "every-editor")
            #expect(options[promptKey] == nil)
            return true
        }
        #expect(all)
    }

    @Test func invalidTargetsNeverPromptOrFallBackToUntargetedTrust() {
        var invalid = ["", "unknown.bundle.identifier", "every-editor"]
        if let ownID = Bundle.main.bundleIdentifier { invalid.append(ownID) }
        var checks = 0
        func evaluate(_ options: [String: Any]) -> Bool { checks += 1; return true }
        for bundleID in invalid {
            #expect(!scoped.check(.application(bundleID), prompt: true, evaluate: evaluate))
        }
        #expect(!scoped.check(.all, prompt: true, evaluate: evaluate))
        #expect(!AccessibilityTrust.unavailable.check(.application(editor), evaluate: evaluate))
        #expect(!AccessibilityTrust.unavailable.check(.all, evaluate: evaluate))
        #expect(checks == 0)
    }

    @Test func legacyAndFirstLaunchRequestsUseOnlyTheStandardPrompt() {
        for (trust, target) in [(AccessibilityTrust.legacy, AccessibilityTrust.Target.application(editor)), (scoped, .any)] {
            let immediate = trust.check(target, prompt: true) { options in
                #expect(options.count == 1 && options[promptKey] as? Bool == true)
                return false
            }
            #expect(!immediate)
        }
        for id in [editor, "unknown.bundle.identifier"] {
            let allowed = AccessibilityTrust.legacy.check(.application(id)) { $0.isEmpty }
            #expect(allowed)
        }
    }

    @Test func disabledAccessStopsFallbackWhileUnsupportedAttributesCanUseIt() throws {
        #expect(try AccessibilityReadError.succeeded(.success))
        #expect(try !AccessibilityReadError.succeeded(.attributeUnsupported))
        #expect(throws: AccessibilityReadError.denied) { try AccessibilityReadError.succeeded(.apiDisabled) }
    }

    @MainActor
    @Test func deniedCopyAndPasteLeaveClipboardUntouched() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        try #require(board.setString("Original", forType: .string))
        let app = FrontmostApplicationInfo(displayName: "Example", bundleIdentifier: editor, processIdentifier: -1)
        var checked = [String]()
        let manager = PasteboardManager(pasteboard: board) { id in checked.append(id); return false }
        let snapshot = try #require(manager.capture())
        let read = await manager.copySelection(in: app, expectedLength: nil)
        #expect(read == nil)
        let write = await manager.paste("Replacement", replacing: snapshot, in: app) {
            Issue.record("A denied command should stop before staging the paste")
            return false
        }
        #expect(write == .notPosted)
        #expect(checked == [editor, editor])
        #expect(board.changeCount == snapshot.changeCount)
        #expect(board.string(forType: .string) == "Original")
    }
}
