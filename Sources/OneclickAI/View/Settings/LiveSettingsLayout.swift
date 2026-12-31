import SwiftUI

/// Editing stays independent of the sample. Narrow windows use one scroll view
/// so the preview can never squeeze a picker or the shortcut recorder.
struct LiveSettingsLayout<Controls: View, Preview: View>: View {
    @ViewBuilder let controls: () -> Controls
    @ViewBuilder let preview: () -> Preview
    @ViewState private var expanded = true

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            if size.width >= 800 {
                HStack(alignment: .top, spacing: 18) {
                    ScrollView {
                        form.padding(.vertical, 18).padding(.trailing, 4)
                    }
                    .frame(width: min(500, max(352, ((size.width - 66) * 0.41).rounded())))
                    scene(stacked: false).padding(.vertical, 18)
                }
                .padding(.horizontal, 24)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Button { expanded.toggle() } label: {
                            HStack {
                                Label(tr("本地预览"), systemImage: "rectangle.on.rectangle")
                                    .font(.system(size: 14, weight: .semibold))
                                Spacer()
                                if expanded { privacyHint }
                                Image(systemName: expanded ? "chevron.up" : "chevron.down")
                                    .foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityValue(expanded ? tr("已展开") : tr("已收起"))
                        if expanded {
                            scene(stacked: true).frame(height: min(475, max(316, size.height - 140)))
                        }
                        form
                    }
                    .padding(.horizontal, 24).padding(.vertical, 16)
                }
            }
        }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 18, content: controls)
            .labeledContentStyle(InspectorRow())
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private struct InspectorRow: LabeledContentStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 8) {
                configuration.label.layoutPriority(1)
                Spacer(minLength: 0)
                configuration.content.fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    private var privacyHint: some View {
        Label(tr("本地示例，不读取选区、不发送请求"), systemImage: "lock")
            .font(.system(size: 12, weight: .medium))
            .lineLimit(1).minimumScaleFactor(0.85)
    }

    private func scene(stacked: Bool) -> some View {
        GeometryReader { proxy in
            let compact = proxy.size.height < 480
            VStack(spacing: compact ? 6 : 12) {
                preview()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if !stacked {
                    privacyHint
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(.regularMaterial, in: Capsule())
                }
            }
            .padding(.vertical, compact ? 9 : 22)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .background { FusionWallpaper() }
        .clipShape(RoundedRectangle(cornerRadius: 21, style: .continuous))
    }
}

struct LivePreviewTabs<Value: Hashable>: View {
    @Binding var selection: Value
    let items: [(Value, String)]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.0) { item, title in
                let active = selection == item
                Button { selection = item } label: {
                    Text(title)
                        .font(.system(size: 13, weight: active ? .semibold : .medium))
                        .lineLimit(1).minimumScaleFactor(0.86)
                        .frame(minWidth: 76, minHeight: 30)
                        .padding(.horizontal, 8)
                        .background(active ? Color.settingsSurface : .clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(3)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.white.opacity(0.45)))
        .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
    }
}

/// Shared control for the color scheme and the result action dock.
struct SettingsVisualChoice<Thumbnail: View>: View {
    let title: String
    let selected: Bool
    let choose: () -> Void
    @ViewBuilder let thumbnail: () -> Thumbnail

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Button(action: choose) {
            VStack(spacing: 7) {
                thumbnail()
                    .frame(maxWidth: .infinity)
                    .frame(height: 68)
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(selected ? Color.settingsAccent : .settingsLine,
                                                lineWidth: selected ? 2 : 1))
                    .overlay(alignment: .topTrailing) {
                        if selected {
                            Image(systemName: "checkmark.circle.fill")
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, Color.settingsAccent)
                                .font(.system(size: 17, weight: .semibold))
                                .background(.white, in: Circle())
                                .offset(x: 3, y: -3)
                        }
                    }
                    .accessibilityHidden(true)
                Text(title).font(.system(size: 13, weight: .medium))
                    .foregroundStyle(selected ? Color.settingsAccent : .primary)
                    .lineLimit(1).minimumScaleFactor(0.84)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct LiveSettingsGroup<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 15, weight: .semibold)).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 9, content: content)
                .font(.system(size: 14))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 14).padding(.vertical, 12)
                .settingsSurface()
        }
    }
}
