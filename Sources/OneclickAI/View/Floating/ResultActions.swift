import SwiftUI

/// The sidebar stacks complete commands, so English words and Chinese
/// phrases stay readable at the same heights used to position the panel.
struct ResultActionButton: View {
    let title: String
    var prominent = false
    let inColumn: Bool
    var horizontalWidth: CGFloat?
    let enabled: Bool
    let action: () -> Void

    @ViewState private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: inColumn ? 11.5 : 12, weight: prominent ? .semibold : .medium))
                .multilineTextAlignment(.center)
                .lineLimit(inColumn ? 2 : 1)
                .minimumScaleFactor(0.9)
                .padding(.horizontal, inColumn ? 3 : 9)
                .frame(width: inColumn ? ResultPanelState.actionRailButtonWidth : horizontalWidth,
                       height: inColumn ? ResultPanelState.actionRailButtonHeight : ResultPanelState.horizontalActionButtonHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(PanelButtonStyle(prominent: prominent, hovering: hovering))
        .disabled(!enabled)
        .onHover { hovering = $0 }
    }

    private struct PanelButtonStyle: ButtonStyle {
        let prominent: Bool
        let hovering: Bool
        @Environment(\.isEnabled) private var enabled
        @Environment(\.colorSchemeContrast) private var contrast

        func makeBody(configuration: Configuration) -> some View {
            let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
            let pressed = configuration.isPressed
            configuration.label
                .foregroundStyle(prominent && enabled ? Color.white : .primary)
                .background {
                    if prominent && enabled {
                        shape.fill(Color.accentColor)
                            .overlay(shape.fill(Color.black.opacity(pressed ? 0.3 : hovering ? 0.15 : 0.07)))
                    } else {
                        shape.fill(Color.primary.opacity(pressed ? 0.18 : hovering ? 0.12 : 0.06))
                    }
                }
                .overlay(shape.strokeBorder(Color.primary.opacity(contrast == .increased ? 0.45 : 0.08)))
                .opacity(enabled ? 1 : 0.47)
        }
    }
}
