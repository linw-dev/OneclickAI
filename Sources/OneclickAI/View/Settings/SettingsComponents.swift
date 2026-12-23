import SwiftUI

enum SettingsSidebarMetrics {
    static let sectionSpacing: CGFloat = 12
    static let controlRowSpacing: CGFloat = 10
    static let outerHorizontalPadding: CGFloat = 10
    static let rowHorizontalPadding: CGFloat = 10
    static let rowVerticalPadding: CGFloat = 8
    static let rowCornerRadius: CGFloat = 12
    static let listRowHorizontalInset: CGFloat = 6
    static let listRowVerticalInset: CGFloat = 4
}

struct SettingsSidebarSelectableContainer<Content: View>: View {
    let isSelected: Bool
    let isHovered: Bool
    var isDragging = false
    @ViewBuilder let content: () -> Content

    private var backgroundFill: Color {
        if isDragging {
            return Color.accentColor.opacity(0.22)
        }
        if isSelected {
            return Color.accentColor.opacity(0.16)
        }
        if isHovered {
            return Color.accentColor.opacity(0.09)
        }
        return Color.clear
    }

    private var strokeColor: Color {
        if isDragging {
            return Color.accentColor.opacity(0.92)
        }
        if isSelected {
            return Color.accentColor.opacity(0.50)
        }
        if isHovered {
            return Color.accentColor.opacity(0.28)
        }
        return Color.secondary.opacity(0.14)
    }

    private var strokeLineWidth: CGFloat {
        if isDragging {
            return 1.25
        }
        if isSelected {
            return 1.1
        }
        return 1
    }

    var body: some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, SettingsSidebarMetrics.rowHorizontalPadding)
            .padding(.vertical, SettingsSidebarMetrics.rowVerticalPadding)
            .background(
                RoundedRectangle(cornerRadius: SettingsSidebarMetrics.rowCornerRadius, style: .continuous)
                    .fill(backgroundFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: SettingsSidebarMetrics.rowCornerRadius, style: .continuous)
                    .stroke(
                        strokeColor,
                        style: StrokeStyle(lineWidth: strokeLineWidth, dash: isDragging ? [5, 4] : [])
                    )
            )
            .shadow(
                color: isDragging ? Color.accentColor.opacity(0.16) : .clear,
                radius: isDragging ? 8 : 0,
                y: isDragging ? 3 : 0
            )
            .scaleEffect(isDragging ? 0.985 : 1)
            .contentShape(RoundedRectangle(cornerRadius: SettingsSidebarMetrics.rowCornerRadius, style: .continuous))
            .animation(.easeInOut(duration: 0.14), value: isHovered)
            .animation(.easeInOut(duration: 0.14), value: isSelected)
            .animation(.easeInOut(duration: 0.14), value: isDragging)
            .listRowInsets(
                EdgeInsets(
                    top: SettingsSidebarMetrics.listRowVerticalInset,
                    leading: SettingsSidebarMetrics.listRowHorizontalInset,
                    bottom: SettingsSidebarMetrics.listRowVerticalInset,
                    trailing: SettingsSidebarMetrics.listRowHorizontalInset
                )
            )
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}

struct SettingsSidebarSearchField: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, SettingsSidebarMetrics.rowHorizontalPadding)
        .padding(.vertical, SettingsSidebarMetrics.rowVerticalPadding)
        .background(
            RoundedRectangle(cornerRadius: SettingsSidebarMetrics.rowCornerRadius, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: SettingsSidebarMetrics.rowCornerRadius, style: .continuous)
                .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
        )
        .padding(.horizontal, SettingsSidebarMetrics.outerHorizontalPadding)
    }
}

struct SettingsRuleCard<Content: View>: View {
    var isError = false
    @ViewBuilder let content: () -> Content

    private var strokeColor: Color {
        isError ? Color.red.opacity(0.42) : Color.secondary.opacity(0.12)
    }

    private var fillColor: Color {
        isError ? Color.red.opacity(0.045) : Color(nsColor: .controlBackgroundColor)
    }

    var body: some View {
        content()
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(fillColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(strokeColor, lineWidth: isError ? 1.1 : 1)
            )
    }
}

struct SettingsSectionActionHeader: View {
    let title: String
    var buttonSystemImage = "plus"
    var buttonHelp: String
    var disabledButtonHelp: String? = nil
    var isButtonEnabled = true
    let action: () -> Void

    private enum Layout {
        static let rowHeight: CGFloat = 22
    }

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(title)
                .lineLimit(1)

            Spacer(minLength: 8)

            SettingsSectionActionButton(
                systemImage: buttonSystemImage,
                helpText: resolvedButtonHelp,
                isEnabled: isButtonEnabled,
                action: action
            )
        }
        .frame(minHeight: Layout.rowHeight, alignment: .center)
        .textCase(nil)
    }

    private var resolvedButtonHelp: String {
        if isButtonEnabled {
            return buttonHelp
        }
        return disabledButtonHelp ?? buttonHelp
    }
}

private struct SettingsSectionActionButton: View {
    let systemImage: String
    let helpText: String
    let isEnabled: Bool
    let action: () -> Void

    @ViewState private var isHovered = false

    private enum Layout {
        static let size: CGFloat = 20
        static let cornerRadius: CGFloat = 6.5
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: Layout.size, height: Layout.size)
                .contentShape(RoundedRectangle(cornerRadius: Layout.cornerRadius, style: .continuous))
        }
        .buttonStyle(SettingsSectionActionButtonStyle(isHovered: isHovered))
        .disabled(!isEnabled)
        .help(helpText)
        .onHover { hovering in
            guard isEnabled else {
                isHovered = false
                return
            }
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
    }
}

private struct SettingsSectionActionButtonStyle: ButtonStyle {
    let isHovered: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(foregroundColor(isPressed: configuration.isPressed))
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(backgroundColor(isPressed: configuration.isPressed))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(borderColor(isPressed: configuration.isPressed), lineWidth: borderWidth)
            )
            .scaleEffect(configuration.isPressed && isEnabled ? 0.96 : 1)
            .opacity(isEnabled ? 1 : 0.55)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.12), value: isHovered)
    }

    private var borderWidth: CGFloat {
        isEnabled && isHovered ? 0.9 : 0.7
    }

    private func foregroundColor(isPressed: Bool) -> Color {
        guard isEnabled else { return .secondary.opacity(0.75) }
        if isPressed {
            return Color(nsColor: .controlAccentColor).opacity(0.92)
        }
        if isHovered {
            return Color(nsColor: .controlAccentColor).opacity(0.84)
        }
        return .secondary
    }

    private func backgroundColor(isPressed: Bool) -> Color {
        guard isEnabled else { return Color.secondary.opacity(0.035) }
        if isPressed {
            return Color(nsColor: .controlAccentColor).opacity(0.16)
        }
        if isHovered {
            return Color(nsColor: .controlAccentColor).opacity(0.10)
        }
        return Color.secondary.opacity(0.05)
    }

    private func borderColor(isPressed: Bool) -> Color {
        guard isEnabled else { return Color.secondary.opacity(0.075) }
        if isPressed {
            return Color(nsColor: .controlAccentColor).opacity(0.28)
        }
        if isHovered {
            return Color(nsColor: .controlAccentColor).opacity(0.20)
        }
        return Color.secondary.opacity(0.10)
    }
}

struct SettingsEmptyStateView: View {
    let title: String
    let systemImage: String
    let message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 26))
                .foregroundStyle(.secondary)
            Text(title)
                .font(.headline)
            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
