import Foundation
import KeyboardShortcuts
import Testing
@testable import OneclickAI

@Test @MainActor func resultShortcutsKeepDistinctDefaultsAndRoundTripCustomKeys() throws {
    let defaults = ResultKeyBinding.decode(nil)
    #expect(defaults["copy"] == KeyboardShortcuts.Shortcut(.c, modifiers: [.shift, .command]))
    #expect(defaults["replace"] == KeyboardShortcuts.Shortcut(.return, modifiers: [.option, .command]))
    #expect(defaults["append"] == KeyboardShortcuts.Shortcut(.return, modifiers: [.shift, .command]))
    var map = defaults
    let custom = KeyboardShortcuts.Shortcut(.k, modifiers: [.control, .shift])
    #expect(ResultKeyBinding.copy.conflict(with: custom, in: map, global: { _ in false }) == nil)
    #expect(ResultKeyBinding.copy.conflict(with: custom, in: map, global: { $0 == custom }) != nil)
    map["copy"] = custom
    #expect(ResultKeyBinding.append.conflict(with: custom, in: map, global: { _ in false }) != nil)
    let encoded = try JSONEncoder().encode(map)
    #expect(ResultKeyBinding.decode(encoded) == map)
    map["append"] = custom
    let duplicate = try JSONEncoder().encode(map)
    #expect(ResultKeyBinding.decode(duplicate) == defaults)
    map["append"] = KeyboardShortcuts.Shortcut(.c, modifiers: .command)
    let reserved = try JSONEncoder().encode(map)
    #expect(ResultKeyBinding.decode(reserved) == defaults)
    map["append"] = nil
    let partial = try JSONEncoder().encode(map)
    #expect(ResultKeyBinding.decode(partial) == defaults)
    #expect(ResultKeyBinding.decode(Data("broken".utf8)) == defaults)
}

@Test @MainActor func resultShortcutsReserveTextEditingNavigationAndUnmodifiedKeys() {
    let reserved: [KeyboardShortcuts.Shortcut] = [
        .init(.return), .init(.return, modifiers: .shift), .init(.slash), .init(.a, modifiers: .option),
        .init(.c, modifiers: .command), .init(.v, modifiers: .command), .init(.x, modifiers: .command),
        .init(.z, modifiers: [.command, .shift]), .init(.one, modifiers: .command), .init(.comma, modifiers: .command),
        .init(.escape, modifiers: .control), .init(.tab, modifiers: .command), .init(.space, modifiers: .command),
        .init(.upArrow, modifiers: .option), .init(.downArrow, modifiers: [.command, .option]),
        .init(carbonKeyCode: -1, carbonModifiers: 256),
    ]
    for shortcut in reserved { #expect(!ResultKeyBinding.isAllowed(shortcut)) }
}
