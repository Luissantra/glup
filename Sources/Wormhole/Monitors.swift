import AppKit
import os
import WormholeCore

/// Detects drags started anywhere: a mouse drag after which the drag pasteboard changed is a drag session.
@MainActor final class DragWatcher {
    private static let log = Logger(subsystem: "com.luissantra.Wormhole", category: "DragWatcher")

    private let onBegan: () -> Void
    private let onShaken: () -> Void
    private let onEnded: () -> Void
    /// Drag pasteboard changeCount at the last mouse down; nil when no gesture is being watched.
    private var baseline: Int?
    private var began = false
    private var shake = ShakeDetector()
    private var monitors: [Any] = []

    init(onBegan: @escaping () -> Void, onShaken: @escaping () -> Void, onEnded: @escaping () -> Void) {
        self.onBegan = onBegan
        self.onShaken = onShaken
        self.onEnded = onEnded
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
        // Global monitors see other apps' events; local ones see drags starting in our own panels.
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
        }) {
            monitors.append(global)
        } else {
            Self.log.error("Cannot install global mouse monitor")
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
            return event
        }) {
            monitors.append(local)
        } else {
            Self.log.error("Cannot install local mouse monitor")
        }
        Self.log.info("Installed \(self.monitors.count, privacy: .public) mouse monitors")
    }

    isolated deinit {
        monitors.forEach(NSEvent.removeMonitor)
    }

    private func handle(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            // Gestures starting in our own panels are our drag-outs, not drags to swallow.
            baseline = event.window is NotchPanel ? nil : NSPasteboard(name: .drag).changeCount
            began = false
            shake = ShakeDetector(.init(rawValue: Pref.shakeSensitivity.value) ?? .normal)
        case .leftMouseDragged:
            if !began, let baseline, NSPasteboard(name: .drag).changeCount != baseline {
                began = true
                onBegan()
            }
            if began, shake.moved(to: NSEvent.mouseLocation, at: event.timestamp) { onShaken() }
        case .leftMouseUp:
            baseline = nil
            if began {
                began = false
                onEnded()
            }
        default:
            break
        }
    }
}

/// Opens the pick row when the cursor rests on the notch, and closes it when the cursor leaves the capsule.
@MainActor final class HoverWatcher {
    private static let log = Logger(subsystem: "com.luissantra.Wormhole", category: "HoverWatcher")

    private weak var controller: AppController?
    private var monitors: [Any] = []
    private var dwellTimer: Timer?
    private var dwellScreen: Int?
    /// The pointer has been inside the open capsule since it opened; only then may leaving it close it, so a
    /// hotkey opening with the cursor elsewhere survives the first mouse move.
    private var armed = false

    init(controller: AppController) {
        self.controller = controller
        // Global: the cursor over other apps (dormant panels ignore the mouse). Local: over our open panel.
        // Mouse drags move the cursor too: they close the pick row and cancel a dwell, but never start one.
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.handle(NSEvent.mouseLocation, dragging: event.type == .leftMouseDragged) }
        }) {
            monitors.append(global)
        } else {
            Self.log.error("Cannot install global hover monitor")
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.handle(NSEvent.mouseLocation, dragging: event.type == .leftMouseDragged) }
            return event
        }) {
            monitors.append(local)
        } else {
            Self.log.error("Cannot install local hover monitor")
        }
        Self.log.info("Installed \(self.monitors.count, privacy: .public) hover monitors")
    }

    isolated deinit {
        dwellTimer?.invalidate()
        monitors.forEach(NSEvent.removeMonitor)
    }

    /// Index of the screen whose hover zone contains `p`; none if the user turned hovering off.
    private static func zone(for p: CGPoint, screens: [ScreenInfo], wing: CGFloat) -> Int? {
        guard Pref.hoverOpens.value, let i = NotchGeometry.screenIndex(containing: p, in: screens) else { return nil }
        return NotchGeometry.contains(NotchGeometry.hoverRect(screens[i], wing: wing), p) ? i : nil
    }

    private static func approach(of p: CGPoint, screens: [ScreenInfo]) -> Approach? {
        guard Pref.leansTowardCursor.value,
              let i = NotchGeometry.screenIndex(containing: p, in: screens),
              // Coarse: the outline decides how much it leans, down to nothing.
              case let reach = screens[i].metrics.leanReach + WormholeView.wingWidth,
              NotchGeometry.contains(NotchGeometry.notchRect(screens[i]).insetBy(dx: -reach, dy: -reach), p)
        else { return nil }
        return Approach(screen: i, point: NotchGeometry.fromNotch(p, screens[i]))
    }

    /// Called on every opening of the pick row.
    func disarm() { armed = false }

    /// Cursor position in global coordinates; `dragging` while the left button is held.
    func handle(_ p: CGPoint, dragging: Bool = false) {
        guard let controller else { return }
        let screens = controller.screenInfos(), wing = WormholeView.wing(controller.pile)
        // Compared first: this runs on every mouse move, and each assignment redraws the notch.
        let approach = dragging || controller.state != .dormant ? nil : Self.approach(of: p, screens: screens)
        if approach != controller.approach { controller.approach = approach }
        switch controller.state {
        case .dormant:
            guard !dragging, let zone = Self.zone(for: p, screens: screens, wing: wing) else {
                return cancelDwell()
            }
            guard dwellTimer == nil || dwellScreen != zone else { return }
            cancelDwell()
            dwellScreen = zone
            let timer = Timer(timeInterval: min(max(Pref.hoverDelay.value, 0), 1), repeats: false) { [weak self, weak controller] _ in
                MainActor.assumeIsolated {
                    self?.cancelDwell()
                    // The cursor may have left without a mouse event reaching us (e.g. a drag began meanwhile).
                    guard let controller, Self.zone(for: NSEvent.mouseLocation, screens: controller.screenInfos(),
                                                    wing: WormholeView.wing(controller.pile)) == zone else { return }
                    controller.send(.hoverDwelled, screen: zone)
                }
            }
            RunLoop.main.add(timer, forMode: .common)
            dwellTimer = timer
        case .openPick:
            cancelDwell()
            guard let i = controller.activeScreen, i < screens.count else { return }
            if NotchGeometry.contains(NotchGeometry.closeRect(screens[i], wing: wing), p) {
                armed = true
            } else if armed {
                controller.send(.pointerLeft)
            }
        case .attentive, .openDrop, .openWide, .overHole, .draggingOut:
            cancelDwell()
        }
    }

    private func cancelDwell() {
        dwellTimer?.invalidate()
        dwellTimer = nil
        dwellScreen = nil
    }
}
