import AppKit
import Foundation

let size = 1024
guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: size,
    pixelsHigh: size,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fputs("无法创建画布\n", stderr)
    exit(1)
}
rep.size = NSSize(width: size, height: size)

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSColor.clear.setFill()
NSRect(x: 0, y: 0, width: size, height: size).fill()

let canvas = CGFloat(size)
let bleed: CGFloat = 1
let shape = NSBezierPath(
    roundedRect: NSRect(x: bleed, y: bleed, width: canvas - bleed * 2, height: canvas - bleed * 2),
    xRadius: canvas * 0.223,
    yRadius: canvas * 0.223
)
let gradient = NSGradient(colors: [
    NSColor(srgbRed: 0.14, green: 0.20, blue: 0.17, alpha: 1),
    NSColor(srgbRed: 0.05, green: 0.08, blue: 0.07, alpha: 1)
])!
gradient.draw(in: shape, angle: -90)

let pulse = NSBezierPath()
let marks: [(CGFloat, CGFloat)] = [
    (0.18, 0.50),
    (0.34, 0.50),
    (0.42, 0.41),
    (0.50, 0.73),
    (0.58, 0.27),
    (0.66, 0.50),
    (0.82, 0.50)
]
pulse.move(to: CGPoint(x: marks[0].0 * canvas, y: marks[0].1 * canvas))
for mark in marks.dropFirst() {
    pulse.line(to: CGPoint(x: mark.0 * canvas, y: mark.1 * canvas))
}
pulse.lineWidth = canvas * 0.068
pulse.lineCapStyle = .round
pulse.lineJoinStyle = .round
NSColor(srgbRed: 0.30, green: 0.90, blue: 0.52, alpha: 1).setStroke()
pulse.stroke()

NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: NSBitmapImageRep.FileType.png, properties: [:]) else {
    fputs("无法导出图标\n", stderr)
    exit(1)
}
try png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
