import SwiftUI
import WormholeCore

/// The capsule for one screen: a black shape grown from the notch, anchored to the top center of the panel.
struct WormholeView: View {
    let controller: AppController
    let screenIndex: Int
    let info: ScreenInfo

    /// File bookmarks resolved when the pick row opens, not per frame.
    @State private var resolutions: [UUID: FileResolution] = [:]

    private static let foreground = Color.white.opacity(0.85)
    /// Width of the black wing (or pill, on virtual screens) holding the content dot and count.
    static let wingWidth: CGFloat = 28

    var body: some View {
        // Only the active screen opens; the others keep their dormant look.
        let state = controller.activeScreen == screenIndex ? controller.state : .dormant
        let items = controller.pile.items
        let showsTiles = state == .openPick || state == .draggingOut
        ZStack(alignment: .top) {
            capsule(state, items: items)
            if state == .dormant && !items.isEmpty && !NotchGeometry.hasPhysicalNotch(info) {
                // Virtual screens: only a small pill right of the virtual notch position.
                contentBadge(count: items.count)
                    .background(.black, in: UnevenRoundedRectangle(bottomLeadingRadius: Self.wingWidth / 2,
                                                                   bottomTrailingRadius: Self.wingWidth / 2))
                    .offset(x: (notch.width + Self.wingWidth) / 2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: showsTiles ? items.map(\.id) : [], initial: true) { _, ids in
            if ids.isEmpty { resolutions = [:] } else { resolveFiles() }
        }
    }

    private var notch: CGSize { NotchGeometry.notchRect(info).size }

    private func capsule(_ state: WormholeState, items: [PileItem]) -> some View {
        let size = switch state {
        case .dormant: notch
        case .attentive: CGSize(width: notch.width + 8, height: notch.height + 4)
        case .openDrop, .openPick, .draggingOut: NotchGeometry.openSize
        }
        // Physical notch with content: the black shape grows a wing to the right holding dot and count.
        let wing = state == .dormant && !items.isEmpty && NotchGeometry.hasPhysicalNotch(info) ? Self.wingWidth : 0
        return UnevenRoundedRectangle(bottomLeadingRadius: 20, bottomTrailingRadius: 20)
            .fill(.black)
            .frame(width: size.width + wing, height: size.height)
            .background {
                if state == .attentive || state == .openDrop { DropTarget(controller: controller) }
            }
            .overlay(alignment: .trailing) {
                if wing > 0 { contentBadge(count: items.count) }
            }
            .offset(x: wing / 2)
            .overlay {
                Group {
                    switch state {
                    case .openDrop:
                        Circle().stroke(.white.opacity(0.3), lineWidth: 1).frame(width: 44, height: 44)
                    case .openPick, .draggingOut:
                        tiles(items)
                    case .dormant, .attentive:
                        EmptyView()
                    }
                }
                // Content sits below the notch, where the screen has pixels.
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, notch.height)
            }
            // Dormant shows nothing: over a physical notch black is invisible; the virtual notch stays hidden.
            .opacity(state == .dormant && !NotchGeometry.hasPhysicalNotch(info) ? 0 : 1)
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
            Text("\(count)").font(.caption2).monospacedDigit()
        }
        .foregroundStyle(Self.foreground)
        .frame(width: Self.wingWidth, height: notch.height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(count) elementos en Wormhole")
    }

    private func url(of item: PileItem, _ resolution: FileResolution?) -> URL? {
        switch (item.kind, resolution) {
        case (.file, .ok(let url)?), (.file, .refreshed(let url, _)?): url
        case (.image(let name), _):
            controller.store.imagesDirectory.appendingPathComponent((name as NSString).lastPathComponent)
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
