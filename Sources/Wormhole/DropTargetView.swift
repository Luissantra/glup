import AppKit
import SwiftUI

/// Drag destination while a drag is in flight: the open capsule, or a larger catch area around the attentive one.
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

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        guard let controller, controller.acceptDrop(sender.draggingPasteboard) else { return false }
        controller.send(.dragEnded)
        return true
    }
}

struct DropTarget: NSViewRepresentable {
    let controller: AppController

    func makeNSView(context: Context) -> DropTargetView { DropTargetView(controller: controller) }
    func updateNSView(_ nsView: DropTargetView, context: Context) {}
}
