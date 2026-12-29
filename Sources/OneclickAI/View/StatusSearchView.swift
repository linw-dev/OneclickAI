import SwiftUI
import AppKit

@MainActor
final class StatusSearchState: NSObject, ObservableObject, NSTextFieldDelegate {
    let catalog: StatusCommandCatalog
    let field = NSTextField()
    @Published private(set) var matches: [StatusCommand]
    @Published private(set) var selection = 0

    init(catalog: StatusCommandCatalog) {
        self.catalog = catalog
        matches = catalog.commands
        super.init()
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.usesSingleLineMode = true
        field.lineBreakMode = .byTruncatingTail
        field.font = .systemFont(ofSize: 16)
        field.placeholderString = tr("搜索 Agent 或工作流")
        field.setAccessibilityLabel(field.placeholderString)
        field.delegate = self
    }

    func controlTextDidChange(_ notification: Notification) {
        filter(field.stringValue)
    }

    func filter(_ query: String) {
        matches = catalog.matching(query)
        selection = 0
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

/// Search only receives names and action IDs. It never receives selected text,
/// user prompts, secrets, workflow URLs or a keyboard monitor.
struct StatusSearchView: View {
    static let size = CGSize(width: 420, height: 356)
    @Environment(\.colorScheme) private var scheme
    @AppStorage(PreferenceKeys.showAgentIcons) private var showAgentIcons = true
    @ViewState private var hover: StatusCommand.ID?
    @ObservedObject var state: StatusSearchState
    let application: String
    let mode: String
    let appIcon: NSImage
    let activate: (StatusCommand.ID) -> Void
    let back: () -> Void

    private var dark: Bool { scheme == .dark }
    private var tint: Color { dark ? Color(red: 0.40, green: 0.93, blue: 0.89) : Color(red: 0, green: 0.36, blue: 0.43) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(nsImage: appIcon).resizable().frame(width: 22, height: 22)
                Text("OneclickAI").font(.system(size: 14, weight: .semibold)).fixedSize()
                Spacer(minLength: 2)
                Button { activate(.details) } label: {
                    HStack(spacing: 5) {
                        Text(verbatim: application).truncationMode(.middle)
                        Text(verbatim: "·")
                        Text(verbatim: mode).fixedSize()
                        Image(systemName: "chevron.down").font(.caption)
                    }
                }
                .buttonStyle(.plain).foregroundStyle(.secondary).help(tr("打开菜单详情"))
            }
            .lineLimit(1).padding(.horizontal, 17).frame(height: 45)

            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.secondary)
                MenuSearchField(field: state.field).frame(maxWidth: .infinity).frame(height: 22)
                Button(action: back) { key("esc") }
                    .buttonStyle(.plain).help(tr("返回扇形菜单")).accessibilityLabel(tr("返回扇形菜单"))
            }
            .padding(.horizontal, 12).frame(height: 42)
            .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(tint.opacity(0.38)))
            .padding(.horizontal, 13)

            if state.matches.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").font(.title2)
                    Text(tr("没有匹配的操作"))
                }
                .foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(state.matches.enumerated()), id: \.element.id) { index, command in
                                row(command, index: index).id(command.id)
                            }
                        }.padding(.horizontal, 9)
                    }
                    .padding(.vertical, 8)
                    .onChange(of: state.current?.id) { id in
                        if let id { proxy.scrollTo(id) }
                    }
                }
            }
            Divider()
            HStack(spacing: 5) {
                key("↑")
                key("↓")
                Text(tr("选择")).padding(.trailing, 8)
                key("↩")
                Text(tr("运行"))
                Spacer()
                Button { activate(.history) } label: { Image(systemName: "clock.arrow.circlepath") }
                    .help(tr("打开历史记录")).accessibilityLabel(tr("打开历史记录"))
                Button { activate(.settings) } label: { Image(systemName: "gearshape") }
                    .padding(.leading, 10).help(tr("打开设置")).accessibilityLabel(tr("打开设置"))
            }
            .buttonStyle(.plain).foregroundStyle(.secondary)
            .padding(.horizontal, 17).frame(height: 43)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background {
            let shape = RoundedRectangle(cornerRadius: 21, style: .continuous)
            shape.fill(.thickMaterial)
                .overlay(shape.fill(dark ? Color(red: 0.045, green: 0.08, blue: 0.15).opacity(0.7) :
                                        Color(red: 0.96, green: 0.98, blue: 1).opacity(0.56)))
        }
        .overlay(RoundedRectangle(cornerRadius: 21).strokeBorder(.primary.opacity(0.14)))
    }

    private func key(_ title: String) -> some View {
        Text(verbatim: title)
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .padding(.horizontal, 5).frame(minWidth: 21, minHeight: 20)
            .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.primary.opacity(0.12)))
    }

    private func row(_ command: StatusCommand, index: Int) -> some View {
        let selected = state.selection == index
        return Button { activate(command.id) } label: {
            HStack(spacing: 10) {
                if showAgentIcons || !command.isAgent {
                    Image(systemName: command.symbol).font(.system(size: 16, weight: .medium))
                        .frame(width: 24).foregroundStyle(iconColor(command))
                }
                Text(verbatim: command.title)
                    .font(.system(size: 14, weight: selected ? .semibold : .regular)).lineLimit(1)
                Spacer(minLength: 3)
                if case .workflow = command.id {
                    Text("HTTP").font(.caption).foregroundStyle(.secondary)
                } else if case .agent = command.id {
                    Text("Agent").font(.caption).foregroundStyle(.secondary)
                }
                Group {
                    if selected { Image(systemName: "return").foregroundStyle(tint) }
                    else if index < 9 && command.id != .quit { key("⌘\(index + 1)").foregroundStyle(.secondary) }
                }.frame(width: 37)
            }
            .padding(.horizontal, 12).frame(height: 40)
            .background(tint.opacity(selected ? (dark ? 0.20 : 0.12) : (hover == command.id ? 0.08 : 0)),
                        in: RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside { hover = command.id }
            else if hover == command.id { hover = nil }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(command.title)
    }

    private func iconColor(_ command: StatusCommand) -> Color {
        switch command.id {
        case .workflow: .orange
        case .agent:
            switch command.symbol {
            case "pencil": dark ? Color(red: 0.77, green: 0.67, blue: 1) : .purple
            case "text.alignleft": dark ? Color(red: 0.59, green: 0.79, blue: 1) : .blue
            case "chevron.left.forwardslash.chevron.right": dark ? Color(red: 1, green: 0.72, blue: 0.60) : .orange
            default: tint
            }
        case .quit, .cancel: .red
        default: .secondary
        }
    }
}
