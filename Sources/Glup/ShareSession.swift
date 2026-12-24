import AppKit

/// One use of the system's share menu. What is shared stays in the pile: AirDrop reports a cancelled transfer as shared.
@MainActor final class ShareSession: NSObject, @preconcurrency NSSharingServicePickerDelegate {
    private let picker: NSSharingServicePicker
    private let scoped: [URL]
    private let onPicked: () -> Void
    private(set) var isPicking = true

    init(items: [Any], scoped: [URL], onPicked: @escaping () -> Void) {
        picker = NSSharingServicePicker(items: items)
        self.scoped = scoped.filter { $0.startAccessingSecurityScopedResource() }
        self.onPicked = onPicked
        super.init()
        picker.delegate = self
    }

    /// Nothing tells for sure when a service is done with the files, so they stay open until the next session.
    isolated deinit { scoped.forEach { $0.stopAccessingSecurityScopedResource() } }

    func show(from view: NSView) { picker.show(relativeTo: view.bounds, of: view, preferredEdge: .minY) }

    func sharingServicePicker(_ picker: NSSharingServicePicker, didChoose service: NSSharingService?) {
        isPicking = false
        if service != nil { onPicked() }
    }
}
