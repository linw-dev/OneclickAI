import SwiftUI

/// Search only public labels. Keep prompts, credentials, request bodies, URLs
/// and history out of the cross-page index.
struct SettingsSearchEntry: Identifiable, Equatable {
    enum Destination: Hashable {
        case tab(SettingsTab), general(GeneralSettingsSection), bindings, shortcuts
        case agent(UUID), workflow(UUID), provider(UUID), application(String)
    }

    let id: Destination
    let title: String
    let section: SettingsTab
    var keywords: String = ""

    static func catalog(agents: [AIAgent], services: [AIServiceConfig], workflows: [CustomWorkflow],
                        applications: [KnownApplicationPreset]) -> [Self] {
        var rows = SettingsTab.allCases.map { tab in
            let aliases: String = switch tab {
            case .services: "供应商 服务 密钥 API Key 测试连接 provider model base url"
            case .applications: "应用 应用规则 调用路径 首选 试运行 rules route path apps"
            case .agents: "agent prompt"
            case .workflows: "工作流 workflow http"
            case .history: "历史记录 history"
            case .actions: "动作库 动作面板 快捷键 HTTP palette shortcuts actions"
            case .general: "通用 general"
            }
            return Self(id: .tab(tab), title: tab.title, section: tab, keywords: aliases)
        }
        rows += GeneralSettingsSection.allCases.map {
            Self(id: .general($0), title: $0.title, section: .general, keywords: $0.keywords)
        }
        rows.append(Self(id: .bindings, title: tr("供应商与参数覆盖"), section: .agents,
                         keywords: "绑定 供应商 模型参数 agent overrides parameters bindings"))
        rows.append(Self(id: .shortcuts, title: tr("快捷键与结果"), section: .agents,
                         keywords: "快捷键 全局快捷键 hotkey shortcut"))
        rows += agents.map {
            Self(id: .agent($0.id), title: $0.name.isEmpty ? tr("未命名 Agent") : $0.name, section: .agents)
        }
        rows += applications.map {
            Self(id: .application($0.bundleIdentifier), title: $0.displayName, section: .applications,
                 keywords: $0.bundleIdentifier)
        }
        rows += services.map {
            Self(id: .provider($0.id), title: ProviderSettingsList.name(of: $0), section: .services,
                 keywords: $0.model + " " + $0.providerKind.searchAliases)
        }
        rows += workflows.map {
            Self(id: .workflow($0.id), title: $0.resolvedName, section: .workflows)
        }
        return rows
    }

    static func matching(_ query: String, in entries: [Self]) -> [Self] {
        let key = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return entries }
        let terms = key.split(whereSeparator: \.isWhitespace)
        var groups = [[Self]](repeating: [], count: 4)
        for row in entries {
            let title = row.title.lowercased()
            if title == key { groups[0].append(row) }
            else if title.hasPrefix(key) { groups[1].append(row) }
            else if terms.allSatisfy({ title.contains($0) }) { groups[2].append(row) }
            else {
                let extra = (row.section.title + " " + row.keywords).lowercased()
                if terms.allSatisfy({ title.contains($0) || extra.contains($0) }) { groups[3].append(row) }
            }
        }
        return groups.flatMap { $0 }
    }
}

struct SettingsSearch: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var agents: AIAgentManager
    @EnvironmentObject private var registry: AIServiceRegistry
    @EnvironmentObject private var workflows: CustomWorkflowManager
    @EnvironmentObject private var apps: ManagedApplicationsStore
    let close: () -> Void

    var body: some View {
        let entries = SettingsSearchEntry.catalog(agents: agents.agents, services: registry.services,
                                                 workflows: workflows.workflows, applications: apps.managedApplications)
        SettingsPickerList(placeholder: tr("搜索设置"), matches: { SettingsSearchEntry.matching($0, in: entries) },
                           choose: open, close: close) { row in
            Image(systemName: row.section.symbol).frame(width: 20).foregroundStyle(.secondary)
            Text(row.title).lineLimit(1).help(row.title)
            Spacer()
            if row.title != row.section.title {
                Text(row.section.title).font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private func open(_ row: SettingsSearchEntry) {
        close()
        switch row.id {
        case .agent(let id): appState.showSettingsAgent(id, section: .profile)
        case .provider(let id): appState.showSettingsProvider(id)
        case .general(let section):
            appState.generalSection = section
            appState.selectedSettingsTab = .general
        case .shortcuts, .bindings:
            appState.agentSettingsSection = row.id == .shortcuts ? .shortcuts : .bindings
            appState.selectedSettingsTab = .agents
        case .workflow(let id):
            appState.selectedWorkflowSettingsID = id
            appState.selectedSettingsTab = .workflows
        case .application(let bundle):
            appState.showingApplicationPreview = true
            appState.selectedApplicationSettingsBundleIdentifier = bundle
            appState.selectedSettingsTab = .applications
        case .tab(let tab):
            if tab == .services { appState.selectedProviderSettingsID = nil }
            if tab == .applications { appState.selectedApplicationSettingsBundleIdentifier = nil }
            appState.selectedSettingsTab = tab
        }
    }
}

/// Share search, preview selection and keyboard behavior across pickers.
/// Searching never changes the live editor until the user commits a choice.
struct SettingsPickerList<Item: Identifiable, Row: View>: View {
    let placeholder: String
    var currentID: Item.ID? = nil
    let matches: (String) -> [Item]
    let choose: (Item) -> Void
    let close: () -> Void
    @ViewBuilder let row: (Item) -> Row
    @ViewState private var query = ""
    @ViewState private var cursor: Item.ID?

    var body: some View {
        let items = matches(query)
        let preferred = cursor ?? (query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? currentID : nil)
        let selected = items.firstIndex { $0.id == preferred } ?? 0
        let selectedID = items.isEmpty ? nil : items[selected].id
        VStack(spacing: 10) {
            SettingsQueryField(placeholder: placeholder, changed: { query = $0; cursor = nil },
                               move: { offset in
                                   if !items.isEmpty {
                                       cursor = items[min(max(0, selected + offset), items.count - 1)].id
                                   }
                               },
                               submit: { if !items.isEmpty { choose(items[selected]) } }, cancel: close)
                .frame(height: SettingsFieldMetrics.searchHeight)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(items) { item in
                            let active = item.id == selectedID
                            Button { choose(item) } label: {
                                HStack(spacing: 8) { row(item) }
                                    .padding(.horizontal, 10)
                                    .frame(maxWidth: .infinity, minHeight: 35, alignment: .leading)
                                    .background(Color.settingsSelection.opacity(active ? 1 : 0), in: RoundedRectangle(cornerRadius: 7))
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(active ? .isSelected : [])
                            .id(item.id)
                        }
                    }
                }
                .onAppear { if let selectedID { proxy.scrollTo(selectedID) } }
                .onChange(of: selectedID) { id in
                    if let id { proxy.scrollTo(id) }
                }
                .overlay {
                    if items.isEmpty { Text(tr("没有匹配项")).foregroundStyle(.secondary) }
                }
            }
        }
        .padding(12)
        .frame(width: 398, height: 355)
    }
}

/// Route arrows only while this field's editor is active. IME candidate
/// selection must consume Return and arrow keys before the results list.
struct SettingsQueryField: NSViewRepresentable {
    let placeholder: String
    let changed: (String) -> Void
    let move: (Int) -> Void
    let submit: () -> Void
    let cancel: () -> Void

    // Popovers focus on mount. Persistent search fields restore their text
    // after returning from detail and take focus only when requested.
    var value: String? = nil
    var focusRequest: Int? = nil

    final class Field: NSSearchField, NSSearchFieldDelegate {
        var actions: SettingsQueryField?

        override var alignmentRectInsets: NSEdgeInsets {
            actions?.value == nil ? super.alignmentRectInsets : NSEdgeInsetsZero
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if actions?.focusRequest == 0 { return }
            requestFocus()
        }

        func requestFocus() {
            guard let window else { return }
            DispatchQueue.main.async { [weak self, weak window] in
                guard let self, let window, self.window === window else { return }
                window.makeFirstResponder(self)
            }
        }

        func controlTextDidChange(_ notification: Notification) {
            actions?.changed(stringValue)
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard !textView.hasMarkedText(), let actions else { return false }
            switch selector {
            case #selector(NSResponder.moveUp(_:)): actions.move(-1)
            case #selector(NSResponder.moveDown(_:)): actions.move(1)
            case #selector(NSResponder.insertNewline(_:)): actions.submit()
            case #selector(NSResponder.cancelOperation(_:)): actions.cancel()
            default: return false
            }
            return true
        }
    }

    func makeNSView(context: Context) -> Field {
        let field = Field()
        field.controlSize = .large
        field.font = .systemFont(ofSize: NSFont.systemFontSize)
        field.placeholderString = placeholder
        field.setAccessibilityLabel(placeholder)
        field.delegate = field
        field.maximumRecents = 0
        return field
    }

    func updateNSView(_ field: Field, context: Context) {
        let previous = field.actions?.focusRequest
        field.actions = self
        if let value, field.stringValue != value,
           (field.currentEditor() as? NSTextView)?.hasMarkedText() != true {
            field.stringValue = value
        }
        if let previous, previous != focusRequest { field.requestFocus() }
    }
}

/// A compact alternative to keeping a second, 300-point sidebar open.
struct SettingsObjectHeader<Item: Identifiable, Icon: View, Row: View, Actions: View>: View {
    let title: String
    let section: SettingsTab
    let currentID: Item.ID?
    let placeholder: String
    let matches: (String) -> [Item]
    let choose: (Item) -> Void
    @ViewBuilder let icon: () -> Icon
    @ViewBuilder let row: (Item) -> Row
    @ViewBuilder let actions: () -> Actions
    @ViewState private var expanded = false

    var body: some View {
        SettingsPageHeader(section) {
            Button { expanded = true } label: {
                HStack(spacing: 9) {
                    icon()
                    Text(title).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.settingsMuted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut("f", modifiers: .command)
            .help(placeholder + " (⌘F)")
            .popover(isPresented: $expanded, arrowEdge: .bottom) {
                SettingsPickerList(placeholder: placeholder, currentID: currentID, matches: matches, choose: { item in
                    expanded = false
                    choose(item)
                }, close: { expanded = false }, row: row)
            }
        } actions: {
            actions()
        }
    }
}
