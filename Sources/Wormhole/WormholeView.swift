import AppKit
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

    var body: some View {
        // Only the active screen opens; the others keep their dormant look.
        let state = controller.activeScreen == screenIndex ? controller.state : .dormant
        let items = controller.pile.items
        let showsTiles = state == .openPick || state == .draggingOut
        ZStack(alignment: .top) {
            capsule(state, items: items)
            if state == .dormant && !items.isEmpty { contentBadge(count: items.count) }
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
        return UnevenRoundedRectangle(bottomLeadingRadius: 20, bottomTrailingRadius: 20)
            .fill(.black)
            .frame(width: size.width, height: size.height)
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

    private func tiles(_ items: [PileItem]) -> some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(items) { item in
                let resolution = resolutions[item.id]
                ItemTile(item: item, url: url(of: item, resolution), isSelected: false,  // selection: Task 11
                         isMissing: resolution == .missing,
                         onDiscard: { controller.pile.remove(id: item.id) })
            }
        }
    }

    /// Dot and count in the right wing, outside the notch, vertically centered in the menu bar.
    private func contentBadge(count: Int) -> some View {
        let barHeight = NotchGeometry.hasPhysicalNotch(info) ? notch.height : NSStatusBar.system.thickness
        return HStack(spacing: 4) {
            Circle().frame(width: 6, height: 6)
            Text("\(count)").font(.caption2).monospacedDigit()
        }
        .foregroundStyle(Self.foreground)
        .frame(height: barHeight)
        .padding(.leading, (NotchGeometry.openSize.width + notch.width) / 2 + 6)
        .frame(maxWidth: .infinity, alignment: .leading)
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
