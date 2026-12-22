import AppKit
import Carbon.HIToolbox
import Observation
import os
import WormholeCore

@MainActor @Observable final class AppController {
    let pile: Pile
    let store: PileStore
    private(set) var state: WormholeState = .dormant
    /// Index in `NSScreen.screens` where the wormhole is open.
    private(set) var activeScreen: Int?
    /// Incremented on every rejected drop or paste; the shake animation that observes it comes in Task 12.
    private(set) var rejectPulse = 0
    /// Index in `pile.items` of the selected tile, 0 on every opening of the pick row; always within the pile.
    var selection: Int {
        get { min(storedSelection, max(pile.items.count - 1, 0)) }
        set { storedSelection = max(0, newValue) }
    }
    private var storedSelection = 0

    @ObservationIgnored private var panels: [NotchPanel] = []
    @ObservationIgnored private var screenObserver: (any NSObjectProtocol)?
    @ObservationIgnored private var dragWatcher: DragWatcher?
    @ObservationIgnored private var hoverWatcher: HoverWatcher?
    /// Polls the mouse button while a drag is in flight: global monitors may miss the mouse up of another app's drag.
    /// Runs in attentive and openDrop so it keeps going after the drag leaves the capsule.
    @ObservationIgnored private var dragEndPoll: Timer?
    /// When the poll first saw the left button up while in openDrop; nil while it is held.
    @ObservationIgnored private var buttonUpSince: Date?
    /// Thumbnails by item id, kept across openings so tiles never blink to placeholders; pruned as items leave.
    var thumbnails: [UUID: NSImage] = [:]
    private static let log = Logger(subsystem: "com.luissantra.Wormhole", category: "AppController")

    init() {
        store = PileStore.appDefault()
        pile = Pile(items: store.load(), store: store)
        rebuildPanels()
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.rebuildPanels() }
        }
        dragWatcher = DragWatcher(onBegan: { [weak self] in self?.send(.dragBegan) },
                                  onEnded: { [weak self] in self?.endDragIfAttentive() })
        hoverWatcher = HoverWatcher(controller: self)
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
        let promised = ClipboardBridge.receivePromises(from: pasteboard, store: store) { [weak self] item in
            _ = self?.add(item.map { [$0] } ?? [])
        }
        return promised || accept(pasteboard)
    }

    /// Adds the pasteboard's content to the pile; unsupported content pulses the reject animation instead.
    func accept(_ pasteboard: NSPasteboard) -> Bool {
        add(ClipboardBridge.items(from: pasteboard, store: store))
    }

    private func add(_ items: [PileItem]) -> Bool {
        guard !items.isEmpty else {
            rejectPulse += 1
            Self.log.info("Rejected content: unsupported or not received")
            return false
        }
        // Keeps the highlight on the same item when new ones land in front of it while the row is open.
        let selectedID = pile.items.indices.contains(selection) ? pile.items[selection].id : nil
        pile.add(items)
        selection = pile.items.firstIndex { $0.id == selectedID } ?? 0
        return true
    }

    /// `screen` names the screen to open on when leaving dormant; by default, the one under the cursor.
    func send(_ event: WormholeEvent, screen: Int? = nil) {
        let old = state
        state = reduce(state, event)
        guard state != old else { return }
        if state == .openPick && old != .openPick {
            selection = 0
            hoverWatcher?.disarm()
        }
        let infos = screenInfos()
        // A drag opens where it is, even when it starts while the pick row is open on another screen.
        if old == .dormant || event == .dragBegan {
            activeScreen = screen ?? NotchGeometry.screenIndex(containing: NSEvent.mouseLocation, in: infos) ?? 0
        } else if state == .dormant {
            activeScreen = nil
        }
        let dragging = state == .attentive || state == .openDrop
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

    /// Every 0.15 s while a drag is in flight: follows the cursor to another screen while attentive, ends the drag
    /// once the button is up outside the capsule, and is the safety net for an openDrop whose drag session never ended.
    private func pollDrag() {
        guard NSEvent.pressedMouseButtons & 1 == 0 else {
            buttonUpSince = nil
            let infos = screenInfos()
            if state == .attentive, let i = NotchGeometry.screenIndex(containing: NSEvent.mouseLocation, in: infos),
               i != activeScreen {
                activeScreen = i
                layoutPanels(infos)
            }
            return
        }
        endDragIfAttentive()
        guard state == .openDrop else { return }
        let since = buttonUpSince ?? .now
        buttonUpSince = since
        // Long enough for a late drop to land first (see endDragIfAttentive).
        if Date.now.timeIntervalSince(since) > 1.5 {
            Self.log.info("Ending an openDrop whose drag session never ended")
            send(.dragEnded)
        }
    }

    /// Keyboard of the open pick row. Returns false for keys it does not handle.
    func handlePickKey(_ keyCode: UInt16) -> Bool {
        guard state == .openPick else { return false }
        let items = pile.items
        switch Int(keyCode) {
        case kVK_LeftArrow: selection -= 1
        case kVK_RightArrow: selection = min(selection + 1, items.count - 1)
        case kVK_Return, kVK_ANSI_KeypadEnter:
            guard selection < items.count else { return true }
            if copyToGeneralPasteboard(items[selection]) {
                pile.remove(id: items[selection].id)
                send(.close)
            } else {
                rejectPulse += 1
            }
        case kVK_Delete:
            if selection < items.count { pile.remove(id: items[selection].id) }
        case kVK_Escape: send(.close)
        default: return false
        }
        return true
    }

    /// Files are resolved fresh and written under their security scope; a missing file fails.
    private func copyToGeneralPasteboard(_ item: PileItem) -> Bool {
        var fileURL: URL?
        if case .file(let bookmark, _) = item.kind {
            switch FileReference.resolve(bookmark) {
            case .ok(let url), .refreshed(let url, _): fileURL = url
            case .missing:
                Self.log.info("Cannot copy a missing file")
                return false
            }
        }
        let scoped = fileURL?.startAccessingSecurityScopedResource() ?? false
        defer { if scoped { fileURL?.stopAccessingSecurityScopedResource() } }
        return ClipboardBridge.write(item, fileURL: fileURL, to: .general, store: store)
    }

    /// Mouse up and the button poll end only a drag outside the capsule. Over it (openDrop) the drag session ends
    /// the gesture itself, so a drop delivered after the button went up still finds its destination.
    private func endDragIfAttentive() {
        if state == .attentive { send(.dragEnded) }
    }

    func screenInfos() -> [ScreenInfo] {
        NSScreen.screens.map(Self.screenInfo)
    }

    /// New panels start dormant (NotchPanel.init lays itself out for `.dormant`), so the state is forced to match;
    /// a `.close` event would not leave `.draggingOut`.
    private func rebuildPanels() {
        state = .dormant
        activeScreen = nil
        dragEndPoll?.invalidate()
        dragEndPoll = nil
        panels.forEach { $0.close() }
        panels = NSScreen.screens.indices.map { NotchPanel(screenIndex: $0, controller: self) }
        panels.forEach { $0.orderFrontRegardless() }
        for screen in NSScreen.screens {
            Self.log.info("""
                screen frame=\(NSStringFromRect(screen.frame), privacy: .public) \
                auxLeft=\(String(describing: screen.auxiliaryTopLeftArea), privacy: .public) \
                auxRight=\(String(describing: screen.auxiliaryTopRightArea), privacy: .public)
                """)
        }
    }

    /// ScreenInfo wants global coordinates. On the built-in screen (origin 0,0) local and global coincide, so the
    /// space of the auxiliary areas could not be told apart empirically; an area that does not lie inside the
    /// screen frame must be screen-local and is shifted by the frame origin.
    private static func screenInfo(_ screen: NSScreen) -> ScreenInfo {
        let frame = screen.frame
        func global(_ r: CGRect?) -> CGRect? {
            r.map { frame.contains($0) ? $0 : $0.offsetBy(dx: frame.minX, dy: frame.minY) }
        }
        return ScreenInfo(frame: frame, auxiliaryTopLeft: global(screen.auxiliaryTopLeftArea),
                          auxiliaryTopRight: global(screen.auxiliaryTopRightArea))
    }
}

