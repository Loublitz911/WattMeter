// Zeichnet das App-Symbol (1024 × 1024 PNG): grüne Kachel, Messbogen, Blitz.
import AppKit

let out = CommandLine.arguments[1]
let side = 1024
guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side,
                                 bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                 colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0)
else { fatalError("Bitmap") }
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// macOS-Raster: 824 × 824 große Kachel mittig auf 1024 × 1024
let body = NSRect(x: 100, y: 100, width: 824, height: 824)
let shape = NSBezierPath(roundedRect: body, xRadius: 185, yRadius: 185)

NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
shadow.shadowBlurRadius = 22
shadow.shadowOffset = NSSize(width: 0, height: -8)
shadow.set()
NSColor.black.setFill()
shape.fill()
NSGraphicsContext.restoreGraphicsState()

NSGraphicsContext.saveGraphicsState()
shape.addClip()
NSGradient(colors: [NSColor(srgbRed: 0.22, green: 0.87, blue: 0.55, alpha: 1),
                    NSColor(srgbRed: 0.02, green: 0.47, blue: 0.33, alpha: 1)])!
    .draw(in: body, angle: -90)
NSGradient(colors: [NSColor.white.withAlphaComponent(0.20), NSColor.white.withAlphaComponent(0)])!
    .draw(in: NSRect(x: 100, y: 540, width: 824, height: 384), angle: -90)
NSGraphicsContext.restoreGraphicsState()

// Messbogen
let center = NSPoint(x: 512, y: 486)
func arc(_ from: CGFloat, _ to: CGFloat, _ color: NSColor) {
    let p = NSBezierPath()
    p.appendArc(withCenter: center, radius: 268, startAngle: from, endAngle: to, clockwise: true)
    p.lineWidth = 60
    p.lineCapStyle = .round
    color.setStroke()
    p.stroke()
}
arc(220, -40, NSColor.white.withAlphaComponent(0.28))
arc(220, 32, NSColor.white)

// Blitz (SF Symbol, weiß eingefärbt)
let config = NSImage.SymbolConfiguration(pointSize: 300, weight: .heavy)
guard let symbol = NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: nil)?
        .withSymbolConfiguration(config) else { fatalError("Symbol") }
let height: CGFloat = 360
let size = NSSize(width: symbol.size.width * height / symbol.size.height, height: height)
let white = NSImage(size: size, flipped: false) { rect in
    symbol.draw(in: rect)
    NSColor.white.set()
    rect.fill(using: .sourceAtop)
    return true
}
NSGraphicsContext.saveGraphicsState()
let boltShadow = NSShadow()
boltShadow.shadowColor = NSColor(srgbRed: 0, green: 0.25, blue: 0.15, alpha: 0.35)
boltShadow.shadowBlurRadius = 18
boltShadow.shadowOffset = NSSize(width: 0, height: -6)
boltShadow.set()
white.draw(in: NSRect(x: center.x - size.width / 2, y: center.y - size.height / 2 - 6,
                      width: size.width, height: size.height))
NSGraphicsContext.restoreGraphicsState()

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
