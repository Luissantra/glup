import CoreGraphics

public struct ScreenInfo: Equatable, Sendable {
    /// Global AppKit coordinates (origin bottom-left).
    public var frame: CGRect
    /// NSScreen.auxiliaryTopLeftArea, already in global coordinates.
    public var auxiliaryTopLeft: CGRect?
    public var auxiliaryTopRight: CGRect?
    public var metrics: Metrics

    public init(frame: CGRect, auxiliaryTopLeft: CGRect?, auxiliaryTopRight: CGRect?, metrics: Metrics = Metrics()) {
        self.frame = frame
        self.auxiliaryTopLeft = auxiliaryTopLeft
        self.auxiliaryTopRight = auxiliaryTopRight
        self.metrics = metrics
    }
}

public enum NotchGeometry {
    public static let virtualSize = CGSize(width: 200, height: 32)
    /// The open capsule at its factory size.
    public static let openSize = CGSize(width: 384, height: 120)
    /// The transparent window at its factory size: room around the open capsule for its shoulders, the drop and their
    /// rebound.
    public static let panelSize = CGSize(width: 600, height: 216)
    /// What each tile adds to the width of the capsule.
    private static let tilePitch: CGFloat = 72

    /// The screens to appear on: all, or only those with a notch, if there is any.
    public static func shown(_ screens: [ScreenInfo], notchOnly: Bool) -> [ScreenInfo] {
        let notched = screens.filter(hasPhysicalNotch)
        return notchOnly && !notched.isEmpty ? notched : screens
    }

    public static func hasPhysicalNotch(_ s: ScreenInfo) -> Bool {
        s.auxiliaryTopLeft != nil && s.auxiliaryTopRight != nil
    }

    /// How far below the top edge the camera cutout floats: 0 for a notch, which hangs from the edge, and for screens
    /// without a cutout. The newer MacBook Pros have a hole instead, over which macOS draws its Dynamic Island. No API
    /// tells them apart, but the hole is 59 x 40 pt and a notch 185 x 32: a ratio, so it holds at any display scaling.
    public static func islandTop(_ s: ScreenInfo) -> CGFloat {
        let size = cutout(s).size
        // Measured by third parties on a Mac17,13: 5 pt of the 40 are above the island.
        return hasPhysicalNotch(s) && size.width < 3 * size.height ? size.height / 8 : 0
    }

    /// The black shape at rest: the cutout, larger if the user wants it so. An island is left alone, as macOS draws its
    /// own over it.
    public static func notchRect(_ s: ScreenInfo) -> CGRect {
        let rect = cutout(s)
        guard hasPhysicalNotch(s), islandTop(s) == 0 else { return rect }
        return grown(rect, sides: s.metrics.restWidth / 2, below: s.metrics.restHeight)
    }

    /// The camera cutout, or the place it would take.
    private static func cutout(_ s: ScreenInfo) -> CGRect {
        if let left = s.auxiliaryTopLeft, let right = s.auxiliaryTopRight {
            return CGRect(x: left.maxX, y: left.minY, width: right.minX - left.maxX, height: s.frame.maxY - left.minY)
        }
        return CGRect(x: s.frame.midX - virtualSize.width / 2, y: s.frame.maxY - virtualSize.height,
                      width: virtualSize.width, height: virtualSize.height)
    }

    private static func grown(_ r: CGRect, sides: CGFloat, below: CGFloat) -> CGRect {
        CGRect(x: r.minX - sides, y: r.minY - below, width: r.width + 2 * sides, height: r.height + below)
    }

    private static func width(ofTiles n: CGFloat) -> CGFloat { openSize.width + (n - 5) * tilePitch }
    private static func tilesWidth(_ s: ScreenInfo) -> CGFloat { width(ofTiles: s.metrics.visibleTiles) }

    /// Whether so many tiles fit in the open capsule, which may be wider than the user asked for.
    public static func fits(_ tiles: Int, _ s: ScreenInfo) -> Bool {
        width(ofTiles: CGFloat(tiles)) * scale(s) <= openSize(s).width + 0.5
    }

    /// Scale of the open capsule: the user's, or less where the panel would not fit across the screen.
    public static func scale(_ s: ScreenInfo) -> CGFloat {
        min(s.metrics.scale, (s.frame.width - (panelSize.width - openSize.width)) / tilesWidth(s))
    }

    public static func openSize(_ s: ScreenInfo) -> CGSize {
        let notch = notchRect(s).size, cutout = cutout(s).size
        // Never narrower than the notch it comes out of. Below the notch, which does not scale, go the tiles.
        return CGSize(width: max(tilesWidth(s) * scale(s), notch.width + 48),
                      height: virtualSize.height + (openSize.height - virtualSize.height) * scale(s) + notch.height - cutout.height)
    }

    public static func panelSize(_ s: ScreenInfo) -> CGSize {
        let open = openSize(s)
        return CGSize(width: open.width + panelSize.width - openSize.width,
                      // The drop reaches past a cursor at the far end of the catch area.
                      height: max(open.height + panelSize.height - openSize.height, s.metrics.catchHeight + 40))
    }

    /// Where a drag opens the hole. It extends past each side of the notch and below it so a flung file opens the hole
    /// before the cursor hits the top edge, where macOS opens Mission Control instead.
    public static func catchSize(_ s: ScreenInfo) -> CGSize {
        CGSize(width: max(notchRect(s).width, virtualSize.width) + 48, height: s.metrics.catchHeight)
    }

    /// Where the hole, once open, keeps receiving the drag: never less than what opened it.
    public static func dropSize(_ s: ScreenInfo) -> CGSize {
        let open = openSize(s), caught = catchSize(s)
        return CGSize(width: max(open.width, caught.width), height: max(open.height, caught.height))
    }

    /// Where the cursor opens the pile: around the notch, plus `wing` on its right for the counter. Without a physical
    /// notch, whose size shows, the size at rest only counts here.
    public static func hoverRect(_ s: ScreenInfo, wing: CGFloat) -> CGRect {
        var rect = notchRect(s)
        rect.size.width += wing
        let m = s.metrics, extra = hasPhysicalNotch(s) ? .zero : CGSize(width: m.restWidth, height: m.restHeight)
        return grown(rect, sides: m.hoverMargin + extra.width / 2, below: m.hoverMargin + extra.height)
    }

    /// Where the cursor keeps the pile open. It holds all of `hoverRect`, or leaving the capsule would open it again.
    public static func closeRect(_ s: ScreenInfo, wing: CGFloat) -> CGRect {
        grown(openRect(s), sides: s.metrics.closeMargin, below: s.metrics.closeMargin).union(hoverRect(s, wing: wing))
    }

    public static func openRect(_ s: ScreenInfo) -> CGRect { hanging(openSize(s), s) }

    public static func panelRect(_ s: ScreenInfo) -> CGRect { hanging(panelSize(s), s) }

    /// The whole screen, centered on the notch like `panelRect`.
    public static func wideRect(_ s: ScreenInfo) -> CGRect {
        let x = notchRect(s).midX
        return hanging(CGSize(width: 2 * max(x - s.frame.minX, s.frame.maxX - x), height: s.frame.height), s)
    }

    /// Where a hole of `side` opens for a drag shaken at `p`: next to the cursor on the side of the notch, whole on the
    /// screen and below what already belongs to the notch.
    public static func holeRect(near p: CGPoint, side: CGFloat, _ s: ScreenInfo) -> CGRect {
        let area = s.frame.insetBy(dx: side / 2, dy: side / 2)
        let x = p.x + (notchRect(s).midX < p.x ? -130 : 130)
        let center = CGPoint(x: min(max(x, area.minX), area.maxX),
                             y: max(min(p.y + 50, area.maxY - s.metrics.catchHeight), area.minY))
        return CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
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
