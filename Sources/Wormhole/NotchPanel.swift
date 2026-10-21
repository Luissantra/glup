import AppKit
import SwiftUI
import WormholeCore

/// Transparent panel covering `openRect` of one screen; the SwiftUI view draws the capsule inside, anchored to the notch.
final class NotchPanel: NSPanel {
    init(screenIndex: Int, controller: AppController) {
        let info = controller.screenInfos()[screenIndex]
        super.init(contentRect: NotchGeometry.openRect(info), styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isReleasedWhenClosed = false
        let hosting = NSHostingView(rootView: WormholeView(controller: controller, screenIndex: screenIndex, info: info))
        hosting.sizingOptions = []  // the panel keeps openRect; the view never resizes the window
        contentView = hosting
        layout(for: .dormant, info: info)
    }

    override var canBecomeKey: Bool { true }

    func layout(for state: WormholeState, info: ScreenInfo) {
        setFrame(NotchGeometry.openRect(info), display: false)
        ignoresMouseEvents = state == .dormant
    }
}
