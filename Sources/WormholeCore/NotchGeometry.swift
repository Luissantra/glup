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
    public static let openSize = CGSize(width: 360, height: 120)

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

    public static func openRect(_ s: ScreenInfo) -> CGRect {
        CGRect(x: notchRect(s).midX - openSize.width / 2, y: s.frame.maxY - openSize.height,
               width: openSize.width, height: openSize.height)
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
