import CoreGraphics
import Foundation

/// Tells a shake from an ordinary drag: the cursor turns back several times in quick succession, in any direction.
public struct ShakeDetector: Sendable {
    public enum Sensitivity: Int, CaseIterable, Sendable { case low, normal, high }

    /// Shortest way back that counts as a turn, longest time between two turns of the same shake, and turns it takes.
    private let leg: CGFloat
    private let pause: TimeInterval
    private let turnsNeeded: Int

    /// The last turn, and the farthest the cursor has gone from it.
    private var anchor: CGPoint?
    private var far = CGPoint.zero
    private var turns = 0
    private var lastTurn: TimeInterval = 0

    public init(_ sensitivity: Sensitivity = .normal) {
        (leg, pause, turnsNeeded) = switch sensitivity {
        case .low: (80, 0.3, 4)
        case .normal: (40, 0.35, 3)
        case .high: (25, 0.45, 3)
        }
    }

    /// True once per shake, however long it goes on.
    public mutating func moved(to p: CGPoint, at time: TimeInterval) -> Bool {
        guard let anchor else {
            anchor = p
            far = p
            return false
        }
        if hypot(p.x - anchor.x, p.y - anchor.y) > hypot(far.x - anchor.x, far.y - anchor.y) {
            far = p
            return false
        }
        let isBack = (p.x - far.x) * (anchor.x - far.x) + (p.y - far.y) * (anchor.y - far.y) > 0
        guard isBack, hypot(p.x - far.x, p.y - far.y) >= leg else { return false }
        self.anchor = far
        far = p
        turns = time - lastTurn > pause ? 1 : turns + 1
        lastTurn = time
        return turns == turnsNeeded
    }
}
