import SwiftUI
import KeyboardShortcuts

struct LibraryPaletteShortcut: View {
    @ObservedObject private var manager = HotkeyManager.shared
    @ViewState private var recording = false

    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: "command")
                .font(.system(size: 21, weight: .medium))
                .foregroundStyle(Color.settingsAccent)
                .frame(width: 38, height: 38)
                .background(Color.settingsSelection, in: RoundedRectangle(cornerRadius: 11))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(tr("动作面板")).font(.system(size: 14, weight: .semibold))
                if let conflict = manager.paletteBinding.conflict {
                    Text(conflict.message).foregroundStyle(.orange)
                } else if manager.paletteShortcutLabel == nil {
                    Text(tr("可从菜单栏打开，也可以录制快捷键。")).foregroundStyle(Color.settingsMuted)
                } else {
                    Text(tr("选中文字后，按快捷键搜索并运行动作。")).foregroundStyle(Color.settingsMuted)
                }
            }
            .font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            Button { recording = true } label: {
                HStack(spacing: 6) {
                    if let shortcut = manager.paletteBinding.shortcut {
                        if shortcut == ActionPaletteShortcutBinding.suggested {
                            key("⌃")
                            key("⇧")
                            key(tr("空格"))
                        } else {
                            key(shortcut.description)
                        }
                    } else {
                        Text(tr("设置快捷键")).foregroundStyle(Color.settingsAccent)
                    }
                    Image(systemName: "pencil").foregroundStyle(Color.settingsMuted).padding(.leading, 4)
                }
                .padding(.vertical, 5).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("打开动作面板"))
            .accessibilityValue(manager.paletteBinding.shortcut?.description ?? tr("未配置"))
            .help(tr("设置快捷键"))
            .popover(isPresented: $recording, arrowEdge: .bottom) {
                ActionPaletteShortcutRow().frame(width: 348).padding(18)
            }
        }
        .padding(.vertical, 14).padding(.horizontal, 17)
        .settingsSurface()
    }

    private func key(_ label: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        return Text(verbatim: label).font(.system(size: 13, weight: .medium))
            .lineLimit(1).padding(.horizontal, 9).frame(minWidth: 30, minHeight: 28)
            .background(Color.settingsCanvas, in: shape)
            .overlay(shape.strokeBorder(Color.settingsLine))
            .shadow(color: .black.opacity(0.08), radius: 0, y: 1)
    }
}

enum LibraryCategory: CaseIterable {
    case all, ai, http
    var name: String {
        switch self {
        case .all: tr("全部")
        case .ai: "AI"
        case .http: "HTTP"
        }
    }

    func matches(_ command: StatusCommand, query: String) -> Bool {
        let kind: String
        switch command.id {
        case .agent where self != .http: kind = "ai"
        case .workflow where self != .ai: kind = "http"
        default: return false
        }
        return query.split(whereSeparator: \.isWhitespace).allSatisfy { word in
            let term = String(word)
            return command.title.localizedCaseInsensitiveContains(term) ||
                kind.localizedCaseInsensitiveContains(term) ||
                command.keywords.localizedCaseInsensitiveContains(term)
        }
    }
}

struct LibraryFilter: View {
    @Binding var category: LibraryCategory
    @Binding var query: String
    @FocusState private var searching: Bool

    var body: some View {
        HStack {
            Picker(tr("动作类型"), selection: $category) {
                ForEach(LibraryCategory.allCases, id: \.self) { item in Text(item.name).tag(item) }
            }
            .labelsHidden().pickerStyle(.segmented).frame(width: 204)
            Spacer()
            HStack(spacing: 7) {
                Button { searching = true } label: { Image(systemName: "magnifyingglass") }
                    .buttonStyle(.plain).keyboardShortcut("f", modifiers: .command)
                    .accessibilityLabel(tr("搜索动作"))
                TextField(tr("搜索动作"), text: $query)
                    .textFieldStyle(.plain).focused($searching)
                    .onExitCommand {
                        if query.isEmpty { searching = false } else { query = "" }
                    }
                if !query.isEmpty {
                    Button { query = ""; searching = true } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).accessibilityLabel(tr("清除搜索"))
                } else if !searching {
                    Text("⌘F").font(.system(size: 11)).accessibilityHidden(true)
                }
            }
            .foregroundStyle(Color.settingsMuted)
            .settingsSearch(focus: $searching)
            .frame(minWidth: 216, idealWidth: 240, maxWidth: 288)
        }
    }
}

/// Keep pointer feedback local to the row. It must not rebuild the service list.
struct LibraryRowHover: ViewModifier {
    @ViewState private var active = false

    func body(content: Content) -> some View {
        content.background(Color.settingsAccent.opacity(active ? 0.05 : 0))
            .onHover { active = $0 }
    }
}

struct LibraryShortcutButton: View {
    let target: ExecutionTriggerTarget
    let title: String
    let shortcut: String?
    @EnvironmentObject private var keys: HotkeyManager
    @ViewState private var editing = false
    @ViewState private var createdID: UUID?
    @ViewState private var hovering = false

    var body: some View {
        Button(action: showEditor) {
            Group {
                if let shortcut {
                    Text(verbatim: shortcut).lineLimit(1).minimumScaleFactor(0.8)
                } else {
                    Label(tr("添加"), systemImage: "plus").labelStyle(.titleAndIcon)
                }
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(hovering ? Color.settingsAccent : shortcut == nil ? Color.settingsMuted : Color.primary)
            .padding(.horizontal, 9).frame(minHeight: 25)
            .background(hovering ? Color.settingsSelection : Color.settingsCanvas, in: RoundedRectangle(cornerRadius: 7))
            .frame(width: 112, height: 32).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(tr("设置快捷键"))
        .accessibilityLabel(title + " · " + tr("设置快捷键"))
        .accessibilityValue(shortcut ?? tr("未配置"))
        .popover(isPresented: $editing, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: title).font(.headline).lineLimit(1)
                switch target {
                case .agent(let id):
                    if let rule = keys.globalAgentShortcut(for: id) {
                        AgentGlobalShortcutRuleRow(assignment: rule) {
                            editing = false
                            keys.removeAgentShortcut(rule.id)
                        }
                    }
                case .workflow(let id):
                    if let rule = keys.globalWorkflowShortcut(for: id) {
                        WorkflowGlobalShortcutRuleRow(assignment: rule) {
                            editing = false
                            keys.removeWorkflowShortcut(rule.id)
                        }
                    }
                }
            }
            .frame(width: 502, alignment: .leading).padding(16)
            .onDisappear(perform: discardUnrecordedShortcut)
        }
    }

    private func showEditor() {
        createdID = nil
        switch target {
        case .agent(let id):
            if keys.globalAgentShortcut(for: id) == nil {
                createdID = keys.addGlobalAgentShortcut(agentID: id).id
            }
        case .workflow(let id):
            if keys.globalWorkflowShortcut(for: id) == nil {
                createdID = keys.addGlobalWorkflowShortcut(workflowID: id).id
            }
        }
        editing = true
    }

    // Never clean up an existing rule or a replacement created by another editor.
    private func discardUnrecordedShortcut() {
        guard let createdID else { return }
        defer { self.createdID = nil }
        switch target {
        case .agent(let id):
            if let rule = keys.globalAgentShortcut(for: id), rule.id == createdID,
               rule.mode == .keyboardShortcut, keys.keyboardShortcutName(for: rule).shortcut == nil {
                keys.removeAgentShortcut(rule.id)
            }
        case .workflow(let id):
            if let rule = keys.globalWorkflowShortcut(for: id), rule.id == createdID,
               rule.mode == .keyboardShortcut, keys.keyboardShortcutName(for: rule).shortcut == nil {
                keys.removeWorkflowShortcut(rule.id)
            }
        }
    }
}
