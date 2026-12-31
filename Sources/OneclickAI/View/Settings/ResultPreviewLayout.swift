import CoreGraphics

/// All coordinates are local to the illustrated desktop. Remembering its
/// position must never read or overwrite the frame of the user's real panel.
@MainActor
struct ResultPreviewLayout {
    let document: CGRect
    let pointer: CGPoint
    let panel: CGRect
    let edge: ResultPanelActionRailEdge

    init(size: CGSize, pointerAt: CGPoint?, lastCenter: CGPoint?,
         position: ResultWindowPositionMode, layout: ResultWindowActionLayout,
         height: ResultWindowMaxHeightOption, extended: Bool) {
        let screen = CGRect(origin: .zero, size: size)
        let bounds = screen.insetBy(dx: 10, dy: 8)
        let paperSize = CGSize(width: min(490, size.width * 0.82), height: min(226, size.height * 0.54))
        document = CGRect(x: max(size.width * 0.055, (size.width - paperSize.width) / 2 - 16),
                          y: size.height * 0.09, width: paperSize.width, height: paperSize.height)
        // Store clicks as fractions of the desktop so a resize preserves the anchor.
        let cursor = pointerAt.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
            ?? CGPoint(x: document.minX + 18, y: max(document.midY, document.minY + 91))
        pointer = cursor
        let baseHeight: CGFloat = size.height < 370 ? 126 : 146
        let width = min(470, size.width * 0.815)
        let panelHeight = min(bounds.height, extended ? max(baseHeight, size.height * height.ratio) : baseHeight)
        let caret = CGPoint(x: document.maxX - 20, y: document.midY)
        let anchor = position == .inputCursorRight ? caret : cursor
        let gap: CGFloat = position == .nearMouse ? 12 : min(30, size.width * 0.085 - 13)
        var x = anchor.x + gap
        if x + width > bounds.maxX { x = anchor.x - gap - width }
        var y = anchor.y - panelHeight / 2
        switch position {
        case .screenCenter, .screenRight:
            x = position == .screenCenter ? bounds.midX - width / 2 : bounds.maxX - width
            y = bounds.midY - panelHeight / 2
        case .rememberLast:
            if let lastCenter {
                x = lastCenter.x * size.width - width / 2
                y = lastCenter.y * size.height - panelHeight / 2
            }
        case .mouseRight, .inputCursorRight, .nearMouse: break
        }
        func constrained(_ x: CGFloat, _ y: CGFloat) -> CGRect {
            CGRect(x: min(max(bounds.minX, x), bounds.maxX - width),
                   y: min(max(bounds.minY, y), bounds.maxY - panelHeight),
                   width: width, height: panelHeight)
        }

        let frame = constrained(x, y)
        switch layout {
        case .bottomBar: edge = .bottom
        case .leadingRail: edge = .leading
        case .followMouse:
            // Score the actual hit areas using the same bottom-left coordinate
            // system as FloatingPanel, before making room for the sample text.
            let dock = ResultActionDock(
                frame: CGRect(x: frame.minX, y: size.height - frame.maxY, width: width, height: panelHeight),
                visibleFrame: screen, pointer: CGPoint(x: cursor.x, y: size.height - cursor.y),
                widths: [76, 76, 76], preferredIndex: 0
            )
            edge = dock.edge
        }
        // In the small illustration the window occupies most of the width.
        // Offset pointer-anchored panels so the selected sentence stays visible.
        if position == .mouseRight || position == .inputCursorRight {
            y = anchor.y + min(42, size.height * 0.09)
        }
        panel = constrained(x, y)
    }
}
