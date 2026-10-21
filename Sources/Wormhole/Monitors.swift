import AppKit
import os

/// Detects drags started anywhere: a mouse drag after which the drag pasteboard changed is a drag session.
@MainActor final class DragWatcher {
    private static let log = Logger(subsystem: "com.luissantra.Wormhole", category: "DragWatcher")

    private let onBegan: () -> Void
    private let onEnded: () -> Void
    /// Drag pasteboard changeCount at the last mouse down; nil when no gesture is being watched.
    private var baseline: Int?
    private var began = false
    private var monitors: [Any] = []

    init(onBegan: @escaping () -> Void, onEnded: @escaping () -> Void) {
        self.onBegan = onBegan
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
        case .leftMouseDragged:
            guard !began, let baseline, NSPasteboard(name: .drag).changeCount != baseline else { return }
            began = true
            onBegan()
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
