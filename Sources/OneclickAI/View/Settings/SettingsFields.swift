import SwiftUI

enum SettingsFieldMetrics {
    static let height: CGFloat = 34
    static let searchHeight: CGFloat = 32
    static let labelWidth: CGFloat = 140
    static let gap: CGFloat = 14
    static let numberWidth: CGFloat = 112
}

/// Align the label with the first control, even when guidance wraps underneath.
struct SettingsFieldRow<Content: View>: View {
    let title: String
    let symbol: String?
    let content: Content

    init(_ title: String, symbol: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.symbol = symbol
        self.content = content()
    }

    var body: some View {
        HStack(alignment: .top, spacing: SettingsFieldMetrics.gap) {
            HStack(spacing: 9) {
                if let symbol {
                    Image(systemName: symbol).foregroundStyle(Color.settingsMuted)
                        .frame(width: 18).accessibilityHidden(true)
                }
                Text(title).font(.system(size: 13, weight: .medium))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: SettingsFieldMetrics.labelWidth, alignment: .leading)
            .frame(minHeight: SettingsFieldMetrics.height)
            VStack(alignment: .leading, spacing: 6) { content }
                .frame(maxWidth: .infinity, minHeight: SettingsFieldMetrics.height, alignment: .leading)
        }
    }
}

struct SettingsTextField: View {
    let title: String
    @Binding var text: String
    let prompt: String

    init(_ title: String, text: Binding<String>, prompt: String = "") {
        self.title = title
        self._text = text
        self.prompt = prompt
    }

    var body: some View {
        SettingsFieldRow(title) {
            TextField(title, text: $text, prompt: Text(prompt).foregroundColor(.secondary))
                .accessibilityLabel(title)
                .settingsInput()
        }
    }
}

extension View {
    /// Keep the native field editor responsible for selection, IME and secure entry.
    func settingsInput(invalid: Bool = false, focus: FocusState<Bool>.Binding? = nil) -> some View {
        textFieldStyle(.plain)
            .modifier(SettingsInputStyle(externalFocus: focus, invalid: invalid))
    }

    func settingsEditor() -> some View {
        modifier(SettingsInputStyle(multiline: true))
    }

    /// TextKit panes already provide their own textContainerInset.
    func settingsPane() -> some View {
        modifier(SettingsFieldSurface())
    }

    func settingsSearch(focus: FocusState<Bool>.Binding) -> some View {
        padding(.horizontal, 10)
            .frame(minHeight: SettingsFieldMetrics.searchHeight)
            .modifier(SettingsFieldSurface(focus: focus))
    }
}

private struct SettingsInputStyle: ViewModifier {
    var externalFocus: FocusState<Bool>.Binding?
    var invalid = false
    var multiline = false
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        let focus = externalFocus ?? $focused
        content
            .focused(focus)
            .padding(.horizontal, multiline ? 6 : 10)
            .padding(.vertical, multiline ? 9 : 0)
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: SettingsFieldMetrics.height, alignment: .leading)
            .modifier(SettingsFieldSurface(focus: focus, invalid: invalid))
    }
}

private struct SettingsFieldSurface: ViewModifier {
    var focus: FocusState<Bool>.Binding?
    var invalid = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorSchemeContrast) private var contrast
    @ViewState private var hovered = false

    private var active: Bool { enabled && focus?.wrappedValue == true }

    private var stroke: Color {
        if active { return .settingsAccent }
        if enabled && invalid { return .orange }
        if contrast == .increased { return .primary.opacity(0.68) }
        return .primary.opacity(enabled && hovered ? 0.32 : 0.17)
    }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        content
            .background {
                // Only the padding belongs to this gesture. Leave the editor's
                // own clicks, double clicks and selection drags untouched.
                shape.fill(enabled ? Color(nsColor: .textBackgroundColor) : Color.settingsCanvas)
                    .contentShape(Rectangle())
                    .onTapGesture { if enabled { focus?.wrappedValue = true } }
                    .allowsHitTesting(focus != nil && enabled)
            }
            .overlay {
                shape.strokeBorder(stroke, lineWidth: active ? 2 : 1)
                    .allowsHitTesting(false)
            }
            .onHover { hovered = $0 }
    }
}
