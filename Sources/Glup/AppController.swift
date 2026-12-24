import AppKit
import Carbon.HIToolbox
import Observation
import os
import GlupCore

/// `point` is measured from the center of the notch on the top edge, y downwards.
struct Approach: Equatable {
    var screen: Int
    var point: CGPoint
}

@MainActor @Observable final class AppController {
    let pile: Pile
    let store: PileStore
    private(set) var state: GlupState = .dormant
    /// Index in `screenInfos()` where the hole is open.
    private(set) var activeScreen: Int?
    /// Incremented on every rejected drop or paste; `GlupView` shakes on it.
    private(set) var rejectPulse = 0
    /// Incremented when what was dropped arrives later (promised files, large images): there is nothing to show yet.
    private(set) var promisedPulse = 0
    /// Incremented when a new item pushes the oldest out of the pile.
    private(set) var evictPulse = 0
    /// Screen of the last drop, where what arrives later is announced.
    private(set) var lastDropScreen: Int?
    /// The bare cursor close to a dormant notch, which leans toward it; nil when it is far or the option is off.
    var approach: Approach?
    /// Open group and selected tile; back to the pile and its first tile on every opening of the pick row.
    private(set) var row = PickRow()
    /// What the pick row shows: the pile, or the files of the open group as one item each.
    var tiles: [PileItem] { row.tiles(in: pile.items) }
    var selection: Int { row.selection(in: pile.items) }
    /// What the keyboard, a drag or the menu acts on.
    var selectedTiles: [PileItem] { row.selectedTiles(in: pile.items) }
    /// Folder watched for screenshots; nil when the option is off, or the folder is gone.
    private(set) var screenshotFolder: URL?

    /// Sizes and distances chosen in Settings.
    private(set) var metrics = AppController.storedMetrics()
    @ObservationIgnored private var notchScreenOnly = Pref.notchScreenOnly.value
    @ObservationIgnored private var settingsObserver: (any NSObjectProtocol)?
    /// Closes the pile that a change of size opened to show itself.
    @ObservationIgnored private var previewEnd: Task<Void, Never>?

    @ObservationIgnored private var panels: [NotchPanel] = []
    /// Kept because every mouse move needs them; read again when the screens or the metrics change.
    @ObservationIgnored private var allScreenInfos: [ScreenInfo] = []
    /// Open next to the cursor since the drag in flight was shaken.
    @ObservationIgnored private var hole: HolePanel?
    /// A menu of the app is open, or was a moment ago.
    @ObservationIgnored private var isMenuOpen = false
    @ObservationIgnored private var menuEnd: Task<Void, Never>?
    @ObservationIgnored private var menuObservers: [any NSObjectProtocol] = []
    @ObservationIgnored private var sharing: ShareSession?
    @ObservationIgnored private var screenshots: ScreenshotWatcher?
    @ObservationIgnored private var lastScreenshot = Date.distantPast
    @ObservationIgnored private var screenObserver: (any NSObjectProtocol)?
    @ObservationIgnored private var dragWatcher: DragWatcher?
    @ObservationIgnored private var hoverWatcher: HoverWatcher?
    /// Polls the mouse button while a drag is in flight: global monitors may miss the mouse up of another app's drag.
    /// Runs in attentive, openDrop, openWide and overHole so it keeps going after the drag leaves the capsule.
    @ObservationIgnored private var dragEndPoll: Timer?
    /// When the poll first saw the left button up while in openDrop, openWide or overHole; nil while it is held.
    @ObservationIgnored private var buttonUpSince: Date?
    /// Thumbnails by file id (item id for images), kept across openings so tiles never blink to placeholders; pruned as items leave.
    var thumbnails: [UUID: NSImage] = [:]
    private static let log = Logger(subsystem: "com.luissantra.Glup", category: "AppController")

    init() {
        store = PileStore.appDefault()
        let isFirstLaunch = !store.hasSavedPile
        let capacities = Pref.capacities
        pile = Pile(items: store.load(), store: store,
                    capacity: min(max(Pref.capacity.value, capacities[0]), capacities[capacities.count - 1]))
        rebuildPanels()
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuildPanels() }
        }
        settingsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.settingsChanged() }
        }
        dragWatcher = DragWatcher(onBegan: { [weak self] in self?.send(.dragBegan) },
                                  onShaken: { [weak self] in self?.dragShaken() },
                                  onEnded: { [weak self] in self?.endDragIfAttentive() })
        hoverWatcher = HoverWatcher(controller: self)
        watchMenus()
        restoreScreenshotFolder()
        if isFirstLaunch { welcome() }
    }

    /// Nothing else would tell that the app is running: the pile opens with something to drag out.
    private func welcome() {
        let title = String(localized: "Drag me out")
        let text = String(localized: "What you drop on the notch stays in Glup until you need it somewhere else.")
        pile.add(PileItem(kind: .text(title + "\n\n" + text)))
        pile.forgetHistory()
        Task {
            try? await Task.sleep(for: .seconds(1))
            send(.hoverDwelled)
        }
    }

    private static func storedMetrics() -> Metrics {
        Metrics { UserDefaults.standard.object(forKey: $0) as? Double }
    }

    /// Everything else is read when it is needed.
    private func settingsChanged() {
        let stored = Self.storedMetrics()
        if stored != metrics {
            metrics = stored
            readScreens()
            layoutPanels(screenInfos())
        }
        if Pref.notchScreenOnly.value != notchScreenOnly {
            notchScreenOnly.toggle()
            rebuildPanels()
        }
    }

    /// Opens the pile for a moment, so a change to its size can be seen.
    func previewOpen() {
        if state == .dormant { send(.hoverDwelled) } else if previewEnd == nil { return }
        previewEnd?.cancel()
        previewEnd = Task {
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            previewEnd = nil
            if state == .openPick { send(.close) }
        }
    }

    private func dragShaken() {
        guard Pref.shakeToDrop.value else { return }
        let motion = HoleMotion.current
        if hole != nil {
            send(.dragShaken)
            closeHole(.dismissed)
        } else if motion == .none {
            send(.dragShaken)
        } else if state == .attentive {
            // Also on a screen without a hole: what falls in it comes out in the notch.
            let mouse = NSEvent.mouseLocation, infos = allScreenInfos
            guard let i = NotchGeometry.screenIndex(containing: mouse, in: infos) else { return }
            hole = HolePanel(near: mouse, on: infos[i], motion: motion, controller: self)
        }
        Self.log.info("Drag shaken: \(String(describing: self.state), privacy: .public), hole \(self.hole != nil, privacy: .public)")
    }

    private func closeHole(_ ending: HolePanel.Ending) {
        hole?.finish(ending)
        hole = nil
    }

    /// Like `acceptDrop`, for the hole next to the cursor, which closes over what it gets.
    func acceptDropInHole(_ pasteboard: NSPasteboard) -> Bool {
        let last = pile.items.first?.id
        guard acceptDrop(pasteboard) else {
            closeHole(.rejected)
            return false
        }
        // Nothing to show yet of files that are only promised.
        let added = pile.items.first.flatMap { $0.id == last ? nil : $0 }
        closeHole(HoleMotion.swallows ? .swallowed(added.map(images) ?? []) : .dismissed)
        return true
    }

    /// What a swallowed item looks like, up to three images: the stored PNG, the files' icons, or the tile placeholder.
    func images(of item: PileItem) -> [NSImage] {
        switch item.kind {
        case .image(let name):
            if let url = store.imageURL(named: name), let image = NSImage(contentsOf: url) { return [image] }
        case .files(let files):
            let icons = files.prefix(3).compactMap { file -> NSImage? in
                guard let url = FileReference.resolve(file.bookmark).url else { return nil }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                return NSWorkspace.shared.icon(forFile: url.path)
            }
            if !icons.isEmpty { return icons }
        case .text: break
        }
        return [DragOutSourceView.placeholder(for: item)]
    }

    /// The one way to open Settings: an agent app must activate first so the window comes to front.
    /// SwiftUI's `openSettings` only exists inside a view, so a view hands it over through `openSettingsAction`.
    func openSettings() {
        NSApp.activate()
        guard let openSettingsAction else { return Self.log.warning("No openSettings action captured yet") }
        openSettingsAction()
    }
    @ObservationIgnored var openSettingsAction: (() -> Void)?

    /// Like `accept`, plus promised files, which land in the pile once their source app has written them.
    func acceptDrop(_ pasteboard: NSPasteboard) -> Bool {
        lastDropScreen = activeScreen
        let entry = UUID()
        let promised = ClipboardBridge.receivePromises(from: pasteboard, store: store) { [weak self] file in
            guard let self else { return }
            guard let file else { return self.reject("Promised file not received") }
            self.changePile { self.noteEvicted(self.pile.add(file, toEntry: entry)) }
        }
        if promised { promisedPulse += 1 }
        return promised || accept(pasteboard)
    }

    /// Like `accept`, for what comes from the Services menu, with the pile closed.
    func acceptService(_ pasteboard: NSPasteboard) {
        lastDropScreen = NotchGeometry.screenIndex(containing: NSEvent.mouseLocation, in: screenInfos()) ?? 0
        _ = accept(pasteboard)
    }

    /// Adds the pasteboard's content to the pile; unsupported content pulses the reject animation instead.
    /// A large image lands in the pile once it has been converted.
    func accept(_ pasteboard: NSPasteboard) -> Bool {
        let isConverting = ClipboardBridge.receiveLargeImage(from: pasteboard, store: store) { [weak self] item in
            guard let self else { return }
            guard let item else { return self.reject("Image not converted") }
            self.changePile { self.noteEvicted(self.pile.add(item)) }
        }
        if isConverting {
            promisedPulse += 1
            return true
        }
        guard let item = ClipboardBridge.item(from: pasteboard, store: store) else {
            reject("Unsupported pasteboard content")
            return false
        }
        changePile { noteEvicted(pile.add(item)) }
        return true
    }

    private func noteEvicted(_ items: [PileItem]) {
        if !items.isEmpty { evictPulse += 1 }
    }

    private func reject(_ reason: String) {
        rejectPulse += 1
        Self.log.info("Rejected: \(reason, privacy: .public)")
    }

    /// Removes tiles of the row, as one step to undo. `files` limits it to those of their files that were delivered; the
    /// rest stay.
    func remove(_ tiles: [PileItem], files: Set<UUID>? = nil) {
        changePile {
            pile.edit {
                for tile in tiles where tile.files.isEmpty { pile.remove(id: tile.id) }
                pile.removeFiles(files ?? Set(tiles.flatMap(\.files).map(\.id)))
            }
        }
    }

    /// Tiles were dropped somewhere or copied: they leave the pile, unless the user prefers to keep them.
    func taken(_ tiles: [PileItem], files: Set<UUID>) {
        if !Pref.keepsTaken.value { remove(tiles, files: files) }
    }

    func undo() { changePile { pile.undo() } }
    func redo() { changePile { pile.redo() } }

    /// What a click, a drag or the menu on a tile acts on: the whole selection if the tile is part of it.
    func tiles(actingOn tile: PileItem) -> [PileItem] {
        let selected = selectedTiles
        return selected.contains { $0.id == tile.id } ? selected : [tile]
    }

    func setCapacity(_ capacity: Int) {
        UserDefaults.standard.set(capacity, forKey: Pref.capacity.key)
        changePile { pile.setCapacity(capacity) }
    }

    func empty() { changePile { pile.removeAll() } }

    /// Every change to what the pile holds goes through here, so the open group and the selection stay valid.
    private func changePile(_ change: () -> Void) {
        let old = pile.items
        change()
        row.pileChanged(from: old, to: pile.items)
    }

    /// A click on a tile: selects it, and opens it if it is a group. With ⌘ it only joins or leaves the selection.
    func click(_ tile: PileItem, adding: Bool = false) {
        guard let i = tiles.firstIndex(where: { $0.id == tile.id }) else { return }
        if adding { return row.toggle(tile.id, in: pile.items) }
        row.select(i, in: pile.items)
        _ = row.open(tile.id, in: pile.items)
    }

    /// Before the menu of a tile: selects it, unless it already is.
    func select(_ tile: PileItem) {
        guard !selectedTiles.contains(where: { $0.id == tile.id }), let i = tiles.firstIndex(where: { $0.id == tile.id }) else { return }
        row.select(i, in: pile.items)
    }

    /// False if no group was open.
    @discardableResult func closeGroup() -> Bool { row.closeGroup(in: pile.items) }

    /// `screen` names the screen to open on when leaving dormant; by default, the one under the cursor.
    func send(_ event: GlupEvent, screen: Int? = nil) {
        let old = state
        state = reduce(state, event)
        guard state != old else { return }
        if state == .openPick && old != .openPick {
            row = PickRow()
            hoverWatcher?.disarm()
        }
        let infos = screenInfos()
        // A drag opens where it is, even when it starts while the pick row is open on another screen.
        if old == .dormant || event == .dragBegan {
            activeScreen = screen ?? NotchGeometry.screenIndex(containing: NSEvent.mouseLocation, in: infos) ?? 0
        } else if state == .dormant {
            activeScreen = nil
        }
        let dragging = [.attentive, .openDrop, .openWide, .overHole].contains(state)
        if !dragging { closeHole(.dismissed) }
        if dragging, dragEndPoll == nil {
            let timer = Timer(timeInterval: 0.15, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.pollDrag() }
            }
            RunLoop.main.add(timer, forMode: .common)
            dragEndPoll = timer
            buttonUpSince = nil
        } else if !dragging {
            dragEndPoll?.invalidate()
            dragEndPoll = nil
        }
        layoutPanels(infos)
        // Only the hotkey takes the keyboard: a hover opening must not steal it from the app being typed in.
        // A hover-opened row becomes key on its first click instead.
        if state == .openPick, event == .hotKey, let i = activeScreen, i < panels.count {
            panels[i].makeKey()  // nonactivating panel: keyboard reaches us without activating the app
        } else if state == .dormant {
            // Give the keyboard back: re-ordering drops key status; the panel is transparent and never moves.
            panels.forEach { if $0.isKeyWindow { $0.orderOut(nil); $0.orderFrontRegardless() } }
        }
    }

    private func layoutPanels(_ infos: [ScreenInfo]) {
        for (i, panel) in panels.enumerated() where i < infos.count {
            panel.layout(for: i == activeScreen ? state : .dormant, info: infos[i])
        }
    }

    /// Every 0.15 s while a drag is in flight: follows the cursor to another screen while out of the capsule, ends the drag
    /// once the button is up outside the capsule, and is the safety net for an openDrop whose drag session never ended.
    private func pollDrag() {
        guard NSEvent.pressedMouseButtons & 1 == 0 else {
            buttonUpSince = nil
            let infos = screenInfos()
            if state != .openDrop, let i = NotchGeometry.screenIndex(containing: NSEvent.mouseLocation, in: infos),
               i != activeScreen {
                activeScreen = i
                layoutPanels(infos)
            }
            return
        }
        endDragIfAttentive()
        guard [.openDrop, .openWide, .overHole].contains(state) else { return }
        let since = buttonUpSince ?? .now
        buttonUpSince = since
        // Long enough for a late drop to land first (see endDragIfAttentive).
        if Date.now.timeIntervalSince(since) > 1.5 {
            Self.log.info("Ending a drop whose drag session never ended")
            send(.dragEnded)
        }
    }

    /// Keyboard of the open pick row: ← → select, ↓ opens a group, ↑ and Esc leave it. Returns false for keys
    /// it does not handle.
    func handlePickKey(_ keyCode: UInt16) -> Bool {
        guard state == .openPick else { return false }
        let selected = selectedTiles
        switch Int(keyCode) {
        case kVK_LeftArrow: row.select(selection - 1, in: pile.items)
        case kVK_RightArrow: row.select(selection + 1, in: pile.items)
        case kVK_DownArrow:
            if selected.count == 1 { _ = row.open(selected[0].id, in: pile.items) }
        case kVK_UpArrow: closeGroup()
        case kVK_Return, kVK_ANSI_KeypadEnter:
            guard !selected.isEmpty else { return true }
            if let copied = copyToGeneralPasteboard(selected) {
                taken(copied.tiles, files: copied.files)
                send(.close)
            } else {
                reject("Nothing to copy")
            }
        case kVK_Delete: remove(selected)
        case kVK_Escape:
            if !closeGroup() { send(.close) }
        default: return false
        }
        return true
    }

    /// ⌘ shortcuts of the open pick row. Returns false for those it does not handle.
    func handlePickCommand(_ key: String, shift: Bool) -> Bool {
        switch (key.lowercased(), shift) {
        case ("v", false): _ = accept(.general)
        case ("a", false): row.selectAll(in: pile.items)
        case ("z", false): undo()
        case ("z", true): redo()
        case ("q", false), ("w", false), (",", false): break  // the user meant the app they were in, not Glup
        default: return false
        }
        return true
    }

    /// Files are resolved fresh and written under their security scope. Returns the tiles written and the ids of their
    /// files, or nil if nothing could be written.
    private func copyToGeneralPasteboard(_ tiles: [PileItem]) -> (tiles: [PileItem], files: Set<UUID>)? {
        let urls = resolve(tiles)
        let scoped = urls.values.filter { $0.startAccessingSecurityScopedResource() }
        defer { scoped.forEach { $0.stopAccessingSecurityScopedResource() } }
        let written = tiles.map { tile in (item: tile, fileURLs: tile.files.compactMap { urls[$0.id] }) }
            .filter { $0.item.files.isEmpty || !$0.fileURLs.isEmpty }
        guard ClipboardBridge.write(written, to: .general, store: store) else { return nil }
        return (written.map(\.item), Set(urls.keys))
    }

    /// Where the files of the tiles are, by their id, without those not found.
    private func resolve(_ tiles: [PileItem]) -> [UUID: URL] {
        var urls: [UUID: URL] = [:]
        for file in tiles.flatMap(\.files) { urls[file.id] = FileReference.resolve(file.bookmark).url }
        return urls
    }

    // MARK: Staying open

    /// The pile stays open, even if the cursor or the keyboard leave it, while the user is in a menu that came
    /// out of it.
    var isHeld: Bool { isMenuOpen || sharing?.isPicking == true }

    private func watchMenus() {
        let center = NotificationCenter.default
        menuObservers = [
            center.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.menuEnd?.cancel()
                    self?.isMenuOpen = true
                }
            },
            center.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.menuClosed() }
            },
        ]
    }

    /// Long enough to see what the menu did, and to bring the cursor back.
    private func menuClosed() {
        menuEnd?.cancel()
        menuEnd = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            isMenuOpen = false
            hoverWatcher?.handle(NSEvent.mouseLocation)
        }
    }

    // MARK: Share

    func share(_ tiles: [PileItem], from view: NSView) {
        let urls = resolve(tiles)
        let items: [any NSPasteboardWriting] = tiles.flatMap { tile in
            ClipboardBridge.pasteboardWriters(for: tile, fileURLs: tile.files.compactMap { urls[$0.id] }, store: store)
        }
        guard !items.isEmpty else { return reject("Nothing to share") }
        sharing = ShareSession(items: items, scoped: Array(urls.values)) { [weak self] in self?.send(.close) }
        sharing?.show(from: view)
    }

    func showInFinder(_ tiles: [PileItem]) {
        let urls = resolve(tiles)
        NSWorkspace.shared.activateFileViewerSelecting(tiles.flatMap(\.files).compactMap { urls[$0.id] })
        send(.close)
    }

    // MARK: Screenshots

    private static let screenshotFolderKey = "screenshotFolder"
    /// Those taken closer than this are one group.
    private static let screenshotBurst: TimeInterval = 120

    /// Nil turns the option off. Returns false if the folder cannot be watched.
    @discardableResult func watchScreenshots(in folder: URL?) -> Bool {
        (screenshots, screenshotFolder) = (nil, nil)
        UserDefaults.standard.removeObject(forKey: Self.screenshotFolderKey)
        guard let folder else { return true }
        do {
            let bookmark = try FileReference.bookmark(for: folder)
            guard startWatching(folder) else { return false }
            UserDefaults.standard.set(bookmark, forKey: Self.screenshotFolderKey)
            return true
        } catch {
            Self.log.error("Cannot remember the screenshots folder: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    private func restoreScreenshotFolder() {
        guard let bookmark = UserDefaults.standard.data(forKey: Self.screenshotFolderKey) else { return }
        let resolution = FileReference.resolve(bookmark)
        if case .refreshed(_, let fresh) = resolution { UserDefaults.standard.set(fresh, forKey: Self.screenshotFolderKey) }
        guard let url = resolution.url else { return Self.log.error("Screenshots folder not found") }
        startWatching(url)
    }

    @discardableResult private func startWatching(_ folder: URL) -> Bool {
        screenshots = ScreenshotWatcher(folder: folder) { [weak self] in self?.addScreenshots($0) }
        screenshotFolder = screenshots == nil ? nil : folder
        return screenshots != nil
    }

    private func addScreenshots(_ urls: [URL]) {
        lastDropScreen = NotchGeometry.screenIndex(containing: NSEvent.mouseLocation, in: screenInfos()) ?? 0
        for url in urls {
            do {
                let file = FileRef(bookmark: try FileReference.bookmark(for: url, readOnly: true), path: url.path)
                let joins = Date.now.timeIntervalSince(lastScreenshot) < Self.screenshotBurst
                changePile { noteEvicted(pile.addScreenshot(file, joining: joins)) }
                lastScreenshot = .now
            } catch {
                Self.log.error("Cannot keep a screenshot: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// Mouse up and the button poll end only a drag outside the capsule. Over it or the hole the drag session ends
    /// the gesture itself, so a drop delivered after the button went up still finds its destination.
    private func endDragIfAttentive() {
        if state == .attentive { send(.dragEnded) }
    }

    /// The screens with a hole; `activeScreen` and the panels go by their index here.
    func screenInfos() -> [ScreenInfo] {
        NotchGeometry.shown(allScreenInfos, notchOnly: notchScreenOnly)
    }

    private func readScreens() {
        allScreenInfos = NSScreen.screens.map {
            var info = Self.screenInfo($0)
            info.metrics = metrics
            return info
        }
    }

    /// New panels start dormant (NotchPanel.init lays itself out for `.dormant`), so the state is forced to match;
    /// a `.close` event would not leave `.draggingOut`.
    private func rebuildPanels() {
        state = .dormant
        activeScreen = nil
        closeHole(.dismissed)
        dragEndPoll?.invalidate()
        dragEndPoll = nil
        panels.forEach { $0.close() }
        readScreens()
        panels = screenInfos().indices.map { NotchPanel(screenIndex: $0, controller: self) }
        panels.forEach { $0.orderFrontRegardless() }
        for screen in NSScreen.screens {
            Self.log.info("""
                screen frame=\(NSStringFromRect(screen.frame), privacy: .public) \
                safeTop=\(screen.safeAreaInsets.top, privacy: .public) \
                auxLeft=\(String(describing: screen.auxiliaryTopLeftArea), privacy: .public) \
                auxRight=\(String(describing: screen.auxiliaryTopRightArea), privacy: .public)
                """)
        }
    }

    /// ScreenInfo wants global coordinates. On the built-in screen (origin 0,0) local and global coincide, so the
    /// space of the auxiliary areas could not be told apart empirically; an area that does not lie inside the
    /// screen frame must be screen-local and is shifted by the frame origin.
    /// On Macs with an island the menu bar is taller than the camera cutout, so the cutout's height is taken from the
    /// safe area, which ends where it does.
    private static func screenInfo(_ screen: NSScreen) -> ScreenInfo {
        let frame = screen.frame
        func global(_ r: CGRect?) -> CGRect? {
            r.map { area in
                var area = frame.contains(area) ? area : area.offsetBy(dx: frame.minX, dy: frame.minY)
                if screen.safeAreaInsets.top > 0 {
                    area.size.height = screen.safeAreaInsets.top
                    area.origin.y = frame.maxY - area.height
                }
                return area
            }
        }
        return ScreenInfo(frame: frame, auxiliaryTopLeft: global(screen.auxiliaryTopLeftArea),
                          auxiliaryTopRight: global(screen.auxiliaryTopRightArea))
    }
}

