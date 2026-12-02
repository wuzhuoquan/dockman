import AppKit
import Foundation

let size = 1024
let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
    NSColor(srgbRed: 0.07, green: 0.11, blue: 0.09, alpha: 1).setFill()
    rect.fill()

    let path = NSBezierPath()
    let mid = CGFloat(size) * 0.46
    func point(_ x: CGFloat, _ dy: CGFloat) -> CGPoint {
        CGPoint(x: x, y: mid + dy)
    }
    path.move(to: point(120, 0))
    path.line(to: point(300, 0))
    path.line(to: point(390, -78))
    path.line(to: point(490, 300))
    path.line(to: point(590, -230))
    path.line(to: point(680, 0))
    path.line(to: point(904, 0))
    path.lineWidth = 58
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    NSColor(srgbRed: 0.30, green: 0.90, blue: 0.52, alpha: 1).setStroke()
    path.stroke()
    return true
}

guard let tiff = image.tiffRepresentation,
      let rep = NSBitmapImageRep(data: tiff),
      let png = rep.representation(using: NSBitmapImageRep.FileType.png, properties: [:]) else {
    fputs("无法生成图标\n", stderr)
    exit(1)
}

let output = URL(fileURLWithPath: CommandLine.arguments[1])
try png.write(to: output)
