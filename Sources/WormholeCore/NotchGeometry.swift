import CoreGraphics

public struct ScreenInfo: Equatable, Sendable {
    /// Global AppKit coordinates (origin bottom-left).
    public var frame: CGRect
    /// NSScreen.auxiliaryTopLeftArea, already in global coordinates.
    public var auxiliaryTopLeft: CGRect?
    public var auxiliaryTopRight: CGRect?

    public init(frame: CGRect, auxiliaryTopLeft: CGRect?, auxiliaryTopRight: CGRect?) {
        self.frame = frame
        self.auxiliaryTopLeft = auxiliaryTopLeft
        self.auxiliaryTopRight = auxiliaryTopRight
    }
}

public enum NotchGeometry {
    public static let virtualSize = CGSize(width: 200, height: 32)
    public static let openSize = CGSize(width: 384, height: 120)
    /// The transparent window: room around the open capsule for its shoulders, the drop and their rebound.
    public static let panelSize = CGSize(width: 600, height: 216)

    public static func hasPhysicalNotch(_ s: ScreenInfo) -> Bool {
        s.auxiliaryTopLeft != nil && s.auxiliaryTopRight != nil
    }

    /// How far below the top edge the camera cutout floats: 0 for a notch, which hangs from the edge, and for screens
    /// without a cutout. The newer MacBook Pros have a hole instead, over which macOS draws its Dynamic Island. No API
    /// tells them apart, but the hole is 59 x 40 pt and a notch 185 x 32: a ratio, so it holds at any display scaling.
    public static func islandTop(_ s: ScreenInfo) -> CGFloat {
        let size = notchRect(s).size
        // Measured by third parties on a Mac17,13: 5 pt of the 40 are above the island.
        return hasPhysicalNotch(s) && size.width < 3 * size.height ? size.height / 8 : 0
    }

    public static func notchRect(_ s: ScreenInfo) -> CGRect {
        if let left = s.auxiliaryTopLeft, let right = s.auxiliaryTopRight {
            return CGRect(x: left.maxX, y: left.minY, width: right.minX - left.maxX, height: s.frame.maxY - left.minY)
        }
        return CGRect(x: s.frame.midX - virtualSize.width / 2, y: s.frame.maxY - virtualSize.height,
                      width: virtualSize.width, height: virtualSize.height)
    }

    public static func openRect(_ s: ScreenInfo) -> CGRect { hanging(openSize, s) }

    public static func panelRect(_ s: ScreenInfo) -> CGRect { hanging(panelSize, s) }

    /// The whole screen, centered on the notch like `panelRect`.
    public static func wideRect(_ s: ScreenInfo) -> CGRect {
        let x = notchRect(s).midX
        return hanging(CGSize(width: 2 * max(x - s.frame.minX, s.frame.maxX - x), height: s.frame.height), s)
    }

    /// A rect of `size` hanging from the top edge, centered on the notch.
    private static func hanging(_ size: CGSize, _ s: ScreenInfo) -> CGRect {
        CGRect(x: notchRect(s).midX - size.width / 2, y: s.frame.maxY - size.height, width: size.width, height: size.height)
    }

    /// A global point measured from the center of the notch on the top edge, y downwards.
    public static func fromNotch(_ p: CGPoint, _ s: ScreenInfo) -> CGPoint {
        CGPoint(x: p.x - notchRect(s).midX, y: s.frame.maxY - p.y)
    }

    public static func screenIndex(containing p: CGPoint, in screens: [ScreenInfo]) -> Int? {
        screens.firstIndex { contains($0.frame, p) }
    }

    /// Cocoa mouseLocation convention: x in [minX, maxX), y in (minY, maxY]. The top row (y == maxY, where the
    /// notch is) is inside, and a shared edge belongs to exactly one rect.
    public static func contains(_ r: CGRect, _ p: CGPoint) -> Bool {
        p.x >= r.minX && p.x < r.maxX && p.y > r.minY && p.y <= r.maxY
    }
}
