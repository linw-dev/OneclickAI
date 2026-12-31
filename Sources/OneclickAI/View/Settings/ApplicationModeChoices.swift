import SwiftUI

/// The highlight always shows the effective action. Picking it explicitly
/// pins it to this app, even if it currently matches the global default.
struct ApplicationModeChoices: View {
    @Binding var handling: AIResultHandlingAppOption
    let globalMode: AIResultHandlingMode
    let compact: Bool

    @FocusState private var focused: AIResultHandlingMode?
    private let modes: [AIResultHandlingMode] = [.showFloatingPanel, .replaceSelection, .appendAfterSelection, .copyResult]
    private var selected: AIResultHandlingMode { handling.resolvedMode ?? globalMode }

    private var followsGlobal: Binding<Bool> {
        Binding(get: { handling == .followGlobal }, set: { handling = $0 ? .followGlobal : globalMode.explicitOption })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            HStack {
                Text(tr("完成后")).font(.system(size: 14, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Toggle(tr("跟随全局"), isOn: followsGlobal)
                    .toggleStyle(.switch).controlSize(.small)
                    .font(.system(size: 12))
                    .help(AIResultHandlingAppOption.followGlobal.title(globalMode: globalMode))
            }
            .padding(.horizontal, 2)

            VStack(spacing: compact ? 7 : 10) {
                HStack(spacing: compact ? 11 : 14) {
                    ForEach(modes) { mode in
                        choice(mode)
                    }
                }
                Divider()
                Text(selected.explanation)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, compact ? 12 : 15)
            .padding(.top, compact ? 12 : 16)
            .padding(.bottom, compact ? 9 : 12)
            .background(Color.settingsSurface, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.primary.opacity(0.085)))
        }
    }

    private func choice(_ mode: AIResultHandlingMode) -> some View {
        let active = mode == selected
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return Button {
            handling = mode.explicitOption
        } label: {
            VStack(spacing: compact ? 7 : 10) {
                Group {
                    if mode == .copyResult {
                        Image(systemName: "doc.on.doc").font(.title2)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color.accentColor.opacity(0.09))
                    } else { ActionIllustration(mode: mode) }
                }
                    .frame(height: compact ? 51 : 69)
                    .clipShape(shape)
                    .overlay(shape.inset(by: -3).strokeBorder(active ? Color.accentColor : .clear, lineWidth: 2))
                    .accessibilityHidden(true)
                Text(mode.choiceTitle)
                    .font(.system(size: compact ? 12 : 13, weight: active ? .semibold : .regular))
                    .foregroundStyle(active ? Color.accentColor : .primary)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(mode.explanation)
        .accessibilityAddTraits(active ? .isSelected : [])
        .focused($focused, equals: mode)
        .onMoveCommand { direction in
            guard direction == .left || direction == .right, let index = modes.firstIndex(of: mode) else { return }
            let next = index + (direction == .left ? -1 : 1)
            guard modes.indices.contains(next) else { return }
            focused = modes[next]
            handling = modes[next].explicitOption
        }
    }
}

private extension AIResultHandlingMode {
    var explicitOption: AIResultHandlingAppOption {
        switch self {
        case .showFloatingPanel: .showFloatingPanel
        case .replaceSelection: .replaceSelection
        case .appendAfterSelection: .appendAfterSelection
        case .copyResult: .copyResult
        }
    }

    var choiceTitle: String {
        switch self {
        case .showFloatingPanel: tr("仅预览")
        case .replaceSelection: tr("替换原文")
        case .copyResult: tr("复制")
        case .appendAfterSelection: tr("增添")
        }
    }

    var explanation: String {
        switch self {
        case .showFloatingPanel: tr("在浮窗中查看结果，原文保持不变。")
        case .replaceSelection: tr("自动用结果替换选中的文字。")
        case .appendAfterSelection: tr("保留原文，在下一行增添结果。")
        case .copyResult: tr("复制写回内容，保留原文。")
        }
    }
}

private struct ActionIllustration: View {
    let mode: AIResultHandlingMode

    var body: some View {
        GeometryReader { proxy in
            let scale = min(proxy.size.width / 108, proxy.size.height / 70)
            ZStack {
                FusionWallpaper()
                    .overlay {
                        if mode != .showFloatingPanel {
                            LinearGradient(colors: mode == .replaceSelection ? [.mint, .teal] : [.purple, .indigo],
                                           startPoint: .topLeading, endPoint: .bottomTrailing)
                                .opacity(0.56)
                        }
                    }
                document
                    .frame(width: 108, height: 70)
                    .scaleEffect(scale)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    private var document: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 2) {
                Circle().fill(.red).frame(width: 4, height: 4)
                Circle().fill(.yellow).frame(width: 4, height: 4)
                Circle().fill(.green).frame(width: 4, height: 4)
            }
            .padding(4)
            Divider()
            VStack(alignment: .leading, spacing: 2) {
                if mode != .replaceSelection {
                    Text(verbatim: "Machine learning")
                        .background(mode == .showFloatingPanel ? Color.blue.opacity(0.28) : .clear)
                }
                if mode != .showFloatingPanel {
                    HStack(spacing: 1) {
                        Text(verbatim: "机器学习")
                        if mode == .appendAfterSelection { Color.blue.frame(width: 1, height: 9) }
                    }
                }
            }
            .padding(4)
            Spacer(minLength: 0)
        }
        .font(.system(size: 8, weight: .medium))
        .frame(width: 82, height: 55)
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 5))
        .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
        .overlay(alignment: .bottomTrailing) {
            if mode == .showFloatingPanel {
                HStack(spacing: 5) {
                    Image(systemName: "character.bubble")
                    Text(verbatim: "机器学习")
                    Image(systemName: "ellipsis")
                }
                .font(.system(size: 8, weight: .medium))
                .padding(.horizontal, 6).frame(height: 19)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
                .offset(x: 6, y: -2)
            }
        }
    }
}
