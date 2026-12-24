import KeyboardShortcuts
import ServiceManagement
import SwiftUI
import GlupCore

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
            Tab("Opening", systemImage: "cursorarrow.rays") { OpeningSettings().settingsPage() }
            Tab("Pile", systemImage: "square.stack") { PileSettings(controller: appDelegate.controller).settingsPage() }
            Tab("Appearance", systemImage: "paintpalette") { LookSettings().settingsPage() }
            Tab("Size and distances", systemImage: "ruler") { MetricsSettings(controller: appDelegate.controller).settingsPage(height: 612) }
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
    private static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"

    var body: some View {
        Form {
            VStack(alignment: .leading, spacing: 2) {
                Toggle("Open at login", isOn: $launchAtLogin)
                if let note = launchError ?? (needsApproval ? String(localized: "Needs approval in System Settings") : nil) {
                    Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Section {
                Toggle("Show in menu bar", isOn: $showMenuBarIcon)
                Picker("Show on", selection: $notchScreenOnly) {
                    Text("All displays").tag(false)
                    Text("Only the one with the notch").tag(true)
                }
            } footer: {
                SettingsNote("To get back to Settings without the icon, open Glup again from Applications.")
            }
            LabeledContent("Version \(Self.version)") {
                Button("Check for Updates…", action: GlupApp.openReleases)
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
            KeyboardShortcuts.Recorder("Shortcut", name: .toggleGlup)
            Section {
                Toggle("Open on hover", isOn: $hoverOpens)
                SliderRow(title: String(localized: "Delay"), value: $hoverDelay, range: 0...1, step: 0.05) {
                    $0.formatted(.number.precision(.fractionLength(2))) + " s"
                }
                .disabled(!hoverOpens)
            }
            Toggle("Lean toward the pointer", isOn: $leansTowardCursor)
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
    @State private var folderFailed = false

    private var count: Int { controller?.pile.items.count ?? 0 }
    private static let lossNote = String(localized: "Files on your Mac are left alone, but text, images and attachments that only exist in Glup are lost.")

    var body: some View {
        Form {
            Section {
                Picker("Limit", selection: Binding { capacity } set: { new in
                    if new < count { lowerCapacity = new } else { controller?.setCapacity(new) }
                }) {
                    ForEach(Pref.capacities, id: \.self) { Text("\($0) items").tag($0) }
                }
                .alert("Lower the limit to \(lowerCapacity ?? capacity) items?",
                       isPresented: Binding { lowerCapacity != nil } set: { if !$0 { lowerCapacity = nil } },
                       presenting: lowerCapacity) { new in
                    Button("Lower Limit", role: .destructive) { controller?.setCapacity(new) }
                    Button("Cancel", role: .cancel) {}
                } message: { new in
                    Text((count - new == 1 ? String(localized: "The oldest item will be removed.") : String(localized: "The \(count - new) oldest items will be removed.")) + " " + Self.lossNote)
                }
                Picker("When you take something out", selection: $keepsTaken) {
                    Text("Remove it from the pile").tag(false)
                    Text("Keep it").tag(true)
                }
                LabeledContent(count == 1 ? String(localized: "1 item saved") : String(localized: "\(count) items saved")) {
                    Button("Empty Pile…", role: .destructive) { isEmptying = true }
                        .disabled(count == 0)
                        .alert("Empty the pile?", isPresented: $isEmptying) {
                            Button("Empty", role: .destructive) { controller?.empty() }
                            Button("Cancel", role: .cancel) {}
                        } message: {
                            Text("You can undo it with ⌘Z until you quit Glup.")
                        }
                }
            }
            Section {
                Toggle("Add new screenshots automatically", isOn: Binding { controller?.screenshotFolder != nil } set: {
                    if $0 { chooseScreenshotFolder() } else { controller?.watchScreenshots(in: nil) }
                })
                if let folder = controller?.screenshotFolder {
                    LabeledContent("Screenshots folder") {
                        Text(folder.lastPathComponent).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        Button("Change…", action: chooseScreenshotFolder)
                    }
                }
            } footer: {
                SettingsNote("They share one slot: those taken in a row are grouped, and a later one takes their place. They come in once the floating thumbnail of macOS goes away.")
            }
            .alert("Glup cannot watch that folder", isPresented: $folderFailed) {}
            Section {
                Toggle("Shake while dragging to save", isOn: $shakeToDrop)
                if shakeToDrop {
                    Picker("Sensitivity", selection: $shakeSensitivity) {
                        Text("Low").tag(ShakeDetector.Sensitivity.low.rawValue)
                        Text("Normal").tag(ShakeDetector.Sensitivity.normal.rawValue)
                        Text("High").tag(ShakeDetector.Sensitivity.high.rawValue)
                    }
                    Picker("Hole on shake", selection: $holeMotion) {
                        Text("Full").tag(HoleMotion.full)
                        Text("Subtle").tag(HoleMotion.subtle)
                        Text("No hole").tag(HoleMotion.none)
                    }
                    if holeMotion != .none {
                        Picker("Hole look", selection: $holeLook) {
                            Text("Drop").tag(HoleLook.drop)
                            Text("Mesh").tag(HoleLook.mesh)
                            Text("Black hole").tag(HoleLook.blackHole)
                        }
                        if holeLook == .drop {
                            Picker("Drop color", selection: $blackDrop) {
                                Text("White").tag(false)
                                Text("Black").tag(true)
                            }
                        }
                    }
                    if holeMotion == .full { Toggle("Animate swallowing what you drop", isOn: $holeSwallows) }
                }
            }
        }
    }
}

private extension PileSettings {
    /// The sandbox only lets the app see folders the user picks. Starts at the desktop, where macOS saves them by default.
    func chooseScreenshotFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.message = String(localized: "Choose the folder where macOS saves your screenshots. Unless you changed it, it is the Desktop.")
        panel.prompt = String(localized: "Choose")
        // Not `homeDirectoryForCurrentUser`, which in the sandbox is the app's container.
        if let home = getpwuid(getuid())?.pointee.pw_dir {
            panel.directoryURL = URL(fileURLWithPath: String(cString: home)).appendingPathComponent("Desktop")
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        folderFailed = controller?.watchScreenshots(in: url) == false
    }
}

private struct LookSettings: View {
    @AppStorage(GlowColor.key) private var glowColor = GlowColor.violet
    @AppStorage(.glowIntensity) private var glowIntensity
    @AppStorage(.showsCounter) private var showsCounter

    var body: some View {
        Form {
            Section {
                LabeledContent("Glow color") {
                    if glowColor != .violet { Button("Reset") { glowColor = .violet } }
                    ColorPicker("Glow color", selection: $glowColor.color, supportsOpacity: false).labelsHidden()
                }
                SliderRow(title: String(localized: "Glow intensity"), value: $glowIntensity, range: 0...1, step: 0.05) {
                    $0.formatted(.percent.precision(.fractionLength(0)))
                }
            }
            Toggle("Show the counter next to the notch", isOn: $showsCounter)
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
                Text("Notch at rest")
            } footer: {
                SettingsNote("The notch can grow, but not shrink. Not applied with Dynamic Island, and without a notch it only widens the area that reacts to the pointer.")
            }
            Section("Open notch") {
                ForEach(Metrics.open) { MetricRow(field: $0) { controller?.previewOpen() } }
            }
            Section("Distances") {
                ForEach(Metrics.distances) { field in
                    MetricRow(field: field)
                        .disabled(field.path == \.hoverMargin && !hoverOpens || field.path == \.leanReach && !leansTowardCursor)
                }
            }
            LabeledContent("Default size and distances") {
                Button("Reset") {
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
    let text: LocalizedStringKey
    init(_ text: LocalizedStringKey) { self.text = text }

    var body: some View {
        Text(text).font(.caption).foregroundStyle(.secondary)
            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
    }
}
