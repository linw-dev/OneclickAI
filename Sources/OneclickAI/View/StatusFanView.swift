import AppKit
import SwiftUI

/// All coordinates are measured from the panel's top left. The mouse-down
/// gesture on the status item and the individual buttons share these paths.
enum StatusFanGeometry {
    static let size = CGSize(width: 420, height: 280)
    static let hub = CGRect(x: 161, y: 4, width: 98, height: 93)
    static let toolbar = CGRect(x: 33, y: 222, width: 354, height: 42)

    static func isBackground(_ point: CGPoint) -> Bool {
        !hub.contains(point) && !toolbar.contains(point) && index(at: point) == nil
    }

    static let sectors = (0..<5).map(makeSector)

    struct Sector: Sendable {
        let frame: CGRect
        let shape: Path
        let labelCenter: CGPoint
    }

    static func index(at point: CGPoint) -> Int? {
        guard point.x.isFinite, point.y.isFinite else { return nil }
        return sectors.firstIndex { sector in
            let rect = sector.frame
            return rect.contains(point) && sector.shape.contains(
                CGPoint(x: point.x - rect.minX, y: point.y - rect.minY)
            )
        }
    }

    private static func makeSector(_ index: Int) -> Sector {
        let pivot = CGPoint(x: size.width / 2, y: 6)
        let inner: CGFloat = 105, outer: CGFloat = 202
        let step = CGFloat.pi / 5
        let middle = (4.5 - CGFloat(index)) * step
        let half = step / 2 - 0.012 // leave a small gap on each radial edge
        let a = middle - half, b = middle + half
        let corner: CGFloat = 11
        func point(_ radius: CGFloat, _ angle: CGFloat) -> CGPoint {
            CGPoint(x: pivot.x + radius * cos(angle), y: pivot.y + radius * sin(angle))
        }
        var path = Path()
        path.move(to: point(inner + corner, a))
        path.addLine(to: point(outer - corner, a))
        path.addQuadCurve(to: point(outer, a + corner / outer), control: point(outer, a))
        path.addArc(center: pivot, radius: outer, startAngle: .radians(a + corner / outer),
                    endAngle: .radians(b - corner / outer), clockwise: false)
        path.addQuadCurve(to: point(outer - corner, b), control: point(outer, b))
        path.addLine(to: point(inner + corner, b))
        path.addQuadCurve(to: point(inner, b - corner / inner), control: point(inner, b))
        path.addArc(center: pivot, radius: inner, startAngle: .radians(b - corner / inner),
                    endAngle: .radians(a + corner / inner), clockwise: true)
        path.addQuadCurve(to: point(inner + corner, a), control: point(inner, a))
        path.closeSubpath()

        // Each button owns a small accessibility frame instead of covering the entire panel.
        let frame = path.boundingRect.integral
        let local = CGAffineTransform(translationX: -frame.minX, y: -frame.minY)
        return Sector(frame: frame, shape: path.applying(local),
                      labelCenter: point((inner + outer) / 2, middle).applying(local))
    }
}

struct StatusFanView: View {
    let commands: [StatusCommand?]
    let highlighted: Int?
    let application: String
    let mode: String
    let historyCount: Int
    let recording: Bool
    let appIcon: NSImage
    let onHoverIndex: (Int?) -> Void
    let onActivate: (Int) -> Void
    let onSearch: () -> Void
    let onHistory: () -> Void
    let onSettings: () -> Void
    let onDetails: () -> Void

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme
    @AppStorage(PreferenceKeys.showAgentIcons) private var showAgentIcons = true
    @ViewState private var hoverIndex: Int?

    var body: some View {
        let size = StatusFanGeometry.size
        ZStack(alignment: .topLeading) {
            ForEach(StatusFanGeometry.sectors.indices, id: \.self) { index in
                let sector = StatusFanGeometry.sectors[index]
                slot(index, sector: sector)
                    .position(x: sector.frame.midX, y: sector.frame.midY)
            }
            hub.position(x: StatusFanGeometry.hub.midX, y: StatusFanGeometry.hub.midY)
            toolbar.position(x: StatusFanGeometry.toolbar.midX, y: StatusFanGeometry.toolbar.midY)
        }
        .buttonStyle(.plain)
        .frame(width: size.width, height: size.height)
        .onContinuousHover { phase in
            let next: Int?
            switch phase {
            case .active(let point): next = StatusFanGeometry.index(at: point)
            case .ended: next = nil
            }
            guard next != hoverIndex else { return }
            hoverIndex = next
            onHoverIndex(next)
        }
    }

    @ViewBuilder
    private func slot(_ index: Int, sector: StatusFanGeometry.Sector) -> some View {
        let frame = sector.frame
        if commands.indices.contains(index), let command = commands[index] {
            let selected = highlighted == index
            Button {
                onActivate(index)
            } label: {
                VStack(spacing: 1) {
                    if showAgentIcons || !command.isAgent {
                        Image(systemName: command.symbol)
                            .font(.system(size: 21, weight: .medium))
                            .frame(height: 24)
                    }
                    Text(verbatim: command.title)
                        .font(.system(size: 14, weight: .semibold))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.75)
                        .frame(width: 74, height: 29)
                }
                .overlay(alignment: .bottom) {
                    if selected {
                        Image(systemName: "return")
                            .font(.system(size: 11, weight: .semibold))
                            .offset(y: 13)
                    }
                }
                .foregroundStyle(selected ? Color.white : .primary)
                .position(x: sector.labelCenter.x, y: sector.labelCenter.y - (selected ? 4 : 0))
                .frame(width: frame.width, height: frame.height)
                .background { surface(sector.shape, selected: selected) }
                .contentShape(sector.shape)
            }
            .accessibilityLabel(command.title)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .help(command.title)
        } else {
            surface(sector.shape)
                .frame(width: frame.width, height: frame.height)
                .opacity(0.28)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private var hub: some View {
        Button(action: onDetails) {
            VStack(spacing: 2) {
                Image(nsImage: appIcon)
                    .resizable()
                    .frame(width: 48, height: 48)
                VStack(spacing: 1) {
                    Text(verbatim: application).font(.system(size: 14, weight: .semibold))
                    Text(verbatim: mode).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.78)
                .frame(width: 98)
                .padding(.vertical, 4)
                .background { surface(RoundedRectangle(cornerRadius: 12, style: .continuous)) }
            }
            .contentShape(Rectangle())
        }
        .accessibilityLabel(tr("打开菜单详情"))
        .accessibilityValue(Text(verbatim: "\(application) · \(mode)"))
        .help(tr("打开菜单详情"))
    }

    private var toolbar: some View {
        HStack(spacing: 0) {
            Button(action: onSearch) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                    Text(tr("搜索 Agent 或工作流"))
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Spacer(minLength: 2)
                    Text(verbatim: "/")
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 18, height: 18)
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(.secondary.opacity(0.5)))
                        .accessibilityHidden(true)
                }
                .padding(.leading, 16)
                .padding(.trailing, 12)
                .frame(height: 42)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(tr("搜索 Agent 或工作流"))
            Divider().frame(height: 20)
            Button(action: onHistory) {
                HStack(spacing: 5) {
                    Image(systemName: recording ? "clock" : "eye.slash")
                    Text(verbatim: String(historyCount))
                        .font(.system(size: 13, weight: .medium))
                        .monospacedDigit()
                }
                .frame(width: 64, height: 42)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(tr("打开历史记录"))
            .accessibilityValue(Text(verbatim: "\(historyCount) · \(recording ? tr("记录已开") : tr("不记历史"))"))
            .help(tr("打开历史记录"))
            Divider().frame(height: 20)
            Button(action: onSettings) {
                Image(systemName: "gearshape")
                    .frame(width: 46, height: 42)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(tr("打开设置"))
            .help(tr("打开设置"))
        }
        .font(.system(size: 16, weight: .medium))
        .frame(width: StatusFanGeometry.toolbar.width, height: StatusFanGeometry.toolbar.height)
        .background { surface(Capsule()) }
        .contentShape(Capsule())
    }

    private func surface<S: Shape>(_ shape: S, selected: Bool = false) -> some View {
        let highContrast = contrast == .increased
        let rim = highContrast ? Color.primary.opacity(0.7) : Color.white.opacity(scheme == .dark ? 0.25 : 0.82)
        return Group {
            if selected {
                shape.fill(LinearGradient(colors: [
                    Color(red: 0.01, green: 0.47, blue: 0.55),
                    Color(red: 0.01, green: 0.33, blue: 0.47)
                ], startPoint: .topLeading, endPoint: .bottomTrailing))
            } else if reduceTransparency || highContrast {
                shape.fill(Color(nsColor: .windowBackgroundColor))
            } else {
                shape.fill(.regularMaterial)
                    .overlay(shape.fill(scheme == .dark ? Color(red: 0.11, green: 0.15, blue: 0.21).opacity(0.43) :
                                            Color(red: 0.93, green: 0.97, blue: 1).opacity(0.28)))
            }
        }
        .overlay(shape.stroke(selected ? Color.cyan.opacity(0.85) : rim, lineWidth: highContrast ? 1.5 : 0.8))
        .shadow(color: .black.opacity(scheme == .dark ? 0.26 : 0.15), radius: 5, y: 3)
    }
}
