import AppKit
import SwiftUI

/// Drag destination while a drag is in flight: the open capsule, a larger catch area around the attentive one, the
/// whole screen once the drag has been shaken, or the hole that the shake opens.
final class DropTargetView: NSView {
    private weak var controller: AppController?
    private let isHole: Bool

    init(controller: AppController, isHole: Bool) {
        self.controller = controller
        self.isHole = isHole
        super.init(frame: .zero)
        // .color is not supported content: registered only so such drags open the capsule and get rejected.
        registerForDraggedTypes([.fileURL, .URL, .png, .tiff, .string, .color]
            + NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) })
        // The window server lets drags through fully transparent pixels of a window; a nearly invisible fill keeps
        // the catch area around the attentive capsule a destination.
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.01).cgColor
    }

    override func layout() {
        super.layout()
        if isHole { layer?.cornerRadius = bounds.width / 2 }
    }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        controller?.send(isHole ? .dragEnteredHole : .dragEnteredNotch)
        return .copy
    }

    override func draggingExited(_ sender: (any NSDraggingInfo)?) {
        controller?.send(isHole ? .dragExitedHole : .dragExitedNotch)
    }

    override func draggingEnded(_ sender: any NSDraggingInfo) {
        controller?.send(.dragEnded)
    }

    override func prepareForDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        sender.animatesToDestination = isHole ? HoleMotion.current == .full : controller?.state == .openWide
        return true
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        guard let controller else { return false }
        let isAccepted = controller.acceptDrop(sender.draggingPasteboard)
        if isHole { controller.closeHole(isAccepted ? .swallowed : .rejected) }
        guard isAccepted else { return false }
        if sender.animatesToDestination {
            // macOS flies what was dropped into the hole, or far from the notch into it.
            let y = isHole ? bounds.midY - HoleLook.current.throat : bounds.maxY - 16
            let end = NSRect(x: bounds.midX - 8, y: y - 8, width: 16, height: 16)
            sender.enumerateDraggingItems(for: self, classes: [NSPasteboardItem.self]) { item, _, _ in item.draggingFrame = end }
        }
        controller.send(.dragEnded)
        return true
    }
}

struct DropTarget: NSViewRepresentable {
    let controller: AppController
    var isHole = false

    func makeNSView(context: Context) -> DropTargetView { DropTargetView(controller: controller, isHole: isHole) }
    func updateNSView(_ nsView: DropTargetView, context: Context) {}
}
