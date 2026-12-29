import AppKit
import KeyboardShortcuts
import Testing
@testable import OneclickAI

@Test func focusShortcutReservesTheCombinationOnlyWhileVisible() {
    let key = KeyboardShortcuts.Shortcut(.j, modifiers: [.control, .shift])
    let focus = ResultFocusBinding(key)
    #expect(focus.availableShortcut == key)
    #expect(!focus.needsRegistration(panelVisible: false))
    #expect(focus.needsRegistration(panelVisible: true))
    let cleared = ResultFocusBinding()
    #expect(!cleared.needsRegistration(panelVisible: true))
    #expect(cleared.conflict == nil)
}

@Test func focusShortcutNeverDisablesOrDispatchesAnExistingRule() {
    let key = KeyboardShortcuts.Shortcut(.j, modifiers: [.control, .shift])
    let conflict = ResultFocusBinding(key, assigned: [key], matchesAction: true)
    #expect(conflict.conflict == .assignedRule)
    #expect(conflict.availableShortcut == nil)
    #expect(conflict.needsRegistration(panelVisible: false))
    #expect(conflict.needsRegistration(panelVisible: true))
    let different = KeyboardShortcuts.Shortcut(.j, modifiers: [.control, .option])
    #expect(ResultFocusBinding(different, assigned: [key]).availableShortcut == different)
}

@Test func focusShortcutCannotShadowSelectionCopyOrPanelCommands() {
    let copyAll = KeyboardShortcuts.Shortcut(.c, modifiers: [.command, .shift])
    let custom = ResultFocusBinding(copyAll, matchesAction: true)
    #expect(custom.conflict == .panelAction)
    #expect(!custom.needsRegistration(panelVisible: true))
    for key in ResultFocusBinding.fixedPanelKeys {
        let conflict = ResultFocusBinding(key)
        #expect(conflict.conflict == .panelAction)
        #expect(conflict.availableShortcut == nil)
        #expect(!conflict.needsRegistration(panelVisible: true))
    }
}
