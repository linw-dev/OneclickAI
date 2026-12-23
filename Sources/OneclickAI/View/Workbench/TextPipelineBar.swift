import SwiftUI

/// One click selects an individual tool. A sequence always starts from the
/// original draft, including when the user removes or reorders a step.
struct TextPipelineBar: View {
    @ObservedObject var model: WorkbenchModel
    @AppStorage(PreferenceKeys.favoritePipeline) private var saved = ""
    @ViewState private var copied = false
    @ViewState private var copyFailed = false

    private var textTools: [LocalTextAction] {
        // Keep JSON separate. A whitespace cleanup after formatting could
        // silently change quoted string values.
        LocalTextAction.allCases.filter { $0 != .formatJSON }
    }

    private var favorite: [LocalTextAction] {
        let names = saved.split(separator: " ")
        let steps = names.compactMap { LocalTextAction(rawValue: String($0)) }
        guard steps.count > 1, steps.count == names.count, Set(steps).count == steps.count,
              steps.allSatisfy(textTools.contains) else { return [] }
        return steps
    }

    var body: some View {
        HStack(spacing: 7) {
            if model.steps.count == 1 {
                ForEach(LocalTextAction.allCases) { action in
                    tool(action)
                }
            } else {
                ForEach(model.steps) { step in
                    if model.steps.first != step {
                        Image(systemName: "arrow.right").foregroundStyle(.secondary).imageScale(.small)
                    }
                    stepMenu(step)
                }
            }
            combineMenu
            if copied {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    .accessibilityLabel(tr("已复制命令"))
            }
        }
        .lineLimit(1)
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { copied = false }
        }
        .alert(tr("无法复制到剪贴板，请重试。"), isPresented: $copyFailed) { Button(tr("好"), role: .cancel) {} }
    }

    private func tool(_ action: LocalTextAction) -> some View {
        let active = model.tool == action
        return Button {
            model.select(action)
        } label: {
            Label(action.title, systemImage: action.icon)
                .font(.system(size: 13, weight: active ? .semibold : .medium))
                .foregroundStyle(active ? Color.accentColor : Color.primary)
                .padding(.horizontal, 11)
                .frame(height: 32)
                .background(active ? Color.accentColor.opacity(0.12) : Color.clear, in: Capsule())
                .overlay(Capsule().strokeBorder(active ? Color.accentColor.opacity(0.28) : .secondary.opacity(0.25)))
                .clipShape(Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func stepMenu(_ step: LocalTextAction) -> some View {
        Menu {
            if let position = model.steps.firstIndex(of: step) {
                Button(tr("前移")) { move(position, by: -1) }.disabled(position == 0)
                Button(tr("后移")) { move(position, by: 1) }.disabled(position + 1 == model.steps.count)
                Divider()
                Button(tr("移除此步")) { model.setSteps(model.steps.filter { $0 != step }) }
                Button(tr("仅使用此工具")) { model.select(step) }
            }
        } label: {
            Label(step.title, systemImage: step.icon)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .font(.system(size: 13, weight: .semibold))
        .padding(.horizontal, 11)
        .frame(height: 32)
        .background(Color.accentColor.opacity(0.1), in: Capsule())
        .help(tr("移动或移除这一步"))
    }

    private func move(_ index: Int, by offset: Int) {
        var steps = model.steps
        guard steps.indices.contains(index), steps.indices.contains(index + offset) else { return }
        steps.swapAt(index, index + offset)
        model.setSteps(steps)
    }

    private var combineMenu: some View {
        Menu {
            if !favorite.isEmpty {
                Button {
                    model.setSteps(favorite)
                } label: {
                    Label(favorite.map(\.title).joined(separator: " → "), systemImage: "star.fill")
                }
                Divider()
            }
            Button(tr("整理空格 → 逐行去重")) { model.setSteps([.cleanSpacing, .uniqueLines]) }
            Button(tr("整理空格 → 修复断行")) { model.setSteps([.cleanSpacing, .joinLines]) }
            if model.tool != .formatJSON && model.steps.count < textTools.count {
                Menu(tr("添加步骤")) {
                    ForEach(textTools.filter { !model.steps.contains($0) }) { action in
                        Button(action.title) { model.setSteps(model.steps + [action]) }
                    }
                }
            }
            if model.steps.count > 1 {
                Divider()
                if favorite != model.steps {
                    Button(favorite.isEmpty ? tr("收藏此组合") : tr("替换收藏的组合")) {
                        saved = model.steps.map(\.rawValue).joined(separator: " ")
                    }
                } else {
                    Button(tr("取消收藏")) { saved = "" }
                }
                Button(tr("返回单个工具")) { model.select(model.tool) }
            }
            Divider()
            Button {
                copied = PasteboardManager.shared.copy(model.command)
                copyFailed = !copied
            } label: {
                Label(tr("复制命令行指令"), systemImage: "terminal")
            }
        } label: {
            Label(tr("组合"), systemImage: "link")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .padding(.leading, 4)
        .help(model.command)
    }
}
