import Testing
@testable import OneclickAI

private func ruleSummary(_ name: String) -> ApplicationRuleSummary {
    ApplicationRuleSummary(application: .init(displayName: name, bundleIdentifier: "org.example.\(name)"))
}

@Test func applicationRulesDistinguishExplicitDefaultsFromInheritance() {
    let inherited = ruleSummary("Inherited")
    var selection = ruleSummary("Selection")
    selection.selection = .disabled
    var completion = ruleSummary("Completion")
    completion.completion = .showFloatingPanel
    var preferred = ruleSummary("Preferred")
    preferred.preferred = "Translate"
    var disabled = ruleSummary("Disabled")
    disabled.shortcuts = [.init(name: "Polish", key: nil)]
    var pending = ruleSummary("Pending")
    pending.shortcuts = [.init(name: "Review", key: tr("待录制"), workflow: true)]

    let rows = [inherited, preferred, disabled, selection, completion, pending]
    let groups = ApplicationRuleGroups(rows, search: " \n ", showInherited: nil)
    #expect(!groups.filtering && !groups.expanded)
    #expect(groups.inherited.map(\.id) == [inherited.id])
    #expect(groups.custom.map(\.id) == [preferred.id, disabled.id, selection.id, completion.id, pending.id])
    #expect(groups.visible.map(\.id) == groups.custom.map(\.id))
}

@Test func applicationRulesSearchIncludesEveryShortcutAndExpandsInheritedMatches() {
    var editor = ruleSummary("Editor")
    editor.preferred = "Summarize"
    editor.shortcuts = [.init(name: "Polish", key: "⌃⌥P"), .init(name: "Review", key: "Fn", workflow: true),
                        .init(name: "Translate", key: nil)]
    let inherited = ruleSummary("Browser")
    func filtered(_ query: String) -> ApplicationRuleGroups {
        ApplicationRuleGroups([editor, inherited], search: query, showInherited: false)
    }
    for term in ["editor", "ORG.EXAMPLE.EDITOR", "SUMMARIZE", "Polish", "  Review  ", "fn", "⌃⌥P", "Translate"] {
        #expect(filtered(term).visible.map(\.id) == [editor.id])
    }
    #expect(filtered("Browser").visible.map(\.id) == [inherited.id])
    #expect(filtered("").visible.map(\.id) == [editor.id])
    #expect(filtered("nonexistent").highlighted(editor.id) == nil)
}

@Test func applicationRulesKeyboardNavigationUsesOnlyVisibleAppsInGroupOrder() {
    let inherited = ruleSummary("Browser")
    var editor = ruleSummary("Editor")
    editor.selection = .currentLine
    let all = ApplicationRuleGroups([inherited, editor], search: "", showInherited: true)
    #expect(all.highlighted(nil)?.id == editor.id)
    #expect(all.highlighted(editor.id, movingBy: 1)?.id == inherited.id)
    #expect(all.highlighted(inherited.id, movingBy: 1)?.id == inherited.id)
    #expect(all.highlighted(inherited.id, movingBy: -1)?.id == editor.id)
    let collapsed = ApplicationRuleGroups([inherited, editor], search: "", showInherited: false)
    #expect(collapsed.highlighted(inherited.id)?.id == editor.id)
    #expect(collapsed.highlighted(editor.id, movingBy: 1)?.id == editor.id)
    let fresh = ApplicationRuleGroups([inherited], search: "", showInherited: nil)
    #expect(fresh.expanded && fresh.visible.count == 1)
}
