import CoreGraphics
import Foundation

/// The black shape, in every state: a body hanging from the top edge of the screen whose edge can bulge into a drop,
/// downwards or sideways. Origin at the center of the notch, on the top edge; y grows downwards.
public struct DropOutline: Equatable, Sendable {
    public var left: CGFloat
    public var right: CGFloat
    /// Height of the body; 0 where there is no notch, so the drop hangs straight from the edge of the screen.
    public var height: CGFloat
    /// Where the body starts: 0 hangs from the top edge; below it the body floats, rounded all around, as an island.
    public var top: CGFloat = 0
    /// Radius of the concave curves joining the body to the top edge, when it hangs from it.
    public var shoulder: CGFloat = 0
    /// The drop: where on the edge it comes out, how far it goes (negative dents the body) and half its width at the tip.
    /// `tip` runs along the edge from below the notch, up the right side when positive and up the left when negative.
    public var tip: CGFloat = 0
    public var depth: CGFloat = 0
    public var spread: CGFloat = 40
    /// The panel it is drawn in, and the distances at which a drag and the bare cursor start pulling it.
    private var panel = NotchGeometry.panelSize
    private var pullReach = Metrics().pullReach
    private var leanReach = Metrics().leanReach

    public init(left: CGFloat, right: CGFloat, height: CGFloat, top: CGFloat = 0, shoulder: CGFloat = 0,
                tip: CGFloat = 0, depth: CGFloat = 0, spread: CGFloat = 40) {
        self.left = left
        self.right = right
        self.height = height
        self.top = top
        self.shoulder = shoulder
        self.tip = tip
        self.depth = depth
        self.spread = spread
    }

    /// The physical notch, or the island floating `top` below the edge, plus `wing` on its right for the counter;
    /// nothing where there is no notch.
    public static func rest(notch: CGSize, physical: Bool, top: CGFloat = 0, wing: CGFloat) -> DropOutline {
        DropOutline(left: -notch.width / 2, right: notch.width / 2 + (physical ? wing : 0), height: physical ? notch.height : 0,
                    top: top)
    }

    /// The capsule holding the tiles.
    public static func open(size: CGSize = NotchGeometry.openSize) -> DropOutline {
        DropOutline(left: -size.width / 2, right: size.width / 2, height: size.height, shoulder: 12)
    }

    /// The same shape in the panel of a screen, with the distances the user has chosen.
    public func fitted(to screen: ScreenInfo) -> DropOutline {
        var outline = self
        outline.panel = NotchGeometry.panelSize(screen)
        outline.pullReach = screen.metrics.pullReach
        outline.leanReach = screen.metrics.leanReach
        return outline
    }

    /// The same shape, starting `top` below the edge of the screen.
    public func floating(at top: CGFloat) -> DropOutline {
        var outline = self
        outline.top = top
        return outline
    }

    /// How much the body outgrows the physical notch on every side while it has a drop: the notch would hide
    /// stretches of the rim otherwise.
    private static let clearance: CGFloat = 5
    /// How far past the capsule a tile being taken out stretches the edge before it lets go.
    private static let release: CGFloat = 48
    /// Room kept between the drop and the edges of the panel, for the rebound and the halo.
    private static let margin: CGFloat = 14
    /// How much more the curve joining the body to the top edge opens where a sideways drop pushes it.
    private static let flare: CGFloat = 12

    /// The outline reacting to the cursor of a drag; unchanged when the state has none or it is out of reach.
    public func pulled(toward cursor: CGPoint, in state: WormholeState) -> DropOutline {
        let gap = gap(to: cursor)
        switch state {
        case .attentive:
            let near = 1 - max(gap, 0) / pullReach
            return near <= 0 ? self : bulging(toward: cursor, depth: 34 * near * near, spread: 40)
        case .openDrop:
            // From the bare edge of a screen the drop comes out right above the cursor.
            return bulging(toward: cursor, depth: max((height < 1 ? cursor.y : gap) + 16, 34), spread: 50)
        case .openWide:
            return bulging(toward: cursor, depth: 58, spread: 56)
        case .draggingOut:
            guard gap > -20, !letsGo(of: cursor) else { return self }
            // Wider than the tile, which covers what is right under the cursor.
            return bulging(toward: cursor, depth: (gap + 20) * 0.8, spread: 56)
        case .dormant, .overHole, .openPick:
            return self
        }
    }

    /// A tile being taken out is too far for the edge to keep hold of it.
    public func letsGo(of cursor: CGPoint) -> Bool { gap(to: cursor) >= Self.release }

    /// The outline at rest reacting to the bare cursor, from closer and less than to a drag.
    public func leaning(toward cursor: CGPoint) -> DropOutline {
        let near = 1 - max(gap(to: cursor), 0) / leanReach
        return near <= 0 ? self : bulging(toward: cursor, depth: 16 * near * near, spread: 36)
    }

    /// The same body with a drop coming out where the cursor is closest.
    public func bulging(toward cursor: CGPoint, depth: CGFloat, spread: CGFloat) -> DropOutline {
        let outline = bulging(tip: 0, depth: depth, spread: spread)
        return bulging(tip: outline.tip(toward: cursor), depth: depth, spread: spread)
    }

    /// The same body with a drop, kept inside the panel.
    public func bulging(tip: CGFloat, depth: CGFloat, spread: CGFloat) -> DropOutline {
        var outline = self
        // Not the capsule, already larger, nor the bare edge of a screen without a notch.
        if height >= 1, shoulder == 0 {
            let grown = Self.clearance * min(max(depth / 6, 0), 1)
            outline.left -= grown
            outline.right += grown
            outline.height += grown
            outline.shoulder = grown
            // Not up to the edge of the screen, or it would stop floating.
            outline.top -= min(grown, top) / 2
        }
        outline.spread = spread
        outline.tip = tip
        outline.tip = outline.heldTip
        let from = outline.edge(at: outline.tip), way = outline.direction
        outline.depth = min(depth, (panel.height - Self.margin - from.y) / max(way.dy, 0.001),
                            (panel.width / 2 - Self.margin - Self.flare - abs(from.x)) / max(abs(way.dx), 0.001))
        return outline
    }

    /// Distance from the body to a point; negative inside, to the closest edge.
    private func gap(to p: CGPoint) -> CGFloat {
        let x = max(left - p.x, p.x - right), y = p.y - height
        return x <= 0 && y <= 0 ? max(x, y) : hypot(max(x, 0), max(y, 0))
    }

    // MARK: Along the edge

    private var isFloating: Bool { top > 0 }
    private var corner: CGFloat { max(0, min(20, isFloating ? (height - top) / 2 : height, (right - left) / 2)) }
    /// Where the straight sides start, below the curves at the top.
    private var sideTop: CGFloat { isFloating ? top + corner : shoulder }
    /// Without a notch the drop hangs from the edge of the screen, anywhere in the panel.
    private var isBare: Bool { height < 1 }

    /// How much of an island this is: 1 the closed one, all round at the sides, down to 0 on its way to the capsule.
    private var pill: CGFloat { isFloating ? min(max(1.1 - (height - corner - sideTop) / 40, 0), 1) : 0 }

    /// An island is too small for a drop to come out of its sides: the whole of it stretches sideways, and only what
    /// goes down is a drop, out of a wider body.
    private var stretched: DropOutline {
        let pill = pill, way = direction
        guard pill > 0, depth > 0 else { return self }
        var outline = self
        let from = edge(at: heldTip), shift = depth * way.dx * pill
        let wider = 22 * min(depth / 30, 1) * min(2 * way.dy, 1) * pill
        let most = panel.width / 2 - Self.margin
        outline.left = max(left + min(shift, 0) - wider, min(left, -most))
        outline.right = min(right + max(shift, 0) + wider, max(right, most))
        // As low as the drop would have gone.
        outline.depth += (max(from.y + depth * way.dy - height, 0) - depth) * pill
        outline.spread *= 1 - 0.25 * pill
        outline.tip = heldTip + (from.x + shift - heldTip) * pill
        let flat = outline.lengths(outline.tip < 0 ? -1 : 1).flat
        outline.tip += (min(max(outline.tip, -flat), flat) - outline.tip) * pill
        return outline
    }

    /// Lengths of the edge on one side (1 right, -1 left), from below the notch to the top of the screen.
    private func lengths(_ side: CGFloat) -> (flat: CGFloat, arc: CGFloat, up: CGFloat) {
        if isBare { return (panel.width / 2 - 1, 0, 0) }
        return ((side > 0 ? right : -left) - corner, corner * .pi / 2, max(height - corner - sideTop, 0))
    }

    /// The highest a tip goes on one side: the drop needs room to join the body before the top of the screen.
    private func highest(_ side: CGFloat) -> CGFloat {
        let (flat, arc, up) = lengths(side)
        return isBare ? flat - reach : flat + arc + up - min(spread, (arc + up) / 2) * (1 - pill)
    }

    /// Tip positions, from the end of the flat edge, over which the drop turns from downwards to sideways.
    private func turn(_ side: CGFloat) -> CGFloat { max(min(lengths(side).arc, highest(side) - lengths(side).flat), 0.001) }

    /// `tip` kept on the edge also while the body shrinks.
    private var heldTip: CGFloat { min(max(tip, -highest(-1)), highest(1)) }

    private func tip(toward p: CGPoint) -> CGFloat {
        if isBare { return p.x }
        let side: CGFloat = p.x < (left + right) / 2 ? -1 : 1
        let (flat, arc, _) = lengths(side), x = p.x * side, base = height - corner
        if x <= flat, height - p.y <= flat + corner - x { return p.x }
        if x > flat, p.y > base { return side * (flat + turn(side) * atan2(x - flat, p.y - base) / (.pi / 2)) }
        return side * (flat + arc + base - p.y)
    }

    /// Where the drop goes: down from the lower edge, sideways from the sides.
    private var direction: CGVector {
        let side: CGFloat = heldTip < 0 ? -1 : 1
        let angle = min(max((abs(heldTip) - lengths(side).flat) / turn(side), 0), 1) * .pi / 2
        return isBare ? CGVector(dx: 0, dy: 1) : CGVector(dx: side * sin(angle), dy: cos(angle))
    }

    /// The point of the body `s` along its edge.
    private func edge(at s: CGFloat) -> CGPoint {
        let side: CGFloat = s < 0 ? -1 : 1, (flat, arc, _) = lengths(side), past = abs(s) - flat
        if past <= 0 { return CGPoint(x: s, y: height) }
        if past < arc {
            return CGPoint(x: side * (flat + corner * sin(past / corner)), y: height - corner + corner * cos(past / corner))
        }
        return CGPoint(x: side * (flat + corner), y: height - corner - (past - arc))
    }

    /// Length of the edge the drop takes on each side of its tip, where there is room.
    private var reach: CGFloat { 2.2 * spread }

    /// `closed: false` leaves out the edge of the screen, for drawing the rim.
    public func path(closed: Bool) -> CGPath { stretched.drawn(closed: closed) }

    private func drawn(closed: Bool) -> CGPath {
        let path = CGMutablePath(), r = corner
        if abs(depth) > 0.1 {
            let ends = [-1, 1].map { side in let (flat, arc, up) = lengths(side); return side * (flat + arc + up) }
            let start = isBare ? heldTip - reach : ends[0], end = isBare ? heldTip + reach : ends[1]
            let from = isBare ? start : -joint(-1), to = isBare ? end : joint(1)
            let pushed = (left: topPush(-1), right: topPush(1))
            let points = Self.span(start, from, by: 1.5).map { edge(at: $0).moved(pushed.left) }
                + dropPoints(from: from, to: to, pushed: pushed)
                + Self.span(to, end, by: 1.5).map { edge(at: $0).moved(pushed.right) }
            func topEnd(_ side: CGFloat, _ push: CGFloat) -> CGFloat { push + side * (shoulder + min(abs(push) / 4, Self.flare)) }
            if isBare {
                path.move(to: CGPoint(x: start, y: 0))
            } else if isFloating {
                addTopCorner(to: path, x: left + pushed.left, side: -1)
            } else {
                path.move(to: CGPoint(x: left + topEnd(-1, pushed.left), y: 0))
                path.addQuadCurve(to: CGPoint(x: left + pushed.left, y: shoulder), control: CGPoint(x: left + pushed.left, y: 0))
            }
            points.forEach { path.addLine(to: $0) }
            if isFloating {
                addTopCorner(to: path, x: right + pushed.right, side: 1)
            } else if !isBare {
                path.addQuadCurve(to: CGPoint(x: right + topEnd(1, pushed.right), y: 0), control: CGPoint(x: right + pushed.right, y: 0))
            }
        } else {
            if isFloating {
                addTopCorner(to: path, x: left, side: -1)
            } else {
                path.move(to: CGPoint(x: left - shoulder, y: 0))
                path.addQuadCurve(to: CGPoint(x: left, y: shoulder), control: CGPoint(x: left, y: 0))
            }
            path.addArc(tangent1End: CGPoint(x: left, y: height), tangent2End: CGPoint(x: left + r, y: height), radius: r)
            path.addArc(tangent1End: CGPoint(x: right, y: height), tangent2End: CGPoint(x: right, y: height - r), radius: r)
            if isFloating {
                addTopCorner(to: path, x: right, side: 1)
            } else {
                path.addLine(to: CGPoint(x: right, y: shoulder))
                path.addQuadCurve(to: CGPoint(x: right + shoulder, y: 0), control: CGPoint(x: right, y: 0))
            }
        }
        // An island has no edge on the screen's: its rim goes all around.
        if closed || isFloating { path.closeSubpath() }
        return path
    }

    /// The rounded top corner of an island whose side is at `x`: the left one starts the path, the right one ends it.
    private func addTopCorner(to path: CGMutablePath, x: CGFloat, side: CGFloat) {
        let onTop = CGPoint(x: x - side * corner, y: top), onSide = CGPoint(x: x, y: top + corner), angle = CGPoint(x: x, y: top)
        if side < 0 { path.move(to: onTop) } else { path.addLine(to: onSide) }
        path.addArc(tangent1End: angle, tangent2End: side < 0 ? onSide : onTop, radius: corner)
    }

    /// How far a drop moves the top of one side: sideways it slides along the edge of the screen instead of hanging
    /// from a fixed point; downwards, not at all.
    private func topPush(_ side: CGFloat) -> CGFloat {
        let (flat, arc, up) = lengths(side), way = direction.dx
        guard !isBare, way * side > 0, depth > 0 else { return 0 }
        let near = max(1 - (flat + arc + up - abs(heldTip)) / reach, 0)
        return depth * way * way * way * near * near * (3 - 2 * near)
    }

    /// How far along one side of the edge the drop joins the body.
    private func joint(_ side: CGFloat) -> CGFloat {
        let (flat, arc, up) = lengths(side), wanted = side * heldTip + reach
        guard wanted > flat else { return wanted }
        // From below it only leans on the corner; joining further up would make it as wide as the body.
        let low = flat + arc * min((wanted - flat) / reach, 1), high = min(wanted, flat + arc + up)
        return max(low + (high - low) * abs(direction.dx), side * heldTip + 1)
    }

    /// The part of the edge the drop takes, `from`...`to`, reshaped into it.
    private func dropPoints(from: CGFloat, to: CGFloat, pushed: (left: CGFloat, right: CGFloat)) -> [CGPoint] {
        let tip = heldTip, way = direction, base = edge(at: tip)
        let head = CGPoint(x: base.x + way.dx * depth, y: base.y + way.dy * depth)
        // Shallow, the edge just swells, whatever its shape; deeper, it becomes a drop with a round head.
        let round = min(max(depth / 24, 0), 1)
        // Sideways the head has to fit between the top of the screen and the lower edge.
        let sideways = abs(way.dx), room = min(spread, tip < 0 ? tip - from : to - tip)
        func half(_ end: CGFloat, _ push: CGFloat) -> [CGPoint] {
            let isUpper = abs(end) > abs(tip) && end * tip > 0
            let width = spread + ((isUpper ? room * 0.8 : spread * 0.6) - spread) * sideways
            let length = max(abs(tip - end), 0.001), toTip: CGFloat = tip < end ? -1 : 1
            let joint = edge(at: end).moved(push), ahead = edge(at: end + toTip * min(0.5, length)).moved(push)
            let step = max(hypot(ahead.x - joint.x, ahead.y - joint.y), 0.001)
            let leave = CGPoint(x: joint.x + (ahead.x - joint.x) / step * length / 2, y: joint.y + (ahead.y - joint.y) / step * length / 2)
            // Along the head, back toward the joint: `way` turned a quarter.
            let arrive = CGPoint(x: head.x - toTip * way.dy * width, y: head.y + toTip * way.dx * width)
            return (0...40).map { i in
                let t = CGFloat(i) / 40, u = 1 - t, ease = t * t * (3 - 2 * t), swell = depth * ease, p = edge(at: end + toTip * length * t).moved(push * (1 - ease))
                func mix(_ p: CGFloat, _ way: CGFloat, _ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat) -> CGFloat {
                    (p + way * swell) * (1 - round) + (u * u * u * a + 3 * u * u * t * b + 3 * u * t * t * c + t * t * t * d) * round
                }
                return CGPoint(x: mix(p.x, way.dx, joint.x, leave.x, arrive.x, head.x), y: mix(p.y, way.dy, joint.y, leave.y, arrive.y, head.y))
            }
        }
        return half(from, pushed.left) + half(to, pushed.right).reversed()
    }

    private static func span(_ a: CGFloat, _ b: CGFloat, by step: CGFloat) -> [CGFloat] {
        let n = max(Int((b - a) / step), 1)
        return (0...n).map { a + (b - a) * CGFloat($0) / CGFloat(n) }
    }
}

private extension CGPoint {
    func moved(_ dx: CGFloat) -> CGPoint { CGPoint(x: x + dx, y: y) }
}
