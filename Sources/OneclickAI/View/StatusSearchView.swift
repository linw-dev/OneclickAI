import SwiftUI
import AppKit

@MainActor
final class StatusSearchState: NSObject, ObservableObject, NSTextFieldDelegate {
    let catalog: StatusCommandCatalog
    let field = NSTextField()
    @Published private(set) var matches: [StatusCommand]
    @Published private(set) var selection = 0

    @Published private(set) var hasQuery = false
    @Published private(set) var requestReveal = 0
    var visibleRows: Set<StatusCommand.ID> = []

    init(catalog: StatusCommandCatalog) {
        self.catalog = catalog
        matches = catalog.visibleActions
        super.init()
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.usesSingleLineMode = true
        field.lineBreakMode = .byTruncatingTail
        field.font = .systemFont(ofSize: 14)
        field.placeholderString = tr("搜索动作")
        field.setAccessibilityLabel(field.placeholderString)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.delegate = self
    }

    func controlTextDidChange(_ notification: Notification) {
        filter(field.stringValue)
    }

    func filter(_ query: String) {
        hasQuery = !query.isEmpty
        matches = query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? catalog.visibleActions : catalog.matching(query)
        selection = 0
    }

    func clear() {
        field.stringValue = ""
        filter("")
        field.selectText(nil)
    }

    // Scroll to a hidden target before it can be run with Return or a number.
    func visibleCommand(at index: Int) -> StatusCommand? {
        guard matches.indices.contains(index) else { return nil }
        let command = matches[index]
        selection = index
        guard visibleRows.contains(command.id) else {
            requestReveal &+= 1
            return nil
        }
        return command
    }

    func move(_ delta: Int) {
        guard !matches.isEmpty else { return }
        selection = (selection + delta + matches.count) % matches.count
    }

    var current: StatusCommand? {
        matches.indices.contains(selection) ? matches[selection] : nil
    }
}

private struct MenuSearchField: NSViewRepresentable {
    let field: NSTextField
    func makeNSView(context: Context) -> NSTextField { field }
    func updateNSView(_ view: NSTextField, context: Context) {}
}

private struct VisibleStatusRows: PreferenceKey {
    static let defaultValue: Set<StatusCommand.ID> = []
    static func reduce(value: inout Set<StatusCommand.ID>, nextValue: () -> Set<StatusCommand.ID>) {
        value.formUnion(nextValue())
    }
}

/// Search receives names, output modes and routing IDs only. The preview
/// provides the same view with local callbacks and a fictional app.
struct StatusSearchView: View {
    private static let rowHeight: CGFloat = 44
    static let size = CGSize(width: 374, height: 146 + 4 * rowHeight)
    static func size(for catalog: StatusCommandCatalog) -> CGSize {
        let count = min(6, max(2, catalog.visibleActions.count))
        return CGSize(width: size.width, height: 146 + CGFloat(count) * rowHeight)
    }

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme
    @AppStorage(PreferenceKeys.showAgentIcons) private var showAgentIcons = true
    @ViewState private var hover: StatusCommand.ID?
    @ObservedObject var state: StatusSearchState
    let application: String
    let mode: String
    let appIcon: NSImage
    let activate: (StatusCommand.ID) -> Void
    let back: () -> Void
    var showsUpdateReminder = false

    private var busy: Bool { state.catalog.commands.first?.id == .cancel }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 19, style: .continuous)
        let dimensions = Self.size(for: state.catalog)
        VStack(spacing: 0) {
            header
            filterBar
            if state.matches.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.title3)
                    Text(tr("没有匹配的操作")).font(.callout)
                }
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                actions
            }
            footer
        }
        .buttonStyle(.plain)
        .frame(width: dimensions.width, height: dimensions.height)
        .background {
            if !reduceTransparency { shape.fill(.regularMaterial) }
            shape.fill(Color(nsColor: .windowBackgroundColor).opacity(reduceTransparency ? 1 : 0.78))
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(.primary.opacity(contrast == .increased ? 0.55 : 0.15)))
    }

    private var header: some View {
        HStack(spacing: 7) {
            Image(nsImage: appIcon).resizable().frame(width: 22, height: 22)
            Text("OneclickAI").font(.system(size: 14, weight: .semibold)).fixedSize()
            if showsUpdateReminder && !busy { UpdateMenuButton(reminderOnly: true) }
            Spacer(minLength: 3)
            Button { activate(.details) } label: {
                HStack(spacing: 6) {
                    Text(verbatim: application).truncationMode(.middle)
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
                }
                .lineLimit(1).font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary).frame(height: 30).contentShape(Rectangle())
            }
            .help(tr("打开菜单详情"))
        }
        .padding(.horizontal, 17)
        .frame(height: 46)
    }

    private var filterBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
            MenuSearchField(field: state.field).frame(maxWidth: .infinity).frame(height: 22)
            if state.hasQuery {
                icon("xmark.circle.fill", tr("清除搜索"), state.clear)
            }
            Divider().frame(height: 15)
            icon("rays", tr("扇形菜单"), back)
        }
        .padding(.leading, 11).padding(.trailing, 4).frame(height: 36)
        .background(.primary.opacity(0.052), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.primary.opacity(0.07)))
        .padding(.horizontal, 13)
    }

    private var actions: some View {
        GeometryReader { bounds in
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(state.matches.enumerated()), id: \.element.id) { index, command in
                            row(command, index: index).id(command.id)
                                .background {
                                    GeometryReader { row in
                                        let rect = row.frame(in: .named("statusRows"))
                                        let visible = rect.minY >= -1 && rect.maxY <= bounds.size.height + 1
                                        Color.clear.preference(key: VisibleStatusRows.self,
                                                               value: visible ? [command.id] : [])
                                    }
                                }
                        }
                    }
                    .padding(.horizontal, 9)
                }
                .coordinateSpace(name: "statusRows")
                .onPreferenceChange(VisibleStatusRows.self) { [state] ids in
                    MainActor.assumeIsolated { state.visibleRows = ids }
                }
                .onChange(of: state.current?.id) { id in
                    if let id { proxy.scrollTo(id) }
                }
                .onChange(of: state.requestReveal) { _ in
                    if let id = state.current?.id { proxy.scrollTo(id, anchor: .center) }
                }
            }
        }
        .padding(.vertical, 8)
    }

    private var footer: some View {
        HStack(spacing: 4) {
            if !busy {
                Button { activate(.manual) } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "text.cursor")
                        Text(tr("手动输入"))
                        key("⌘T")
                    }
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                    .frame(height: 32)
                    .contentShape(Rectangle())
                }
            }
            Spacer(minLength: 4)
            icon("clock.arrow.circlepath", tr("打开历史记录")) { activate(.history) }
            icon("slider.horizontal.3", tr("打开菜单详情")) { activate(.details) }
            icon("gearshape", tr("打开设置")) { activate(.settings) }
            if !busy {
                Divider().frame(height: 14).padding(.horizontal, 3)
                icon("power", tr("退出应用")) { activate(.quit) }
            }
        }
        .padding(.leading, 18).padding(.trailing, 10)
        .frame(height: 48)
        .overlay(alignment: .top) { Divider().padding(.horizontal, 15) }
    }

    private func icon(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .frame(width: 29, height: 29)
                .contentShape(Rectangle())
                .foregroundStyle(.secondary)
        }
        .accessibilityLabel(label).help(label)
    }

    private func key(_ value: String) -> some View {
        Text(verbatim: value)
            .font(.system(size: 11, weight: .medium, design: .rounded))
            .foregroundStyle(.secondary)
            .frame(minWidth: 29, minHeight: 20)
            .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 5))
    }

    private func row(_ command: StatusCommand, index: Int) -> some View {
        let selected = state.selection == index
        let active = scheme == .dark ? 0.26 : 0.13
        let background = selected ? Color.blue.opacity(contrast == .increased ? 0.35 : active)
                                  : Color.primary.opacity(hover == command.id ? 0.055 : 0)
        return Button { activate(command.id) } label: {
            HStack(spacing: 10) {
                if showAgentIcons || !command.isAgent {
                    ActionMark(symbol: command.symbol, size: 28)
                }
                Text(verbatim: command.title)
                    .font(.system(size: 14, weight: .medium)).lineLimit(1)
                if case .workflow = command.id {
                    Text(verbatim: "HTTP").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 2)
                switch command.id {
                case .agent, .workflow:
                    Text(verbatim: command.outputTitle(default: mode))
                        .font(.system(size: 12))
                        .lineLimit(1)
                        .foregroundStyle(.secondary)
                        .layoutPriority(1)
                default: EmptyView()
                }
                Group {
                    if selected {
                        Image(systemName: "return").font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.blue)
                    } else if index < 9 && command.id != .quit {
                        key("⌘\(index + 1)")
                    }
                }
                .frame(width: 30)
            }
            .padding(.horizontal, 10)
            .frame(height: Self.rowHeight)
            .background(background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }
        .onHover { inside in
            if inside { hover = command.id }
            else if hover == command.id { hover = nil }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(command.title)
    }
}
