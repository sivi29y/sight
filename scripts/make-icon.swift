// Draws Sight's app icon: a simple eye inside a rounded box.
// Usage: swift scripts/make-icon.swift <output-dir>
// Writes icon-ios.png (1024, full bleed, iOS rounds the corners) and
// icon-mac.png (1024, macOS-style rounded tile with margin and shadow).
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? ".")
let size: CGFloat = 1024

let top = NSColor(srgbRed: 0.16, green: 0.42, blue: 0.62, alpha: 1)      // calm blue
let bottom = NSColor(srgbRed: 0.09, green: 0.24, blue: 0.40, alpha: 1)    // deep blue

func drawTile(in rect: CGRect, corner: CGFloat) {
    let tile = NSBezierPath(roundedRect: rect, xRadius: corner, yRadius: corner)
    NSGradient(starting: top, ending: bottom)!.draw(in: tile, angle: -90)

    let s = rect.width / size          // scale relative to a 1024 tile
    let cx = rect.midX, cy = rect.midY
    NSColor.white.setStroke()
    NSColor.white.setFill()

    // The box: a rounded square outline around the eye.
    let boxSide = 600 * s
    let box = NSBezierPath(roundedRect: CGRect(x: cx - boxSide / 2, y: cy - boxSide / 2, width: boxSide, height: boxSide),
                           xRadius: 120 * s, yRadius: 120 * s)
    box.lineWidth = 34 * s
    box.stroke()

    // The eye: two arcs meeting at pointed corners.
    let w = 420 * s, h = 250 * s
    let left = CGPoint(x: cx - w / 2, y: cy), right = CGPoint(x: cx + w / 2, y: cy)
    let eye = NSBezierPath()
    eye.move(to: left)
    eye.curve(to: right, controlPoint1: CGPoint(x: cx - w / 4, y: cy + h * 0.9), controlPoint2: CGPoint(x: cx + w / 4, y: cy + h * 0.9))
    eye.curve(to: left, controlPoint1: CGPoint(x: cx + w / 4, y: cy - h * 0.9), controlPoint2: CGPoint(x: cx - w / 4, y: cy - h * 0.9))
    eye.close()
    eye.lineWidth = 34 * s
    eye.lineJoinStyle = .round
    eye.stroke()

    // Iris and pupil.
    let r = 82 * s
    NSBezierPath(ovalIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)).fill()
    bottom.setFill()
    let p = 30 * s
    NSBezierPath(ovalIn: CGRect(x: cx - p + 18 * s, y: cy - p + 18 * s, width: p * 2, height: p * 2)).fill()
}

func render(_ name: String, _ draw: () -> Void) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    draw()
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name))
}

// iOS: square, full bleed, no transparency.
render("icon-ios.png") { drawTile(in: CGRect(x: 0, y: 0, width: size, height: size), corner: 0) }

// macOS: 824 pt tile centred in 1024 with a soft shadow (Apple's grid).
render("icon-mac.png") {
    let rect = CGRect(x: 100, y: 100, width: 824, height: 824)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
    shadow.shadowBlurRadius = 20
    shadow.shadowOffset = NSSize(width: 0, height: -10)
    shadow.set()
    bottom.setFill()
    NSBezierPath(roundedRect: rect, xRadius: 185, yRadius: 185).fill()   // shadow under the tile only
    NSGraphicsContext.restoreGraphicsState()
    drawTile(in: rect, corner: 185)
}
