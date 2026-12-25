import AppKit

/// The app icon's rim and fingertip, as a template image that follows the menu bar's color.
enum MenuBarIcon {
    static let image: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let r = NSRect(x: 2.5, y: 2.5, width: 13, height: 12), radius: CGFloat = 3
            NSColor.black.withAlphaComponent(0.45).setStroke()
            let rim = NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius)
            rim.lineWidth = 1.5
            rim.stroke()

            NSColor.black.set()
            let level = NSBezierPath()
            level.move(to: NSPoint(x: r.maxX, y: 5.5))
            level.line(to: NSPoint(x: r.maxX, y: r.maxY - radius))
            level.appendArc(withCenter: NSPoint(x: r.maxX - radius, y: r.maxY - radius), radius: radius, startAngle: 0, endAngle: 90)
            level.line(to: NSPoint(x: 7.5, y: r.maxY))
            level.lineWidth = 2.25
            level.lineCapStyle = .round
            level.stroke()
            NSBezierPath(ovalIn: NSRect(x: 5, y: r.maxY - 2.5, width: 5, height: 5)).fill()
            return true
        }
        image.isTemplate = true
        return image
    }()
}
