import CoreGraphics
import Testing
@testable import WormholeCore

struct DropOutlineTests {
    private let notch = CGSize(width: 185, height: 32)
    private var rest: DropOutline { .rest(notch: notch, physical: true, wing: 0) }
    private let island = DropOutline.rest(notch: CGSize(width: 59, height: 40), physical: true, top: 5, wing: 0)
    private func box(_ o: DropOutline) -> CGRect { o.path(closed: true).boundingBoxOfPath }

    @Test func restMatchesTheNotch() {
        #expect(box(rest) == CGRect(x: -92.5, y: 0, width: 185, height: 32))
        #expect(box(.rest(notch: notch, physical: true, wing: 28)) == CGRect(x: -92.5, y: 0, width: 213, height: 32))
    }

    @Test func restWithoutNotchIsEmpty() {
        #expect(box(.rest(notch: NotchGeometry.virtualSize, physical: false, wing: 0)).height == 0)
    }

    @Test func openMatchesTheCapsule() {
        #expect(DropOutline.open().right - DropOutline.open().left == NotchGeometry.openSize.width)
        #expect(box(.open()).height == NotchGeometry.openSize.height)
    }

    @Test func tipStaysInsideThePanel() {
        let panel = CGRect(x: -NotchGeometry.panelSize.width / 2, y: 0,
                           width: NotchGeometry.panelSize.width, height: NotchGeometry.panelSize.height)
        for state in [WormholeState.attentive, .openDrop, .draggingOut] {
            for body in [rest, .open(), island, .open().floating(at: 5), .rest(notch: NotchGeometry.virtualSize, physical: false, wing: 0)] {
                for x in stride(from: -900.0, through: 900, by: 50) {
                    for y in stride(from: 0.0, through: 1000, by: 20) {
                        #expect(panel.contains(box(body.pulled(toward: CGPoint(x: x, y: y), in: state))))
                    }
                }
            }
        }
    }

    @Test func reactsFromTheChosenDistancesInTheChosenPanel() {
        var screen = NotchGeometryTests.notched
        (screen.metrics.pullReach, screen.metrics.leanReach, screen.metrics.catchHeight) = (900, 300, 200)
        let body = rest.fitted(to: screen), far = CGPoint(x: 0, y: 700)
        #expect(rest.pulled(toward: far, in: .attentive) == rest && body.pulled(toward: far, in: .attentive) != body)
        #expect(body.leaning(toward: CGPoint(x: 0, y: 250)) != body)
        // The drop still gets past the cursor at the far end of the catch area.
        #expect(box(body.pulled(toward: CGPoint(x: 0, y: 200), in: .openDrop)).maxY > 200)
    }

    @Test func shallowDropStaysUnderTheBody() {
        let far = rest.pulled(toward: CGPoint(x: 300, y: 400), in: .attentive)
        #expect(far.depth > 0 && far.right < rest.right + 1 && box(far).maxX <= far.right + far.shoulder + far.depth)
        // The capsule closes with the tip still where the tile left it.
        var closing = DropOutline.open().bulging(tip: 180, depth: -2, spread: 40)
        closing.left = -92; closing.right = 92; closing.height = 40
        #expect(box(closing).maxX <= 92 + closing.shoulder)
    }

    @Test func pullGrowsAsTheCursorNears() {
        let depths = [450.0, 300, 150, 80].map { rest.pulled(toward: CGPoint(x: 40, y: $0), in: .attentive).depth }
        #expect(depths == depths.sorted() && depths[0] > 0)
        #expect(rest.pulled(toward: CGPoint(x: 40, y: 80), in: .attentive).tip == 40)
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
        let depth = { (y: CGFloat) in DropOutline.open().pulled(toward: CGPoint(x: 0, y: y), in: .draggingOut).depth }
        #expect(depth(70) == 0)
        #expect(depth(150) > depth(125))
        #expect(depth(220) == 0)
        let letsGo = { (x: CGFloat, y: CGFloat) in DropOutline.open().letsGo(of: CGPoint(x: x, y: y)) }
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
                var drops = [body.leaning(toward: CGPoint(x: x, y: 34)), body.bulging(tip: x, depth: 9, spread: 24)]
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

    @Test func islandFloatsAndWrapsTheOneOfMacOS() {
        #expect(box(island) == CGRect(x: -29.5, y: 5, width: 59, height: 35))
        #expect(box(.open().floating(at: 5)) == CGRect(x: -192, y: 5, width: 384, height: 115))
        // The island macOS draws, 60 x 33 pt, grown by 1 pt.
        let macOS = CGPath(roundedRect: CGRect(x: -31, y: 5, width: 62, height: 35), cornerWidth: 17.5, cornerHeight: 17.5, transform: nil)
        for x in stride(from: -300.0, through: 300, by: 20) {
            for y in stride(from: 5.0, through: 200, by: 15) {
                let cursor = CGPoint(x: x, y: y), drop = island.pulled(toward: cursor, in: .openDrop)
                #expect(drop.top > 0 && macOS.subtracting(drop.path(closed: true)).boundingBoxOfPath.width <= 0.1, "\(cursor)")
            }
        }
    }

    @Test func dropComesOutOfTheNearestSide() {
        let width = { (o: DropOutline) in (left: -box(o).minX, right: box(o).maxX) }
        let right = width(rest.pulled(toward: CGPoint(x: 150, y: 14), in: .openDrop))
        let left = width(rest.pulled(toward: CGPoint(x: -150, y: 14), in: .openDrop))
        #expect(right.right > 150 && right.left < 105)
        #expect(left.left > 150 && left.right < 105)
        // Straight out, not hanging from the lower edge.
        #expect(box(rest.pulled(toward: CGPoint(x: 150, y: 14), in: .openDrop)).maxY < 60)
        let lean = rest.leaning(toward: CGPoint(x: 120, y: 14))
        #expect(width(lean).right > lean.right + 6)
        // Taking a tile out through the side of the capsule stretches that side.
        #expect(box(DropOutline.open().pulled(toward: CGPoint(x: 215, y: 70), in: .draggingOut)).maxX > 215)
    }

    @Test func dropReachesTheCursorAllAround() {
        for p in [(130, 20), (-130, 20), (120, 60), (-120, 60), (170, 100), (0, 110), (60, 70)] {
            let cursor = CGPoint(x: p.0, y: p.1)
            #expect(rest.pulled(toward: cursor, in: .openDrop).path(closed: true).contains(cursor), "\(p)")
        }
    }

    @Test func sideDropIsWideAndClingsToTheTop() {
        for side in [1.0, -1] {
            let path = rest.pulled(toward: CGPoint(x: side * 150, y: 14), in: .openDrop).path(closed: true)
            // Two thirds of the way out it still goes from the top of the screen to the height of the notch.
            for y in [2.0, 15, 34] { #expect(path.contains(CGPoint(x: side * 130, y: y)), "\(side) \(y)") }
        }
        // Hanging straight down, the sides stay put.
        let down = rest.pulled(toward: CGPoint(x: 0, y: 90), in: .openDrop)
        #expect(!down.path(closed: true).contains(CGPoint(x: 105, y: 2)))
    }

    @Test func centeredDropIsABellNotABelly() {
        let drop = rest.pulled(toward: CGPoint(x: 0, y: 90), in: .openDrop), path = drop.path(closed: true)
        // Halfway down it is already clearly narrower than the notch.
        let y = drop.height + drop.depth / 2
        #expect(path.contains(CGPoint(x: 40, y: y)) && !path.contains(CGPoint(x: 75, y: y)))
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
