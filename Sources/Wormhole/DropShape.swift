import SwiftUI
import WormholeCore

/// `DropOutline` as a shape SwiftUI can animate, centered on the top edge of its frame.
struct DropShape: Shape {
    var outline: DropOutline
    /// False for the rim, which leaves out the edge of the screen.
    var closed = true

    var animatableData: Components {
        get {
            Components(v: [outline.left, outline.right, outline.height, outline.shoulder,
                           outline.tip, outline.depth, outline.spread, outline.top])
        }
        set {
            // In place: the rest of the outline is not animated.
            (outline.left, outline.right, outline.height) = (newValue.v[0], newValue.v[1], max(0, newValue.v[2]))
            (outline.top, outline.shoulder) = (max(0, newValue.v[7]), max(0, newValue.v[3]))
            (outline.tip, outline.depth, outline.spread) = (newValue.v[4], newValue.v[5], newValue.v[6])
        }
    }

    func path(in rect: CGRect) -> Path {
        Path(outline.path(closed: closed)).offsetBy(dx: rect.midX, dy: rect.minY)
    }

    struct Components: VectorArithmetic {
        var v: SIMD8<Double> = .zero
        static let zero = Components()
        static func + (a: Self, b: Self) -> Self { Self(v: a.v + b.v) }
        static func - (a: Self, b: Self) -> Self { Self(v: a.v - b.v) }
        mutating func scale(by k: Double) { v *= k }
        var magnitudeSquared: Double { (v * v).sum() }
    }
}

/// A dropped item going from where it was let go into the notch.
struct SwallowedImage: View {
    let image: NSImage
    let from: CGPoint
    let to: CGPoint
    let delay: Double
    @State private var gone = false

    var body: some View {
        Image(nsImage: image)
            .resizable().scaledToFit()
            .frame(width: ItemTile.side, height: ItemTile.side)
            .scaleEffect(gone ? 0.1 : 0.85)
            .rotationEffect(.degrees(gone ? 25 : 0))
            .opacity(gone ? 0 : 1)
            .position(gone ? to : from)
            .onAppear { withAnimation(.easeIn(duration: 0.22).delay(delay)) { gone = true } }
            .accessibilityHidden(true)
    }
}
