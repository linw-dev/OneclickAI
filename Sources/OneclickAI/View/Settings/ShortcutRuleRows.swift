import KeyboardShortcuts
import SwiftUI

struct WorkflowGlobalShortcutRuleRow: View {
    @EnvironmentObject private var hotkeyManager: HotkeyManager

    let assignment: WorkflowShortcutAssignment
    let onDelete: () -> Void

    private enum Layout {
        static let modePickerWidth: CGFloat = 92
        static let shortcutControlWidth: CGFloat = 160
        static let shortcutControlHeight: CGFloat = 30
    }

    var body: some View {
        SettingsRuleCard(isError: hasRowIssue) {
            HStack(alignment: .center, spacing: 10) {
                HStack(spacing: 6) {
                    Text(tr("全局快捷键"))
                        .font(.headline)
                        .lineLimit(1)

                    if let rowIssueHint {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(hasShortcutConflict ? .red : .orange)
                            .help(rowIssueHint)
                    }
                }
                .frame(minWidth: 150, idealWidth: 190, maxWidth: .infinity, alignment: .leading)

                Picker(tr("触发键"), selection: modeBinding) {
                    Text("Fn").tag(ShortcutMode.fnKey)
                        .disabled(!hotkeyManager.canSelectFn(for: assignment) && assignment.mode != .fnKey)
                    Text(tr("组合键")).tag(ShortcutMode.keyboardShortcut)
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(width: Layout.modePickerWidth)

                if assignment.mode == .keyboardShortcut {
                    shortcutRecorderSurface {
                        KeyboardShortcuts.Recorder(
                            for: hotkeyManager.keyboardShortcutName(for: assignment),
                            onChange: { shortcut in
                                hotkeyManager.handleKeyboardShortcutRecorderChange(for: assignment, shortcut: shortcut)
                            }
                        )
                        .controlSize(.small)
                        .frame(maxWidth: .infinity, alignment: .center)
                    }
                } else {
                    shortcutRecorderSurface {
                        Text(tr("Fn 单键"))
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    }
                }

                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
            }
        }
    }

    private var modeBinding: Binding<ShortcutMode> {
        Binding(
            get: { assignment.mode },
            set: { hotkeyManager.updateWorkflowShortcutMode(assignment.id, mode: $0) }
        )
    }

    private var shortcutConflictHint: String? {
        hotkeyManager.shortcutConflictHint(for: assignment)
    }

    private var hasShortcutConflict: Bool {
        hotkeyManager.hasShortcutConflict(for: assignment)
    }

    private var rowIssueHint: String? {
        shortcutConflictHint ?? (assignment.mode == .fnKey ? hotkeyManager.fnUsageHint(for: assignment) : nil)
    }

    private var hasRowIssue: Bool {
        rowIssueHint != nil
    }

    @ViewBuilder
    private func shortcutRecorderSurface<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 4)
            .frame(width: Layout.shortcutControlWidth, height: Layout.shortcutControlHeight, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(hasShortcutConflict ? Color.red.opacity(0.46) : Color.secondary.opacity(0.12), lineWidth: 1)
            )
    }
}

private struct AgentShortcutAssignmentEditorView: View {
    @EnvironmentObject private var agentManager: AIAgentManager
    @EnvironmentObject private var hotkeyManager: HotkeyManager

    let assignment: AgentShortcutAssignment
    let title: String
    let description: String
    var showsAgentPicker = true
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.headline)
                Spacer()
                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
            }

            if showsAgentPicker {
                Picker(tr("调用 Agent"), selection: selectedAgentBinding) {
                    ForEach(agentManager.agents) { agent in
                        Text(agent.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? tr("未命名 Agent") : agent.name)
                            .tag(agent.id)
                    }
                }
            }

            Picker(tr("触发键"), selection: modeBinding) {
                Text("Fn").tag(ShortcutMode.fnKey)
                    .disabled(!hotkeyManager.canSelectFn(for: assignment) && assignment.mode != .fnKey)
                Text(tr("组合键")).tag(ShortcutMode.keyboardShortcut)
            }
            .pickerStyle(.segmented)

            if assignment.mode == .keyboardShortcut {
                recorderSurface {
                    KeyboardShortcuts.Recorder(
                        tr("录制快捷键"),
                        name: hotkeyManager.keyboardShortcutName(for: assignment),
                        onChange: { shortcut in
                            hotkeyManager.handleKeyboardShortcutRecorderChange(for: assignment, shortcut: shortcut)
                        }
                    )
                }
            } else {
                shortcutToken(title: tr("Fn 单键"))
            }

            LabeledContent(tr("当前组合键")) {
                Text(hotkeyManager.shortcutDescription(for: assignment))
                    .foregroundStyle(hasShortcutConflict ? .red : .secondary)
            }

            if let fnUsageHint = hotkeyManager.fnUsageHint(for: assignment) {
                Text(fnUsageHint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let shortcutConflictHint = hotkeyManager.shortcutConflictHint(for: assignment) {
                Text(shortcutConflictHint)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            Text(description)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private var selectedAgentBinding: Binding<UUID> {
        Binding(
            get: { assignment.agentID },
            set: { hotkeyManager.updateAgentShortcut(assignment.id, agentID: $0) }
        )
    }

    private var modeBinding: Binding<ShortcutMode> {
        Binding(
            get: { assignment.mode },
            set: { hotkeyManager.updateAgentShortcutMode(assignment.id, mode: $0) }
        )
    }

    private var hasShortcutConflict: Bool {
        hotkeyManager.hasShortcutConflict(for: assignment)
    }

    @ViewBuilder
    private func shortcutToken(title: String) -> some View {
        HStack {
            Spacer(minLength: 0)
            Text(title)
                .font(.system(.body, design: .rounded).weight(.medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
                )
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func recorderSurface<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(hasShortcutConflict ? Color.red.opacity(0.045) : Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(hasShortcutConflict ? Color.red.opacity(0.42) : Color.secondary.opacity(0.12), lineWidth: 1)
            )
    }
}

struct ApplicationGlobalAgentShortcutRow: View {
    @EnvironmentObject private var agentManager: AIAgentManager
    @EnvironmentObject private var hotkeyManager: HotkeyManager

    let application: KnownApplicationPreset
    let assignment: AgentShortcutAssignment

    var body: some View {
        SettingsRuleCard(isError: enableConflictHint != nil) {
            HStack(alignment: .center, spacing: 10) {
                HStack(spacing: 6) {
                    Text(resolvedAgentName)
                        .font(.headline)
                        .lineLimit(1)

                    if let enableConflictHint {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .help(enableConflictHint)
                    }
                }
                .frame(minWidth: 120, idealWidth: 160, maxWidth: .infinity, alignment: .leading)

                shortcutSurface {
                    Text(hotkeyManager.shortcutDescription(for: assignment))
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                }

                Text(isEnabledForApplication ? tr("已启用") : tr("已关闭"))
                    .font(.caption)
                    .foregroundStyle(isEnabledForApplication ? Color.settingsAccent : .secondary)
                    .frame(width: 54, alignment: .center)

                Button(isEnabledForApplication ? tr("停用") : tr("启用")) {
                    _ = hotkeyManager.setGlobalAgentEnabled(!isEnabledForApplication, agentID: assignment.agentID, for: application)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(!isEnabledForApplication && enableConflictHint != nil)
            }
        }
    }

    private var resolvedAgentName: String {
        let rawName = agentManager.agents.first(where: { $0.id == assignment.agentID })?.name ?? ""
        let trimmedName = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedName.isEmpty ? tr("未命名 Agent") : trimmedName
    }

    private var isEnabledForApplication: Bool {
        hotkeyManager.isGlobalAgentEnabled(assignment.agentID, for: application)
    }

    private var enableConflictHint: String? {
        hotkeyManager.globalAgentConflictHint(agentID: assignment.agentID, for: application)
    }

    @ViewBuilder
    private func shortcutSurface<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .background(Color.clear)
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
            )
    }
}

struct ApplicationAgentShortcutRuleRow: View {
    @EnvironmentObject private var hotkeyManager: HotkeyManager

    let assignment: AgentShortcutAssignment
    let selectableAgents: [AIAgent]
    let onDelete: () -> Void

    private enum Layout {
        static let modePickerWidth: CGFloat = 92
        static let shortcutControlWidth: CGFloat = 160
        static let shortcutControlHeight: CGFloat = 30
    }

    var body: some View {
        SettingsRuleCard(isError: hasRowIssue) {
            HStack(alignment: .center, spacing: 10) {
                HStack(spacing: 6) {
                    Picker(tr("调用 Agent"), selection: selectedAgentBinding) {
                        ForEach(selectableAgents) { agent in
                            Text(agent.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? tr("未命名 Agent") : agent.name)
                                .tag(agent.id)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .frame(minWidth: 140, idealWidth: 180, maxWidth: .infinity, alignment: .leading)

                    if let rowIssueHint {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(hasShortcutConflict ? .red : .orange)
                            .help(rowIssueHint)
                    }
                }
                .frame(minWidth: 150, idealWidth: 190, maxWidth: .infinity, alignment: .leading)

                Picker(tr("触发键"), selection: modeBinding) {
                    Text("Fn").tag(ShortcutMode.fnKey)
                        .disabled(!hotkeyManager.canSelectFn(for: assignment) && assignment.mode != .fnKey)
                    Text(tr("组合键")).tag(ShortcutMode.keyboardShortcut)
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(width: Layout.modePickerWidth)

                if assignment.mode == .keyboardShortcut {
                    shortcutRecorderSurface {
                        KeyboardShortcuts.Recorder(
                            for: hotkeyManager.keyboardShortcutName(for: assignment),
                            onChange: { shortcut in
                                hotkeyManager.handleKeyboardShortcutRecorderChange(for: assignment, shortcut: shortcut)
                            }
                        )
                        .controlSize(.small)
                        .frame(maxWidth: .infinity, alignment: .center)
                    }
                } else {
                    shortcutRecorderSurface {
                        Text(tr("Fn 单键"))
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    }
                }

                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
            }
        }
    }

    private var selectedAgentBinding: Binding<UUID> {
        Binding(
            get: { assignment.agentID },
            set: { hotkeyManager.updateAgentShortcut(assignment.id, agentID: $0) }
        )
    }

    private var modeBinding: Binding<ShortcutMode> {
        Binding(
            get: { assignment.mode },
            set: { hotkeyManager.updateAgentShortcutMode(assignment.id, mode: $0) }
        )
    }

    private var shortcutConflictHint: String? {
        hotkeyManager.shortcutConflictHint(for: assignment)
    }

    private var hasShortcutConflict: Bool {
        hotkeyManager.hasShortcutConflict(for: assignment)
    }

    private var rowIssueHint: String? {
        shortcutConflictHint ?? (assignment.mode == .fnKey ? hotkeyManager.fnUsageHint(for: assignment) : nil)
    }

    private var hasRowIssue: Bool {
        rowIssueHint != nil
    }

    @ViewBuilder
    private func shortcutRecorderSurface<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 4)
            .frame(width: Layout.shortcutControlWidth, height: Layout.shortcutControlHeight, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(hasShortcutConflict ? Color.red.opacity(0.46) : Color.secondary.opacity(0.12), lineWidth: 1)
            )
    }
}

struct ApplicationGlobalWorkflowShortcutRow: View {
    @EnvironmentObject private var customWorkflowManager: CustomWorkflowManager
    @EnvironmentObject private var hotkeyManager: HotkeyManager

    let application: KnownApplicationPreset
    let assignment: WorkflowShortcutAssignment

    var body: some View {
        SettingsRuleCard(isError: enableConflictHint != nil) {
            HStack(alignment: .center, spacing: 10) {
                HStack(spacing: 6) {
                    Text(resolvedWorkflowName)
                        .font(.headline)
                        .lineLimit(1)

                    if let enableConflictHint {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .help(enableConflictHint)
                    }
                }
                .frame(minWidth: 120, idealWidth: 160, maxWidth: .infinity, alignment: .leading)

                shortcutSurface {
                    Text(hotkeyManager.shortcutDescription(for: assignment))
                        .font(.caption.weight(.medium))
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                }

                Text(isEnabledForApplication ? tr("已启用") : tr("已关闭"))
                    .font(.caption)
                    .foregroundStyle(isEnabledForApplication ? Color.settingsAccent : .secondary)
                    .frame(width: 54, alignment: .center)

                Button(isEnabledForApplication ? tr("停用") : tr("启用")) {
                    _ = hotkeyManager.setGlobalWorkflowEnabled(!isEnabledForApplication, workflowID: assignment.workflowID, for: application)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(!isEnabledForApplication && enableConflictHint != nil)
            }
        }
    }

    private var resolvedWorkflowName: String {
        let rawName = customWorkflowManager.workflows.first(where: { $0.id == assignment.workflowID })?.resolvedName ?? ""
        return rawName.isEmpty ? tr("未命名工作流") : rawName
    }

    private var isEnabledForApplication: Bool {
        hotkeyManager.isGlobalWorkflowEnabled(assignment.workflowID, for: application)
    }

    private var enableConflictHint: String? {
        hotkeyManager.globalWorkflowConflictHint(workflowID: assignment.workflowID, for: application)
    }

    @ViewBuilder
    private func shortcutSurface<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .background(Color.clear)
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
            )
    }
}

struct ApplicationWorkflowShortcutRuleRow: View {
    @EnvironmentObject private var hotkeyManager: HotkeyManager

    let assignment: WorkflowShortcutAssignment
    let selectableWorkflows: [CustomWorkflow]
    let onDelete: () -> Void

    private enum Layout {
        static let modePickerWidth: CGFloat = 92
        static let shortcutControlWidth: CGFloat = 160
        static let shortcutControlHeight: CGFloat = 30
    }

    var body: some View {
        SettingsRuleCard(isError: hasRowIssue) {
            HStack(alignment: .center, spacing: 10) {
                HStack(spacing: 6) {
                    Picker(tr("调用工作流"), selection: selectedWorkflowBinding) {
                        ForEach(selectableWorkflows) { workflow in
                            Text(workflow.resolvedName)
                                .tag(workflow.id)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .frame(minWidth: 140, idealWidth: 180, maxWidth: .infinity, alignment: .leading)

                    if let rowIssueHint {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(hasShortcutConflict ? .red : .orange)
                            .help(rowIssueHint)
                    }
                }
                .frame(minWidth: 150, idealWidth: 190, maxWidth: .infinity, alignment: .leading)

                Picker(tr("触发键"), selection: modeBinding) {
                    Text("Fn").tag(ShortcutMode.fnKey)
                        .disabled(!hotkeyManager.canSelectFn(for: assignment) && assignment.mode != .fnKey)
                    Text(tr("组合键")).tag(ShortcutMode.keyboardShortcut)
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(width: Layout.modePickerWidth)

                if assignment.mode == .keyboardShortcut {
                    shortcutRecorderSurface {
                        KeyboardShortcuts.Recorder(
                            for: hotkeyManager.keyboardShortcutName(for: assignment),
                            onChange: { shortcut in
                                hotkeyManager.handleKeyboardShortcutRecorderChange(for: assignment, shortcut: shortcut)
                            }
                        )
                        .controlSize(.small)
                        .frame(maxWidth: .infinity, alignment: .center)
                    }
                } else {
                    shortcutRecorderSurface {
                        Text(tr("Fn 单键"))
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    }
                }

                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
            }
        }
    }

    private var selectedWorkflowBinding: Binding<UUID> {
        Binding(
            get: { assignment.workflowID },
            set: { hotkeyManager.updateWorkflowShortcut(assignment.id, workflowID: $0) }
        )
    }

    private var modeBinding: Binding<ShortcutMode> {
        Binding(
            get: { assignment.mode },
            set: { hotkeyManager.updateWorkflowShortcutMode(assignment.id, mode: $0) }
        )
    }

    private var shortcutConflictHint: String? {
        hotkeyManager.shortcutConflictHint(for: assignment)
    }

    private var hasShortcutConflict: Bool {
        hotkeyManager.hasShortcutConflict(for: assignment)
    }

    private var rowIssueHint: String? {
        shortcutConflictHint ?? (assignment.mode == .fnKey ? hotkeyManager.fnUsageHint(for: assignment) : nil)
    }

    private var hasRowIssue: Bool {
        rowIssueHint != nil
    }

    @ViewBuilder
    private func shortcutRecorderSurface<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 4)
            .frame(width: Layout.shortcutControlWidth, height: Layout.shortcutControlHeight, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(hasShortcutConflict ? Color.red.opacity(0.46) : Color.secondary.opacity(0.12), lineWidth: 1)
            )
    }
}

struct AgentGlobalShortcutRuleRow: View {
    @EnvironmentObject private var hotkeyManager: HotkeyManager

    let assignment: AgentShortcutAssignment
    let onDelete: () -> Void

    private enum Layout {
        static let modePickerWidth: CGFloat = 92
        static let shortcutControlWidth: CGFloat = 160
        static let shortcutControlHeight: CGFloat = 30
    }

    var body: some View {
        SettingsRuleCard(isError: hasRowIssue) {
            HStack(alignment: .center, spacing: 10) {
                HStack(spacing: 6) {
                    Text(tr("全局快捷键"))
                        .font(.headline)
                        .lineLimit(1)

                    if let rowIssueHint {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(hasShortcutConflict ? .red : .orange)
                            .help(rowIssueHint)
                    }
                }
                .frame(minWidth: 150, idealWidth: 190, maxWidth: .infinity, alignment: .leading)

                Picker(tr("触发键"), selection: modeBinding) {
                    Text("Fn").tag(ShortcutMode.fnKey)
                        .disabled(!hotkeyManager.canSelectFn(for: assignment) && assignment.mode != .fnKey)
                    Text(tr("组合键")).tag(ShortcutMode.keyboardShortcut)
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(width: Layout.modePickerWidth)

                if assignment.mode == .keyboardShortcut {
                    shortcutRecorderSurface {
                        KeyboardShortcuts.Recorder(
                            for: hotkeyManager.keyboardShortcutName(for: assignment),
                            onChange: { shortcut in
                                hotkeyManager.handleKeyboardShortcutRecorderChange(for: assignment, shortcut: shortcut)
                            }
                        )
                        .controlSize(.small)
                        .frame(maxWidth: .infinity, alignment: .center)
                    }
                } else {
                    shortcutRecorderSurface {
                        Text(tr("Fn 单键"))
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    }
                }

                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
            }
        }
    }

    private var modeBinding: Binding<ShortcutMode> {
        Binding(
            get: { assignment.mode },
            set: { hotkeyManager.updateAgentShortcutMode(assignment.id, mode: $0) }
        )
    }

    private var shortcutConflictHint: String? {
        hotkeyManager.shortcutConflictHint(for: assignment)
    }

    private var hasShortcutConflict: Bool {
        hotkeyManager.hasShortcutConflict(for: assignment)
    }

    private var rowIssueHint: String? {
        shortcutConflictHint ?? (assignment.mode == .fnKey ? hotkeyManager.fnUsageHint(for: assignment) : nil)
    }

    private var hasRowIssue: Bool {
        rowIssueHint != nil
    }

    @ViewBuilder
    private func shortcutRecorderSurface<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 4)
            .frame(width: Layout.shortcutControlWidth, height: Layout.shortcutControlHeight, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(hasShortcutConflict ? Color.red.opacity(0.46) : Color.secondary.opacity(0.12), lineWidth: 1)
            )
    }
}
