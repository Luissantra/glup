import AppKit
import KeyboardShortcuts
import WormholeCore

extension KeyboardShortcuts.Name {
    static let toggleWormhole = Self("toggleWormhole", default: .init(.space, modifiers: [.option]))
}

@MainActor enum HotKey {
    /// Call once at launch: the shortcut opens (or closes) the wormhole on the screen under the cursor.
    static func register(_ controller: AppController) {
        KeyboardShortcuts.onKeyUp(for: .toggleWormhole) { [weak controller] in
            // Carbon hotkey handlers run on the main thread.
            MainActor.assumeIsolated {
                guard let controller else { return }
                let screen = NotchGeometry.screenIndex(containing: NSEvent.mouseLocation, in: controller.screenInfos())
                controller.send(.hotKey, screen: screen ?? 0)
            }
        }
    }
}
