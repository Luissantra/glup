import CoreGraphics
import Testing
@testable import WormholeCore

@Suite struct NotchGeometryTests {
    static let virtual = ScreenInfo(frame: CGRect(x: 0, y: 0, width: 1920, height: 1080), auxiliaryTopLeft: nil, auxiliaryTopRight: nil)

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
}
