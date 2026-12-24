import AppKit
import SwiftUI
import GlupCore

/// Transparent panel covering `panelRect` of one screen; the SwiftUI view draws the capsule inside, anchored to the notch.
final class NotchPanel: NSPanel {
    private weak var controller: AppController?

    init(screenIndex: Int, controller: AppController) {
        let info = controller.screenInfos()[screenIndex]
        super.init(contentRect: NotchGeometry.panelRect(info), styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        self.controller = controller
        level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        acceptsMouseMovedEvents = true  // lets HoverWatcher's local monitor see the cursor over the open capsule
        isReleasedWhenClosed = false
        let hosting = NSHostingView(rootView: GlupView(controller: controller, screenIndex: screenIndex, screen: info))
        hosting.sizingOptions = []  // the panel keeps panelRect; the view never resizes the window
        contentView = hosting
        layout(for: .dormant, info: info)
    }

    /// Only the open pick row takes the keyboard; otherwise app activation (e.g. at launch) would make a dormant
    /// panel key and swallow the user's typing.
    override var canBecomeKey: Bool { controller?.state == .openPick }

    /// Clicking elsewhere closes a pick row that holds the keyboard.
    override func resignKey() {
        super.resignKey()
        if controller?.state == .openPick, controller?.isHeld != true { controller?.send(.close) }
    }

    /// ⌘V, ⌘Z and the rest while the pick row is open. Handled as key equivalents so the app's Edit menu cannot take
    /// them first.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard let controller, controller.state == .openPick, isKeyWindow, modifiers.subtracting(.shift) == .command,
              let key = event.charactersIgnoringModifiers,
              controller.handlePickCommand(key, shift: modifiers.contains(.shift))
        else { return super.performKeyEquivalent(with: event) }
        return true
    }

    /// ← → Return ⌫ Esc while the pick row is open; anything else follows the normal path.
    override func keyDown(with event: NSEvent) {
        if controller?.handlePickKey(event.keyCode) != true { super.keyDown(with: event) }
    }

    func layout(for state: GlupState, info: ScreenInfo) {
        setFrame(state == .openWide ? NotchGeometry.wideRect(info) : NotchGeometry.panelRect(info), display: false)
        ignoresMouseEvents = state == .dormant
    }
}
