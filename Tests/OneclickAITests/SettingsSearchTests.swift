import AppKit
import Testing
@testable import OneclickAI

@Test func settingsSearchRanksExactNamesAndSkipsPrivateContent() {
    var agent = AIAgent.defaults[0]
    agent.name = "Team Translate"
    agent.systemPrompt = "secret-prompt"
    var provider = AIServiceConfig.preset(kind: .openAI, priority: 0)
    provider.displayName = "Team"
    provider.apiKey = "secret-key"
    provider.baseURL = "https://secret-host.invalid"
    let workflow = CustomWorkflow(name: "Translate", endpointURL: "https://secret-endpoint.invalid")
    let rows = SettingsSearchEntry.catalog(agents: [agent], services: [provider], workflows: [workflow],
                                           applications: [.init(displayName: "TextEdit", bundleIdentifier: "com.apple.TextEdit")])
    func matches(_ query: String) -> [SettingsSearchEntry.Destination] {
        SettingsSearchEntry.matching(query, in: rows).map(\.id)
    }
    #expect(matches("  team  ").prefix(2) == [.provider(provider.id), .agent(agent.id)])
    #expect(matches("Translate").first == .workflow(workflow.id))
    #expect(matches("team TRANSLATE") == [.agent(agent.id)])
    #expect(matches("gpt-5.4-mini") == [.provider(provider.id)])
    #expect(matches("com.apple.TextEdit") == [.application("com.apple.TextEdit")])
    #expect(matches("secret").isEmpty)
    #expect(matches("操作按钮布局").first == .general(.resultWindow))
    #expect(matches("input monitoring").first == .general(.permissions))
    #expect(matches("快捷键").contains(.general(.resultWindow)))
    #expect(matches("调用路径").first == .tab(.applications))
    #expect(matches("结果窗口预览").first == .general(.resultWindow))
    #expect(matches("菜单栏预览").first == .general(.appearance))
    #expect(matches("menu preview").first == .general(.appearance))
    #expect(matches("应用规则").first == .tab(.applications))
    #expect(matches("全局快捷键").first == .shortcuts)
    #expect(matches("   ").count == rows.count)
}

@MainActor
@Test func settingsQueryFieldConsumesOnlyNavigationAndLeavesMarkedTextAlone() {
    _ = NSApplication.shared
    let field = SettingsQueryField.Field()
    let editor = NSTextView()
    var events: [String] = []
    field.actions = SettingsQueryField(placeholder: "", changed: { _ in }, move: { events.append(String($0)) },
                                       submit: { events.append("submit") }, cancel: { events.append("cancel") })
    func send(_ selector: Selector) -> Bool {
        field.control(field, textView: editor, doCommandBy: selector)
    }
    #expect(send(#selector(NSResponder.moveDown(_:))))
    #expect(send(#selector(NSResponder.moveUp(_:))))
    #expect(send(#selector(NSResponder.insertNewline(_:))))
    #expect(send(#selector(NSResponder.cancelOperation(_:))))
    #expect(!send(#selector(NSResponder.moveLeft(_:))))
    editor.setMarkedText("fan", selectedRange: NSRange(location: 3, length: 0),
                         replacementRange: NSRange(location: 0, length: 0))
    #expect(editor.hasMarkedText())
    #expect(!send(#selector(NSResponder.moveDown(_:))))
    #expect(!send(#selector(NSResponder.insertNewline(_:))))
    #expect(events == ["1", "-1", "submit", "cancel"])
}
