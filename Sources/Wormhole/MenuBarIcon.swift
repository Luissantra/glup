import AppKit

/// Wormhole motif: a filled disc crossed by a tilted ring. Shared look with scripts/make-icon.swift: the ring's back
/// half goes behind the disc and its front half crosses it, knocked out of the disc so the template still shows it.
enum MenuBarIcon {
    static func image() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            var t = AffineTransform(translationByX: rect.midX, byY: rect.midY)
            t.rotate(byDegrees: -20)
            func ring() -> NSBezierPath {
                let ring = NSBezierPath(ovalIn: NSRect(x: -7.5, y: -2.7, width: 15, height: 5.4))
                ring.lineWidth = 1.5
                ring.transform(using: t)
                return ring
            }
            let disc = NSBezierPath(ovalIn: NSRect(x: rect.midX - 5, y: rect.midY - 5, width: 10, height: 10))
            NSColor.black.set()
            disc.fill()
            ring().stroke()
            // Front half (lower side in the ring's frame) over the disc: cut out of it.
            NSGraphicsContext.saveGraphicsState()
            let front = NSBezierPath(rect: NSRect(x: -10, y: -10, width: 20, height: 10))
            front.transform(using: t)
            front.addClip()
            disc.addClip()
            NSGraphicsContext.current?.compositingOperation = .destinationOut
            ring().stroke()
            NSGraphicsContext.restoreGraphicsState()
            return true
        }
        image.isTemplate = true
        return image
    }
}
