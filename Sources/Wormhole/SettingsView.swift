import KeyboardShortcuts
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @AppStorage("showMenuBarIcon") private var showMenuBarIcon = true
    @State private var launchAtLogin = false
    @State private var launchError: String?

    var body: some View {
        Form {
            KeyboardShortcuts.Recorder("Atajo", name: .toggleWormhole)
            Toggle("Mostrar en la barra de menús", isOn: $showMenuBarIcon)
            VStack(alignment: .leading, spacing: 2) {
                Toggle("Abrir al iniciar sesión", isOn: $launchAtLogin)
                if let launchError {
                    Text(launchError).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { launchAtLogin = SMAppService.mainApp.status == .enabled }
        .onChange(of: launchAtLogin) { _, enabled in
            guard enabled != (SMAppService.mainApp.status == .enabled) else { return }
            do {
                if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                launchError = nil
            } catch {
                launchError = error.localizedDescription
                launchAtLogin = !enabled
            }
        }
    }
}
