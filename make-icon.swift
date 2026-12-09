import AppKit
import Foundation

guard CommandLine.arguments.count == 2 else {
    fputs("Usage: make-icon.swift <iconset-dir>\n", stderr)
    exit(1)
}

let iconsetURL = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

func renderIcon(pixelSize: Int) -> Data? {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let s = CGFloat(pixelSize)
    let inset = s * 0.085
    let rect = NSRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let corner = rect.width * 0.23
    let squircle = NSBezierPath(roundedRect: rect, xRadius: corner, yRadius: corner)

    // Deep midnight-navy to sapphire gradient (#0B1325 -> #0F2754 -> #1947A6).
    let baseGrad = NSGradient(colors: [
        NSColor(calibratedRed: 0.10, green: 0.28, blue: 0.65, alpha: 1.0),
        NSColor(calibratedRed: 0.06, green: 0.15, blue: 0.33, alpha: 1.0),
        NSColor(calibratedRed: 0.04, green: 0.07, blue: 0.15, alpha: 1.0)
    ], atLocations: [0.0, 0.48, 1.0], colorSpace: .deviceRGB)!
    baseGrad.draw(in: squircle, angle: -90)

    NSGraphicsContext.saveGraphicsState()
    squircle.addClip()

    // Upper-center luminous cyan-blue radial glow behind the boost chevrons.
    let glowGrad = NSGradient(colors: [
        NSColor(calibratedRed: 0.06, green: 0.65, blue: 0.91, alpha: 0.36),
        NSColor(calibratedRed: 0.16, green: 0.44, blue: 0.96, alpha: 0.12),
        NSColor(calibratedRed: 0.04, green: 0.08, blue: 0.18, alpha: 0.0)
    ], atLocations: [0.0, 0.50, 1.0], colorSpace: .deviceRGB)!
    glowGrad.draw(in: squircle, relativeCenterPosition: NSPoint(x: 0.0, y: 0.32))

    let cx = rect.midX
    let minY = rect.minY
    let u = rect.width

    let emblemShadow = NSShadow()
    emblemShadow.shadowColor = NSColor(calibratedRed: 0.01, green: 0.03, blue: 0.08, alpha: 0.45)
    emblemShadow.shadowOffset = NSSize(width: 0, height: -u * 0.018)
    emblemShadow.shadowBlurRadius = max(1.0, u * 0.035)

    // 1. Lower Bridge Arch + Deck (bottom-middle in AppKit y-up coordinates).
    NSGraphicsContext.saveGraphicsState()
    emblemShadow.set()
    NSGraphicsContext.current?.cgContext.beginTransparencyLayer(auxiliaryInfo: nil)

    let deckRect = NSRect(
        x: cx - u * 0.33,
        y: minY + u * 0.315,
        width: u * 0.66,
        height: u * 0.062
    )
    let deckPath = NSBezierPath(roundedRect: deckRect, xRadius: u * 0.031, yRadius: u * 0.031)

    let archPath = NSBezierPath()
    archPath.move(to: NSPoint(x: cx - u * 0.285, y: minY + u * 0.32))
    archPath.line(to: NSPoint(x: cx + u * 0.285, y: minY + u * 0.32))
    archPath.line(to: NSPoint(x: cx + u * 0.285, y: minY + u * 0.205))
    archPath.line(to: NSPoint(x: cx + u * 0.205, y: minY + u * 0.205))
    archPath.curve(
        to: NSPoint(x: cx - u * 0.205, y: minY + u * 0.205),
        controlPoint1: NSPoint(x: cx + u * 0.165, y: minY + u * 0.322),
        controlPoint2: NSPoint(x: cx - u * 0.165, y: minY + u * 0.322)
    )
    archPath.line(to: NSPoint(x: cx - u * 0.285, y: minY + u * 0.205))
    archPath.close()

    NSColor(calibratedRed: 0.94, green: 0.97, blue: 1.0, alpha: 0.97).setFill()
    archPath.fill()
    deckPath.fill()
    NSGraphicsContext.current?.cgContext.endTransparencyLayer()
    NSGraphicsContext.restoreGraphicsState()

    // 2. Lower Boost Chevron (luminous sky-cyan #38BDF8).
    NSGraphicsContext.saveGraphicsState()
    emblemShadow.set()
    let lowerChevron = NSBezierPath()
    lowerChevron.move(to: NSPoint(x: cx - u * 0.165, y: minY + u * 0.47))
    lowerChevron.line(to: NSPoint(x: cx, y: minY + u * 0.605))
    lowerChevron.line(to: NSPoint(x: cx + u * 0.165, y: minY + u * 0.47))
    lowerChevron.lineWidth = max(1.6, u * 0.082)
    lowerChevron.lineCapStyle = .round
    lowerChevron.lineJoinStyle = .round
    NSColor(calibratedRed: 0.22, green: 0.74, blue: 0.97, alpha: 1.0).setStroke()
    lowerChevron.stroke()
    NSGraphicsContext.restoreGraphicsState()

    // 3. Upper Primary Boost Chevron (crisp white #FFFFFF).
    NSGraphicsContext.saveGraphicsState()
    emblemShadow.set()
    let upperChevron = NSBezierPath()
    upperChevron.move(to: NSPoint(x: cx - u * 0.23, y: minY + u * 0.615))
    upperChevron.line(to: NSPoint(x: cx, y: minY + u * 0.78))
    upperChevron.line(to: NSPoint(x: cx + u * 0.23, y: minY + u * 0.615))
    upperChevron.lineWidth = max(1.8, u * 0.095)
    upperChevron.lineCapStyle = .round
    upperChevron.lineJoinStyle = .round
    NSColor.white.setStroke()
    upperChevron.stroke()
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.restoreGraphicsState()

    // Specular inner rim.
    NSColor(calibratedRed: 0.48, green: 0.80, blue: 1.0, alpha: 0.26).setStroke()
    squircle.lineWidth = max(1.0, s * 0.012)
    squircle.stroke()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

let sizes: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (name, px) in sizes {
    guard let png = renderIcon(pixelSize: px) else {
        fputs("Failed to render \(name)\n", stderr)
        exit(1)
    }
    try png.write(to: iconsetURL.appendingPathComponent(name))
}
