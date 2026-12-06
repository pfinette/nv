import AppKit

// Draws nv's app icon on Apple's 1024 grid (824 pt squircle, 100 pt inset).
// One heavy 速 ("fast", from 速記, shorthand) in paper on a vermilion face, after Notational Velocity's site header.
//
// Usage: swift assets/icon.swift out.png

let args = CommandLine.arguments
guard args.count == 2 else { fatalError("usage: icon.swift out.png") }

let vermilion: UInt32 = 0xD8432A
let paper: UInt32 = 0xE2DED6

func rgb(_ v: UInt32, _ a: Double = 1) -> NSColor {
    NSColor(srgbRed: Double(v >> 16 & 0xFF) / 255, green: Double(v >> 8 & 0xFF) / 255, blue: Double(v & 0xFF) / 255, alpha: a)
}

/// Apple's superellipse, exponent 5.
func squircle(_ r: NSRect) -> NSBezierPath {
    let path = NSBezierPath()
    let n = 5.0
    for i in 0..<720 {
        let t = Double(i) / 720 * 2 * .pi
        let (c, s) = (cos(t), sin(t))
        let x = r.midX + r.width / 2 * copysign(pow(abs(c), 2 / n), c)
        let y = r.midY + r.height / 2 * copysign(pow(abs(s), 2 / n), s)
        i == 0 ? path.move(to: NSPoint(x: x, y: y)) : path.line(to: NSPoint(x: x, y: y))
    }
    path.close()
    return path
}

/// One glyph centered on `center`, by its ink bounds rather than its line box.
func glyph(_ ch: String, font: String, size: CGFloat, color: NSColor, center: NSPoint) {
    let f = NSFont(name: font, size: size)!
    let s = NSAttributedString(string: ch, attributes: [.font: f, .foregroundColor: color])
    let b = s.boundingRect(with: .zero, options: [.usesDeviceMetrics, .usesLineFragmentOrigin])
    s.draw(at: NSPoint(x: center.x - b.midX, y: center.y - b.midY))
}

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

let face = squircle(NSRect(x: 100, y: 100, width: 824, height: 824))
NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowOffset = NSSize(width: 0, height: -10)
shadow.shadowBlurRadius = 28
shadow.shadowColor = NSColor.black.withAlphaComponent(0.32)
shadow.set()
rgb(vermilion).setFill()
face.fill()
NSGraphicsContext.restoreGraphicsState()

// A thin rim inside the edge, so the face holds on white and on black.
NSGraphicsContext.saveGraphicsState()
face.addClip()
rgb(0x55524C, 0.6).setStroke()
face.lineWidth = 4
face.stroke()
NSGraphicsContext.restoreGraphicsState()

glyph("速", font: "HiraginoSans-W9", size: 640, color: rgb(paper), center: NSPoint(x: 512, y: 512))

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[1]))
