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

    // Matte midnight-obsidian base gradient (#0B1220 -> #060A12).
    let baseGrad = NSGradient(colors: [
        NSColor(calibratedRed: 0.08, green: 0.13, blue: 0.24, alpha: 1.0),
        NSColor(calibratedRed: 0.04, green: 0.07, blue: 0.13, alpha: 1.0),
        NSColor(calibratedRed: 0.02, green: 0.04, blue: 0.07, alpha: 1.0)
    ], atLocations: [0.0, 0.55, 1.0], colorSpace: .deviceRGB)!
    baseGrad.draw(in: squircle, angle: -90)

    NSGraphicsContext.saveGraphicsState()
    squircle.addClip()

    // Electric sapphire-to-cyan diagonal ribbon (#2563EB -> #0EA5E9).
    let accentPath = NSBezierPath()
    accentPath.move(to: NSPoint(x: rect.minX + rect.width * 0.40, y: rect.minY))
    accentPath.line(to: NSPoint(x: rect.maxX, y: rect.minY))
    accentPath.line(to: NSPoint(x: rect.maxX, y: rect.maxY))
    accentPath.line(to: NSPoint(x: rect.minX + rect.width * 0.66, y: rect.maxY))
    accentPath.close()
    let blueGlow = NSGradient(colors: [
        NSColor(calibratedRed: 0.06, green: 0.65, blue: 0.91, alpha: 0.90),
        NSColor(calibratedRed: 0.15, green: 0.39, blue: 0.92, alpha: 0.72),
        NSColor(calibratedRed: 0.05, green: 0.12, blue: 0.28, alpha: 0.18)
    ], atLocations: [0.0, 0.55, 1.0], colorSpace: .deviceRGB)!
    blueGlow.draw(in: accentPath, angle: -45)

    // Sharp white geometric parallel bridge slashes.
    let cx = rect.midX
    let cy = rect.midY
    let u = rect.width

    let primaryBar = NSBezierPath()
    primaryBar.move(to: NSPoint(x: cx - u * 0.24, y: cy - u * 0.26))
    primaryBar.line(to: NSPoint(x: cx - u * 0.06, y: cy + u * 0.26))
    primaryBar.line(to: NSPoint(x: cx + u * 0.07, y: cy + u * 0.26))
    primaryBar.line(to: NSPoint(x: cx - u * 0.11, y: cy - u * 0.26))
    primaryBar.close()
    NSColor.white.setFill()
    primaryBar.fill()

    let secondaryBar = NSBezierPath()
    secondaryBar.move(to: NSPoint(x: cx + u * 0.03, y: cy - u * 0.14))
    secondaryBar.line(to: NSPoint(x: cx + u * 0.13, y: cy + u * 0.16))
    secondaryBar.line(to: NSPoint(x: cx + u * 0.25, y: cy + u * 0.16))
    secondaryBar.line(to: NSPoint(x: cx + u * 0.15, y: cy - u * 0.14))
    secondaryBar.close()
    NSColor(calibratedRed: 0.93, green: 0.98, blue: 1.0, alpha: 0.94).setFill()
    secondaryBar.fill()

    NSGraphicsContext.restoreGraphicsState()

    // Specular inner rim.
    NSColor(calibratedRed: 0.45, green: 0.78, blue: 1.0, alpha: 0.22).setStroke()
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
