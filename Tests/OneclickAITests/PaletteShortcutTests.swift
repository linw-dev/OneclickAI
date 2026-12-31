import AppKit
import KeyboardShortcuts
import Testing
@testable import OneclickAI

@Test func paletteShortcutDefersToExistingRulesAndResultBindings() {
    let key = ActionPaletteShortcutBinding.suggested
    #expect(key == KeyboardShortcuts.Shortcut(.space, modifiers: [.control, .shift]))
    #expect(ActionPaletteShortcutBinding(key).availableShortcut == key)
    let rule = ActionPaletteShortcutBinding(key, assigned: [key], focus: key, matchesResult: true)
    #expect(rule.conflict == .rule)
    #expect(rule.sharesRegistration)
    #expect(rule.availableShortcut == nil)
    let focus = ActionPaletteShortcutBinding(key, focus: key)
    #expect(focus.conflict == .focus)
    #expect(focus.sharesRegistration)
    #expect(focus.availableShortcut == nil)
    let result = ActionPaletteShortcutBinding(key, matchesResult: true)
    #expect(result.conflict == .result)
    #expect(!result.sharesRegistration)
    #expect(result.availableShortcut == nil)
    for reserved in ResultFocusBinding.fixedPanelKeys {
        #expect(ActionPaletteShortcutBinding(reserved).conflict == .result)
    }
    let system = ActionPaletteShortcutBinding(key, systemReserved: true)
    #expect(system.conflict == .system)
    #expect(!system.sharesRegistration)
    #expect(system.availableShortcut == nil)
}

@Test func paletteShortcutSupportsClearingAndProtectsTextAndMenuKeys() {
    let cleared = ActionPaletteShortcutBinding()
    #expect(cleared.availableShortcut == nil)
    #expect(cleared.conflict == nil)
    let custom = KeyboardShortcuts.Shortcut(.p, modifiers: [.control, .shift])
    let other = ActionPaletteShortcutBinding.suggested
    #expect(ActionPaletteShortcutBinding(custom, assigned: [other]).availableShortcut == custom)
    for key in [KeyboardShortcuts.Key.a, .v, .x, .f, .t, .i, .return, .one, .nine] {
        #expect(ActionPaletteShortcutBinding(.init(key, modifiers: .command)).availableShortcut == nil)
    }
    #expect(ActionPaletteShortcutBinding(.init(.a)).availableShortcut == nil)
}

@Test func paletteShortcutNeverDispatchesTheReleaseOfARecordedOrReboundKey() {
    var press = ActionPaletteKeyPress()
    func check(_ binding: ActionPaletteShortcutBinding, _ expected: Bool) {
        let finished = press.finish(binding)
        #expect(finished == expected)
    }
    let original = ActionPaletteShortcutBinding(.init(.space, modifiers: [.control, .option]))
    let alternate = ActionPaletteShortcutBinding(.init(.p, modifiers: [.shift, .control]))
    check(original, false)
    press.begin(original)
    press.cancel()
    check(original, false)
    press.begin(original)
    check(alternate, false)
    press.begin(original)
    check(ActionPaletteShortcutBinding(), false)
    press.begin(alternate)
    press.begin(alternate)
    check(alternate, true)
    check(alternate, false)
}
