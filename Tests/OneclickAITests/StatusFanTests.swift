import Foundation
import Testing
@testable import OneclickAI

@Test func statusFanUsesTheSameFiveTargetsForClicksAndDraggedReleases() {
    let centers = [
        CGPoint(x: 63, y: 54), CGPoint(x: 119, y: 131), CGPoint(x: 210, y: 160),
        CGPoint(x: 301, y: 131), CGPoint(x: 357, y: 54)
    ]
    let panel = CGRect(origin: .zero, size: StatusFanGeometry.size)
    for (index, point) in centers.enumerated() {
        let sector = StatusFanGeometry.sectors[index]
        #expect(panel.contains(sector.frame))
        #expect(StatusFanGeometry.index(at: point) == index)
        let label = CGPoint(x: sector.frame.minX + sector.labelCenter.x, y: sector.frame.minY + sector.labelCenter.y)
        #expect(StatusFanGeometry.index(at: label) == index)
        // Reject a regression that leaves only an icon-sized click target.
        for x: CGFloat in [-18, 18] {
            for y: CGFloat in [-18, 18] {
                #expect(StatusFanGeometry.index(at: CGPoint(x: point.x + x, y: point.y + y)) == index)
            }
        }
    }
}

@Test func statusFanLeavesTheHubToolbarAndGapsInactive() {
    for point in [CGPoint.zero, CGPoint(x: 210, y: 6), CGPoint(x: 210, y: 102),
                  CGPoint(x: 210, y: 215), CGPoint(x: 210, y: 243),
                  CGPoint(x: 415, y: 202), CGPoint(x: -1, y: 10),
                  CGPoint(x: 210, y: CGFloat.nan), CGPoint(x: CGFloat.infinity, y: 200)] {
        #expect(StatusFanGeometry.index(at: point) == nil)
    }
    for boundary in 0...5 {
        let angle = CGFloat(boundary) * .pi / 5
        for radius: CGFloat in [110, 152, 190] {
            let point = CGPoint(x: 210 + cos(angle) * radius, y: 6 + sin(angle) * radius)
            #expect(StatusFanGeometry.index(at: point) == nil)
        }
    }
}
