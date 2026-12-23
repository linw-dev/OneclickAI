import AppKit
import SwiftUI

struct ActionRailButtonView: View {
    let characters: [String]
    let width: CGFloat
    let accented: Bool
    let enabled: Bool
    let action: () -> Void
    let selectionNamespace: Namespace.ID
    let onHoverChanged: (Bool) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewState private var isHovered = false

    private var buttonHeight: CGFloat {
        max(
            CGFloat(max(characters.count, 2)) * ResultPanelState.actionRailButtonLineHeight + ResultPanelState.actionRailButtonVerticalInset,
            ResultPanelState.actionRailButtonMinHeight
        )
    }

    var body: some View {
        let buttonShape = RoundedRectangle(cornerRadius: ResultPanelState.actionButtonCornerRadius, style: .continuous)

        Button(action: action) {
            VStack(spacing: 1) {
                ForEach(Array(characters.enumerated()), id: \.offset) { _, character in
                    Text(character)
                        .font(.system(size: 11.5, weight: accented ? .semibold : .medium))
                        .foregroundStyle(textColor)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(width: width)
            .frame(minHeight: buttonHeight)
            .padding(.vertical, 2)
            .contentShape(buttonShape)
            .background {
                buttonBackgroundLayer
                    .allowsHitTesting(false)
            }
            .overlay {
                buttonBorderLayer
                    .allowsHitTesting(false)
            }
            .shadow(color: accented ? Color.accentColor.opacity(isHovered ? 0.14 : 0.08) : .clear, radius: 6, y: 2)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.5)
        .scaleEffect(isHovered && enabled && !reduceMotion ? 1.015 : 1)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.14), value: isHovered)
        .onHover { hovered in
            isHovered = hovered
            onHoverChanged(hovered)
        }
        .contentShape(buttonShape)
    }

    @ViewBuilder
    private var buttonBackgroundLayer: some View {
        let shape = RoundedRectangle(cornerRadius: ResultPanelState.actionButtonCornerRadius, style: .continuous)

        shape
            .fill(
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.07),
                        Color.white.opacity(0.035),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay {
                if accented {
                    shape
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.accentColor.opacity(enabled ? (isHovered ? 0.34 : 0.24) : 0.12),
                                    Color.accentColor.opacity(enabled ? (isHovered ? 0.22 : 0.14) : 0.08),
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .matchedGeometryEffect(
                            id: "actionRailSelectionBackground",
                            in: selectionNamespace,
                            properties: .frame,
                            anchor: .center,
                            isSource: accented
                        )
                }
            }
    }

    @ViewBuilder
    private var buttonBorderLayer: some View {
        let shape = RoundedRectangle(cornerRadius: ResultPanelState.actionButtonCornerRadius, style: .continuous)

        shape
            .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6)
            .overlay {
                if accented {
                    shape
                        .strokeBorder(Color.white.opacity(isHovered ? 0.26 : 0.18), lineWidth: 0.7)
                        .matchedGeometryEffect(
                            id: "actionRailSelectionBorder",
                            in: selectionNamespace,
                            properties: .frame,
                            anchor: .center,
                            isSource: accented
                        )
                }
            }
    }

    private var buttonBorderColor: Color {
        if accented {
            return Color.white.opacity(isHovered ? 0.26 : 0.18)
        }
        return Color.white.opacity(isHovered ? 0.16 : 0.08)
    }

    private var textColor: Color {
        if accented {
            return enabled ? Color.white.opacity(0.96) : Color.white.opacity(0.58)
        }
        return enabled ? Color.primary.opacity(isHovered ? 0.96 : 0.88) : Color.secondary.opacity(0.72)
    }
}

struct HorizontalActionButtonView: View {
    let title: String
    let accented: Bool
    let enabled: Bool
    let action: () -> Void
    let selectionNamespace: Namespace.ID
    let onHoverChanged: (Bool) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewState private var isHovered = false

    private var buttonShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: ResultPanelState.horizontalActionButtonCornerRadius, style: .continuous)
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: accented ? .semibold : .medium))
                .foregroundStyle(textColor)
                .lineLimit(1)
                .padding(.horizontal, 9)
                .frame(height: ResultPanelState.horizontalActionButtonHeight)
                .contentShape(buttonShape)
                .background {
                    backgroundLayer
                        .allowsHitTesting(false)
                }
                .overlay {
                    borderLayer
                        .allowsHitTesting(false)
                }
                .shadow(color: accented ? Color.accentColor.opacity(isHovered ? 0.12 : 0.08) : .clear, radius: 5, y: 1.5)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.5)
        .scaleEffect(isHovered && enabled && !reduceMotion ? 1.01 : 1)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.14), value: isHovered)
        .onHover { hovered in
            isHovered = hovered
            onHoverChanged(hovered)
        }
        .contentShape(buttonShape)
    }

    @ViewBuilder
    private var backgroundLayer: some View {
        buttonShape
            .fill(
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.07),
                        Color.white.opacity(0.035),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay {
                if accented {
                    buttonShape
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.accentColor.opacity(enabled ? (isHovered ? 0.34 : 0.24) : 0.12),
                                    Color.accentColor.opacity(enabled ? (isHovered ? 0.22 : 0.14) : 0.08),
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .matchedGeometryEffect(
                            id: "horizontalActionBarSelectionBackground",
                            in: selectionNamespace,
                            properties: .frame,
                            anchor: .center,
                            isSource: accented
                        )
                }
            }
    }

    @ViewBuilder
    private var borderLayer: some View {
        buttonShape
            .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6)
            .overlay {
                if accented {
                    buttonShape
                        .strokeBorder(Color.white.opacity(isHovered ? 0.24 : 0.16), lineWidth: 0.7)
                        .matchedGeometryEffect(
                            id: "horizontalActionBarSelectionBorder",
                            in: selectionNamespace,
                            properties: .frame,
                            anchor: .center,
                            isSource: accented
                        )
                }
            }
    }

    private var textColor: Color {
        if accented {
            return enabled ? Color.white.opacity(0.96) : Color.white.opacity(0.58)
        }
        return enabled ? Color.primary.opacity(isHovered ? 0.96 : 0.88) : Color.secondary.opacity(0.72)
    }
}
