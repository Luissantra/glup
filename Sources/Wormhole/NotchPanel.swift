import AppKit
import SwiftUI
import WormholeCore

/// Transparent panel covering `openRect` of one screen; the SwiftUI view draws the capsule inside, anchored to the notch.
final class NotchPanel: NSPanel {
    private weak var controller: AppController?

    init(screenIndex: Int, controller: AppController) {
        let info = controller.screenInfos()[screenIndex]
        super.init(contentRect: NotchGeometry.openRect(info), styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        self.controller = controller
        level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        acceptsMouseMovedEvents = true  // lets HoverWatcher's local monitor see the cursor over the open capsule
        isReleasedWhenClosed = false
        let hosting = NSHostingView(rootView: WormholeView(controller: controller, screenIndex: screenIndex, info: info))
        hosting.sizingOptions = []  // the panel keeps openRect; the view never resizes the window
        contentView = hosting
        layout(for: .dormant, info: info)
    }

    override var canBecomeKey: Bool { true }

    /// ⌘V while the pick row is open pastes the clipboard into the pile. Handled as a key equivalent so the app's
    /// Edit menu cannot take it first.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard let controller, controller.state == .openPick,
              event.modifierFlags.intersection([.command, .shift, .option, .control]) == .command,
              event.charactersIgnoringModifiers == "v" else { return super.performKeyEquivalent(with: event) }
        _ = controller.accept(.general)
        return true
    }

    /// ← → Return ⌫ Esc while the pick row is open; anything else follows the normal path.
    override func keyDown(with event: NSEvent) {
        if controller?.handlePickKey(event.keyCode) != true { super.keyDown(with: event) }
    }

    func layout(for state: WormholeState, info: ScreenInfo) {
        setFrame(NotchGeometry.openRect(info), display: false)
        ignoresMouseEvents = state == .dormant
    }
}
