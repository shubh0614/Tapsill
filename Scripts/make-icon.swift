// Draws the app icon: swift Scripts/make-icon.swift  →  Resources/AppIcon.icns
import AppKit

func color(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

/// Artwork on a 1024-point canvas; the tile follows Apple's 824-point icon grid.
func draw() {
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = .black.withAlphaComponent(0.3)
    shadow.shadowOffset = NSSize(width: 0, height: -10)
    shadow.shadowBlurRadius = 20
    shadow.set()
    color(0xE8452C).setFill()
    tile.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: color(0xFF7A45), ending: color(0xDD3527))!.draw(in: tile, angle: -90)

    // The rim, all the way round.
    let r = NSRect(x: 232, y: 232, width: 560, height: 560), radius: CGFloat = 104
    let rim = NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius)
    rim.lineWidth = 76
    color(0x7A1410, 0.38).setStroke()
    rim.stroke()

    // The level: up the right edge, round the corner, to the fingertip.
    let end = NSPoint(x: 452, y: r.maxY)
    let level = NSBezierPath()
    level.move(to: NSPoint(x: r.maxX, y: 350))
    level.line(to: NSPoint(x: r.maxX, y: r.maxY - radius))
    level.appendArc(withCenter: NSPoint(x: r.maxX - radius, y: r.maxY - radius), radius: radius, startAngle: 0, endAngle: 90)
    level.line(to: end)
    level.lineWidth = 76
    level.lineCapStyle = .round
    color(0xFFF3E4).setStroke()
    level.stroke()

    NSGraphicsContext.saveGraphicsState()
    let lift = NSShadow()
    lift.shadowColor = color(0x5A0E0A, 0.45)
    lift.shadowOffset = NSSize(width: 0, height: -10)
    lift.shadowBlurRadius = 22
    lift.set()
    NSColor.white.setFill()
    NSBezierPath(ovalIn: NSRect(x: end.x - 78, y: end.y - 78, width: 156, height: 156)).fill()
    NSGraphicsContext.restoreGraphicsState()
}

let folder = FileManager.default.temporaryDirectory.appending(path: "AppIcon-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                                      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSGraphicsContext.current!.cgContext.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
        draw()
        try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appending(path: "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"))
    }
}
let tool = Process()
tool.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
tool.arguments = ["-c", "icns", folder.path, "-o", "Resources/AppIcon.icns"]
try tool.run()
tool.waitUntilExit()
if CommandLine.arguments.count > 1 { try FileManager.default.copyItem(at: folder, to: URL(fileURLWithPath: CommandLine.arguments[1])) }
try FileManager.default.removeItem(at: folder)
exit(tool.terminationStatus)
