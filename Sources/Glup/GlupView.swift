import AppKit
import SwiftUI
import GlupCore

/// The hole of one screen: a black liquid mass that is the notch at rest, stretches toward what is dragged near it
/// and spreads into the capsule holding the pile.
struct GlupView: View {
    let controller: AppController
    let screenIndex: Int
    /// The screen when the panel was made; `info` adds the sizes and distances as they are now.
    let screen: ScreenInfo

    /// By file id. Resolved when the pick row opens, not per frame; kept on close so a reopening starts from them.
    @State private var resolutions: [UUID: FileResolution] = [:]
    /// Where the drag that pulls the edge is, from the center of the notch on the top edge, y downwards.
    @State private var cursor: CGPoint?
    /// Where the last drop came out: the edge flattens there instead of sliding to the center.
    @State private var restTip: CGFloat = 0
    /// Shape of the drop during a one-shot gesture, instead of the one the cursor pulls.
    @State private var gesture: Drop?
    @State private var gestureTask: Task<Void, Never>?
    /// The drop that opens the pile has fallen: the body is the capsule.
    @State private var isSpread = false
    @State private var swallowed: [Swallowed] = []
    /// Bumped to play the shake, the counter's pulse and the falling droplet.
    @State private var shakes = 0
    @State private var arrivals = 0
    /// What the counter shows while what was dropped in the hole by the cursor has not come out yet.
    @State private var heldCount: Int?
    @State private var evictions = 0
    /// Color of the rim and the halo.
    @AppStorage(GlowColor.key) private var glowColor = GlowColor.violet
    @AppStorage(.glowIntensity) private var glowIntensity
    @AppStorage(.showsCounter) private var showsCounter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @Environment(\.openSettings) private var openSettings

    private static let foreground = Color.white.opacity(0.85)
    private static let fade = Animation.easeInOut(duration: 0.2)
    /// Back to rest and into the capsule: the rebound dies out within 0.7 s.
    private static let settle = Animation.spring(duration: 0.38, bounce: 0.3)
    /// Behind the cursor.
    private static let follow = Animation.interactiveSpring(response: 0.2, dampingFraction: 0.72)
    /// Between the steps of a gesture.
    private static let snap = Animation.spring(duration: 0.16, bounce: 0.1)
    /// Between those of what comes out of the notch by itself, with nothing in the hand to keep up with.
    private static let emerge = Animation.spring(duration: 0.45, bounce: 0.1)
    /// Width of the black wing (or pill, on virtual screens) holding the content dot and count.
    static let wingWidth: CGFloat = 28

    /// What the counter takes to the right of the notch at rest.
    static func wing(_ pile: Pile) -> CGFloat { pile.items.isEmpty || !Pref.showsCounter.value ? 0 : wingWidth }

    private struct Drop: Equatable {
        var tip: CGFloat
        var depth: CGFloat
        var spread: CGFloat
        var isSlow = false
    }

    private struct Swallowed: Identifiable {
        let id = UUID()
        let image: NSImage
        let from: CGPoint
        let delay: Double
    }

    /// What the one-shot gestures react to; `active` tells which screen the change happened on.
    private struct Pulses: Equatable {
        var ids: [UUID]
        var files: Int
        var reject: Int
        var promised: Int
        var evict: Int
        var state: GlupState
        var active: Bool
    }

    var body: some View {
        // Only the active screen opens; the others keep their dormant look.
        let isActive = controller.activeScreen == screenIndex
        let state = isActive ? controller.state : .dormant
        let items = controller.pile.items
        let showsTiles = state == .openPick || state == .draggingOut
        let isTracking = !reduceMotion && [.attentive, .openDrop, .openWide, .draggingOut].contains(state)
        let approach = controller.approach.flatMap { $0.screen == screenIndex && state == .dormant && !reduceMotion ? $0.point : nil }
        let outline = outline(state, isTracking: isTracking, approach: approach)
        ZStack(alignment: .top) {
            droplet(from: outline.height)
            surface(state, outline: outline)
            content(state)
                .frame(width: openSize.width, height: openSize.height - notch.height)
                // Content sits below the notch, where the screen has pixels.
                .padding(.top, notch.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                // Kept inside the black while it moves.
                .clipShape(DropShape(outline: reduceMotion ? capsule : outline))
            ForEach(swallowed) { item in
                SwallowedImage(image: item.image, from: inPanel(item.from), to: inPanel(CGPoint(x: item.from.x / 3, y: 12)),
                               delay: item.delay)
            }
            if hasWing { badge(count: shownCount, isShown: state == .dormant) }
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
        .animation(reduceMotion ? Self.fade : gesture != nil ? (gesture?.isSlow == true ? Self.emerge : Self.snap)
            : outline.depth != 0 && (isTracking || approach != nil) ? Self.follow : Self.settle, value: outline)
        .animation(reduceMotion ? Self.fade : Self.settle, value: state)
        .animation(reduceMotion ? Self.fade : Self.settle, value: shownCount)
        .animation(reduceMotion ? Self.fade : Self.settle, value: controller.row.openGroup)
        .task(id: isTracking) {
            // Only while a drag is in flight, so nothing runs at rest.
            guard isTracking else { return }
            if controller.state == .attentive { await aim(at: rest.pulled(toward: mouse(), in: .attentive).tip) }
            var hasLetGo = false
            while !Task.isCancelled {
                let point = mouse()
                if controller.state == .draggingOut, capsule.letsGo(of: point) {
                    // Played whole however fast the tile left; the edge follows it again if it comes back.
                    if !hasLetGo { letGo(of: point) }
                    hasLetGo = true
                } else {
                    hasLetGo = false
                    if point != cursor { cursor = point }
                }
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
        .onChange(of: outline.tip) { _, tip in restTip = tip }
        .onChange(of: state) { old, new in stateChanged(from: old, to: new) }
        .task(id: showsTiles ? items.flatMap(\.files).map(\.id) : []) {
            if showsTiles { await resolveFiles() }
        }
        .onChange(of: items.map(\.id) + items.flatMap(\.files).map(\.id)) { _, ids in
            let ids = Set(ids)
            controller.thumbnails = controller.thumbnails.filter { ids.contains($0.key) }
        }
        .onChange(of: Pulses(ids: items.map(\.id), files: items.map(\.files.count).reduce(0, +),
                             reject: controller.rejectPulse, promised: controller.promisedPulse,
                             evict: controller.evictPulse, state: state, active: isActive)) { old, new in
            pulsed(from: old, to: new)
        }
    }

    /// The mouse, in the coordinates of `cursor`.
    private func mouse() -> CGPoint {
        let mouse = NSEvent.mouseLocation
        return NotchGeometry.fromNotch(mouse, info)
    }

    // MARK: Shape

    private var info: ScreenInfo {
        var info = screen
        info.metrics = controller.metrics
        return info
    }

    private var openSize: CGSize { NotchGeometry.openSize(info) }
    private var scale: CGFloat { NotchGeometry.scale(info) }

    /// Rounded to the backing scale so the dormant shape lands exactly on the physical notch pixels.
    private var notch: CGSize {
        let size = NotchGeometry.notchRect(info).size
        return CGSize(width: pixelRounded(size.width), height: pixelRounded(size.height))
    }

    private func pixelRounded(_ value: CGFloat) -> CGFloat {
        (value * displayScale).rounded() / displayScale
    }

    private var isPhysical: Bool { NotchGeometry.hasPhysicalNotch(info) }

    /// 0 unless the camera is in an island, floating below the edge of the screen.
    private var islandTop: CGFloat { pixelRounded(NotchGeometry.islandTop(info)) }

    private var capsule: DropOutline { .open(size: openSize).floating(at: islandTop).fitted(to: info) }
    /// The notch alone, which is what drags find.
    private var rest: DropOutline { .rest(notch: notch, physical: isPhysical, top: islandTop, wing: 0).fitted(to: info) }
    /// The notch with the counter, which is what a drop leaves: its right side is further out.
    private var dormant: DropOutline {
        .rest(notch: notch, physical: isPhysical, top: islandTop, wing: hasWing ? Self.wingWidth : 0).fitted(to: info)
    }

    private var hasWing: Bool { showsCounter && shownCount > 0 }
    private var shownCount: Int { heldCount ?? controller.pile.items.count }

    private func outline(_ state: GlupState, isTracking: Bool, approach: CGPoint?) -> DropOutline {
        let isOpen = isSpread && (state == .openPick || state == .draggingOut)
        let body = isOpen && !reduceMotion ? capsule
            // Also while it opens: the counter is still fading out.
            : state == .dormant || state == .openPick ? dormant : rest
        if let gesture { return body.bulging(tip: gesture.tip, depth: gesture.depth, spread: gesture.spread) }
        let pulled = isTracking ? cursor.map { body.pulled(toward: $0, in: state) } : approach.map(body.leaning)
        guard let pulled, pulled != body else { return body.bulging(tip: restTip, depth: 0, spread: 40) }
        return pulled
    }

    private func surface(_ state: GlupState, outline: DropOutline) -> some View {
        // Nothing around the notch at rest.
        let glow = min(1, max(outline.shoulder, outline.depth, 0) / 6)
        return ZStack(alignment: .top) {
            // At rest an island is all macOS's, which draws its own above every window, unless it holds the counter.
            liquid(outline, glow: glow).opacity(islandTop > 0 && !hasWing ? glow : 1)
            if reduceMotion {
                // Nothing stretches: the capsule fades in and out, also to receive a drop.
                liquid(capsule, glow: 1).opacity([.dormant, .attentive, .overHole].contains(state) ? 0 : 1)
            }
        }
        .background(alignment: .top) {
            if [.attentive, .openDrop, .openWide, .overHole].contains(state) {
                let size = state == .attentive || state == .overHole ? NotchGeometry.catchSize(info) : NotchGeometry.dropSize(info)
                DropTarget(controller: controller)
                    .frame(maxWidth: state == .openWide ? .infinity : size.width, maxHeight: state == .openWide ? .infinity : size.height)
            }
        }
        .contentShape(DropShape(outline: reduceMotion && state != .dormant ? capsule : outline))
        .contextMenu {
            // Dormant there is nothing to right-click on: the shape is just the notch.
            if state != .dormant {
                Button("Undo") { controller.undo() }.disabled(!controller.pile.canUndo)
                Divider()
                Button("Settings…") { controller.openSettings() }
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
    }

    private var rim: Color { glowColor.color.opacity(min(max(glowIntensity, 0), 1)) }

    /// The black shape, with a colored rim and a halo that tell it apart from dark backgrounds.
    private func liquid(_ outline: DropOutline, glow: CGFloat) -> some View {
        ZStack {
            DropShape(outline: outline, closed: false).stroke(rim, lineWidth: 5).blur(radius: 6).opacity(glow * 0.9)
            DropShape(outline: outline).fill(.black)
            DropShape(outline: outline, closed: false).stroke(rim.opacity(0.7), lineWidth: 1).opacity(glow)
        }
    }

    /// Falls from the lower edge when a new item pushes the oldest out; invisible at rest.
    private func droplet(from edge: CGFloat) -> some View {
        Circle()
            .fill(.black)
            .stroke(rim.opacity(0.7), lineWidth: 1)
            .frame(width: 10, height: 10)
            .keyframeAnimator(initialValue: 0.0, trigger: evictions) { content, t in
                content
                    .offset(y: edge - 10 + 52 * t * t)
                    .opacity(t > 0 && t < 1 ? 1 - t * t : 0)
            } keyframes: { _ in
                LinearKeyframe(1.0, duration: 0.5)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func inPanel(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x + NotchGeometry.panelSize(info).width / 2, y: p.y) }

    // MARK: Gestures

    private func stateChanged(from old: GlupState, to new: GlupState) {
        switch new {
        case .openPick:
            guard !reduceMotion else { return withAnimation(Self.fade) { isSpread = true } }
            play {
                await aim(at: 0)
                await step(Drop(tip: 0, depth: 46, spread: 44), 90)
                if !Task.isCancelled { isSpread = true }
            }
        case .attentive, .openDrop, .openWide, .overHole:
            stopGesture()
            isSpread = false
        case .dormant:
            isSpread = false
            // After a drop the gesture that swallows or spits it is still playing.
            if ![.openDrop, .openWide, .overHole].contains(old) { stopGesture() }
        case .draggingOut:
            stopGesture()
        }
    }

    private func pulsed(from old: Pulses, to new: Pulses) {
        let isHere = old.active || new.active
        // What a drop only promised arrives with the hole closed, on the screen where it was dropped.
        let isLate = !isHere && controller.activeScreen == nil && controller.lastDropScreen == screenIndex
        guard isHere || isLate else { return }
        let added = controller.pile.items.first { !old.ids.contains($0.id) }
        if new.evict != old.evict && !reduceMotion { evictions += 1 }
        if new.reject != old.reject {
            // The hole shakes instead when it was dropped there.
            if old.state == .openDrop { spit() } else if old.state != .overHole { shakes += 1 }
        } else if old.state == .overHole, added != nil || new.promised != old.promised {
            comeOut(after: old.ids.count)
        } else if old.state == .openWide, added != nil || new.promised != old.promised {
            swallowFromAfar()
        } else if old.state == .openDrop, added != nil || new.promised != old.promised {
            swallow(added.map(controller.images) ?? [])
        } else if isLate, added != nil || new.files > old.files {
            play { await announce() }
        }
    }

    /// Runs a gesture, replacing the one still playing, and lets the shape settle after it.
    private func play(_ steps: @escaping @MainActor () async -> Void) {
        stopGesture()
        gestureTask = Task {
            await steps()
            if !Task.isCancelled { gesture = nil }
        }
    }

    private func stopGesture() {
        gestureTask?.cancel()
        gesture = nil
        heldCount = nil
    }

    /// Puts the flat edge's tip where the next drop comes out, unseen, so it does not slide there from the last one.
    private func aim(at tip: CGFloat) async {
        guard !Task.isCancelled else { return }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { (restTip, cursor) = (tip, nil) }
        try? await Task.sleep(for: .milliseconds(16))  // one frame, or both changes would be animated together
    }

    private func step(_ drop: Drop?, _ milliseconds: Int) async {
        guard !Task.isCancelled else { return }
        gesture = drop
        try? await Task.sleep(for: .milliseconds(milliseconds))
    }

    /// Closes over what was dropped, one gulp per file, and carries it to the counter.
    private func swallow(_ images: [NSImage]) {
        guard !reduceMotion else { return arrivals += 1 }
        let at = cursor ?? mouse(), drop = dormant.pulled(toward: at, in: .openDrop), depth = drop.depth + 20
        swallowed = images.enumerated().map { Swallowed(image: $1, from: at, delay: 0.04 + 0.08 * Double($0)) }
        play {
            await step(Drop(tip: drop.tip, depth: depth, spread: 62), 130)
            for _ in images.dropFirst() {
                await step(Drop(tip: drop.tip, depth: depth * 0.7, spread: 50), 40)
                await step(Drop(tip: drop.tip, depth: depth * 0.9, spread: 58), 40)
            }
            await step(nil, 240)
            if !Task.isCancelled { await announce() }
            swallowed = []
        }
    }

    /// Waits, open, for what macOS flies in from where it was released.
    private func swallowFromAfar() {
        guard !reduceMotion else { return arrivals += 1 }
        let drop = dormant.pulled(toward: cursor ?? mouse(), in: .openWide)
        play {
            await step(Drop(tip: drop.tip, depth: drop.depth, spread: drop.spread), 200)
            await step(Drop(tip: drop.tip, depth: drop.depth + 20, spread: 66), 130)
            await step(nil, 240)
            if !Task.isCancelled { await announce() }
        }
    }

    /// What fell in the hole by the cursor comes out in the notch, slides to the counter and only then counts.
    private func comeOut(after count: Int) {
        guard !reduceMotion else { return arrivals += 1 }
        play {
            await aim(at: 0)
            await step(nil, HoleMotion.swallows ? 700 : 150)
            await step(Drop(tip: 0, depth: 20, spread: 38, isSlow: true), 380)
            if showsCounter { await step(Drop(tip: notch.width / 2 - 12, depth: 13, spread: 28, isSlow: true), 300) }
            guard !Task.isCancelled else { return }
            heldCount = nil
            arrivals += 1
        }
        heldCount = count
    }

    /// Opens wide and lets go: macOS flies the rejected content back.
    private func spit() {
        shakes += 1
        guard !reduceMotion else { return }
        let drop = dormant.pulled(toward: cursor ?? mouse(), in: .openDrop)
        play { await step(Drop(tip: drop.tip, depth: drop.depth + 8, spread: 70), 110) }
    }

    /// The edge clings to the tile that leaves, thins into a neck and springs back.
    private func letGo(of tile: CGPoint) {
        let tip = capsule.bulging(toward: tile, depth: 62, spread: 56).tip
        play {
            await step(Drop(tip: tip, depth: 62, spread: 56), 110)
            await step(Drop(tip: tip, depth: 80, spread: 38), 90)
        }
        cursor = nil
    }

    /// Something reached the pile: a small bulge under the counter, which pulses.
    private func announce() async {
        arrivals += 1
        guard isPhysical, !reduceMotion else { return }
        let tip = notch.width / 2
        await aim(at: tip)
        await step(Drop(tip: tip, depth: 9, spread: 24), 110)
    }

    // MARK: Content

    @ViewBuilder private func content(_ state: GlupState) -> some View {
        switch state {
        case .openPick, .draggingOut:
            if isSpread {
                ZStack { tiles }
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.6, anchor: .top).combined(with: .opacity))
            }
        case .openDrop, .openWide:
            if reduceMotion { hint.transition(.opacity) }
        case .dormant, .attentive, .overHole:
            EmptyView()
        }
    }

    private var hint: some View {
        Text("Drop here").font(.caption).foregroundStyle(.white.opacity(0.4))
    }

    @ViewBuilder private var tiles: some View {
        if controller.pile.items.isEmpty { hint }
        if controller.row.openGroup == nil {
            Group {
                if NotchGeometry.fits(controller.tiles.count, info) {
                    HStack(alignment: .top, spacing: 8 * scale) { tileRow }
                } else {
                    scrollingTiles(leading: 16 * scale)
                }
            }
            .transition(levelTransition)
        } else {
            openGroup.transition(levelTransition)
        }
    }

    /// Between the pile and an open group: its files spread from the group's tile and gather back into it.
    private var levelTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        let items = controller.pile.items
        let index = items.firstIndex { $0.id == controller.row.openGroup } ?? controller.selection
        let x = 0.5 + (Double(index) - Double(items.count - 1) / 2) * (ItemTile.side + 16) * scale / openSize.width
        return .scale(scale: 0.4, anchor: UnitPoint(x: x, y: 0.5)).combined(with: .opacity)
    }

    private var tileRow: some View {
        let selected = controller.selectedTiles
        return ForEach(controller.tiles) { item in
            let isSelected = selected.contains { $0.id == item.id }
            ItemTile(controller: controller, item: item, scale: scale, files: found(item).files,
                     missing: item.files.count { resolutions[$0.id] == .missing },
                     isSelected: isSelected, dragged: isSelected ? selected.map(found) : [found(item)])
                .transition(reduceMotion ? .opacity : .scale(scale: 0.4).combined(with: .opacity))
        }
    }

    private func found(_ item: PileItem) -> FoundTile {
        FoundTile(item: item, files: item.files.compactMap { file in
            resolutions[file.id]?.url.map { ResolvedFile(id: file.id, url: $0) }
        })
    }

    /// Back button and the group's files, scrolling sideways when they do not fit.
    private var openGroup: some View {
        HStack(spacing: 0) {
            Button { controller.closeGroup() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Self.foreground)
                    .frame(width: 32)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back to the pile")
            scrollingTiles(leading: 0)
        }
    }

    private func scrollingTiles(leading: CGFloat) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 8 * scale) { tileRow }  // fills the height: centered, like the pile
                    .padding(.leading, leading)
                    .padding(.trailing, 12 * scale)
            }
            .scrollIndicators(.never)
            .onChange(of: controller.selection) { _, selection in
                let tiles = controller.tiles
                guard tiles.indices.contains(selection) else { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { proxy.scrollTo(tiles[selection].id) }
            }
        }
    }

    /// Dot and count right of the notch: on the black wing, or on a pill of its own where there is no notch.
    private func badge(count: Int, isShown: Bool) -> some View {
        HStack(spacing: 3) {
            Circle().frame(width: 6, height: 6)
            Text("\(count)").font(.caption2).monospacedDigit().contentTransition(.numericText())
        }
        .foregroundStyle(Self.foreground)
        .keyframeAnimator(initialValue: 1.0, trigger: arrivals) { [reduceMotion] content, scale in
            content.scaleEffect(reduceMotion ? 1 : scale)
        } keyframes: { _ in
            CubicKeyframe(1.35, duration: 0.12)
            SpringKeyframe(1.0, duration: 0.3, spring: .init(duration: 0.3, bounce: 0.3))
        }
        .frame(width: Self.wingWidth, height: notch.height - islandTop)
        .background {
            if !isPhysical {
                UnevenRoundedRectangle(bottomLeadingRadius: Self.wingWidth / 2, bottomTrailingRadius: Self.wingWidth / 2)
                    .fill(.black)
            }
        }
        // ponytail: macOS grows its island over the counter while it shows something; past ~70 pt from the center it would
        // clear it, but float apart from the island the rest of the time.
        .offset(x: (notch.width + Self.wingWidth) / 2, y: islandTop)
        .opacity(isShown ? 1 : 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(count == 1 ? String(localized: "1 item in Glup") : String(localized: "\(count) items in Glup"))
        .accessibilityHidden(!isShown)
    }

    /// Away from the main thread: a slow disk would freeze the opening.
    private func resolveFiles() async {
        let files = controller.pile.items.flatMap(\.files)
        guard !files.isEmpty else { return }
        let result = await Task.detached(priority: .userInitiated) {
            Dictionary(files.map { ($0.id, FileReference.resolve($0.bookmark)) }) { first, _ in first }
        }.value
        guard !Task.isCancelled else { return }
        controller.pile.updateBookmarks(result.compactMapValues {
            if case .refreshed(_, let bookmark) = $0 { bookmark } else { nil }
        })
        resolutions = result
    }
}
