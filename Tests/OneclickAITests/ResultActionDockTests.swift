import AppKit
import Testing
@testable import OneclickAI

@MainActor
@Test func smartDockUsesThePreferredButtonHitAreaOnAllFourEdges() {
    let screen = CGRect(x: -1440, y: 80, width: 1440, height: 960)
    let frame = CGRect(x: -1320, y: 480, width: 560, height: 220)
    let widths: [CGFloat] = [66, 72, 80]
    let cases: [(CGPoint, ResultPanelActionRailEdge)] = [
        (.init(x: frame.minX - 20, y: frame.midY), .leading),
        (.init(x: frame.maxX + 20, y: frame.midY), .trailing),
        (.init(x: frame.midX, y: frame.maxY + 20), .top),
        (.init(x: frame.midX, y: frame.minY - 20), .bottom),
    ]
    for index in widths.indices {
        for (pointer, expected) in cases {
            let dock = ResultActionDock(frame: frame, visibleFrame: screen, pointer: pointer,
                                        widths: widths, preferredIndex: index)
            #expect(dock.edge == expected)
            if expected == .top || expected == .bottom {
                let targetX = dock.barLeading + ResultPanelState.horizontalActionBarHorizontalPadding
                    + widths.prefix(index).reduce(0, +) + CGFloat(index) * ResultPanelState.horizontalActionBarSpacing
                    + widths[index] / 2
                #expect(targetX == frame.width / 2)
                #expect(dock.growsUp == (expected == .bottom))
            }
        }
    }
    // The left edge's line is closer, but its Copy button sits two slots above the corner.
    let pointer = CGPoint(x: frame.minX - 2, y: frame.minY - 20)
    let dock = ResultActionDock(frame: frame, visibleFrame: screen, pointer: pointer, widths: widths, preferredIndex: 0)
    #expect(dock.edge == .bottom)
}

@MainActor
@Test func smartDockKeepsScreenCoordinatesThroughStreamingCompletionAndFollowUp() throws {
    let screen = CGRect(x: 0, y: 0, width: 1280, height: 800)
    let bounds = screen.insetBy(dx: 16, dy: 16)
    for startY in [CGFloat(120), CGFloat(510)] {
        let frame = CGRect(x: 240, y: startY, width: 560, height: ResultPanelState.completedMinimumHeight)
        let panel = ResultPanelState()
        func begin() {
            panel.configureLoading(title: "A", subtitle: "B", summaryText: "Input", statusText: "Waiting",
                                   isPinned: false, actionLayout: .followMouse, primaryActionTitle: "Replace",
                                   secondaryActionTitle: "Append", preferredWidth: frame.width, maxPanelHeight: 740,
                                   startCollapsed: true)
            panel.onPrimaryAction = { _ in }
            panel.onSecondaryAction = { _ in }
        }
        begin()
        panel.setActionLayout(.followMouse, panelFrame: frame, visibleFrame: screen,
                              mouseLocation: CGPoint(x: frame.minX - 20, y: frame.midY))
        let dock = try #require(panel.actionDock)
        #expect(dock.edge == .leading)
        #expect(dock.growsUp == (frame.midY < screen.midY))
        let anchor = frame.maxY - panel.preferredActionRailTopOffset(for: frame.height)
        var current = frame
        func checkFrame(_ height: CGFloat) {
            current = ResultActionDock.resizedFrame(from: current, height: height, dock: panel.actionDock, bounds: bounds)
            #expect(bounds.contains(current))
            #expect(panel.actionRailEdge == .leading)
            #expect(current.maxY - panel.preferredActionRailTopOffset(for: current.height) == anchor)
        }
        panel.expandLoadingLayout()
        panel.upsertServiceGroup(id: UUID(), serviceName: "B", contentText: "Partial", order: 0, isStreaming: true)
        checkFrame(panel.preferredHeight())
        checkFrame(740)
        #expect(current.height < 740)
        panel.apply(snapshot: .init(title: "A", subtitle: "B", text: "Done", statusText: "Ready",
                                    statusSymbol: "sparkles", primaryActionTitle: "Replace", onPrimaryAction: { _ in },
                                    secondaryActionTitle: "Append", onSecondaryAction: { _ in }, onClose: {}))
        checkFrame(panel.preferredHeight())
        begin()
        panel.expandLoadingLayout()
        checkFrame(380)
        panel.clearContent()
        #expect(panel.actionDock == nil)
    }
}

@MainActor
@Test func choosingAManualLayoutReleasesTheSmartDock() {
    let panel = ResultPanelState()
    let frame = CGRect(x: 50, y: 50, width: 560, height: 220)
    let screen = CGRect(x: 0, y: 0, width: 1280, height: 960)
    panel.apply(snapshot: .init(title: "A", subtitle: "B", text: "Done", statusText: "Ready", statusSymbol: "sparkles",
                                primaryActionTitle: "Close", onPrimaryAction: { _ in }, secondaryActionTitle: nil,
                                onSecondaryAction: nil, onClose: {}))
    for layout in [ResultWindowActionLayout.followMouse, .leadingRail, .bottomBar] {
        panel.setActionLayout(layout, panelFrame: frame, visibleFrame: screen,
                              mouseLocation: CGPoint(x: frame.maxX + 20, y: frame.midY))
        switch layout {
        case .followMouse: #expect(panel.displayedActionEdge == .trailing && panel.actionDock != nil)
        case .leadingRail: #expect(panel.displayedActionEdge == .leading && panel.actionDock == nil)
        case .bottomBar: #expect(panel.displayedActionEdge == .bottom && panel.actionDock == nil)
        }
    }
}
