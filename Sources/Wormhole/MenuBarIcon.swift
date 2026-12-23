import AppKit

/// Wormhole motif: a drop coming off a black edge. Same drawing as scripts/make-icon.swift.
enum MenuBarIcon {
    static func image() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            NSColor.black.setFill()
            let edge = NSBezierPath()
            edge.move(to: NSPoint(x: 1, y: 2))
            edge.line(to: NSPoint(x: 17, y: 2))
            edge.line(to: NSPoint(x: 17, y: 4))
            edge.curve(to: NSPoint(x: 9, y: 11), controlPoint1: NSPoint(x: 12, y: 4), controlPoint2: NSPoint(x: 12.5, y: 11))
            edge.curve(to: NSPoint(x: 1, y: 4), controlPoint1: NSPoint(x: 5.5, y: 11), controlPoint2: NSPoint(x: 6, y: 4))
            edge.close()
            edge.fill()
            NSBezierPath(ovalIn: NSRect(x: 7.2, y: 12.6, width: 3.6, height: 3.6)).fill()
            return true
        }
        image.isTemplate = true
        return image
    }
}
