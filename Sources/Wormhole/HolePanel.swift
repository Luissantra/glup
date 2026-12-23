import AppKit
import SwiftUI
import WormholeCore

/// How much the hole that a shake opens moves.
enum HoleMotion: String {
    case full, subtle
    /// No hole: the whole screen takes the shaken drag.
    case none

    static let key = "holeMotion"

    @MainActor static var current: HoleMotion {
        let chosen = UserDefaults.standard.string(forKey: key).flatMap(Self.init) ?? .full
        return chosen == .full && NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? .subtle : chosen
    }
}

enum HoleLook: String {
    /// The funnel of the landing page, with the notch's black for a throat.
    case mesh
    case blackHole

    static let key = "holeLook"

    static var current: HoleLook { UserDefaults.standard.string(forKey: key).flatMap(Self.init) ?? .mesh }

    /// How far below the center things fall in.
    var throat: CGFloat { self == .mesh ? 14 : 0 }
}

/// The hole a shaken drag opens next to the cursor. It lives as long as the drag, and a little more to close.
final class HolePanel: NSPanel {
    enum Ending { case dismissed, swallowed, rejected }

    @MainActor @Observable final class Model {
        fileprivate(set) var ending: Ending?
    }

    /// Of the window: the hole and the room it needs to grow and to shake.
    private static let side: CGFloat = 160
    private let model = Model()

    init(near cursor: CGPoint, on screen: ScreenInfo, motion: HoleMotion, controller: AppController) {
        super.init(contentRect: NotchGeometry.holeRect(near: cursor, side: Self.side, screen),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isReleasedWhenClosed = false
        let center = CGPoint(x: frame.midX, y: frame.midY)
        let hosting = NSHostingView(rootView: HoleView(controller: controller, model: model, look: .current,
                                                       isStill: motion != .full, center: center))
        hosting.sizingOptions = []
        contentView = hosting
        orderFrontRegardless()
    }

    /// Plays how it ends and closes; what is dragged goes through it from now on.
    func finish(_ ending: Ending) {
        guard model.ending == nil else { return }
        model.ending = ending
        // A drop still has to be flown in by macOS, which needs the window as it was.
        if ending != .swallowed { ignoresMouseEvents = true }
        Task {
            try? await Task.sleep(for: .seconds(1))
            close()
        }
    }
}

struct HoleView: View {
    let controller: AppController
    let model: HolePanel.Model
    let look: HoleLook
    /// Smaller, without spinning, growing or sucking in: it only fades.
    let isStill: Bool
    /// In global coordinates.
    let center: CGPoint

    @State private var scale = 0.01
    @State private var opacity = 0.0
    @State private var shakes = 0
    @AppStorage(GlowColor.key) private var glowColor = GlowColor.violet

    /// Reaches everything drawn: a drop on a part of the window that is not a destination would be lost.
    private static let reach: CGFloat = 140
    private static let stillScale = 0.7

    var body: some View {
        ZStack {
            if model.ending == nil || model.ending == .swallowed {
                DropTarget(controller: controller, isHole: true)
                    .frame(width: isStill ? Self.reach * Self.stillScale : Self.reach,
                           height: isStill ? Self.reach * Self.stillScale : Self.reach)
            }
            Group {
                if isStill {
                    drawing(time: 0, scale: Self.stillScale)
                        .opacity(controller.state == .overHole || model.ending != nil ? 1 : 0.8)
                        .animation(.easeInOut(duration: 0.15), value: controller.state)
                } else {
                    TimelineView(.animation) { timeline in
                        drawing(time: timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600),
                                scale: 0.9 + 0.18 * nearness)
                    }
                    .scaleEffect(scale)
                }
            }
            .opacity(opacity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .keyframeAnimator(initialValue: 0.0, trigger: shakes) { [isStill] content, t in
            content.offset(x: isStill ? 0 : 6 * sin(t * 6 * .pi))
        } keyframes: { _ in
            LinearKeyframe(1.0, duration: 0.36)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            withAnimation(.spring(duration: 0.4, bounce: 0.3)) { scale = 1 }
            withAnimation(.easeOut(duration: 0.15)) { opacity = 1 }
        }
        .onChange(of: model.ending) { _, ending in
            if let ending { end(ending) }
        }
    }

    private func end(_ ending: HolePanel.Ending) {
        switch ending {
        case .dismissed:
            withAnimation(.easeIn(duration: 0.18)) { (scale, opacity) = (0.01, 0) }
        case .rejected:
            shakes += 1
            withAnimation(.easeIn(duration: 0.18).delay(0.36)) { (scale, opacity) = (0.01, 0) }
        case .swallowed:
            // Gulps when what macOS flies in gets there.
            withAnimation(.easeOut(duration: 0.12).delay(isStill ? 0 : 0.15)) { scale = 1.06 } completion: {
                withAnimation(.easeIn(duration: 0.22)) { scale = 0.01 }
                withAnimation(.easeIn(duration: 0.1).delay(isStill ? 0 : 0.12)) { opacity = 0 }
            }
        }
    }

    /// 1 with the cursor on the hole, 0 from 170 pt away.
    private var nearness: Double {
        let mouse = NSEvent.mouseLocation
        return 1 - min(max((hypot(mouse.x - center.x, mouse.y - center.y) - 30) / 140, 0), 1)
    }

    private func drawing(time: Double, scale: Double) -> some View {
        Canvas { context, size in
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.scaleBy(x: scale, y: scale)
            switch look {
            case .mesh: Self.mesh(&context, time, glowColor.color)
            case .blackHole: Self.blackHole(&context, time, glowColor.color)
            }
        }
    }

    // MARK: Looks. Both within 60 pt of the center, time in seconds.

    private static func blackHole(_ context: inout GraphicsContext, _ time: Double, _ glow: Color) {
        context.fill(circle(60), with: .radialGradient(Gradient(colors: [glow.opacity(0.75), glow.opacity(0)]),
                                                       center: .zero, startRadius: 26, endRadius: 60))
        let light = Gradient(stops: [.init(color: glow.opacity(0), location: 0), .init(color: glow.opacity(0.9), location: 0.6),
                                     .init(color: .white, location: 0.72), .init(color: glow.opacity(0), location: 0.76),
                                     .init(color: glow.opacity(0), location: 1)])
        // The inner rings go around faster.
        for i in 0..<4 {
            let angle = Angle.radians(time * (1.6 - Double(i) * 0.25) + Double(i) * 1.7)
            context.stroke(circle(37 + CGFloat(i) * 4), with: .conicGradient(light, center: .zero, angle: angle), lineWidth: 2.5)
        }
        context.fill(circle(35), with: .color(.black))
    }

    private static func circle(_ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: -radius, y: -radius, width: 2 * radius, height: 2 * radius))
    }

    /// The wormhole of the landing page: at a distance `l` from a throat of radius `b`, the radius is √(b² + l²) and the
    /// height b · asinh(l / b), seen from above at an angle.
    private static func mesh(_ context: inout GraphicsContext, _ time: Double, _ glow: Color) {
        let b = 13.0, edge = 58.0, spokes = 24, steps = 8, rings = 6
        func point(_ l: Double, _ angle: Double) -> CGPoint {
            let r = hypot(b, l)
            return CGPoint(x: r * cos(angle), y: r * sin(angle) * 0.72 - 0.44 * b * asinh(l / b) + HoleLook.mesh.throat)
        }
        func ring(_ l: Double) -> Path {
            Path { $0.addLines((0..<60).map { point(l, Double($0) / 60 * 2 * .pi) }); $0.closeSubpath() }
        }
        func fade(_ l: Double) -> Double { pow(1 - l / edge, 0.8) }

        // Darker toward the throat, so the lines read on any background.
        for i in 0..<30 {
            let u = Double(i) / 30
            context.fill(ring(edge * (1 - u)), with: .color(Color(red: 0.114, green: 0.071, blue: 0.439).opacity(0.02 + 0.16 * u * u)))
        }
        for step in 0..<steps {
            let from = edge * Double(step) / Double(steps), to = edge * Double(step + 1) / Double(steps)
            let lines = Path { path in
                for spoke in 0..<spokes {
                    let angle = Double(spoke) / Double(spokes) * 2 * .pi + time * 0.25
                    path.move(to: point(from, angle))
                    path.addLine(to: point(to, angle))
                }
            }
            context.stroke(lines, with: .color(glow.opacity(fade(from) * 0.85)), lineWidth: 1)
        }
        // Falling in, one after another.
        for i in 0..<rings {
            let u = 1 - ((time * 0.7 + Double(i)) / Double(rings)).truncatingRemainder(dividingBy: 1), l = edge * u
            context.stroke(ring(l), with: .color(glow.opacity(fade(l) * min(1, u * 8))), lineWidth: 1)
        }
        context.fill(ring(0), with: .color(.black))
        context.stroke(ring(0), with: .color(glow), lineWidth: 1.5)
    }
}
