import AppKit
import SwiftUI
import WormholeCore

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
        let hosting = NSHostingView(rootView: WormholeView(controller: controller, screenIndex: screenIndex, screen: info))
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
        if controller?.state == .openPick { controller?.send(.close) }
    }

    /// ⌘V while the pick row is open pastes the clipboard into the pile. Handled as a key equivalent so the app's
    /// Edit menu cannot take it first. ⌘Q ⌘W ⌘, are swallowed: the user meant the app they were in, not Wormhole.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard let controller, controller.state == .openPick, isKeyWindow,
              event.modifierFlags.intersection([.command, .shift, .option, .control]) == .command
        else { return super.performKeyEquivalent(with: event) }
        switch event.charactersIgnoringModifiers {
        case "v": _ = controller.accept(.general)
        case "q", "w", ",": break
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }

    /// ← → Return ⌫ Esc while the pick row is open; anything else follows the normal path.
    override func keyDown(with event: NSEvent) {
        if controller?.handlePickKey(event.keyCode) != true { super.keyDown(with: event) }
    }

    func layout(for state: WormholeState, info: ScreenInfo) {
        setFrame(state == .openWide ? NotchGeometry.wideRect(info) : NotchGeometry.panelRect(info), display: false)
        ignoresMouseEvents = state == .dormant
    }
}
