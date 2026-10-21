import AppKit
import SwiftUI

/// Drag destination covering the capsule while a drag is in flight.
final class DropTargetView: NSView {
    private weak var controller: AppController?

    init(controller: AppController) {
        self.controller = controller
        super.init(frame: .zero)
        // .color is not supported content: registered only so such drags open the capsule and get rejected.
        registerForDraggedTypes([.fileURL, .URL, .png, .tiff, .string, .color])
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
        guard let controller, controller.accept(sender.draggingPasteboard) else { return false }
        controller.send(.dragEnded)
        return true
    }
}

struct DropTarget: NSViewRepresentable {
    let controller: AppController

    func makeNSView(context: Context) -> DropTargetView { DropTargetView(controller: controller) }
    func updateNSView(_ nsView: DropTargetView, context: Context) {}
}
