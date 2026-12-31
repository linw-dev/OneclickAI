import AppKit
import SwiftUI

enum ApplicationRouteStation { case application, agent, provider, result }

struct ApplicationRoutePath: View {
    let spacious: Bool
    let application: KnownApplicationPreset
    let icon: NSImage?
    let agent: AIAgent?
    let mode: AIResultHandlingMode
    let route: ApplicationRoute
    @Binding var station: ApplicationRouteStation
    @ViewState private var hovering: ApplicationRouteStation?

    private var result: (String, String, String) {
        switch mode {
        case .copyResult: (tr("复制到剪贴板"), tr("不修改原文"), "doc.on.doc")
        case .showFloatingPanel: (tr("仅预览"), tr("不修改原文"), "eye")
        case .replaceSelection: (mode.displayName, tr("完成后自动写回"), "arrow.triangle.2.circlepath")
        case .appendAfterSelection: (mode.displayName, tr("完成后自动写回"), "text.append")
        }
    }

    private var agentSymbol: String {
        switch agent?.id {
        case AIAgent.translateID: "character.bubble"
        case AIAgent.polishID: "pencil"
        case AIAgent.summaryID: "text.alignleft"
        case AIAgent.codeExplainID: "chevron.left.forwardslash.chevron.right"
        default: "sparkles"
        }
    }

    private var provider: (String, String, String) {
        guard let target = route.firstUsable else {
            return (tr("供应商"), route.targets.isEmpty ? tr("未配置") : tr("检查配置"), "exclamationmark.triangle")
        }
        if route.targets.count > 1 {
            return (tr("\(route.targets.count) 个供应商"), route.compares ? tr("并发比较") : tr("按顺序尝试"), "server.rack")
        }
        return (target.name, target.model, "server.rack")
    }

    var body: some View {
        let node = provider
        VStack(spacing: 14) {
            HStack {
                Text(tr("调用路径")).font(.system(size: 14, weight: .semibold))
                Spacer()
                Label(tr("本地推演 · 不发送文本"), systemImage: "lock")
                    .font(.system(size: 12)).foregroundStyle(Color.settingsMuted)
            }
            .padding(.horizontal, 16)
            HStack(alignment: .top, spacing: 0) {
                item(.application, application.displayName, tr("当前应用"), "app.dashed")
                item(.agent, agent?.name.nonEmptyRouteName ?? tr("未配置"), tr("首选 Agent"), agentSymbol)
                item(.provider, node.0, node.1, node.2)
                item(.result, result.0, result.1, result.2)
            }
            .background {
                Canvas { context, size in
                    let gap = size.width / 4
                    for i in 1...3 {
                        let center = CGFloat(i) * gap
                        let half = max(7, gap / 2 - 38)
                        let end = center + half
                        var path = Path()
                        path.move(to: CGPoint(x: center - half, y: 27))
                        path.addLine(to: CGPoint(x: end, y: 27))
                        path.move(to: CGPoint(x: end - 5, y: 23))
                        path.addLine(to: CGPoint(x: end, y: 27))
                        path.addLine(to: CGPoint(x: end - 5, y: 31))
                        context.stroke(path, with: .color(Color.settingsAccent.opacity(0.58)), lineWidth: 1.2)
                    }
                }
            }
        }
        .padding(.vertical, spacious ? 21 : 15)
        .settingsSurface()
    }

    private func item(_ value: ApplicationRouteStation, _ title: String, _ subtitle: String,
                      _ symbol: String) -> some View {
        let selected = station == value
        let highlighted = hovering == value
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return Button { station = value } label: {
            VStack(spacing: 5) {
                Group {
                    if value == .application, let icon {
                        Image(nsImage: icon).resizable().frame(width: 38, height: 38)
                    } else {
                        Image(systemName: symbol)
                            .font(.system(size: 24, weight: .medium))
                            .foregroundStyle(selected ? Color.settingsOnAccent : .settingsMuted)
                    }
                }
                .frame(width: 54, height: 54)
                .background(selected ? Color.settingsAccent : highlighted ? .settingsSelection : .settingsCanvas,
                            in: shape)
                .overlay(shape.strokeBorder(selected || highlighted ? Color.settingsAccent : .settingsLine))
                .padding(.bottom, 3)
                Text(title).font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(selected ? Color.settingsAccent : .primary)
                Text(subtitle).font(.system(size: 12)).foregroundStyle(Color.settingsMuted)
            }
            .lineLimit(1)
            .padding(.horizontal, 5)
            .frame(minWidth: 0, maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside { hovering = value } else if hovering == value { hovering = nil }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(title + " · " + subtitle)
    }
}

private extension String {
    var nonEmptyRouteName: String {
        trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? tr("未命名 Agent") : self
    }
}
