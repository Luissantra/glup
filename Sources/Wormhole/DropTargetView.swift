import AppKit
import SwiftUI

/// Drag destination while a drag is in flight: the open capsule, a larger catch area around the attentive one, or the
/// whole screen once the drag has been shaken.
final class DropTargetView: NSView {
    private weak var controller: AppController?

    init(controller: AppController) {
        self.controller = controller
        super.init(frame: .zero)
        // .color is not supported content: registered only so such drags open the capsule and get rejected.
        registerForDraggedTypes([.fileURL, .URL, .png, .tiff, .string, .color]
            + NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) })
        // The window server lets drags through fully transparent pixels of a window; a nearly invisible fill keeps
        // the catch area around the attentive capsule a destination.
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.01).cgColor
    }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        controller?.send(.dragEnteredNotch)
        return .copy
    }

    override func draggingExited(_ sender: (any NSDraggingInfo)?) {
        controller?.send(.dragExitedNotch)
    }

    override func draggingEnded(_ sender: any NSDraggingInfo) {
        controller?.send(.dragEnded)
    }

    override func prepareForDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        sender.animatesToDestination = controller?.state == .openWide
        return true
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        guard let controller, controller.acceptDrop(sender.draggingPasteboard) else { return false }
        if sender.animatesToDestination {
            // macOS flies what was dropped far from the notch into it.
            let notch = NSRect(x: bounds.midX - 8, y: bounds.maxY - 24, width: 16, height: 16)
            sender.enumerateDraggingItems(for: self, classes: [NSPasteboardItem.self]) { item, _, _ in item.draggingFrame = notch }
        }
        controller.send(.dragEnded)
        return true
    }
}

struct DropTarget: NSViewRepresentable {
    let controller: AppController

    func makeNSView(context: Context) -> DropTargetView { DropTargetView(controller: controller) }
    func updateNSView(_ nsView: DropTargetView, context: Context) {}
}
