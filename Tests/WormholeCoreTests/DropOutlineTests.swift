import CoreGraphics
import Testing
@testable import WormholeCore

struct DropOutlineTests {
    private let notch = CGSize(width: 185, height: 32)
    private var rest: DropOutline { .rest(notch: notch, physical: true, wing: 0) }
    private func box(_ o: DropOutline) -> CGRect { o.path(closed: true).boundingBoxOfPath }

    @Test func restMatchesTheNotch() {
        #expect(box(rest) == CGRect(x: -92.5, y: 0, width: 185, height: 32))
        #expect(box(.rest(notch: notch, physical: true, wing: 28)) == CGRect(x: -92.5, y: 0, width: 213, height: 32))
    }

    @Test func restWithoutNotchIsEmpty() {
        #expect(box(.rest(notch: NotchGeometry.virtualSize, physical: false, wing: 0)).height == 0)
    }

    @Test func openMatchesTheCapsule() {
        #expect(DropOutline.open.right - DropOutline.open.left == NotchGeometry.openSize.width)
        #expect(box(.open).height == NotchGeometry.openSize.height)
    }

    @Test func tipStaysInsideThePanel() {
        let panel = CGRect(x: -NotchGeometry.panelSize.width / 2, y: 0,
                           width: NotchGeometry.panelSize.width, height: NotchGeometry.panelSize.height)
        for state in [WormholeState.attentive, .openDrop, .draggingOut] {
            for body in [rest, .open, .rest(notch: NotchGeometry.virtualSize, physical: false, wing: 0)] {
                for x in stride(from: -900.0, through: 900, by: 50) {
                    for y in stride(from: 0.0, through: 1000, by: 20) {
                        #expect(panel.contains(box(body.pulled(toward: CGPoint(x: x, y: y), in: state))))
                    }
                }
            }
        }
    }

    @Test func shallowDropStaysUnderTheBody() {
        let far = rest.pulled(toward: CGPoint(x: 300, y: 400), in: .attentive)
        #expect(far.depth > 0 && far.right < rest.right + 1 && box(far).maxX <= far.right + far.shoulder)
        // The capsule closes with the tip still where the tile left it.
        var closing = DropOutline.open.bulging(x: 180, depth: -2, spread: 40)
        closing.left = -92; closing.right = 92; closing.height = 40
        #expect(box(closing).maxX <= 92 + closing.shoulder)
    }

    @Test func pullGrowsAsTheCursorNears() {
        let depths = [450.0, 300, 150, 80].map { rest.pulled(toward: CGPoint(x: 40, y: $0), in: .attentive).depth }
        #expect(depths == depths.sorted() && depths[0] > 0)
        #expect(rest.pulled(toward: CGPoint(x: 40, y: 80), in: .attentive).tipX == 40)
    }

    @Test func noPullOutOfReach() {
        #expect(rest.pulled(toward: CGPoint(x: 0, y: 900), in: .attentive) == rest)
        #expect(rest.pulled(toward: CGPoint(x: 0, y: 50), in: .dormant) == rest)
    }

    @Test func dropReachesPastTheCursor() {
        for y in [60.0, 90, 120] {
            let drop = rest.pulled(toward: CGPoint(x: 0, y: y), in: .openDrop)
            #expect(drop.height + drop.depth > y)
        }
    }

    @Test func edgeLetsGoOfATileFarAway() {
        let depth = { (y: CGFloat) in DropOutline.open.pulled(toward: CGPoint(x: 0, y: y), in: .draggingOut).depth }
        #expect(depth(70) == 0)
        #expect(depth(150) > depth(125))
        #expect(depth(220) == 0)
        let letsGo = { (x: CGFloat, y: CGFloat) in DropOutline.open.letsGo(of: CGPoint(x: x, y: y)) }
        #expect(!letsGo(0, 70) && !letsGo(0, 150))
        #expect(letsGo(0, 220) && letsGo(300, 70) && letsGo(-300, 70))
    }

    /// Otherwise the notch hides stretches of the rim, which then looks broken.
    @Test func stretchedShapeSurroundsThePhysicalNotch() {
        // The notch grown by 1 pt, with corners as tight as the real ones.
        let edge = CGPath(roundedRect: CGRect(x: -93.5, y: -40, width: 187, height: 73), cornerWidth: 9, cornerHeight: 9, transform: nil)
        for wing in [0.0, 28] {
            let body = DropOutline.rest(notch: notch, physical: true, wing: wing)
            for x in stride(from: -300.0, through: 300, by: 20) {
                var drops = [body.leaning(toward: CGPoint(x: x, y: 34)), body.bulging(x: x, depth: 9, spread: 24)]
                for y in stride(from: 20.0, through: 200, by: 20) {
                    drops.append(body.pulled(toward: CGPoint(x: x, y: y), in: .attentive))
                    drops.append(body.pulled(toward: CGPoint(x: x, y: y), in: .openDrop))
                }
                for drop in drops where drop.depth >= 6 {
                    #expect(edge.subtracting(drop.path(closed: true)).boundingBoxOfPath.maxY <= 0.01, "\(drop)")
                }
            }
        }
    }

    @Test func leansOnlyTowardACloseCursor() {
        let depth = { (x: CGFloat, y: CGFloat) in rest.leaning(toward: CGPoint(x: x, y: y)).depth }
        #expect(depth(0, 40) > depth(0, 90) && depth(0, 90) > 0)
        #expect(rest.leaning(toward: CGPoint(x: 0, y: 300)) == rest)
        #expect(rest.leaning(toward: CGPoint(x: 400, y: 10)) == rest)
        // Less than for a drag: nothing is being offered.
        #expect(depth(0, 40) < rest.pulled(toward: CGPoint(x: 0, y: 40), in: .attentive).depth)
    }
}
