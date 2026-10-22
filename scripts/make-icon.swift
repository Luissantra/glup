#!/usr/bin/env swift
// Renders the app icon (same motif as MenuBarIcon) into build/AppIcon.iconset and Resources/AppIcon.icns.
import AppKit

let root = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent()
let set = root.appendingPathComponent("build/AppIcon.iconset")
try? FileManager.default.removeItem(at: set)
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)

func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px)
    // Squircle with the standard 10 % margin, then the motif scaled from the 18 pt menu bar drawing.
    let body = NSRect(x: s * 0.1, y: s * 0.1, width: s * 0.8, height: s * 0.8)
    NSColor(white: 0.1, alpha: 1).setFill()
    NSBezierPath(roundedRect: body, xRadius: body.width * 0.225, yRadius: body.width * 0.225).fill()
    let k = body.width * 0.8 / 18
    let c = NSPoint(x: body.midX, y: body.midY)
    let light = NSColor(white: 0.9, alpha: 1)
    func ring() -> NSBezierPath {
        let r = NSBezierPath(ovalIn: NSRect(x: -8.5 * k, y: -3 * k, width: 17 * k, height: 6 * k))
        r.lineWidth = 1.6 * k
        var t = AffineTransform(translationByX: c.x, byY: c.y)
        t.rotate(byDegrees: -20)
        r.transform(using: t)
        return r
    }
    light.setStroke()
    ring().stroke()  // whole ring, then a black disc with a light rim hides its back half
    NSColor.black.setFill()
    let disc = NSBezierPath(ovalIn: NSRect(x: c.x - 5 * k, y: c.y - 5 * k, width: 10 * k, height: 10 * k))
    disc.fill()
    disc.lineWidth = 0.6 * k
    disc.stroke()
    // Front half of the ring (lower side) passes over the disc.
    NSGraphicsContext.saveGraphicsState()
    var t = AffineTransform(translationByX: c.x, byY: c.y)
    t.rotate(byDegrees: -20)
    let clip = NSBezierPath(rect: NSRect(x: -20 * k, y: -20 * k, width: 40 * k, height: 20 * k))
    clip.transform(using: t)
    clip.addClip()
    ring().stroke()
    NSGraphicsContext.restoreGraphicsState()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try render(base).write(to: set.appendingPathComponent("icon_\(base)x\(base).png"))
    try render(base * 2).write(to: set.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", set.path, "-o", root.appendingPathComponent("Resources/AppIcon.icns").path]
try p.run(); p.waitUntilExit()
exit(p.terminationStatus)
