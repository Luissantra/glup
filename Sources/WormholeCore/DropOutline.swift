import CoreGraphics
import Foundation

/// The black shape, in every state: a body hanging from the top edge of the screen whose lower edge can bulge into a
/// drop. Origin at the center of the notch, on the top edge; y grows downwards.
public struct DropOutline: Equatable, Sendable {
    public var left: CGFloat
    public var right: CGFloat
    /// Height of the body; 0 where there is no notch, so the drop hangs straight from the edge of the screen.
    public var height: CGFloat
    /// Radius of the concave curves joining the body to the top edge.
    public var shoulder: CGFloat = 0
    /// The drop: where its tip is, how far it hangs below the body (negative dents it) and half its width at the tip.
    public var tipX: CGFloat = 0
    public var depth: CGFloat = 0
    public var spread: CGFloat = 40

    public init(left: CGFloat, right: CGFloat, height: CGFloat, shoulder: CGFloat = 0,
                tipX: CGFloat = 0, depth: CGFloat = 0, spread: CGFloat = 40) {
        self.left = left
        self.right = right
        self.height = height
        self.shoulder = shoulder
        self.tipX = tipX
        self.depth = depth
        self.spread = spread
    }

    /// The physical notch, plus `wing` on its right for the counter; nothing where there is no notch.
    public static func rest(notch: CGSize, physical: Bool, wing: CGFloat) -> DropOutline {
        DropOutline(left: -notch.width / 2, right: notch.width / 2 + (physical ? wing : 0), height: physical ? notch.height : 0)
    }

    /// The capsule holding the tiles.
    public static let open = DropOutline(left: -NotchGeometry.openSize.width / 2, right: NotchGeometry.openSize.width / 2,
                                         height: NotchGeometry.openSize.height, shoulder: 12)

    /// Distance from the lower edge at which a drag starts pulling it.
    private static let pullReach: CGFloat = 500
    private static let leanReach: CGFloat = 140
    /// How much the body outgrows the physical notch on every side while it has a drop: the notch would hide
    /// stretches of the rim otherwise.
    private static let clearance: CGFloat = 5
    /// How far past the capsule a tile being taken out stretches the edge before it lets go.
    private static let release: CGFloat = 48
    /// Room kept between the drop and the lower edge of the panel, for the rebound.
    private static let margin: CGFloat = 8

    /// The outline reacting to the cursor of a drag; unchanged when the state has none or it is out of reach.
    public func pulled(toward cursor: CGPoint, in state: WormholeState) -> DropOutline {
        let below = cursor.y - height
        switch state {
        case .attentive:
            let near = 1 - hypot(max(abs(cursor.x) - right, 0), max(below, 0)) / Self.pullReach
            return near <= 0 ? self : bulging(x: cursor.x, depth: 34 * near * near, spread: 40)
        case .openDrop:
            return bulging(x: cursor.x, depth: max(below + 16, 34), spread: 50)
        case .draggingOut:
            guard below > -20, !letsGo(of: cursor) else { return self }
            // Wider than the tile, which covers what is right under the cursor.
            return bulging(x: cursor.x, depth: (below + 20) * 0.8, spread: 56)
        case .dormant, .openPick:
            return self
        }
    }

    /// A tile being taken out is too far for the edge to keep hold of it.
    public func letsGo(of cursor: CGPoint) -> Bool {
        cursor.y - height >= Self.release || cursor.x < left - Self.release || cursor.x > right + Self.release
    }

    /// The outline at rest reacting to the bare cursor, from closer and less than to a drag.
    public func leaning(toward cursor: CGPoint) -> DropOutline {
        let near = 1 - hypot(max(left - cursor.x, cursor.x - right, 0), max(cursor.y - height, 0)) / Self.leanReach
        return near <= 0 ? self : bulging(x: cursor.x, depth: 16 * near * near, spread: 36)
    }

    /// The same body with a drop, kept under the body and inside the panel.
    public func bulging(x: CGFloat, depth: CGFloat, spread: CGFloat) -> DropOutline {
        var outline = self
        // Not the capsule, already larger, nor the bare edge of a screen without a notch.
        if height >= 1, shoulder == 0 {
            let grown = Self.clearance * min(max(depth / 6, 0), 1)
            outline.left -= grown
            outline.right += grown
            outline.height += grown
            outline.shoulder = grown
        }
        outline.tipX = x
        outline.depth = min(depth, NotchGeometry.panelSize.height - Self.margin - outline.height)
        outline.spread = spread
        outline.tipX = outline.heldTip
        return outline
    }

    /// Half the width of the drop where it joins the body.
    private var reach: CGFloat { 2.2 * spread }

    /// 0 for a shallow drop, 1 for one deep enough to hang past the sides.
    private var hang: CGFloat { min(max(depth / 40, 0), 1) }

    /// `tipX` held under the body, also while the body shrinks. Only a deep drop may hang past the sides, from the
    /// corner; a shallow one would stick out as a spike.
    private var heldTip: CGFloat {
        let half = NotchGeometry.panelSize.width / 2 - 1
        guard height >= 1 else { return min(max(tipX, reach - half), half - reach) }
        let overhang = (corner + 16) * hang - corner
        return min(max(tipX, left - overhang, spread - half), right + overhang, half - spread)
    }

    private var corner: CGFloat { max(0, min(20, height, (right - left) / 2)) }

    /// `closed: false` leaves out the top edge, for drawing the rim.
    public func path(closed: Bool) -> CGPath {
        let path = CGMutablePath(), r = corner
        path.move(to: CGPoint(x: left - shoulder, y: 0))
        path.addQuadCurve(to: CGPoint(x: left, y: shoulder), control: CGPoint(x: left, y: 0))
        path.addLine(to: CGPoint(x: left, y: height - r))
        if abs(depth) > 0.1 {
            // Flat at the tip and tangent to the body where it joins it, so it reads as one liquid mass.
            let tip = CGPoint(x: heldTip, y: height + depth)
            let half = NotchGeometry.panelSize.width / 2
            let sides = height < 1 ? -half...half : (left - spread * hang)...(right + spread * hang)
            let from = joint(side: -1, tip: tip.x), to = joint(side: 1, tip: tip.x)
            path.addArc(center: CGPoint(x: left + r, y: height - r), radius: r, startAngle: .pi,
                        endAngle: .pi / 2 + from.turn, clockwise: true)
            path.addLine(to: from.point)
            path.addCurve(to: tip, control1: from.handle, control2: CGPoint(x: max(tip.x - spread, sides.lowerBound), y: tip.y))
            path.addCurve(to: to.point, control1: CGPoint(x: min(tip.x + spread, sides.upperBound), y: tip.y), control2: to.handle)
            path.addLine(to: CGPoint(x: right - r + r * sin(to.turn), y: height - r + r * cos(to.turn)))
            path.addArc(center: CGPoint(x: right - r, y: height - r), radius: r, startAngle: .pi / 2 - to.turn,
                        endAngle: 0, clockwise: true)
        } else {
            path.addArc(tangent1End: CGPoint(x: left, y: height), tangent2End: CGPoint(x: left + r, y: height), radius: r)
            path.addLine(to: CGPoint(x: right - r, y: height))
            path.addArc(tangent1End: CGPoint(x: right, y: height), tangent2End: CGPoint(x: right, y: height - r), radius: r)
        }
        path.addLine(to: CGPoint(x: right, y: shoulder))
        path.addQuadCurve(to: CGPoint(x: right + shoulder, y: 0), control: CGPoint(x: right, y: 0))
        if closed { path.closeSubpath() }
        return path
    }

    /// Where one side of the drop joins the body: on the lower edge, or, when it does not fit there, up the rounded
    /// corner, `turn` radians into it. `handle` keeps the curve tangent to the body.
    private func joint(side: CGFloat, tip: CGFloat) -> (point: CGPoint, handle: CGPoint, turn: CGFloat) {
        let r = corner, wanted = tip + side * reach
        // Straight from the edge of the screen there are no corners to respect.
        guard height >= 1 else {
            return (CGPoint(x: wanted, y: height), CGPoint(x: wanted - side * reach / 2, y: height), 0)
        }
        let edge = side < 0 ? left + r : right - r
        let excess = side * (wanted - edge)
        guard excess > 0 else {
            return (CGPoint(x: wanted, y: height), CGPoint(x: wanted - side * reach / 2, y: height), 0)
        }
        let turn = min(excess / reach, 1) * .pi / 2
        let point = CGPoint(x: edge + side * r * sin(turn), y: height - r + r * cos(turn))
        // Shorter for shallow drops, whose handle would otherwise reach below the tip.
        let length = max(abs(tip - point.x) / 2 * cos(turn) + max(depth, 0) * 0.6 * sin(turn), 0)
        return (point, CGPoint(x: point.x - side * length * cos(turn), y: point.y + length * sin(turn)), turn)
    }
}
