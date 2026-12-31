import CoreGraphics
import Testing
@testable import OneclickAI

@MainActor
@Test func resultPreviewKeepsDocumentAndDockInBounds() {
    for size in [CGSize(width: 654, height: 254), CGSize(width: 380, height: 326), CGSize(width: 490, height: 468)] {
        let screen = CGRect(origin: .zero, size: size)
        for position in ResultWindowPositionMode.allCases {
            for layout in ResultWindowActionLayout.allCases {
                for point in [CGPoint.zero, CGPoint(x: 1, y: 1)] {
                    let preview = ResultPreviewLayout(size: size, pointerAt: point, lastCenter: nil,
                                                      position: position, layout: layout, height: .percent100, extended: true)
                    #expect(screen.contains(preview.document))
                    #expect(screen.contains(preview.panel))
                    if layout == .bottomBar { #expect(preview.edge == .bottom) }
                    if layout == .leadingRail { #expect(preview.edge == .leading) }
                }
            }
        }
    }
}

@MainActor
@Test func resultPreviewRespondsToPointerHeightAndRememberedPosition() {
    let size = CGSize(width: 490, height: 468)
    func sample(_ x: CGFloat?, _ height: ResultWindowMaxHeightOption = .percent60,
                extended: Bool = false, last: CGPoint? = nil) -> ResultPreviewLayout {
        ResultPreviewLayout(size: size, pointerAt: x.map { CGPoint(x: $0, y: 0.5) },
                            lastCenter: last, position: last == nil ? .mouseRight : .rememberLast,
                            layout: .followMouse, height: height, extended: extended)
    }

    let initial = sample(nil)
    #expect(initial.edge == .leading)
    #expect(initial.panel.minX > initial.pointer.x)
    let right = sample(0.96)
    #expect(right.edge == .trailing)
    #expect(right.panel.maxX < right.pointer.x)
    let saved = CGPoint(x: right.panel.midX / size.width, y: right.panel.midY / size.height)
    #expect(abs(sample(0.02, last: saved).panel.midX - right.panel.midX) < 0.001)
    #expect(abs(sample(0.02, last: saved).panel.midY - right.panel.midY) < 0.001)
    #expect(sample(nil, .percent80).panel == initial.panel)
    #expect(sample(nil, .percent80, extended: true).panel.height > sample(nil, .percent50, extended: true).panel.height)
}

@MainActor
@Test func compactPreviewKeepsTheSelectedSentenceVisible() {
    let sample = ResultPreviewLayout(size: CGSize(width: 654, height: 254), pointerAt: nil, lastCenter: nil,
                                     position: .mouseRight, layout: .followMouse, height: .percent60, extended: false)
    #expect(sample.panel.minY >= sample.document.minY + 90)
    #expect(sample.panel.minX > sample.pointer.x)
}
