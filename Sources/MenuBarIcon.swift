import AppKit

/// The Half sun mark drawn in code as a template image, so macOS tints it
/// for light and dark menu bars automatically.
enum MenuBarIcon {
    static func make() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { rect in
            let s = rect.width / 100
            func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: x * s, y: y * s) }

            NSColor.black.setStroke()
            NSColor.black.setFill()

            let rays = NSBezierPath()
            rays.lineWidth = 9 * s
            rays.lineCapStyle = .round
            let segments: [(NSPoint, NSPoint)] = [
                (p(78, 50), p(90, 50)), (p(50, 78), p(50, 90)),
                (p(22, 50), p(10, 50)), (p(50, 22), p(50, 10)),
            ]
            for (a, b) in segments {
                rays.move(to: a)
                rays.line(to: b)
            }
            rays.stroke()

            let ring = NSBezierPath(ovalIn: NSRect(x: 32 * s, y: 32 * s, width: 36 * s, height: 36 * s))
            ring.lineWidth = 9 * s
            ring.stroke()

            // Left half filled: from the top, around the left side, to the bottom.
            let half = NSBezierPath()
            half.move(to: p(50, 32))
            half.appendArc(withCenter: p(50, 50), radius: 18 * s, startAngle: 270, endAngle: 90, clockwise: true)
            half.close()
            half.fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Luma"
        return image
    }
}
