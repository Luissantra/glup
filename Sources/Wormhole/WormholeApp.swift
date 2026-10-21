import AppKit
import KeyboardShortcuts
import SwiftUI

@main
struct WormholeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings { Text("Wormhole") }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) var controller: AppController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let controller = AppController()
        HotKey.register(controller)
        self.controller = controller
    }
}
