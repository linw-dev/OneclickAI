import SwiftUI
import AppKit

private struct ActionPaletteField: NSViewRepresentable {
    let field: NSTextField
    func makeNSView(context: Context) -> NSTextField { field }
    func updateNSView(_ view: NSTextField, context: Context) {}
}

private struct VisibleActionRows: PreferenceKey {
    static let defaultValue: Set<ExecutionTriggerTarget> = []
    static func reduce(value: inout Set<ExecutionTriggerTarget>, nextValue: () -> Set<ExecutionTriggerTarget>) { value.formUnion(nextValue()) }
}

struct ActionPaletteView: View {
    @ObservedObject var state: ActionPaletteState
    let perform: (ActionPaletteKey) -> Void
    let choose: (ActionPaletteItem) -> Void
    @ViewState private var hover: ExecutionTriggerTarget?
    @Environment(\.colorScheme) private var scheme

    private var previewOnly: Bool { state.manual || state.addingInstruction }
    private var hasActions: Bool { !state.items.isEmpty }
    private var ready: Bool {
        (!state.manual || state.draft.contains(where: { !$0.isWhitespace })) &&
        (!state.addingInstruction || state.hasInstruction)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 21, style: .continuous)
        VStack(spacing: 0) {
            header
            if state.manual && hasActions { draft }
            if state.addingInstruction { instruction }
            Divider().padding(.horizontal, 16)
            if state.matches.isEmpty { emptyState } else { actions }
            Divider()
            footer
        }
        .background(.thickMaterial, in: shape)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.84), in: shape)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.primary.opacity(0.12)))
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .medium))
                .foregroundStyle(.secondary).accessibilityHidden(true)
            ActionPaletteField(field: state.search).frame(maxWidth: .infinity).frame(height: 24)
            if !state.query.isEmpty {
                Button(action: state.clearSearch) { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                    .accessibilityLabel(tr("清除搜索"))
            }
            if hasActions && state.allowsSelection {
                Picker(tr("输入来源"), selection: Binding(get: { state.manual }, set: { mode in
                    if mode != state.manual { perform(.toggleManual) }
                })) {
                    Text(tr("选中文字")).tag(false)
                    Text(tr("手动输入")).tag(true)
                }
                .labelsHidden().pickerStyle(.segmented).controlSize(.regular)
                .fixedSize().help(tr("切换输入来源 (⌘T)"))
            }
            Button { perform(.settings) } label: {
                Image(systemName: "gearshape").font(.system(size: 15)).frame(width: 24, height: 26)
            }
            .buttonStyle(.plain).foregroundStyle(.secondary)
            .help(tr("打开设置")).accessibilityLabel(tr("打开设置"))
        }
        .padding(.leading, 21).padding(.trailing, 15).frame(height: 56)
    }

    private var draft: some View {
        let placeholder = tr("输入或粘贴要处理的文字")
        return ZStack(alignment: .topLeading) {
            NativeTextPane(text: state.draft, monospaced: false, label: placeholder, pointSize: 14,
                           inset: NSSize(width: 7, height: 10), editor: state.editor, onEdit: { state.draft = $0 })
            if state.draft.isEmpty {
                Text(placeholder).font(.system(size: 14)).foregroundStyle(.tertiary)
                    .padding(.top, 10).padding(.leading, 12).allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity).frame(height: 84)
        .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal, 14).padding(.bottom, 12)
    }

    private var instruction: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles").foregroundStyle(Color.settingsAccent)
            ActionPaletteField(field: state.instruction).frame(maxWidth: .infinity).frame(height: 22)
            Button { perform(.toggleInstruction) } label: {
                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
            }
            .buttonStyle(.plain).accessibilityLabel(tr("移除临时指令"))
        }
        .padding(.horizontal, 21).frame(height: 34).padding(.bottom, 8)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: hasActions ? "magnifyingglass" : "square.stack.3d.up")
                .font(.system(size: 22)).foregroundStyle(.secondary)
            Text(hasActions ? tr("没有匹配的操作") : tr("还没有可用的动作"))
                .font(.system(size: 14, weight: .medium))
            if hasActions {
                Button(tr("清除搜索"), action: state.clearSearch)
            } else {
                Button(tr("配置 AI 或 HTTP 工作流")) { perform(.settings) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var actions: some View {
        GeometryReader { bounds in
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(state.matches.enumerated()), id: \.element.id) { index, item in
                            row(item, index: index)
                                .id(item.id)
                                .background {
                                    GeometryReader { row in
                                        let frame = row.frame(in: .named("paletteRows"))
                                        let shown = frame.minY >= -1 && frame.maxY <= bounds.size.height + 1
                                        Color.clear.preference(key: VisibleActionRows.self, value: shown ? [item.id] : [])
                                    }
                                }
                        }
                    }
                    .padding(.horizontal, 10)
                }
                .coordinateSpace(name: "paletteRows")
                .onPreferenceChange(VisibleActionRows.self) { [state] rows in
                    MainActor.assumeIsolated { state.visibleRows = rows }
                }
                .onAppear {
                    if let id = state.current?.id, state.selection > 0 { scroll.scrollTo(id) }
                }
                .onChange(of: state.revealRequest) { _ in
                    if let id = state.current?.id { scroll.scrollTo(id, anchor: .center) }
                }
                .onChange(of: state.current?.id) { id in
                    if let id { scroll.scrollTo(id) }
                }
            }
        }
        .padding(.vertical, 7)
    }

    private func row(_ item: ActionPaletteItem, index: Int) -> some View {
        let selected = index == state.selection
        let mode = previewOnly ? tr("仅浮窗显示") : item.output
        let info = (item.isAI ? "AI" : "HTTP") + (item.destination.isEmpty ? "" : "  ·  " + item.destination)
        return Button {
            guard let current = state.matches.firstIndex(where: { $0.id == item.id }) else { return }
            state.selection = current
            choose(item)
        } label: {
            HStack(spacing: 12) {
                ActionMark(symbol: item.symbol, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: item.title).font(.system(size: 14, weight: .medium))
                    Text(verbatim: info).font(.system(size: 11.5)).foregroundStyle(.secondary)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 4)
                Text(verbatim: mode).font(.system(size: 12))
                    .foregroundStyle(selected ? Color.settingsAccent : .secondary).fixedSize()
                Group {
                    if index < 9 { Text(verbatim: "⌘\(index + 1)") }
                    else if selected { Image(systemName: "return") }
                }
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary).frame(width: 30)
            }
            .lineLimit(1)
            .padding(.horizontal, 11).frame(height: ActionPaletteLayout.rowHeight - 2)
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? Color.settingsAccent.opacity(scheme == .dark ? 0.20 : 0.10)
                          : Color.primary.opacity(hover == item.id ? 0.055 : 0))
            }
            .padding(.vertical, 1).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside { hover = item.id }
            else if hover == item.id { hover = nil }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help([item.title, info, mode].joined(separator: "\n"))
    }

    private var footer: some View {
        HStack(spacing: 8) {
            if state.manual {
                Label(tr("仅浮窗显示"), systemImage: "macwindow")
            } else {
                Label { Text(verbatim: state.application).truncationMode(.middle) }
                    icon: { Image(systemName: "text.cursor") }
            }
            if state.items.contains(where: \.isAI) {
                Divider().frame(height: 13).padding(.horizontal, 3)
                Button { perform(.toggleInstruction) } label: {
                    Label(tr("临时指令"), systemImage: state.addingInstruction ? "checkmark" : "plus")
                }
                .buttonStyle(.plain).fixedSize()
                .foregroundStyle(state.addingInstruction ? Color.settingsAccent : .secondary)
                .help(tr("仅本次替换 AI 指令，结果仅在浮窗中显示 (⌘I)"))
            }
            Spacer(minLength: 4)
            if !state.matches.isEmpty {
                if state.manual {
                    Text(verbatim: "⌘F").fontWeight(.medium)
                    Text(tr("搜索"))
                } else {
                    Text(verbatim: "↑↓").fontWeight(.medium)
                    Text(tr("选择"))
                }
                Button { perform(.run) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: state.manual ? "command" : "return")
                        if state.manual { Image(systemName: "return") }
                        Text(tr("运行"))
                    }
                    .fontWeight(.medium).padding(.horizontal, 9).frame(height: 24)
                    .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain).foregroundStyle(.primary).disabled(!ready).padding(.leading, 4)
            }
        }
        .font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
        .padding(.horizontal, 18).frame(height: 44)
    }
}
