import AppKit

/// Wormhole motif: a filled disc crossed by a tilted ring. Shared look with scripts/make-icon.swift.
enum MenuBarIcon {
    static func image() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(ovalIn: NSRect(x: rect.midX - 6, y: rect.midY - 6, width: 12, height: 12)).fill()
            NSColor.black.setStroke()
            let ring = NSBezierPath(ovalIn: NSRect(x: -7, y: -2.8, width: 14, height: 5.6))
            ring.lineWidth = 1.5
            var t = AffineTransform(translationByX: rect.midX + 1, byY: rect.midY - 1)
            t.rotate(byDegrees: -20)
            ring.transform(using: t)
            ring.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }
}
