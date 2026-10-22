import AppKit
import SwiftUI
import WormholeCore

/// The capsule for one screen: a black shape grown from the notch, anchored to the top center of the panel.
struct WormholeView: View {
    let controller: AppController
    let screenIndex: Int
    let info: ScreenInfo

    /// File bookmarks resolved when the pick row opens, not per frame; kept on close so a reopening starts from them.
    @State private var resolutions: [UUID: FileResolution] = [:]
    /// Image of the item being swallowed; removed on appear so its removal transition plays.
    @State private var swallowed: NSImage?
    @State private var haloFlash = false
    @State private var shakes = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @Environment(\.openSettings) private var openSettings

    private static let foreground = Color.white.opacity(0.85)
    private static let haloColor = Color(red: 0.45, green: 0.4, blue: 1.0).opacity(0.25)
    private static let spring = Animation.spring(duration: 0.35, bounce: 0.2)
    /// Width of the black wing (or pill, on virtual screens) holding the content dot and count.
    static let wingWidth: CGFloat = 28
    /// While attentive the drag destination reaches this far below the screen top and this far past each side of
    /// the capsule, so a flung file opens the hole before the cursor hits the top edge, where macOS opens Mission
    /// Control instead. Stays inside the panel (openSize).
    private static let catchHeight: CGFloat = 80
    private static let catchMargin: CGFloat = 20

    /// What the one-shot animations react to; `active` tells which screen the change happened on.
    private struct Pulses: Equatable {
        var ids: [UUID]
        var reject: Int
        var draggingOut: Bool
        var active: Bool
    }

    var body: some View {
        // Only the active screen opens; the others keep their dormant look.
        let isActive = controller.activeScreen == screenIndex
        let state = isActive ? controller.state : .dormant
        let items = controller.pile.items
        let showsTiles = state == .openPick || state == .draggingOut
        let physical = NotchGeometry.hasPhysicalNotch(info)
        ZStack(alignment: .top) {
            halo(for: capsuleSize(state, items: items))
                .opacity(state == .attentive || haloFlash ? 1 : 0)
            capsule(state, items: items)
            if !items.isEmpty && !physical {
                // Virtual screens: only a small pill right of the virtual notch position.
                contentBadge(count: items.count)
                    .background(.black, in: UnevenRoundedRectangle(bottomLeadingRadius: Self.wingWidth / 2,
                                                                   bottomTrailingRadius: Self.wingWidth / 2))
                    .offset(x: (notch.width + Self.wingWidth) / 2)
                    .opacity(state == .dormant ? 1 : 0)
                    .accessibilityHidden(state != .dormant)
            }
        }
        // Reject: three ±6 pt cycles, or a fade dip with Reduce Motion. Both rest at t = 0 and t = 1.
        .keyframeAnimator(initialValue: 0.0, trigger: shakes) { [reduceMotion] content, t in
            content
                .offset(x: reduceMotion ? 0 : 6 * sin(t * 6 * .pi))
                .opacity(reduceMotion ? 1 - 0.5 * sin(t * .pi) : 1)
        } keyframes: { _ in
            LinearKeyframe(1.0, duration: 0.36)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { controller.openSettingsAction = { openSettings() } }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : Self.spring, value: state)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : Self.spring, value: items.count)
        .onChange(of: showsTiles ? items.map(\.id) : [], initial: true) { _, ids in
            if !ids.isEmpty { resolveFiles() }
        }
        .onChange(of: items.map(\.id)) { _, ids in
            controller.thumbnails = controller.thumbnails.filter { ids.contains($0.key) }
        }
        .onChange(of: Pulses(ids: items.map(\.id), reject: controller.rejectPulse,
                             draggingOut: state == .draggingOut, active: isActive)) { old, new in
            // A drop ends the drag in the same turn, so the screen it landed on is the one active before.
            guard old.active || new.active else { return }
            if new.reject != old.reject { shakes += 1 }
            if let added = items.first(where: { !old.ids.contains($0.id) }) {
                swallowed = image(of: added)
                flashHalo()
            }
            if old.draggingOut && !new.draggingOut { flashHalo() }
        }
    }

    private var notch: CGSize { NotchGeometry.notchRect(info).size }

    /// Sizes rounded to the backing scale so the dormant shape lands exactly on the physical notch pixels.
    private func capsuleSize(_ state: WormholeState, items: [PileItem]) -> CGSize {
        let size = switch state {
        case .dormant: notch
        case .attentive: CGSize(width: notch.width + 8, height: notch.height + 4)
        case .openDrop, .openPick, .draggingOut: NotchGeometry.openSize
        }
        return CGSize(width: pixelRounded(size.width + wing(state, items: items)), height: pixelRounded(size.height))
    }

    /// Physical notch with content: the black shape grows a wing to the right holding dot and count.
    private func wing(_ state: WormholeState, items: [PileItem]) -> CGFloat {
        state == .dormant && !items.isEmpty && NotchGeometry.hasPhysicalNotch(info) ? Self.wingWidth : 0
    }

    private func pixelRounded(_ value: CGFloat) -> CGFloat {
        (value * displayScale).rounded() / displayScale
    }

    private func capsule(_ state: WormholeState, items: [PileItem]) -> some View {
        let size = capsuleSize(state, items: items)
        let wing = wing(state, items: items)
        return UnevenRoundedRectangle(bottomLeadingRadius: 20, bottomTrailingRadius: 20)
            .fill(.black)
            .frame(width: size.width, height: size.height)
            .background(alignment: .top) {
                if state == .attentive || state == .openDrop {
                    DropTarget(controller: controller)
                        .frame(width: state == .attentive ? size.width + 2 * Self.catchMargin : size.width,
                               height: state == .attentive ? Self.catchHeight : size.height)
                }
            }
            .overlay(alignment: .trailing) {
                // Kept in place and faded, so the count leaves with the wing instead of vanishing.
                if !items.isEmpty && NotchGeometry.hasPhysicalNotch(info) {
                    contentBadge(count: items.count).opacity(wing > 0 ? 1 : 0).accessibilityHidden(wing == 0)
                }
            }
            .offset(x: wing / 2)
            .contextMenu {
                // Dormant with no content has nothing to right-click on: the capsule is just the notch.
                if state != .dormant || wing > 0 {
                    Button("Ajustes…") { controller.openSettings() }
                    Button("Salir") { NSApp.terminate(nil) }
                }
            }
            .overlay {
                ZStack {
                    switch state {
                    case .openDrop:
                        Swirl(reduceMotion: reduceMotion)
                    case .openPick, .draggingOut:
                        tiles(items)
                    case .dormant, .attentive:
                        EmptyView()
                    }
                    if let swallowed {
                        Image(nsImage: swallowed)
                            .resizable().scaledToFit()
                            .frame(width: ItemTile.side, height: ItemTile.side)
                            .transition(.asymmetric(insertion: .identity,
                                                    removal: reduceMotion ? .opacity : AnyTransition(SwallowTransition())))
                            .onAppear {
                                withAnimation(.spring(duration: 0.35, bounce: 0)) { self.swallowed = nil }
                            }
                    }
                }
                // Content sits below the notch, where the screen has pixels.
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, notch.height)
                // Kept inside the black shape while it shrinks: rings and the swallowed item vanish into it.
                .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 20, bottomTrailingRadius: 20))
            }
            // Dormant shows nothing: over a physical notch black is invisible; the virtual notch stays hidden.
            .opacity(state == .dormant && !NotchGeometry.hasPhysicalNotch(info) ? 0 : 1)
    }

    /// Event-horizon glow hugging the capsule, fading to 0 inside the panel so it never shows a clipped edge.
    private func halo(for capsule: CGSize) -> some View {
        EllipticalGradient(stops: [.init(color: Self.haloColor, location: 0.5),
                                   .init(color: Self.haloColor.opacity(0), location: 1)],
                           center: .center, endRadiusFraction: 0.5)
            .frame(width: min(capsule.width + 60, NotchGeometry.openSize.width),
                   height: min(2 * (capsule.height + 30), 2 * NotchGeometry.openSize.height))
            // Only the lower half lies in the panel; laid out at that height so the view never outgrows openRect.
            .frame(height: min(capsule.height + 30, NotchGeometry.openSize.height), alignment: .bottom)
            .allowsHitTesting(false)
    }

    private func flashHalo() {
        haloFlash = true
        Task {
            try? await Task.sleep(for: .milliseconds(150))
            withAnimation(.easeOut(duration: 0.2)) { haloFlash = false }
        }
    }

    /// What the swallowed item looks like: the stored PNG, the file's icon, or the tile placeholder.
    private func image(of item: PileItem) -> NSImage {
        switch item.kind {
        case .image:
            if let url = url(of: item, nil), let image = NSImage(contentsOf: url) { return image }
        case .file(let bookmark, _):
            switch FileReference.resolve(bookmark) {
            case .ok(let url), .refreshed(let url, _):
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                return NSWorkspace.shared.icon(forFile: url.path)
            case .missing: break
            }
        case .text: break
        }
        return DragOutSourceView.placeholder(ItemTile.placeholderSymbol(item.kind))
    }

    @ViewBuilder private func tiles(_ items: [PileItem]) -> some View {
        if items.isEmpty {
            Text("Suelta aquí").font(.caption).foregroundStyle(.white.opacity(0.4))
        }
        HStack(alignment: .top, spacing: 8) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                let resolution = resolutions[item.id]
                ItemTile(controller: controller, item: item, url: url(of: item, resolution),
                         isSelected: index == controller.selection,
                         isMissing: resolution == .missing,
                         onDiscard: { controller.pile.remove(id: item.id) })
            }
        }
    }

    /// Dot and count, sized to the wing (or pill) right of the notch.
    private func contentBadge(count: Int) -> some View {
        HStack(spacing: 3) {
            Circle().frame(width: 6, height: 6)
            Text("\(count)").font(.caption2).monospacedDigit().contentTransition(.numericText())
        }
        .foregroundStyle(Self.foreground)
        .frame(width: Self.wingWidth, height: notch.height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(count == 1 ? "1 elemento en Wormhole" : "\(count) elementos en Wormhole")
    }

    private func url(of item: PileItem, _ resolution: FileResolution?) -> URL? {
        switch (item.kind, resolution) {
        case (.file, .ok(let url)?), (.file, .refreshed(let url, _)?): url
        case (.image(let name), _): controller.store.imageURL(named: name)
        default: nil
        }
    }

    private func resolveFiles() {
        var result: [UUID: FileResolution] = [:]
        for item in controller.pile.items {
            guard case .file(let bookmark, _) = item.kind else { continue }
            let resolution = FileReference.resolve(bookmark)
            if case .refreshed(_, let fresh) = resolution { controller.pile.updateBookmark(id: item.id, to: fresh) }
            result[item.id] = resolution
        }
        resolutions = result
    }
}

/// Three thin rings contracting slowly while a drag is held over the open capsule.
private struct Swirl: View {
    let reduceMotion: Bool
    private static let side: CGFloat = 64
    private static let period = 2.4

    var body: some View {
        if reduceMotion {
            // Still rings: the swirl motion is replaced by the state's fade.
            ZStack {
                ForEach(0..<3, id: \.self) { i in ring(scale: 1 - 0.2 * Double(i), opacity: 0.3 - 0.075 * Double(i)) }
            }
        } else {
            TimelineView(.animation) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                ZStack {
                    ForEach(0..<3, id: \.self) { i in
                        let phase = (t / Self.period + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                        // 30 % at full size down to 15 % at 0.6, with a short fade at the wrap so rings never pop.
                        let edges = min(1, phase / 0.1, (1 - phase) / 0.1)
                        ring(scale: 1 - 0.4 * phase, opacity: edges * (0.3 - 0.15 * phase))
                            .rotationEffect(.degrees(t * 8 + Double(i) * 40))
                    }
                }
            }
        }
    }

    /// Slightly flattened so the slow rotation reads, like the app icon's ring in perspective.
    private func ring(scale: Double, opacity: Double) -> some View {
        Ellipse()
            .stroke(.white.opacity(opacity), lineWidth: 1)
            .frame(width: Self.side * scale, height: Self.side * scale * 0.8)
    }
}

/// Swallow: shrink to nothing while turning 90° toward the center.
private struct SwallowTransition: Transition {
    func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .scaleEffect(phase.isIdentity ? 1 : 0)
            .rotationEffect(.degrees(phase.isIdentity ? 0 : 90))
    }
}
