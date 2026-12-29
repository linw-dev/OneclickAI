import AppKit
import SwiftUI

// Resolve on the window's appearance, including the in-app light/dark override.
extension Color {
    private static func settingsTone(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let rgb = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        })
    }

    static let settingsAccent = settingsTone(0x006D69, 0x6DE1CE)
    static let settingsMuted = settingsTone(0x58636F, 0xA9B4BF)
    static let settingsLine = settingsTone(0xDFE4E8, 0x343A42)
    static let settingsCanvas = settingsTone(0xF8F9FB, 0x181C21)
    static let settingsSurface = settingsTone(0xFFFFFF, 0x20252B)
    static let settingsSidebar = settingsTone(0xEBEFF3, 0x101318)
    static let settingsSelection = settingsTone(0xD3E6E6, 0x1B373A)
    static let settingsOnAccent = settingsTone(0xFFFFFF, 0x092825)
}

extension View {
    func settingsSurface() -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return background(Color.settingsSurface, in: shape)
            .overlay(shape.strokeBorder(Color.settingsLine).allowsHitTesting(false))
    }
}

struct SettingsActionStyle: ButtonStyle {
    var prominent = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        ActionLabel(configuration: configuration, prominent: prominent && enabled, enabled: enabled)
    }

    private struct ActionLabel: View {
        let configuration: ButtonStyleConfiguration
        let prominent: Bool
        let enabled: Bool
        @ViewState private var hovering = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
            let accent: Color = configuration.role == .destructive && hovering ? .red : .settingsAccent
            configuration.label
                .font(.system(size: 13, weight: .medium))
                .lineLimit(1)
                .foregroundStyle(prominent ? Color.settingsOnAccent : hovering && enabled ? accent : .primary)
                .padding(.horizontal, 10)
                .frame(minWidth: 30, minHeight: 30)
                .background(prominent ? accent : Color.settingsSurface, in: shape)
                .overlay(shape.strokeBorder(prominent ? .clear : hovering && enabled ? accent.opacity(0.6) : .settingsLine))
                .overlay(shape.fill(Color.primary.opacity(configuration.isPressed ? 0.10 : 0)))
                .contentShape(shape)
                .onHover { hovering = $0 }
                .opacity(enabled ? 1 : 0.52)
        }
    }
}

/// Page title, optional object switcher and persistent actions share the same baseline.
struct SettingsPageHeader<Object: View, Actions: View>: View {
    let page: SettingsTab
    let object: Object
    let actions: Actions

    init(_ page: SettingsTab, @ViewBuilder _ object: () -> Object, @ViewBuilder actions: () -> Actions) {
        self.page = page
        self.object = object()
        self.actions = actions()
    }

    init(_ page: SettingsTab, @ViewBuilder actions: () -> Actions) where Object == EmptyView {
        self.init(page, { EmptyView() }, actions: actions)
    }

    var body: some View {
        HStack(spacing: 12) {
            Text(page.title).font(.system(size: 19, weight: .semibold))
                .fixedSize().accessibilityAddTraits(.isHeader)
            if Object.self != EmptyView.self {
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.tertiary).accessibilityHidden(true)
                object
            }
            Spacer(minLength: 0)
            HStack(spacing: 8) { actions }
                .buttonStyle(SettingsActionStyle())
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 24)
        .frame(height: 64)
        .overlay(alignment: .bottom) { Color.settingsLine.frame(height: 1) }
    }
}

struct SettingsTabs<Value: Hashable>: View {
    @Binding var selection: Value
    let items: [(Value, String)]
    @FocusState private var focus: Value?
    @ViewState private var hovered: Value?

    var body: some View {
        HStack(spacing: 20) {
            ForEach(items, id: \.0) { value, title in
                let active = selection == value
                Button { selection = value } label: {
                    Text(title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(active ? Color.settingsAccent : hovered == value ? .primary : .settingsMuted)
                        .lineLimit(1)
                        .frame(height: 40)
                        .padding(.horizontal, 2)
                        .contentShape(Rectangle())
                        .overlay(alignment: .bottom) {
                            if active { Capsule().fill(Color.settingsAccent).frame(height: 2) }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
                .focused($focus, equals: value)
                .onHover { inside in
                    if inside { hovered = value } else if hovered == value { hovered = nil }
                }
                .onMoveCommand { direction in
                    guard direction == .left || direction == .right,
                          let index = items.firstIndex(where: { $0.0 == value }) else { return }
                    let next = index + (direction == .left ? -1 : 1)
                    if items.indices.contains(next) {
                        selection = items[next].0
                        focus = selection
                    }
                }
            }
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .bottom) { Color.settingsLine.frame(height: 1) }
    }
}

/// Grouped macOS Form centers a capped-width column on wide windows. Keep
/// the original native controls, but align groups with the other inspectors.
struct SettingsForm<Content: View>: View {
    private struct AlignedRow: LabeledContentStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 12) {
                configuration.label
                Spacer(minLength: 0)
                configuration.content
            }
        }
    }

    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20, content: content)
                .labeledContentStyle(AlignedRow())
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.vertical, 20)
        }
    }
}

struct SettingsGroup<Header: View, Content: View>: View {
    let header: Header
    let content: Content

    init(@ViewBuilder _ content: () -> Content, @ViewBuilder header: () -> Header) {
        self.header = header()
        self.content = content()
    }

    init(@ViewBuilder _ content: () -> Content) where Header == EmptyView {
        self.init(content, header: { EmptyView() })
    }

    init(_ title: String, @ViewBuilder content: () -> Content) where Header == Text {
        self.init(content, header: { Text(title) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header.font(.system(size: 14, weight: .semibold)).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 10) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 13)
                .settingsSurface()
        }
    }
}

struct SettingsPicker<Selection: Hashable, Content: View>: View {
    let title: String
    @Binding var selection: Selection
    let content: Content

    init(_ title: String, selection: Binding<Selection>, @ViewBuilder content: () -> Content) {
        self.title = title
        self._selection = selection
        self.content = content()
    }

    var body: some View {
        LabeledContent(title) {
            Picker(title, selection: $selection) { content }
                .labelsHidden()
                .lineLimit(1)
                .frame(maxWidth: 252, alignment: .trailing)
        }
        .frame(minHeight: 30)
    }
}

struct SettingsToggle: View {
    let title: String
    @Binding var isOn: Bool

    init(_ title: String, isOn: Binding<Bool>) {
        self.title = title
        self._isOn = isOn
    }

    var body: some View {
        LabeledContent(title) { Toggle(title, isOn: $isOn).labelsHidden().toggleStyle(.switch) }
            .frame(minHeight: 30)
    }
}

struct SettingsTextField: View {
    let title: String
    @Binding var text: String

    init(_ title: String, text: Binding<String>) {
        self.title = title
        self._text = text
    }

    var body: some View {
        HStack(spacing: 16) {
            Text(title).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            TextField("", text: $text).accessibilityLabel(title)
                .textFieldStyle(.roundedBorder).labelsHidden()
                .frame(minWidth: 168, maxWidth: 350)
                .layoutPriority(1)
        }
        .frame(minHeight: 30)
    }
}
