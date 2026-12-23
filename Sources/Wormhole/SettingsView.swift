import KeyboardShortcuts
import ServiceManagement
import SwiftUI

/// Color of the drop's rim and halo, stored as 0xRRGGBB.
struct GlowColor: RawRepresentable, Equatable {
    static let key = "glowColor"
    /// The app icon's.
    static let violet = GlowColor(rawValue: 0x8C7AFF)

    var rawValue: Int

    var color: Color {
        get {
            let parts = [16, 8, 0].map { Double(rawValue >> $0 & 0xFF) / 255 }
            return Color(.sRGB, red: parts[0], green: parts[1], blue: parts[2])
        }
        set {
            let c = newValue.resolve(in: EnvironmentValues())
            // Wide-gamut colors fall outside 0...1.
            rawValue = [c.red, c.green, c.blue].reduce(0) { $0 << 8 | Int((min(max($1, 0), 1) * 255).rounded()) }
        }
    }
}

struct SettingsView: View {
    @AppStorage("showMenuBarIcon") private var showMenuBarIcon = true
    static let leansKey = "leansTowardCursor"
    static let shakeKey = "shakeToDrop"
    @AppStorage(shakeKey) private var shakeToDrop = true
    @AppStorage(leansKey) private var leansTowardCursor = true
    @AppStorage(GlowColor.key) private var glowColor = GlowColor.violet
    @State private var launchAtLogin = false
    @State private var launchError: String?
    @State private var launchStatus: SMAppService.Status = .notRegistered

    var body: some View {
        Form {
            KeyboardShortcuts.Recorder("Atajo", name: .toggleWormhole)
            Toggle("Mostrar en la barra de menús", isOn: $showMenuBarIcon)
            Toggle("Acercarse al ratón", isOn: $leansTowardCursor)
            Toggle("Agitar al arrastrar para guardar", isOn: $shakeToDrop)
            LabeledContent("Color del halo") {
                if glowColor != .violet { Button("Restablecer") { glowColor = .violet } }
                ColorPicker("Color del halo", selection: $glowColor.color, supportsOpacity: false).labelsHidden()
            }
            VStack(alignment: .leading, spacing: 2) {
                Toggle("Abrir al iniciar sesión", isOn: $launchAtLogin)
                if let note = launchError ?? (needsApproval ? "Requiere aprobación en Ajustes del Sistema" : nil) {
                    Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear {
            NSApp.activate()  // an agent app's window opens behind the front app otherwise
            launchError = nil
            refreshLaunchStatus()
        }
        .onChange(of: launchAtLogin) { _, enabled in
            let status = SMAppService.mainApp.status
            do {
                if enabled {
                    // Waiting for approval counts as on: the user already asked for it.
                    guard status != .enabled && status != .requiresApproval else { return }
                    try SMAppService.mainApp.register()
                } else {
                    guard status != .notRegistered else { return }
                    try SMAppService.mainApp.unregister()
                }
                launchError = nil
            } catch {
                launchError = error.localizedDescription
            }
            refreshLaunchStatus()
            if needsApproval { SMAppService.openSystemSettingsLoginItems() }
        }
    }

    private var needsApproval: Bool { launchStatus == .requiresApproval }

    private func refreshLaunchStatus() {
        launchStatus = SMAppService.mainApp.status
        launchAtLogin = launchStatus == .enabled || launchStatus == .requiresApproval
    }
}
