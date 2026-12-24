import KeyboardShortcuts
import ServiceManagement
import SwiftUI
import WormholeCore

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
    let appDelegate: AppDelegate

    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") { GeneralSettings().settingsPage() }
            Tab("Abrir", systemImage: "cursorarrow.rays") { OpeningSettings().settingsPage() }
            Tab("Pila", systemImage: "square.stack") { PileSettings(controller: appDelegate.controller).settingsPage() }
            Tab("Aspecto", systemImage: "paintpalette") { LookSettings().settingsPage() }
            Tab("Tamaño y distancias", systemImage: "ruler") { MetricsSettings(controller: appDelegate.controller).settingsPage(height: 612) }
        }
        .frame(width: 520)
        .onAppear { NSApp.activate() }  // an agent app's window opens behind the front app otherwise
        // Each tab resizes the window downwards, which can take the end of the tallest one off the screen.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResizeNotification)) { note in
            guard let window = note.object as? NSWindow, window.styleMask.contains(.titled),
                  let visible = window.screen?.visibleFrame, window.frame.minY < visible.minY else { return }
            window.setFrameOrigin(CGPoint(x: window.frame.minX, y: visible.minY))
        }
    }
}

private extension View {
    func settingsPage() -> some View {
        formStyle(.grouped).scrollDisabled(true).fixedSize(horizontal: false, vertical: true)
    }

    /// For a page that may not fit whole on a small screen, where it scrolls. The title and the tabs take the other 90 pt.
    func settingsPage(height: CGFloat) -> some View {
        formStyle(.grouped).scrollBounceBehavior(.basedOnSize)
            .frame(height: min(height, (NSScreen.main?.visibleFrame.height ?? .infinity) - 90))
    }
}

private struct GeneralSettings: View {
    @AppStorage(.showMenuBarIcon) private var showMenuBarIcon
    @AppStorage(.notchScreenOnly) private var notchScreenOnly
    @State private var launchAtLogin = false
    @State private var launchError: String?
    @State private var launchStatus: SMAppService.Status = .notRegistered

    var body: some View {
        Form {
            VStack(alignment: .leading, spacing: 2) {
                Toggle("Abrir al iniciar sesión", isOn: $launchAtLogin)
                if let note = launchError ?? (needsApproval ? "Requiere aprobación en Ajustes del Sistema" : nil) {
                    Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Section {
                Toggle("Mostrar en la barra de menús", isOn: $showMenuBarIcon)
                Picker("Mostrar en", selection: $notchScreenOnly) {
                    Text("Todas las pantallas").tag(false)
                    Text("Solo la del notch").tag(true)
                }
            } footer: {
                SettingsNote("Para volver a Ajustes sin el icono, abre Wormhole otra vez desde Aplicaciones.")
            }
        }
        .onAppear {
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

private struct OpeningSettings: View {
    @AppStorage(.hoverOpens) private var hoverOpens
    @AppStorage(.hoverDelay) private var hoverDelay
    @AppStorage(.leansTowardCursor) private var leansTowardCursor

    var body: some View {
        Form {
            KeyboardShortcuts.Recorder("Atajo", name: .toggleWormhole)
            Section {
                Toggle("Abrir al pasar el ratón", isOn: $hoverOpens)
                SliderRow(title: "Espera", value: $hoverDelay, range: 0...1, step: 0.05) {
                    $0.formatted(.number.precision(.fractionLength(2))) + " s"
                }
                .disabled(!hoverOpens)
            }
            Toggle("Acercarse al ratón", isOn: $leansTowardCursor)
        }
    }
}

private struct PileSettings: View {
    let controller: AppController?
    @AppStorage(.shakeToDrop) private var shakeToDrop
    @AppStorage(.shakeSensitivity) private var shakeSensitivity
    @AppStorage(HoleMotion.key) private var holeMotion = HoleMotion.full
    @AppStorage(HoleLook.key) private var holeLook = HoleLook.drop
    @AppStorage(.blackDrop) private var blackDrop
    @AppStorage(.holeSwallows) private var holeSwallows
    @AppStorage(.capacity) private var capacity
    @AppStorage(.keepsTaken) private var keepsTaken
    /// The limit to confirm, as it evicts items.
    @State private var lowerCapacity: Int?
    @State private var isEmptying = false

    private var count: Int { controller?.pile.items.count ?? 0 }
    private static let lossNote = "Los archivos de tu Mac no se tocan, pero los textos, las imágenes y los adjuntos que solo están en Wormhole se pierden."

    var body: some View {
        Form {
            Section {
                Picker("Límite", selection: Binding { capacity } set: { new in
                    if new < count { lowerCapacity = new } else { controller?.setCapacity(new) }
                }) {
                    ForEach(Pref.capacities, id: \.self) { Text("\($0) elementos").tag($0) }
                }
                .alert("¿Bajar el límite a \(lowerCapacity ?? capacity) elementos?",
                       isPresented: Binding { lowerCapacity != nil } set: { if !$0 { lowerCapacity = nil } },
                       presenting: lowerCapacity) { new in
                    Button("Bajar el límite", role: .destructive) { controller?.setCapacity(new) }
                    Button("Cancelar", role: .cancel) {}
                } message: { new in
                    Text((count - new == 1 ? "Se quitará el elemento más antiguo. " : "Se quitarán los \(count - new) elementos más antiguos. ") + Self.lossNote)
                }
                Picker("Al sacar algo", selection: $keepsTaken) {
                    Text("Quitarlo de la pila").tag(false)
                    Text("Conservarlo").tag(true)
                }
                LabeledContent(count == 1 ? "1 elemento guardado" : "\(count) elementos guardados") {
                    Button("Vaciar la pila…", role: .destructive) { isEmptying = true }
                        .disabled(count == 0)
                        .alert("¿Vaciar la pila?", isPresented: $isEmptying) {
                            Button("Vaciar", role: .destructive) { controller?.empty() }
                            Button("Cancelar", role: .cancel) {}
                        } message: {
                            Text(Self.lossNote)
                        }
                }
            }
            Section {
                Toggle("Agitar al arrastrar para guardar", isOn: $shakeToDrop)
                if shakeToDrop {
                    Picker("Sensibilidad", selection: $shakeSensitivity) {
                        Text("Baja").tag(ShakeDetector.Sensitivity.low.rawValue)
                        Text("Normal").tag(ShakeDetector.Sensitivity.normal.rawValue)
                        Text("Alta").tag(ShakeDetector.Sensitivity.high.rawValue)
                    }
                    Picker("Agujero al agitar", selection: $holeMotion) {
                        Text("Completo").tag(HoleMotion.full)
                        Text("Discreto").tag(HoleMotion.subtle)
                        Text("Sin agujero").tag(HoleMotion.none)
                    }
                    if holeMotion != .none {
                        Picker("Aspecto del agujero", selection: $holeLook) {
                            Text("Gota").tag(HoleLook.drop)
                            Text("Malla").tag(HoleLook.mesh)
                            Text("Agujero negro").tag(HoleLook.blackHole)
                        }
                        if holeLook == .drop {
                            Picker("Color de la gota", selection: $blackDrop) {
                                Text("Blanco").tag(false)
                                Text("Negro").tag(true)
                            }
                        }
                    }
                    if holeMotion == .full { Toggle("Animar cómo se traga lo que sueltas", isOn: $holeSwallows) }
                }
            }
        }
    }
}

private struct LookSettings: View {
    @AppStorage(GlowColor.key) private var glowColor = GlowColor.violet
    @AppStorage(.glowIntensity) private var glowIntensity
    @AppStorage(.showsCounter) private var showsCounter

    var body: some View {
        Form {
            Section {
                LabeledContent("Color del halo") {
                    if glowColor != .violet { Button("Restablecer") { glowColor = .violet } }
                    ColorPicker("Color del halo", selection: $glowColor.color, supportsOpacity: false).labelsHidden()
                }
                SliderRow(title: "Intensidad del halo", value: $glowIntensity, range: 0...1, step: 0.05) {
                    $0.formatted(.percent.precision(.fractionLength(0)))
                }
            }
            Toggle("Mostrar el contador junto al notch", isOn: $showsCounter)
        }
    }
}

private struct MetricsSettings: View {
    let controller: AppController?
    @AppStorage(.hoverOpens) private var hoverOpens
    @AppStorage(.leansTowardCursor) private var leansTowardCursor

    var body: some View {
        Form {
            Section {
                ForEach(Metrics.rest) { MetricRow(field: $0) }
            } header: {
                Text("Notch en reposo")
            } footer: {
                SettingsNote("El notch puede crecer, pero no encoger. No se aplica con Dynamic Island, y sin notch solo agranda la zona que reacciona al ratón.")
            }
            Section("Notch abierto") {
                ForEach(Metrics.open) { MetricRow(field: $0) { controller?.previewOpen() } }
            }
            Section("Distancias") {
                ForEach(Metrics.distances) { field in
                    MetricRow(field: field)
                        .disabled(field.path == \.hoverMargin && !hoverOpens || field.path == \.leanReach && !leansTowardCursor)
                }
            }
            LabeledContent("Tamaño y distancias de fábrica") {
                Button("Restablecer") {
                    Metrics.fields.forEach { UserDefaults.standard.removeObject(forKey: $0.key) }
                }
                .disabled(controller?.metrics == Metrics())
            }
        }
    }
}

private struct MetricRow: View {
    let field: Metrics.Field
    var onChange: () -> Void = {}
    @AppStorage private var value: Double

    init(field: Metrics.Field, onChange: @escaping () -> Void = {}) {
        self.field = field
        self.onChange = onChange
        _value = AppStorage(wrappedValue: field.initial, field.key)
    }

    var body: some View {
        SliderRow(title: field.title, value: $value, range: field.range, step: field.step) {
            field.path == \.scale ? $0.formatted(.percent.precision(.fractionLength(0)))
                : field.path == \.visibleTiles ? $0.formatted() : $0.formatted() + " pt"
        }
        .onChange(of: value) { onChange() }
    }
}

private struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let format: (Double) -> String

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 8) {
                Group {
                    if (range.upperBound - range.lowerBound) / step <= 10 {
                        Slider(value: $value, in: range, step: step) { Text(title) }
                    } else {
                        // Rounded here: a slider with a step draws a tick for each one.
                        Slider(value: Binding { value } set: { value = (($0 / step).rounded() * step * 100).rounded() / 100 }, in: range) { Text(title) }
                    }
                }
                .labelsHidden()
                .accessibilityValue(format(value))
                .frame(width: 180)
                Text(format(value)).monospacedDigit().foregroundStyle(.secondary).frame(width: 60, alignment: .trailing)
                    .accessibilityHidden(true)
            }
        }
    }
}

private struct SettingsNote: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.caption).foregroundStyle(.secondary)
            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
    }
}
