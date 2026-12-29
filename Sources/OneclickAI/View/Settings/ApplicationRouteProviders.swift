import SwiftUI

struct ApplicationRouteProviders: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var registry: AIServiceRegistry
    let agent: AIAgent?
    let route: ApplicationRoute
    let spacious: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(tr("供应商与模型")).font(.system(size: spacious ? 20 : 17, weight: .bold))
                    Spacer()
                    action
                        .font(.system(size: 14, weight: .semibold))
                        .controlSize(.large)
                        .buttonStyle(.borderedProminent)
                        .tint(Color(red: 0.02, green: 0.49, blue: 0.43))
                }
                .padding(.vertical, spacious ? 20 : 16)

                if let agent, let first = route.targets.first {
                    Divider()
                    if route.targets.count == 1 {
                        details(first, agent: agent)
                    } else {
                        candidates(agent)
                    }
                    if route.duplicateCount > 0 {
                        Text(tr("已合并 \(route.duplicateCount) 个重复服务配置"))
                            .font(.callout).foregroundStyle(.secondary)
                            .padding(.vertical, 8)
                    }
                } else {
                    SettingsRequestWarning(message: reason)
                }
            }
            .padding(.bottom, 16)
        }
    }

    private var reason: String {
        if agent == nil { return tr("原 Agent 已删除，请重新选择 Agent") }
        if let issue = registry.blockingIssue { return issue.localizedDescription }
        if registry.enabledServices.isEmpty { return tr("请先在设置中启用至少一个 AI 服务") }
        return tr("当前 Agent 未选用任何已启用的供应商，请在 Agent 页检查配置")
    }

    @ViewBuilder private var action: some View {
        if let agent {
            if registry.enabledServices.isEmpty {
                Button(tr("配置服务")) { appState.selectedSettingsTab = .services }
            } else {
                Button(tr("编辑绑定")) { appState.showSettingsAgent(agent.id, provider: route.targets.first?.id) }
            }
        } else {
            Button(tr("配置 Agent")) { appState.selectedSettingsTab = .agents }
        }
    }

    @ViewBuilder private func candidates(_ agent: AIAgent) -> some View {
        Text(route.compares
             ? tr("并发比较，最多同时请求 \(route.limit) 个供应商。首个成功的回复作为主结果。")
             : tr("按优先级依次尝试，收到首个成功回复后停止。"))
            .font(.callout).foregroundStyle(.secondary)
            .padding(.vertical, 12)
        ForEach(route.targets) { target in
            Divider()
            DisclosureGroup {
                details(target, agent: agent)
                    .padding(.leading, 16)
            } label: {
                HStack(spacing: 10) {
                    if target.issue != nil {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                    Text(target.name).font(.headline)
                    Text(target.model).foregroundStyle(.secondary)
                    Spacer()
                    Text(target.host ?? "—").foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .frame(minHeight: 43)
            }
        }
    }

    @ViewBuilder private func details(_ target: ApplicationRoute.Target, agent: AIAgent) -> some View {
        if let issue = target.issue {
            SettingsRequestWarning(message: issue).padding(.vertical, 10)
            Divider()
        }
        row(tr("供应商"), target.name,
            agent.allowedServiceIDs == nil ? tr("按供应商优先级") : tr("由「\(agent.name)」指定")) {
            appState.showSettingsAgent(agent.id, provider: target.id)
        }
        Divider()
        row(tr("模型"), target.model.isEmpty ? tr("未配置") : target.model, tr("继承供应商设置")) {
            appState.showSettingsProvider(target.id)
        }
        Divider()
        row(tr("请求目标"), target.host ?? "—", tr("查看供应商"), symbol: "arrow.up.right") {
            appState.showSettingsProvider(target.id)
        }
        Divider()
        if spacious { Divider().padding(.top, 18) }
        row(tr("参数覆盖"), "", target.overrideCount == 0 ? tr("使用默认值") : tr("\(target.overrideCount) 项参数模板")) {
            appState.showSettingsAgent(agent.id, provider: target.id)
        }
        Divider()
    }

    private func row(_ label: String, _ value: String, _ hint: String, symbol: String = "chevron.right",
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Text(label).fontWeight(.medium).frame(width: spacious ? 130 : 120, alignment: .leading).layoutPriority(2)
                Text(value)
                Spacer(minLength: 0)
                Text(hint).foregroundStyle(Color.primary.opacity(0.74)).frame(maxWidth: 230, alignment: .trailing)
                Image(systemName: symbol).foregroundStyle(.secondary).font(.callout.weight(.medium))
            }
            .font(.system(size: spacious ? 16 : 15))
            .lineLimit(1)
            .frame(minHeight: 47)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help([label, value, hint].filter { !$0.isEmpty }.joined(separator: " · "))
    }
}
