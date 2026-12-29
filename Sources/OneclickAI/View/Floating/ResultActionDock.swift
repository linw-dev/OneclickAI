import CoreGraphics

/// Resolve once against the expanded window, before the pointer can leave the source.
/// Measurements inside the window are from its top left. Screen frames use AppKit's bottom left.
@MainActor
struct ResultActionDock {
    let edge: ResultPanelActionRailEdge
    let growsUp: Bool
    let barLeading: CGFloat
    private let railInset: CGFloat

    init(frame: CGRect, visibleFrame: CGRect, pointer: CGPoint, widths: [CGFloat], preferredIndex: Int) {
        typealias Panel = ResultPanelState
        let x = pointer.x - frame.minX
        let y = frame.maxY - pointer.y
        let widths = widths.isEmpty ? [Panel.horizontalCopyButtonWidth] : widths
        let index = widths.indices.contains(preferredIndex) ? preferredIndex : 0
        let width = widths[index]
        let height = Panel.horizontalActionButtonHeight
        let padding = Panel.horizontalActionBarHorizontalPadding
        let gap = Panel.horizontalActionBarSpacing
        let barWidth = widths.reduce(0, +) + padding * 2 + CGFloat(widths.count - 1) * gap
        let slotX = padding + widths.prefix(index).reduce(0, +) + CGFloat(index) * gap
        let barInset = Panel.unifiedHorizontalEdgeInset
        let left = max(barInset, min(x - slotX - width / 2, frame.width - barWidth - barInset))

        let railHeight = Panel.actionRailButtonHeight
        let railStep = railHeight + Panel.actionRailButtonSpacing
        let stackHeight = CGFloat(widths.count) * railStep - Panel.actionRailButtonSpacing
        let slotY = CGFloat(index) * railStep
        let safety = Panel.completedActionRailVisualSafetyInset
        let top = max(Panel.actionRailTopInset + safety,
                      min(y - slotY - railHeight / 2, frame.height - stackHeight - Panel.actionRailBottomInset - safety))
        let railWidth = Panel.actionRailButtonWidth
        let side = Panel.actionRailSidebarInset
        let barY = Panel.horizontalActionBarEdgeInset + Panel.horizontalActionBarVerticalInset

        // Score the actual button's hit area. Infinite edge lines give misleading results near corners.
        let candidates: [(ResultPanelActionRailEdge, CGRect)] = [
            (.leading, CGRect(x: side, y: top + slotY, width: railWidth, height: railHeight)),
            (.trailing, CGRect(x: frame.width - side - railWidth, y: top + slotY, width: railWidth, height: railHeight)),
            (.top, CGRect(x: left + slotX, y: barY, width: width, height: height)),
            (.bottom, CGRect(x: left + slotX, y: frame.height - barY - height, width: width, height: height)),
        ]
        func distanceSquared(_ rect: CGRect) -> CGFloat {
            let dx = max(rect.minX - x, 0, x - rect.maxX)
            let dy = max(rect.minY - y, 0, y - rect.maxY)
            return dx * dx + dy * dy
        }
        let nearest = candidates.min { distanceSquared($0.1) < distanceSquared($1.1) }?.0 ?? .leading
        edge = nearest
        barLeading = left
        switch nearest {
        case .top: growsUp = false
        case .bottom: growsUp = true
        case .leading, .trailing:
            // Anchor side controls to the end with less space. Long answers grow away from them.
            growsUp = frame.midY < visibleFrame.midY
        }
        railInset = growsUp ? frame.height - top : top
    }

    func railTop(height: CGFloat) -> CGFloat {
        growsUp ? height - railInset : railInset
    }

    static func resizedFrame(from frame: CGRect, height: CGFloat, dock: Self?, bounds: CGRect) -> CGRect {
        let growsUp = dock?.growsUp == true
        // Stop growth at the screen edge and let the existing text view scroll.
        // Only move the controls if the available space cannot fit a usable panel.
        let room = growsUp ? bounds.maxY - frame.minY : frame.maxY - bounds.minY
        let limit = dock == nil ? bounds.height : min(bounds.height, max(260, room))
        let height = min(limit, height)
        let y = growsUp ? frame.minY : frame.maxY - height
        return CGRect(
            x: max(bounds.minX, min(frame.minX, bounds.maxX - frame.width)),
            y: max(bounds.minY, min(y, bounds.maxY - height)),
            width: frame.width, height: height
        )
    }
}
