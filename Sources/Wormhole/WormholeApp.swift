import AppKit
import KeyboardShortcuts
import SwiftUI

@main
struct WormholeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    @AppStorage("showMenuBarIcon") private var showMenuBarIcon = true

    var body: some Scene {
        MenuBarExtra(isInserted: $showMenuBarIcon) {
            SettingsLink { Text("Ajustes…") }  // SettingsView activates the app so the window comes to front
            Button("Salir") { NSApp.terminate(nil) }
        } label: {
            Image(nsImage: MenuBarIcon.image())
        }
        Settings { SettingsView() }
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
