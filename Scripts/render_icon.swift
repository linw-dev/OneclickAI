// Regenerate with "make icon". Coordinates use a 1024-point, top-left canvas.
// For the README and offline pages, copy Build/OneclickAI.iconset/icon_256x256.png to docs/images/app-icon.png.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Continuous corners with a flat center along each edge.
func background() -> CGPath {
    let tile = CGMutablePath()
    tile.move(to: CGPoint(x: 356, y: 100))
    tile.addLine(to: CGPoint(x: 668, y: 100))
    tile.addCurve(to: CGPoint(x: 924, y: 356), control1: CGPoint(x: 838, y: 100), control2: CGPoint(x: 924, y: 186))
    tile.addLine(to: CGPoint(x: 924, y: 668))
    tile.addCurve(to: CGPoint(x: 668, y: 924), control1: CGPoint(x: 924, y: 838), control2: CGPoint(x: 838, y: 924))
    tile.addLine(to: CGPoint(x: 356, y: 924))
    tile.addCurve(to: CGPoint(x: 100, y: 668), control1: CGPoint(x: 186, y: 924), control2: CGPoint(x: 100, y: 838))
    tile.addLine(to: CGPoint(x: 100, y: 356))
    tile.addCurve(to: CGPoint(x: 356, y: 100), control1: CGPoint(x: 100, y: 186), control2: CGPoint(x: 186, y: 100))
    tile.closeSubpath()
    return tile
}

// The middle text line flows directly into the sparkle, with no overlapping edges.
func textFlow(pixels: Int) -> CGPath {
    let mark = CGMutablePath()
    // Give the short lines their own pixel rows even in Finder's smallest list view.
    let pitch: CGFloat
    switch pixels {
    case 16: pitch = 160
    case 32: pitch = 128
    case 64: pitch = 112
    default: pitch = 108
    }
    let radius: CGFloat = pixels == 16 ? 40 : 32
    for y in [512 - pitch, 512 + pitch] {
        mark.addRoundedRect(in: CGRect(x: 200, y: y - radius, width: 276, height: 2 * radius),
                            cornerWidth: radius, cornerHeight: radius)
    }

    let half: CGFloat = pixels == 16 ? 52 : 32
    let tip: CGFloat = pixels == 16 ? 206 : 178
    let neck: CGFloat = pixels == 16 ? 30 : (pixels == 32 ? 16 : 8)
    let top = 512 - tip
    let bottom = 512 + tip
    mark.move(to: CGPoint(x: 200 + half, y: 512 - half))
    mark.addLine(to: CGPoint(x: 510, y: 512 - half))
    mark.addCurve(to: CGPoint(x: 660 - neck, y: top + neck),
                  control1: CGPoint(x: 598, y: 512 - half), control2: CGPoint(x: 628, y: 442))
    mark.addCurve(to: CGPoint(x: 660 + neck, y: top + neck),
                  control1: CGPoint(x: 660 - neck * 0.75, y: top - neck / 3),
                  control2: CGPoint(x: 660 + neck * 0.75, y: top - neck / 3))
    mark.addCurve(to: CGPoint(x: 818, y: 508 - neck),
                  control1: CGPoint(x: 680 + neck, y: 444), control2: CGPoint(x: 718, y: 484 - neck))
    mark.addCurve(to: CGPoint(x: 818, y: 516 + neck),
                  control1: CGPoint(x: 840, y: 505), control2: CGPoint(x: 840, y: 519))
    mark.addCurve(to: CGPoint(x: 660 + neck, y: bottom - neck),
                  control1: CGPoint(x: 718, y: 540 + neck), control2: CGPoint(x: 680 + neck, y: 580))
    mark.addCurve(to: CGPoint(x: 660 - neck, y: bottom - neck),
                  control1: CGPoint(x: 660 + neck * 0.75, y: bottom + neck / 3),
                  control2: CGPoint(x: 660 - neck * 0.75, y: bottom + neck / 3))
    mark.addCurve(to: CGPoint(x: 510, y: 512 + half),
                  control1: CGPoint(x: 628, y: 582), control2: CGPoint(x: 598, y: 512 + half))
    mark.addLine(to: CGPoint(x: 200 + half, y: 512 + half))
    mark.addArc(center: CGPoint(x: 200 + half, y: 512), radius: half,
                startAngle: .pi / 2, endAngle: 3 * .pi / 2, clockwise: false)
    mark.closeSubpath()
    return mark
}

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

    func shadow(_ path: CGPath, opacity: CGFloat) {
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -12 * scale), blur: 21 * scale, color: color(0x020417, opacity))
        context.setFillColor(color(0x080A17))
        context.addPath(path)
        context.fillPath()
        context.restoreGState()
    }

    let tile = background()
    shadow(tile, opacity: 0.3)
    fill(tile, colors: [color(0x565A6C), color(0x303344), color(0x1C1F2E), color(0x131523),
                        color(0x0F1120), color(0x0B0D1B), color(0x070814)],
         from: CGPoint(x: 170, y: 145), to: CGPoint(x: 744, y: 888))
    if pixels >= 64 {
        // Cast a soft inner highlight from just outside the tile.
        context.saveGState()
        context.addPath(tile)
        context.clip()
        context.setShadow(offset: CGSize(width: 4 * scale, height: -5 * scale),
                          blur: 14 * scale, color: color(0xE5EBFF, 0.17))
        context.addRect(CGRect(x: 0, y: 0, width: 1024, height: 1024))
        context.addPath(tile)
        context.fillPath(using: .evenOdd)
        context.restoreGState()
    }

    let mark = textFlow(pixels: pixels)
    if pixels >= 64 { shadow(mark, opacity: 0.58) }
    fill(mark, colors: [color(0xFBFCFF), color(0xC3FAE6), color(0x79F9D5), color(0x06F1CF), color(0x00E7D2)],
         from: CGPoint(x: 204, y: 455), to: CGPoint(x: 780, y: 509))
    fill(mark, colors: [color(0xFFFFFF, 0.42), color(0xFFFFFF, 0), color(0x009FBA, 0.06)],
         from: CGPoint(x: 620, y: 344), to: CGPoint(x: 595, y: 654))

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
