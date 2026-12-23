// Regenerate artwork with "make icon". All coordinates are in a 1024-point, top-left canvas.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func render(pixels: Int, to url: URL) throws {
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                            bytesPerRow: 0, space: colorSpace,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(pixels) / 1024
    context.translateBy(x: 0, y: CGFloat(pixels))
    context.scaleBy(x: scale, y: -scale)

    func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(colorSpace: colorSpace, components: [
            CGFloat((hex >> 16) & 255) / 255, CGFloat((hex >> 8) & 255) / 255,
            CGFloat(hex & 255) / 255, alpha
        ])!
    }

    func fill(_ path: CGPath, colors: [CGColor], from start: CGPoint, to end: CGPoint) {
        context.saveGState()
        context.addPath(path)
        context.clip()
        let gradient = CGGradient(colorsSpace: colorSpace, colors: colors as CFArray, locations: nil)!
        context.drawLinearGradient(gradient, start: start, end: end, options: [.drawsAfterEndLocation, .drawsBeforeStartLocation])
        context.restoreGState()
    }

    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824),
                      cornerWidth: 188, cornerHeight: 188, transform: nil)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -14 * scale), blur: 24 * scale, color: color(0x021327, 0.32))
    context.setFillColor(color(0x102A43))
    context.addPath(tile)
    context.fillPath()
    context.restoreGState()
    fill(tile, colors: [color(0x255470), color(0x102D4A), color(0x09152B)],
         from: CGPoint(x: 650, y: 100), to: CGPoint(x: 380, y: 900))
    context.addPath(tile)
    context.setStrokeColor(color(0xFFFFFF, 0.23))
    context.setLineWidth(5)
    context.strokePath()

    for (index, width) in [268, 146, 101].enumerated() {
        let rect = CGRect(x: 229, y: 270 + index * 114, width: width, height: 51)
        let line = CGPath(roundedRect: rect, cornerWidth: 25.5, cornerHeight: 25.5, transform: nil)
        context.addPath(line)
        context.setFillColor(color(0xC4F7FF, 0.91 - CGFloat(index) * 0.14))
        context.fillPath()
    }

    let cursor = CGMutablePath()
    cursor.move(to: CGPoint(x: 423, y: 398))
    cursor.addQuadCurve(to: CGPoint(x: 453, y: 370), control: CGPoint(x: 412, y: 359))
    cursor.addLine(to: CGPoint(x: 786, y: 508))
    cursor.addQuadCurve(to: CGPoint(x: 785, y: 560), control: CGPoint(x: 835, y: 536))
    cursor.addLine(to: CGPoint(x: 655, y: 597))
    cursor.addLine(to: CGPoint(x: 776, y: 735))
    cursor.addQuadCurve(to: CGPoint(x: 773, y: 767), control: CGPoint(x: 792, y: 753))
    cursor.addLine(to: CGPoint(x: 724, y: 809))
    cursor.addQuadCurve(to: CGPoint(x: 695, y: 806), control: CGPoint(x: 707, y: 822))
    cursor.addLine(to: CGPoint(x: 578, y: 666))
    cursor.addLine(to: CGPoint(x: 518, y: 790))
    cursor.addQuadCurve(to: CGPoint(x: 470, y: 780), control: CGPoint(x: 482, y: 836))
    cursor.closeSubpath()
    fill(cursor, colors: [color(0xFFFFFF), color(0xDAEAFF)],
         from: CGPoint(x: 540, y: 459), to: CGPoint(x: 710, y: 807))

    let star = CGMutablePath()
    star.move(to: CGPoint(x: 689, y: 198))
    star.addCurve(to: CGPoint(x: 817, y: 326), control1: CGPoint(x: 713, y: 287), control2: CGPoint(x: 728, y: 302))
    star.addCurve(to: CGPoint(x: 689, y: 454), control1: CGPoint(x: 728, y: 350), control2: CGPoint(x: 713, y: 365))
    star.addCurve(to: CGPoint(x: 561, y: 326), control1: CGPoint(x: 665, y: 365), control2: CGPoint(x: 650, y: 350))
    star.addCurve(to: CGPoint(x: 689, y: 198), control1: CGPoint(x: 650, y: 302), control2: CGPoint(x: 665, y: 287))
    star.closeSubpath()
    context.addPath(star)
    context.setLineJoin(.round)
    context.setLineWidth(13)
    context.setStrokeColor(color(0x66F3D2))
    context.setFillColor(color(0x66F3D2))
    context.drawPath(using: .fillStroke)

    let image = context.makeImage()!
    let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
}

let directory = URL(fileURLWithPath: "Build/OneclickAI.iconset")
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(size)x\(size)" + (scale == 1 ? "" : "@2x") + ".png"
        try render(pixels: size * scale, to: directory.appendingPathComponent(name))
    }
}
