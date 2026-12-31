import SwiftUI

/// Device-independent illustration shared by the desktop and the action swatches.
struct FusionWallpaper: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            guard w > 0, h > 0 else { return }
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: w * x, y: h * y) }
            func sheet(_ heights: [CGFloat], _ hues: [UInt32], from: CGPoint, to: CGPoint) {
                var edge = Path()
                edge.move(to: point(-0.02, heights[0]))
                edge.addCurve(to: point(1.02, heights[3]), control1: point(0.40, heights[1]), control2: point(0.74, heights[2]))
                var surface = edge
                surface.addLine(to: point(1.02, 1.04))
                surface.addLine(to: point(-0.02, 1.04))
                surface.closeSubpath()
                let colors = hues.map { rgb in
                    Color(red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
                }
                context.fill(surface, with: .linearGradient(Gradient(colors: colors), startPoint: from, endPoint: to))
                context.stroke(edge, with: .color(.white.opacity(0.6)), lineWidth: min(1.3, w / 225))
            }

            sheet([-0.05, -0.05, -0.05, -0.05], [0x60B3F6, 0xB2E5FF, 0x65CFFF], from: .zero, to: point(1, 0.38))
            guard !reduceTransparency else { return }
            sheet([0.17, 0.31, 0.25, 0.08], [0xB4CCFF, 0x3275DA, 0x77D6FF], from: point(0, 0.18), to: point(0.50, 0.55))
            sheet([0.24, 0.32, 0.38, 0.19], [0x0879DA, 0x70CBFA, 0xB8EDFF], from: point(0, 0.23), to: point(0.12, 0.74))
            sheet([0.50, 0.47, 0.15, -0.065], [0x2274CE, 0xB9EEFF, 0x0F90D8], from: point(0.78, 0.03), to: point(0.93, 0.24))
            sheet([0.70, 0.52, 0.35, 0.11], [0x64E3F1, 0x117CCA, 0x57D6E7], from: point(0.36, 0.81), to: point(0.03, 0.58))
            sheet([0.63, 0.71, 0.60, 0.40], [0x5BD7EE, 0x3386DB, 0xD4C7FF], from: point(0.10, 0.77), to: point(0.96, 0.45))
            sheet([0.86, 0.70, 0.62, 0.53], [0x2BB3D6, 0x93EDFB, 0x3E77D3], from: point(0.18, 1), to: point(0.90, 0.51))
            sheet([1.08, 0.80, 0.68, 0.61], [0x9BF1FF, 0x3CAEED, 0x3777DA], from: point(0.52, 1.01), to: point(0.84, 0.62))
            sheet([1.12, 1.07, 0.98, 0.84], [0xB8B9FE, 0x496FD5], from: point(0.86, 0.92), to: point(0.91, 1))
        }
        .overlay(Color.black.opacity(scheme == .dark ? 0.52 : 0))
        .accessibilityHidden(true).allowsHitTesting(false)
    }
}
