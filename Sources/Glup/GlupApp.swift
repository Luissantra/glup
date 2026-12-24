import AppKit
import KeyboardShortcuts
import SwiftUI

@main
struct GlupApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    @AppStorage(.showMenuBarIcon) private var showMenuBarIcon

    var body: some Scene {
        MenuBarExtra(isInserted: $showMenuBarIcon) {
            SettingsLink { Text("Settings…") }  // SettingsView activates the app so the window comes to front
            Button("Check for Updates…", action: Self.openReleases)
            Button("Quit") { NSApp.terminate(nil) }
        } label: {
            Image(nsImage: MenuBarIcon.image())
        }
        Settings { SettingsView(appDelegate: appDelegate) }
    }

    /// In the browser: the app has no network access.
    static func openReleases() {
        NSWorkspace.shared.open(URL(string: "https://github.com/Luissantra/glup/releases/latest")!)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) var controller: AppController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let controller = AppController()
        HotKey.register(controller)
        self.controller = controller
        NSApp.servicesProvider = self
    }

    /// "Send to Glup" in the Services menu, declared in Info.plist.
    @MainActor @objc func sendToGlup(_ pasteboard: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        controller?.acceptService(pasteboard)
    }

    /// Opening the app again is the way back to Settings when the icon is hidden and nothing opens the notch.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        controller?.openSettings()
        return false
    }
}
