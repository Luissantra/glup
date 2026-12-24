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

    /// Whether what is dropped in the hole is seen falling in.
    @MainActor static var swallows: Bool { current == .full && Pref.holeSwallows.value }
}

enum HoleLook: String {
    /// The other end of the notch: a drop as liquid and uneven, white unless the user wants it black.
    case drop
    /// The funnel of the landing page, with the notch's black for a throat.
    case mesh
    case blackHole

    static let key = "holeLook"

    static var current: HoleLook { UserDefaults.standard.string(forKey: key).flatMap(Self.init) ?? .drop }

    /// Where things fall in, from the center of the hole.
    var throat: CGPoint { CGPoint(x: 0, y: self == .mesh ? 14 : 0) }
    var throatSize: CGSize { self == .mesh ? CGSize(width: 26, height: 26 * Self.tilt) : CGSize(width: 70, height: 70) }
    /// Height of a circle of the mesh over its width, as it is seen at an angle.
    static let tilt = 0.72
}

/// The hole a shaken drag opens next to the cursor. It lives as long as the drag, and a little more to close.
final class HolePanel: NSPanel {
    enum Ending: Equatable {
        case dismissed, rejected
        /// With what is seen falling in.
        case swallowed([NSImage])
    }

    @MainActor @Observable final class Model {
        fileprivate(set) var ending: Ending?
        fileprivate(set) var endedAt = Date.distantFuture
        /// Where the cursor let go, from the center of the hole, y downwards.
        fileprivate(set) var from = CGPoint.zero
    }

    /// Of the window: the hole and the room it needs to grow, to shake and for what falls in from its edge.
    private static let side: CGFloat = 200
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
        let mouse = NSEvent.mouseLocation
        model.from = CGPoint(x: mouse.x - frame.midX, y: frame.midY - mouse.y)
        model.endedAt = .now
        model.ending = ending
        ignoresMouseEvents = true
        Task {
            try? await Task.sleep(for: .seconds(1.4))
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
    @AppStorage(.blackDrop) private var blackDrop

    /// Reaches everything drawn: a drop on a part of the window that is not a destination would be lost.
    private static let reach: CGFloat = 140
    private static let stillScale = 0.7
    /// How long each thing takes to fall, and how long after the one before.
    private static let fall = 0.5
    private static let gap = 0.08

    var body: some View {
        ZStack {
            DropTarget(controller: controller, isHole: true)
                .frame(width: isStill ? Self.reach * Self.stillScale : Self.reach,
                       height: isStill ? Self.reach * Self.stillScale : Self.reach)
            Group {
                if isStill {
                    drawing(time: 0, scale: Self.stillScale)
                        .opacity(opacity)
                        .opacity(controller.state == .overHole || model.ending != nil ? 1 : 0.8)
                        .animation(.easeInOut(duration: 0.15), value: controller.state)
                } else {
                    TimelineView(.animation) { timeline in
                        frame(at: timeline.date)
                    }
                }
            }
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
        case .swallowed: break  // `swallowing` goes by the time since
        }
    }

    /// The hole and, once something is dropped in it, what falls in.
    @ViewBuilder private func frame(at date: Date) -> some View {
        let time = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
        if case .swallowed(let images) = model.ending {
            swallowing(images, time: time, elapsed: max(date.timeIntervalSince(model.endedAt), 0))
        } else {
            let mouse = NSEvent.mouseLocation
            drawing(time: time, scale: Self.size(near: nearness(of: mouse)),
                    cursor: CGPoint(x: mouse.x - center.x, y: center.y - mouse.y))
                .scaleEffect(scale).opacity(opacity)
        }
    }

    /// Things fall in, the hole gulps as the last one gets to the throat, and closes with a wave.
    private func swallowing(_ images: [NSImage], time: Double, elapsed: Double) -> some View {
        /// How much of the step that starts at `start` is done.
        func done(_ start: Double, _ duration: Double) -> Double { min(max((elapsed - start) / duration, 0), 1) }
        let end = images.isEmpty ? 0.1 : Self.fall + Self.gap * Double(images.count - 1)
        let first = Self.size(near: nearness(of: CGPoint(x: center.x + model.from.x, y: center.y - model.from.y)))
        let gulp = done(end - 0.08, 0.12), closing = pow(done(end + 0.04, 0.2), 2), wave = 1 - pow(1 - done(end + 0.12, 0.45), 2)
        let width = look.throatSize.width * 0.5 + 110 * wave, held = 1 - done(0, 0.2)
        return ZStack {
            // Spins faster and faster.
            drawing(time: time + 3 * elapsed * elapsed, scale: first + (1.08 - first) * done(0, 0.2),
                    cursor: CGPoint(x: model.from.x * held, y: model.from.y * held))
                .scaleEffect(max((1 + 0.12 * gulp) * (1 - closing), 0.01))
                .opacity(1 - pow(closing, 4))
            Ellipse()
                .stroke(glowColor.color, lineWidth: 2)
                .frame(width: width, height: width * look.throatSize.height / look.throatSize.width)
                .offset(y: look.throat.y)
                .opacity(wave > 0 ? 1 - wave : 0)
            ForEach(images.indices, id: \.self) { i in
                FallingImage(image: images[i], from: model.from, to: look.throat, progress: done(Self.gap * Double(i), Self.fall))
                    .zIndex(Double(images.count - i))
            }
        }
    }

    /// 1 with the cursor on the hole, 0 from 170 pt away.
    private func nearness(of mouse: CGPoint) -> Double {
        1 - min(max((hypot(mouse.x - center.x, mouse.y - center.y) - 30) / 140, 0), 1)
    }

    private static func size(near: Double) -> Double { 0.9 + 0.18 * near }

    /// `cursor` is from the center of the hole, y downwards; at the center it pulls nothing.
    private func drawing(time: Double, scale: Double, cursor: CGPoint = .zero) -> some View {
        Canvas { context, size in
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.scaleBy(x: scale, y: scale)
            switch look {
            case .drop: Self.drop(&context, time, glowColor.color, isBlack: blackDrop, cursor: cursor)
            case .mesh: Self.mesh(&context, time, glowColor.color)
            case .blackHole: Self.blackHole(&context, time, glowColor.color)
            }
        }
    }

    // MARK: Looks. All within 60 pt of the center, time in seconds.

    /// Its edge ripples in waves that never line up, and bulges toward the cursor as the notch does.
    private static func drop(_ context: inout GraphicsContext, _ time: Double, _ glow: Color, isBlack: Bool, cursor: CGPoint) {
        let distance = hypot(cursor.x, cursor.y), toCursor = atan2(cursor.y, cursor.x)
        // Nothing with the cursor at the center, where the angle to it jumps.
        let depth = 13 * min(distance / 40, 1) * max(1 - max(distance - 40, 0) / 110, 0)
        let edge = Path { path in
            path.addLines((0..<120).map { i in
                let a = Double(i) / 120 * 2 * .pi, off = remainder(a - toCursor, 2 * .pi)
                let ripple = 0.055 * sin(2 * a + time * 0.9) + 0.045 * sin(3 * a - time * 1.25 + 1) + 0.02 * sin(5 * a + time * 1.7 + 2)
                let r = 38 * (1 + ripple) + depth * exp(-off * off / 0.32)
                return CGPoint(x: r * cos(a), y: r * sin(a))
            })
            path.closeSubpath()
        }
        context.drawLayer { halo in
            halo.addFilter(.blur(radius: 5))
            halo.stroke(edge, with: .color(glow.opacity(0.9)), lineWidth: isBlack ? 5 : 7)
        }
        context.fill(edge, with: .color(isBlack ? .black : .white))
        if !isBlack {
            // Tinted inside the edge, to tell it from a white window.
            context.drawLayer { tint in
                tint.clip(to: edge)
                tint.addFilter(.blur(radius: 6))
                tint.stroke(edge, with: .color(glow.opacity(0.45)), lineWidth: 11)
            }
        }
        context.stroke(edge, with: .color(glow.opacity(isBlack ? 0.7 : 0.95)), lineWidth: 1)
    }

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
            return CGPoint(x: r * cos(angle), y: r * sin(angle) * HoleLook.tilt - 0.44 * b * asinh(l / b) + HoleLook.mesh.throat.y)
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

/// Something dropped going around the throat of the hole, closer and smaller until it is gone. Points are from the center.
private struct FallingImage: View {
    let image: NSImage
    let from: CGPoint
    let to: CGPoint
    /// From 0, where it was let go, to 1, in the throat.
    let progress: Double

    var body: some View {
        let near = progress * progress
        let dx = from.x - to.x, dy = from.y - to.y
        // Swings out a little, so that it also goes around when it is let go right over the throat.
        let radius = hypot(dx, dy) * (1 - near) + 16 * sin(.pi * near)
        let angle = atan2(dy, dx) + near * 2.4 * .pi
        Image(nsImage: image)
            .resizable().scaledToFit()
            .frame(width: 44, height: 44)
            .scaleEffect(x: (1 - 0.95 * near) * (1 - 0.3 * near), y: 1 - 0.95 * near)
            .rotationEffect(.degrees(near * 260))
            .offset(x: to.x + radius * cos(angle), y: to.y + radius * sin(angle) * (1 - (1 - HoleLook.tilt) * near))
            .opacity(1 - max(near - 0.85, 0) / 0.15)
    }
}
