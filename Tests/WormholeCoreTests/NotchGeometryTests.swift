import CoreGraphics
import Testing
@testable import WormholeCore

@Suite struct NotchGeometryTests {
    static let virtual = ScreenInfo(frame: CGRect(x: 0, y: 0, width: 1920, height: 1080), auxiliaryTopLeft: nil, auxiliaryTopRight: nil)

    static let notched = ScreenInfo(
        frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
        auxiliaryTopLeft: CGRect(x: 0, y: 950, width: 654, height: 32),
        auxiliaryTopRight: CGRect(x: 858, y: 950, width: 654, height: 32))

    @Test func storedMetricsStayInRange() {
        let stored = ["openScale": 9.0, "pullReach": -3, "leanReach": .nan, "restHeight": 10]
        let m = Metrics { stored[$0] }
        #expect(m.scale == 1.5 && m.pullReach == 100 && m.leanReach == 140 && m.restHeight == 10 && m.visibleTiles == 5)
    }

    @Test func factorySizes() {
        for s in [Self.virtual, Self.notched] {
            #expect(NotchGeometry.openSize(s) == NotchGeometry.openSize)
            #expect(NotchGeometry.panelSize(s) == NotchGeometry.panelSize)
            #expect(NotchGeometry.hoverRect(s, wing: 0) == NotchGeometry.notchRect(s))
            #expect(NotchGeometry.closeRect(s, wing: 28) == NotchGeometry.openRect(s))
        }
    }

    @Test func onlyAPhysicalNotchGrowsAtRest() {
        var s = Self.notched, v = Self.virtual
        (s.metrics.restWidth, s.metrics.restHeight) = (40, 10)
        v.metrics = s.metrics
        #expect(NotchGeometry.notchRect(s) == CGRect(x: 634, y: 940, width: 244, height: 42))
        #expect(NotchGeometry.openSize(s).height == 130)
        #expect(NotchGeometry.notchRect(v).size == NotchGeometry.virtualSize)
        #expect(NotchGeometry.hoverRect(v, wing: 0).size == CGSize(width: 240, height: 42))
        var island = Self.notched
        island.auxiliaryTopLeft = CGRect(x: 0, y: 942, width: 726, height: 40)
        island.auxiliaryTopRight = CGRect(x: 785, y: 942, width: 727, height: 40)
        island.metrics = s.metrics
        #expect(NotchGeometry.islandTop(island) == 5 && NotchGeometry.notchRect(island).size == CGSize(width: 59, height: 40))
    }

    @Test func capsuleFitsTheScreenAndTheNotch() {
        var s = Self.notched
        (s.metrics.scale, s.metrics.visibleTiles) = (1.5, 8)
        #expect(NotchGeometry.openSize(s) == CGSize(width: 900, height: 164))
        s.frame.size.width = 1024
        #expect(NotchGeometry.panelSize(s).width == 1024)
        var small = Self.notched
        (small.metrics.scale, small.metrics.visibleTiles, small.metrics.restWidth) = (0.8, 3, 120)
        #expect(NotchGeometry.openSize(small).width > NotchGeometry.notchRect(small).width)
        #expect(NotchGeometry.fits(5, Self.notched) && !NotchGeometry.fits(6, Self.notched))
        #expect(NotchGeometry.fits(4, small) && !NotchGeometry.fits(8, small))
    }

    /// Otherwise the hole would open and close on its own under a still cursor.
    @Test func whatOpensItKeepsItOpen() {
        for base in [Self.virtual, Self.notched] {
            var s = base
            s.metrics = Metrics { key in Metrics.fields.first { $0.key == key }?.range.upperBound }
            (s.metrics.scale, s.metrics.visibleTiles, s.metrics.closeMargin) = (0.8, 3, 0)
            #expect(NotchGeometry.closeRect(s, wing: 28).contains(NotchGeometry.hoverRect(s, wing: 28)))
            let caught = NotchGeometry.catchSize(s), drop = NotchGeometry.dropSize(s), panel = NotchGeometry.panelSize(s)
            #expect(drop.width >= caught.width && drop.height >= caught.height)
            #expect(panel.width >= drop.width && panel.height >= drop.height)
        }
    }

    @Test func notchOnlyFallsBackToEveryScreen() {
        #expect(NotchGeometry.shown([Self.virtual, Self.notched], notchOnly: true) == [Self.notched])
        #expect(NotchGeometry.shown([Self.virtual, Self.notched], notchOnly: false).count == 2)
        #expect(NotchGeometry.shown([Self.virtual], notchOnly: true) == [Self.virtual])
    }

    @Test func physicalNotchRect() {
        let s = ScreenInfo(
            frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            auxiliaryTopLeft: CGRect(x: 0, y: 950, width: 654, height: 32),
            auxiliaryTopRight: CGRect(x: 858, y: 950, width: 654, height: 32))
        #expect(NotchGeometry.hasPhysicalNotch(s))
        #expect(NotchGeometry.notchRect(s) == CGRect(x: 654, y: 950, width: 204, height: 32))
    }

    /// Cutouts reported by a 14" notch and a Dynamic Island, each at two display scalings.
    @Test(arguments: [(185.0, 32.0, 0.0), (125, 22, 0), (59, 40, 5), (70, 47.5, 5.9375)])
    func islandIsToldFromNotch(width: Double, height: Double, top: Double) {
        let s = ScreenInfo(frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
                           auxiliaryTopLeft: CGRect(x: 0, y: 982 - height, width: 756 - width / 2, height: height),
                           auxiliaryTopRight: CGRect(x: 756 + width / 2, y: 982 - height, width: 756 - width / 2, height: height))
        #expect(NotchGeometry.islandTop(s) == CGFloat(top))
        #expect(NotchGeometry.islandTop(Self.virtual) == 0)
    }

    @Test func virtualNotchRect() {
        #expect(!NotchGeometry.hasPhysicalNotch(Self.virtual))
        #expect(NotchGeometry.notchRect(Self.virtual) == CGRect(x: 860, y: 1048, width: 200, height: 32))
    }

    @Test func openRectAnchoredTop() {
        #expect(NotchGeometry.openRect(Self.virtual) == CGRect(x: 768, y: 960, width: 384, height: 120))
    }

    @Test func externalScreenOffset() {
        let s = ScreenInfo(frame: CGRect(x: 1512, y: 0, width: 2560, height: 1440), auxiliaryTopLeft: nil, auxiliaryTopRight: nil)
        let r = NotchGeometry.notchRect(s)
        #expect(r.midX == CGFloat(1512 + 1280))
        #expect(r.maxY == 1440)
    }

    @Test func screenIndexForCursor() {
        let a = ScreenInfo(frame: CGRect(x: 0, y: 0, width: 1512, height: 982), auxiliaryTopLeft: nil, auxiliaryTopRight: nil)
        let b = ScreenInfo(frame: CGRect(x: 1512, y: 0, width: 2560, height: 1440), auxiliaryTopLeft: nil, auxiliaryTopRight: nil)
        #expect(NotchGeometry.screenIndex(containing: CGPoint(x: 2000, y: 500), in: [a, b]) == 1)
        #expect(NotchGeometry.screenIndex(containing: CGPoint(x: -10, y: 500), in: [a, b]) == nil)
    }

    @Test func screenIndexIncludesTopEdge() {
        let a = ScreenInfo(frame: CGRect(x: 0, y: 0, width: 1512, height: 982), auxiliaryTopLeft: nil, auxiliaryTopRight: nil)
        #expect(NotchGeometry.screenIndex(containing: CGPoint(x: 756, y: a.frame.maxY), in: [a]) == 0)
    }

    @Test func stackedScreensTopEdgeBelongsToLowerScreen() {
        let external = ScreenInfo(frame: CGRect(x: 0, y: 982, width: 2560, height: 1440), auxiliaryTopLeft: nil, auxiliaryTopRight: nil)
        let builtIn = ScreenInfo(frame: CGRect(x: 0, y: 0, width: 1512, height: 982), auxiliaryTopLeft: nil, auxiliaryTopRight: nil)
        #expect(NotchGeometry.screenIndex(containing: CGPoint(x: 700, y: 982), in: [external, builtIn]) == 1)
    }

    @Test func sideBySideSharedEdgeBelongsToRightScreen() {
        let a = ScreenInfo(frame: CGRect(x: 0, y: 0, width: 1512, height: 982), auxiliaryTopLeft: nil, auxiliaryTopRight: nil)
        let b = ScreenInfo(frame: CGRect(x: 1512, y: 0, width: 2560, height: 1440), auxiliaryTopLeft: nil, auxiliaryTopRight: nil)
        #expect(NotchGeometry.screenIndex(containing: CGPoint(x: 1512, y: 500), in: [a, b]) == 1)
    }

    @Test func containsIsHalfOpenLikeMouseLocation() {
        let r = CGRect(x: 10, y: 20, width: 100, height: 50)
        #expect(NotchGeometry.contains(r, CGPoint(x: 10, y: 70)))   // left edge and top row are inside
        #expect(!NotchGeometry.contains(r, CGPoint(x: 110, y: 40))) // right edge is outside
        #expect(!NotchGeometry.contains(r, CGPoint(x: 50, y: 20)))  // bottom edge is outside
        #expect(!NotchGeometry.contains(r, CGPoint(x: 50, y: 70.5)))
    }

    /// On a screen away from the origin, from its corners, its edges, next to the notch and in the middle.
    @Test(arguments: [(-1920.0, 0.0), (-1, 0), (-1920, 1080), (-1, 1080), (-960, 1070), (-960, 1000), (-900, 540), (-1500, 540)])
    func holeOpensBesideTheCursor(x: Double, y: Double) {
        let s = ScreenInfo(frame: CGRect(x: -1920, y: 0, width: 1920, height: 1080), auxiliaryTopLeft: nil, auxiliaryTopRight: nil)
        let hole = NotchGeometry.holeRect(near: CGPoint(x: x, y: y), side: 160, s)
        #expect(s.frame.contains(hole))
        #expect(hole.maxY <= 1080 - 80)
        // Never under the cursor, and toward the notch.
        #expect(abs(hole.midX - x) >= 80)
        #expect((hole.midX < x) == (x > -960))
    }
}
