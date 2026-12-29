import AppKit
import SwiftUI

enum ApplicationRouteStation { case application, agent, provider, result }

struct ApplicationRoutePath: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let spacious: Bool
    let application: KnownApplicationPreset
    let icon: NSImage?
    let agent: AIAgent?
    let mode: AIResultHandlingMode
    let route: ApplicationRoute
    @Binding var station: ApplicationRouteStation
    @ViewState private var hovering: ApplicationRouteStation?

    private var accent: Color {
        scheme == .dark ? Color(red: 0.30, green: 0.96, blue: 0.84) : Color(red: 0.02, green: 0.43, blue: 0.44)
    }

    private var result: (String, String, String) {
        switch mode {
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
        VStack(spacing: spacious ? 25 : 14) {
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
                        let half = max(7, gap / 2 - 51)
                        let end = center + half
                        var path = Path()
                        path.move(to: CGPoint(x: center - half, y: 40))
                        path.addLine(to: CGPoint(x: end, y: 40))
                        path.move(to: CGPoint(x: end - 5, y: 35))
                        path.addLine(to: CGPoint(x: end, y: 40))
                        path.addLine(to: CGPoint(x: end - 5, y: 45))
                        context.stroke(path, with: .color(accent), lineWidth: 1.5)
                    }
                }
            }
            Label(tr("本地推演 · 不发送文本"), systemImage: "lock")
                .font(.system(size: spacious ? 14 : 12))
                .foregroundStyle(Color.primary.opacity(0.72))
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.top, spacious ? 34 : 29)
        .padding(.bottom, spacious ? 22 : 18)
        .background {
            Canvas { context, size in
                var points = Path()
                for x in stride(from: 4.0, to: size.width, by: 14.0) {
                    for y in stride(from: 9.0, to: size.height - 40, by: 14.0) {
                        points.addEllipse(in: CGRect(x: x, y: y, width: 1.25, height: 1.25))
                    }
                }
                context.fill(points, with: .color(.secondary.opacity(0.33)))
            }
        }
    }

    private func item(_ value: ApplicationRouteStation, _ title: String, _ subtitle: String,
                      _ symbol: String) -> some View {
        let selected = station == value
        let highlighted = hovering == value
        let shape = RoundedRectangle(cornerRadius: 19, style: .continuous)
        let tile = scheme == .dark ? Color(red: 0.08, green: 0.13, blue: 0.17) : Color.white
        return Button { station = value } label: {
            VStack(spacing: 6) {
                Group {
                    if value == .application, let icon {
                        Image(nsImage: icon).resizable().frame(width: 51, height: 51)
                    } else {
                        Image(systemName: symbol)
                            .font(.system(size: 36, weight: .medium))
                            .foregroundStyle(value == .agent ? accent : Color.primary)
                    }
                }
                .frame(width: 80, height: 80)
                .background(shape.fill(tile).shadow(color: accent.opacity(selected && !reduceTransparency
                                                                      ? (scheme == .dark ? 0.48 : 0.17) : 0), radius: 14))
                .overlay {
                    shape.fill(accent.opacity(selected ? 0.10 : (highlighted ? 0.065 : 0)))
                    shape.strokeBorder(selected || highlighted ? accent : Color.secondary.opacity(0.36),
                                       lineWidth: selected ? 2 : 1)
                }
                .padding(.bottom, 4)
                Text(title).font(.system(size: spacious ? 18 : 16, weight: .bold))
                Text(subtitle).font(.system(size: 14)).foregroundStyle(Color.primary.opacity(0.72))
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
