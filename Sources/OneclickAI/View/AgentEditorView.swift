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
            Section("基础信息") {
                TextField("Agent 名称", text: $draft.name)

                HStack(spacing: 10) {
                    TextField("Agent 图标（1-2 个字符或 Emoji）", text: iconBinding)
                    AgentIconBadgeView(imageData: draft.iconImagePNGData, text: draft.resolvedIconText, size: 34)
                }

                HStack(spacing: 10) {
                    Button("上传 PNG 图标") {
                        isImportingPNGIcon = true
                    }

                    if draft.hasCustomImageIcon {
                        Button("移除图片", role: .destructive) {
                            draft.iconImagePNGData = nil
                        }
                    }
                }

                Text("示例：译、润、总、码、✨、🌐。上传 PNG 后将优先显示图片；留空时会自动使用默认或名称首字符。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("系统 Prompt") {
                TextEditor(text: $draft.systemPrompt)
                    .font(.system(.body, design: .monospaced))
                    .frame(minHeight: 260)
            }

            if showsDefaultModelParameters {
                Section("默认模型参数") {
                    Toggle("启用温度参数", isOn: $draft.temperatureEnabled)

                    HStack(alignment: .center, spacing: 12) {
                        Text("温度")
                            .frame(width: 48, alignment: .leading)

                        Slider(value: $draft.temperature, in: 0 ... 2, step: 0.1)
                            .disabled(!draft.temperatureEnabled)

                        Text(draft.temperature.formatted(.number.precision(.fractionLength(1))))
                            .foregroundStyle(draft.temperatureEnabled ? .secondary : .tertiary)
                            .monospacedDigit()
                            .frame(width: 36, alignment: .trailing)
                    }
                    .opacity(draft.temperatureEnabled ? 1 : 0.5)

                    Toggle("启用最大 Token 参数", isOn: $draft.maxTokensEnabled)

                    Stepper(value: $draft.maxTokens, in: 128 ... 8192, step: 128) {
                        HStack {
                            Text("最大 Token")
                            Spacer()
                            Text("\(draft.maxTokens)")
                                .foregroundStyle(draft.maxTokensEnabled ? .secondary : .tertiary)
                                .monospacedDigit()
                        }
                    }
                    .disabled(!draft.maxTokensEnabled)
                    .opacity(draft.maxTokensEnabled ? 1 : 0.5)

                    Text("这里的值会作为 Agent 的默认参数；若在下方按供应商单独覆盖，则会以供应商覆盖值为准。关闭后，请求体中不会携带对应参数。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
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
                .fill(Color.accentColor.opacity(0.12))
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
            return String(localized: "agent.name.required", bundle: .oneclick) + "，" + String(localized: "agent.prompt.required", bundle: .oneclick)
        } else if isNameEmpty {
            return String(localized: "agent.name.required", bundle: .oneclick)
        } else if isPromptEmpty {
            return String(localized: "agent.prompt.required", bundle: .oneclick)
        }
        return nil
    }

    var body: some View {
        VStack(spacing: 16) {
            Form {
                AgentFormSections(draft: $draft)
            }
            .formStyle(.grouped)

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
                Button("取消") { dismiss() }
                Button("保存") {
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
