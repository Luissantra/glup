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

    public static func notchRect(_ s: ScreenInfo) -> CGRect {
        if let left = s.auxiliaryTopLeft, let right = s.auxiliaryTopRight {
            return CGRect(x: left.maxX, y: left.minY, width: right.minX - left.maxX, height: s.frame.maxY - left.minY)
        }
        return CGRect(x: s.frame.midX - virtualSize.width / 2, y: s.frame.maxY - virtualSize.height,
                      width: virtualSize.width, height: virtualSize.height)
    }

    public static func openRect(_ s: ScreenInfo) -> CGRect { hanging(openSize, s) }

    public static func panelRect(_ s: ScreenInfo) -> CGRect { hanging(panelSize, s) }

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
