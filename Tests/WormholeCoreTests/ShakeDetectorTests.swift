import CoreGraphics
import Testing
@testable import WormholeCore

struct ShakeDetectorTests {
    /// Shakes fired along a path through `corners`, `leg` seconds each, sampled at 60 Hz.
    private func shakes(_ corners: [CGPoint], leg: Double, _ sensitivity: ShakeDetector.Sensitivity = .normal) -> Int {
        var detector = ShakeDetector(sensitivity), time = 10.0, count = 0
        for (a, b) in zip(corners, corners.dropFirst()) {
            let steps = max(Int(leg * 60), 1)
            for i in 1...steps {
                let t = CGFloat(i) / CGFloat(steps)
                time += leg / Double(steps)
                if detector.moved(to: CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t), at: time) { count += 1 }
            }
        }
        return count
    }

    private func zigzag(_ turns: Int, _ dx: CGFloat, _ dy: CGFloat = 0) -> [CGPoint] {
        (0...turns + 1).map { CGPoint(x: 500 + ($0 % 2 == 0 ? 0 : dx), y: 500 + ($0 % 2 == 0 ? 0 : dy)) }
    }

    @Test func firesOncePerShakeInAnyDirection() {
        #expect(shakes(zigzag(3, 120), leg: 0.12) == 1)
        #expect(shakes(zigzag(3, 0, 120), leg: 0.12) == 1)
        #expect(shakes(zigzag(9, 90, 90), leg: 0.12) == 1)
        // A second shake after a rest.
        #expect(shakes(zigzag(4, 120) + [CGPoint(x: 500, y: 500), CGPoint(x: 500, y: 500), CGPoint(x: 500, y: 500),
                                         CGPoint(x: 500, y: 500)] + zigzag(4, 120), leg: 0.12) == 2)
    }

    @Test func sensitivityChangesWhatCounts() {
        #expect(shakes(zigzag(9, 30), leg: 0.1) == 0 && shakes(zigzag(9, 30), leg: 0.1, .high) == 1)
        #expect(shakes(zigzag(3, 120), leg: 0.12, .low) == 0 && shakes(zigzag(9, 150), leg: 0.12, .low) == 1)
        // Not even the most sensitive takes an ordinary drag for a shake.
        #expect(shakes(zigzag(2, 300), leg: 0.2, .high) == 0 && shakes(zigzag(9, 300), leg: 0.5, .high) == 0)
    }

    @Test func ordinaryDragsDoNotFire() {
        #expect(shakes([CGPoint(x: 100, y: 100), CGPoint(x: 900, y: 700)], leg: 0.3) == 0)
        #expect(shakes(zigzag(2, 300), leg: 0.2) == 0)  // overshoots and comes back
        #expect(shakes(zigzag(9, 20), leg: 0.08) == 0)  // trembling hand
        #expect(shakes(zigzag(9, 300), leg: 0.5) == 0)  // looking for where to drop
    }
}
