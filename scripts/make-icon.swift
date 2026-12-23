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
    // Squircle with the standard 10 % margin; inside it, y grows downwards in units of the body's side.
    let body = NSRect(x: s * 0.1, y: s * 0.1, width: s * 0.8, height: s * 0.8)
    func p(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: body.minX + x * body.width, y: body.maxY - y * body.height) }
    let squircle = NSBezierPath(roundedRect: body, xRadius: body.width * 0.225, yRadius: body.width * 0.225)
    NSColor(white: 0.95, alpha: 1).setFill()
    squircle.fill()
    squircle.addClip()
    // The black edge stretches into a drop.
    NSColor.black.setFill()
    let edge = NSBezierPath()
    edge.move(to: p(0, 0))
    edge.line(to: p(1, 0))
    edge.line(to: p(1, 0.24))
    edge.curve(to: p(0.5, 0.63), controlPoint1: p(0.7, 0.24), controlPoint2: p(0.7, 0.63))
    edge.curve(to: p(0, 0.24), controlPoint1: p(0.3, 0.63), controlPoint2: p(0.3, 0.24))
    edge.close()
    edge.fill()
    // The drop that comes off it, the only color.
    NSColor(srgbRed: 0.45, green: 0.38, blue: 1, alpha: 1).setFill()
    let r = 0.075 * body.width, c = p(0.5, 0.78)
    NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)).fill()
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
