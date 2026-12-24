import AppKit
import KeyboardShortcuts
import GlupCore

extension KeyboardShortcuts.Name {
    static let toggleGlup = Self("toggleGlup", default: .init(.space, modifiers: [.option]))
}

@MainActor enum HotKey {
    /// Call once at launch: the shortcut opens (or closes) the hole on the screen under the cursor.
    static func register(_ controller: AppController) {
        KeyboardShortcuts.onKeyUp(for: .toggleGlup) { [weak controller] in
            // Carbon hotkey handlers run on the main thread.
            MainActor.assumeIsolated {
                guard let controller else { return }
                let screen = NotchGeometry.screenIndex(containing: NSEvent.mouseLocation, in: controller.screenInfos())
                controller.send(.hotKey, screen: screen ?? 0)
            }
        }
    }
}
