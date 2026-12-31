import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct AgentFormSections: View {
    @Binding var draft: AIAgent
    var showsDefaultModelParameters = true
    @ViewState private var isImportingPNGIcon = false

    private var iconBinding: Binding<String> {
        Binding(
            get: { draft.iconText },
            set: { draft.iconText = AIAgent.sanitizedIconText($0) }
        )
    }

    var body: some View {
        Group {
            SettingsGroup(tr("基础信息")) {
                SettingsTextField(tr("Agent 名称"), text: $draft.name)

                Divider()
                iconRow
            }

            SettingsGroup(tr("系统 Prompt")) {
                TextEditor(text: $draft.systemPrompt)
                    .font(.system(.body, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 260)
                    .settingsEditor()
            }

            if showsDefaultModelParameters {
                SettingsGroup(tr("默认模型参数")) {
                    SettingsToggle(tr("启用温度参数"), isOn: $draft.temperatureEnabled)

                    HStack(alignment: .center, spacing: 12) {
                        Text(tr("温度"))
                            .frame(width: 48, alignment: .leading)

                        Slider(value: $draft.temperature, in: 0 ... 2, step: 0.1)
                            .disabled(!draft.temperatureEnabled)

                        Text(draft.temperature.formatted(.number.precision(.fractionLength(1))))
                            .foregroundStyle(draft.temperatureEnabled ? .secondary : .tertiary)
                            .monospacedDigit()
                            .frame(width: 36, alignment: .trailing)
                    }
                    .opacity(draft.temperatureEnabled ? 1 : 0.5)

                    SettingsToggle(tr("启用最大 Token 参数"), isOn: $draft.maxTokensEnabled)

                    Stepper(value: $draft.maxTokens, in: 128 ... 8192, step: 128) {
                        HStack {
                            Text(tr("最大 Token"))
                            Spacer()
                            Text("\(draft.maxTokens)")
                                .foregroundStyle(draft.maxTokensEnabled ? .secondary : .tertiary)
                                .monospacedDigit()
                        }
                    }
                    .disabled(!draft.maxTokensEnabled)
                    .opacity(draft.maxTokensEnabled ? 1 : 0.5)

                    Text(tr("这里的值会作为 Agent 的默认参数；若在下方按供应商单独覆盖，则会以供应商覆盖值为准。关闭后，请求体中不会携带对应参数。"))
                        .font(.system(size: 12))
                        .foregroundStyle(Color.settingsMuted)
                }
            }
        }
        .fileImporter(
            isPresented: $isImportingPNGIcon,
            allowedContentTypes: [.png],
            allowsMultipleSelection: false
        ) { result in
            guard case let .success(urls) = result, let url = urls.first else { return }
            let accessing = url.startAccessingSecurityScopedResource()
            defer {
                if accessing {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            if let data = try? Data(contentsOf: url), NSImage(data: data) != nil {
                draft.iconImagePNGData = data
            }
        }
    }

    private var iconRow: some View {
        let title = tr("Agent 图标（1-2 个字符或 Emoji）")
        return SettingsFieldRow(tr("Agent 图标")) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    TextField("", text: iconBinding)
                        .accessibilityLabel(title)
                        .settingsInput().help(title)
                        .frame(width: 84)
                    AgentIconBadgeView(imageData: draft.iconImagePNGData, text: draft.resolvedIconText, size: 32)
                    Button(tr("上传 PNG 图标")) { isImportingPNGIcon = true }
                    if draft.hasCustomImageIcon {
                        Button(tr("移除图片"), role: .destructive) { draft.iconImagePNGData = nil }
                    }
                }
                .buttonStyle(SettingsActionStyle())
                Text(tr("输入 1–2 个字符或表情，留空使用默认图标或名称首字。上传的 PNG 优先显示。"))
                    .font(.system(size: 12))
                    .foregroundStyle(Color.settingsMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct AgentIconBadgeView: View {
    let imageData: Data?
    let text: String
    var size: CGFloat = 34

    var body: some View {
        Group {
            if let imageData, let nsImage = NSImage(data: imageData) {
                Image(nsImage: nsImage)
                    .resizable()
                    .scaledToFill()
            } else {
                Text(text)
                    .font(.system(size: size * 0.45, weight: .bold))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
        .background(
            RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                .fill(Color.settingsSelection)
        )
    }
}

struct AgentEditorView: View {
    @Environment(\.dismiss) private var dismiss

    @ViewState private var draft: AIAgent
    let onSave: (AIAgent) -> Void

    init(agent: AIAgent, onSave: @escaping (AIAgent) -> Void) {
        _draft = ViewState(initialValue: agent)
        self.onSave = onSave
    }

    private var isNameEmpty: Bool {
        draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var isPromptEmpty: Bool {
        draft.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var validationMessage: String? {
        if isNameEmpty && isPromptEmpty {
            return tr("请输入 Agent 名称和系统提示词")
        } else if isNameEmpty {
            return tr("agent.name.required")
        } else if isPromptEmpty {
            return tr("agent.prompt.required")
        }
        return nil
    }

    var body: some View {
        VStack(spacing: 16) {
            SettingsForm {
                AgentFormSections(draft: $draft)
            }

            if let validationMessage {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                    Text(validationMessage)
                        .font(.callout)
                        .foregroundStyle(.red)
                    Spacer()
                }
                .padding(.horizontal, 20)
            }

            HStack {
                Spacer()
                Button(tr("取消")) { dismiss() }
                Button(tr("保存")) {
                    onSave(draft)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(isNameEmpty || isPromptEmpty)
            }
        }
        .padding(20)
        .frame(width: 640, height: 560)
    }
}
