// Draws the 1024×1024 app icon with CoreGraphics. Run in CI: swift scripts/make_icon.swift <output.png>
// Design: a cube outline with LiDAR points and a scan line, inside a camera viewfinder, on a blue gradient.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let size = 1024
let space = CGColorSpaceCreateDeviceRGB()
guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                          space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { exit(1) }
// Work with the origin at the top-left, like most drawing tools.
ctx.translateBy(x: 0, y: CGFloat(size))
ctx.scaleBy(x: 1, y: -1)

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: a)
}

let gradient = CGGradient(colorsSpace: space, colors: [color(11, 27, 58), color(30, 79, 216)] as CFArray,
                          locations: [0, 1])!
ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size), options: [])

let cx: CGFloat = 512, cy: CGFloat = 520, s: CGFloat = 230, h = 0.866 * s
let top = CGPoint(x: cx, y: cy - s), upperRight = CGPoint(x: cx + h, y: cy - s / 2)
let lowerRight = CGPoint(x: cx + h, y: cy + s / 2), bottom = CGPoint(x: cx, y: cy + s)
let lowerLeft = CGPoint(x: cx - h, y: cy + s / 2), upperLeft = CGPoint(x: cx - h, y: cy - s / 2)
let centre = CGPoint(x: cx, y: cy)
let cyan = color(92, 225, 255)

func fill(_ pts: [CGPoint], _ c: CGColor) {
    ctx.beginPath(); ctx.addLines(between: pts); ctx.closePath()
    ctx.setFillColor(c); ctx.fillPath()
}
fill([top, upperRight, centre, upperLeft], color(120, 220, 255, 0.35))
fill([upperLeft, centre, bottom, lowerLeft], color(120, 220, 255, 0.18))
fill([centre, upperRight, lowerRight, bottom], color(120, 220, 255, 0.10))

ctx.setLineCap(.round)
ctx.setLineJoin(.round)
ctx.setStrokeColor(color(255, 255, 255))
ctx.setLineWidth(18)
ctx.beginPath(); ctx.addLines(between: [top, upperRight, lowerRight, bottom, lowerLeft, upperLeft]); ctx.closePath()
ctx.strokePath()
for p in [upperLeft, upperRight, bottom] {
    ctx.beginPath(); ctx.move(to: centre); ctx.addLine(to: p); ctx.strokePath()
}

// Scan line with a soft glow.
let scanY: CGFloat = 600
ctx.setStrokeColor(color(92, 225, 255, 0.25)); ctx.setLineWidth(60)
ctx.beginPath(); ctx.move(to: CGPoint(x: 170, y: scanY)); ctx.addLine(to: CGPoint(x: 854, y: scanY)); ctx.strokePath()
ctx.setStrokeColor(cyan); ctx.setLineWidth(10)
ctx.beginPath(); ctx.move(to: CGPoint(x: 170, y: scanY)); ctx.addLine(to: CGPoint(x: 854, y: scanY)); ctx.strokePath()

// LiDAR points on the corners.
ctx.setFillColor(cyan)
for p in [top, upperRight, lowerRight, bottom, lowerLeft, upperLeft, centre] {
    ctx.fillEllipse(in: CGRect(x: p.x - 16, y: p.y - 16, width: 32, height: 32))
}

// Viewfinder corners.
ctx.setStrokeColor(color(255, 255, 255, 0.9)); ctx.setLineWidth(40)
let inset: CGFloat = 150, arm: CGFloat = 150, far = CGFloat(size) - inset
for (x, y, dx, dy) in [(inset, inset, 1.0, 1.0), (far, inset, -1.0, 1.0), (inset, far, 1.0, -1.0), (far, far, -1.0, -1.0)] {
    ctx.beginPath()
    ctx.move(to: CGPoint(x: x, y: y + dy * arm))
    ctx.addLine(to: CGPoint(x: x, y: y))
    ctx.addLine(to: CGPoint(x: x + dx * arm, y: y))
    ctx.strokePath()
}

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png")
guard let image = ctx.makeImage(),
      let dest = CGImageDestinationCreateWithURL(out as CFURL, UTType.png.identifier as CFString, 1, nil) else { exit(1) }
CGImageDestinationAddImage(dest, image, nil)
exit(CGImageDestinationFinalize(dest) ? 0 : 1)
