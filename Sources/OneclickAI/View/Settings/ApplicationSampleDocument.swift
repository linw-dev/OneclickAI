import SwiftUI

/// This desktop is drawn entirely in the settings window. Its controls have
/// local equivalents, and never dispatch to ResultPanelState or global hotkeys.
struct ApplicationSampleDocument: View {
    let application: KnownApplicationPreset
    let icon: NSImage?
    let agent: AIAgent?
    let model: String?
    let mode: AIResultHandlingMode
    let layout: ResultWindowActionLayout
    let compact: Bool
    let width: CGFloat
    let temporary: Bool
    @Binding var rehearsal: ApplicationRehearsal
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var example: SettingsPreviewExample { SettingsPreviewExample(agentID: agent?.id, mode: mode) }
    private var effect: AIResultHandlingMode { rehearsal.effect(default: mode) }
    private var source: Bool { rehearsal.pane == .source }
    private var left: Bool { layout == .leadingRail || (layout == .followMouse && rehearsal.leading) }
    private var short: Bool { compact || width < 367 }
    private var translation: Bool { agent?.id == AIAgent.translateID }

    var body: some View {
        VStack(spacing: 0) {
            paper
            if source || rehearsal.restored || effect != .showFloatingPanel {
                feedback.padding(.top, compact ? 10 : 16)
            } else {
                output
                    .padding(.top, compact ? -20 : -28)
                    .offset(x: left ? -width * 0.028 : width * 0.028)
            }
            if temporary {
                Button { rehearsal.run() } label: {
                    Label(tr("返回首选 Agent"), systemImage: "arrow.uturn.backward")
                        .font(.callout)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(.regularMaterial, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 10)
            }
        }
        .frame(width: width)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: rehearsal)
    }

    private var paper: some View {
        VStack(spacing: 0) {
            HStack(spacing: 5) {
                if let icon {
                    Image(nsImage: icon).resizable().frame(width: 20, height: 20)
                }
                Text(application.displayName).font(.system(size: 13, weight: .medium))
                    .lineLimit(1).truncationMode(.middle)
            }
            .padding(.horizontal, 64)
            .frame(maxWidth: .infinity, minHeight: compact ? 31 : 39)
            .overlay(alignment: .leading) {
                HStack(spacing: 5) {
                    ForEach([Color.red, .yellow, .green], id: \.self) { color in
                        Circle().fill(color).frame(width: 10, height: 10)
                    }
                }
                .padding(.leading, 13).accessibilityHidden(true)
            }
            .background(Color.settingsCanvas)
            Divider()
            VStack(alignment: .leading, spacing: compact ? 10 : 15) {
                if translation { Text(verbatim: InterfaceLanguage.current == .english ? "大家好，" : "Hi team,") }
                VStack(alignment: .leading, spacing: 4) {
                    if effect == .appendAfterSelection { Text(verbatim: example.input) }
                    let original = effect == .showFloatingPanel || effect == .copyResult
                    Text(verbatim: original ? example.input : example.output)
                        .padding(.horizontal, 2).padding(.vertical, 1)
                        .background((original ? Color.blue : .green).opacity(scheme == .dark ? 0.48 : 0.26),
                                    in: RoundedRectangle(cornerRadius: 2))
                }
                .fixedSize(horizontal: false, vertical: true)
                if translation { Text(verbatim: InterfaceLanguage.current == .english ? "周五见，\nLin" : "See you there,\nLin") }
            }
            .font(.system(size: compact ? 14 : 16))
            .padding(.horizontal, compact ? 16 : 22)
            .padding(.top, compact ? 12 : 20)
            .padding(.bottom, compact ? 31 : 43)
            .frame(maxWidth: .infinity, minHeight: compact ? 130 : 169, alignment: .topLeading)
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { point in
                rehearsal.run(agentID: rehearsal.temporaryAgentID, leading: point.x < width / 2)
            }
            .help(layout == .followMouse ? tr("点按例文左侧或右侧，试用智能停靠") : tr("仅使用内置例文试运行"))
        }
        .background(Color(nsColor: .textBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .shadow(color: .black.opacity(0.15), radius: 14, y: 8)
    }

    private var output: some View {
        let stack = layout.usesSideRail ? AnyLayout(HStackLayout(spacing: 9)) : AnyLayout(VStackLayout(spacing: 10))
        return stack {
            if left { actions }
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 6) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 25, height: 25)
                    Text(agent?.name ?? tr("结果")).font(.system(size: 14, weight: .semibold)).layoutPriority(1)
                    if let model, !model.isEmpty {
                        Text(model).font(.system(size: 11)).foregroundStyle(.secondary).help(model)
                    }
                }
                .lineLimit(1).truncationMode(.middle)
                Text(verbatim: example.output)
                    .font(.system(size: compact ? 14 : 15))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
            .frame(maxWidth: .infinity, minHeight: layout.usesSideRail ? (compact ? 85 : 97) : 54, alignment: .topLeading)
            .layoutPriority(0)
            if !left { actions }
        }
        .padding(short ? 10 : 13)
        .frame(width: width * 0.94)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.85), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(scheme == .dark ? 0.15 : 0.75)))
        .shadow(color: .black.opacity(0.20), radius: 15, y: 7)
    }

    private var actions: some View {
        let side = layout.usesSideRail
        let stack = side ? AnyLayout(VStackLayout(spacing: 5)) : AnyLayout(HStackLayout(spacing: 5))
        return stack {
            ForEach(example.actions, id: \.self) { action in
                sampleButton(action)
            }
        }
        .frame(width: side ? (width < 365 ? 76 : 110) : nil)
        .layoutPriority(1)
    }

    private func sampleButton(_ action: ResultDockAction) -> some View {
        let selected = action == (layout == .followMouse ? agent?.dockAction ?? .copy : example.actions.last)
        let copied = rehearsal.copied && action == .copy
        let title: String
        let symbol: String
        let key: KeyboardShortcut
        let hint: String
        switch action {
        case .copy:
            title = copied ? tr("已模拟") : tr("复制")
            symbol = copied ? "checkmark" : "doc.on.doc"
            key = KeyboardShortcut("c", modifiers: [.shift, .command])
            hint = "⇧⌘C"
        case .replace:
            title = tr("替换")
            symbol = "arrow.triangle.2.circlepath"
            key = KeyboardShortcut(.return, modifiers: [.option, .command])
            hint = "⌥⌘↩"
        case .append:
            title = tr("增添")
            symbol = "text.append"
            key = KeyboardShortcut(.return, modifiers: [.shift, .command])
            hint = "⇧⌘↩"
        }
        return Button { rehearsal.perform(action) } label: {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                Text(title).lineLimit(1).minimumScaleFactor(0.84)
                if width > 375 && layout.usesSideRail && !copied {
                    Spacer(minLength: 0)
                    Text(hint).font(.system(size: 11)).opacity(0.84)
                }
            }
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: compact ? 25 : 29)
            .foregroundStyle(selected || copied ? .white : Color.primary)
            .background(copied ? Color.green : selected ? .blue : .primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(key)
        .help((action == .copy ? tr("仅模拟复制，剪贴板未变") : action.title) + " (" + hint + ")")
    }

    private var feedback: some View {
        HStack(spacing: 8) {
            if !source {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                Text(rehearsal.restored ? tr("已恢复原文") : effect == .copyResult ? tr("已模拟复制") : effect == .replaceSelection ? tr("已在例文中替换") : tr("已增添到例文后"))
                    .lineLimit(1)
            }
            if source || rehearsal.restored {
                Button { rehearsal.run(agentID: rehearsal.temporaryAgentID) } label: {
                    Label(tr("试运行"), systemImage: "play.fill")
                }
            } else {
                Button(tr("撤销")) { rehearsal.undo() }.keyboardShortcut("z", modifiers: .command)
            }
        }
        .buttonStyle(.link)
        .font(.system(size: 13, weight: .medium))
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
    }
}
