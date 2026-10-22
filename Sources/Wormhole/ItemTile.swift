import AppKit
import os
import QuickLookThumbnailing
import SwiftUI
import WormholeCore

/// One pile item in the open capsule: 56 pt thumbnail, name below, × on hover.
struct ItemTile: View {
    static let side: CGFloat = 56

    let controller: AppController
    let item: PileItem
    /// File to thumbnail: the resolved file or the stored PNG; nil for text and missing files.
    let url: URL?
    let isSelected: Bool
    let isMissing: Bool
    let onDiscard: () -> Void

    @State private var isHovering = false
    /// Bumped when a drag of this tile starts, playing the emerge animation.
    @State private var emerges = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        VStack(spacing: 4) {
            preview
                .frame(width: Self.side, height: Self.side)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay {
                    DragOutSource(controller: controller, item: item, url: url, isMissing: isMissing,
                                  image: thumbnail ?? DragOutSourceView.placeholder(Self.placeholderSymbol(item.kind)),
                                  onDragStart: { emerges += 1 })
                }
                .overlay {
                    if isSelected { RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.85), lineWidth: 1) }
                }
                .overlay(alignment: .topTrailing) {
                    if isHovering {
                        Button(action: onDiscard) {
                            Image(systemName: "xmark.circle.fill")
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white.opacity(0.85), .black)
                        }
                        .buttonStyle(.plain)
                        .padding(3)  // inside the tile: never over the notch band nor outside the hover area
                    }
                }
            Text(isMissing ? "No encontrado" : item.displayName)
                .font(.caption2)
                .lineLimit(1)
                .minimumScaleFactor(isMissing ? 0.8 : 1)  // "No encontrado" fits whole; names truncate
                .truncationMode(.middle)
                .frame(width: Self.side + 8)
        }
        .foregroundStyle(.white.opacity(0.85))
        .opacity(isMissing ? 0.35 : 1)
        // Emerge: the drag image cannot be animated once handed to AppKit, so the tile itself stretches
        // out to 1.1 and springs back to 1 as the drag leaves it (a fade-in with Reduce Motion).
        .keyframeAnimator(initialValue: 1.0, trigger: emerges) { [reduceMotion] content, t in
            content
                .scaleEffect(reduceMotion ? 1 : 1.1 - 0.1 * t)
                .opacity(reduceMotion ? 0.6 + 0.4 * t : 1)
        } keyframes: { _ in
            MoveKeyframe(0.0)
            SpringKeyframe(1.0, duration: 0.35, spring: .init(duration: 0.35, bounce: 0.2))
        }
        .onHover { isHovering = $0 }
        .task(id: url) {
            guard let url, controller.thumbnails[item.id] == nil else { return }
            let image = await Self.thumbnail(for: url, scale: displayScale)
            if !Task.isCancelled { controller.thumbnails[item.id] = image }  // a removed item gets no entry back
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.displayName)
        .accessibilityValue(isMissing ? "No encontrado" : "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityAction(named: "Descartar", onDiscard)
    }

    /// Cached on the controller so a reopening shows it at once; none while the file cannot be resolved.
    private var thumbnail: NSImage? { url == nil ? nil : controller.thumbnails[item.id] }

    @ViewBuilder private var preview: some View {
        if let thumbnail {
            Image(nsImage: thumbnail).resizable().scaledToFit()
        } else {
            Image(systemName: Self.placeholderSymbol(item.kind))
                .font(.system(size: 24))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.white.opacity(0.08))
        }
    }

    static func placeholderSymbol(_ kind: PileItem.Kind) -> String {
        switch kind {
        case .file: "doc"
        case .image: "photo"
        case .text: "text.alignleft"
        }
    }

    private static func thumbnail(for url: URL, scale: CGFloat) async -> NSImage? {
        // Needed for bookmarked files; a no-op returning false for the app's own stored PNGs.
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: side, height: side),
                                                   scale: scale, representationTypes: .all)
        return try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).nsImage
    }
}

/// Starts the system drag of one tile's item; a drop that takes it removes the item from the pile.
final class DragOutSourceView: NSView, NSDraggingSource {
    private static let log = Logger(subsystem: "com.luissantra.Wormhole", category: "DragOutSourceView")

    weak var controller: AppController?
    var item: PileItem?
    var url: URL?
    var isMissing = false
    var image: NSImage?
    var onDragStart: (() -> Void)?

    /// The item being dragged and the file whose security scope the drag holds open.
    private var draggedID: UUID?
    private var scopedURL: URL?
    private var gestureStarted = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        gestureStarted = false
        draggedID = nil  // self-heals if a previous session never reported endedAt
    }

    /// A click without a drag selects the tile.
    override func mouseUp(with event: NSEvent) {
        guard !gestureStarted, let controller, let item,
              let index = controller.pile.items.firstIndex(where: { $0.id == item.id }) else { return }
        controller.selection = index
    }

    override func mouseDragged(with event: NSEvent) {
        guard !gestureStarted, draggedID == nil, !isMissing, let item, let controller,
              let writer = ClipboardBridge.pasteboardWriter(for: item, fileURL: url, store: controller.store) else { return }
        gestureStarted = true
        if case .file = item.kind, let url, url.startAccessingSecurityScopedResource() { scopedURL = url }
        draggedID = item.id
        let draggingItem = NSDraggingItem(pasteboardWriter: writer)
        draggingItem.setDraggingFrame(aspectFitFrame(for: image), contents: image)
        // Before the session starts, so the capsule is already in draggingOut when the cursor leaves it.
        controller.send(.dragOutBegan)
        onDragStart?()
        beginDraggingSession(with: [draggingItem], event: event, source: self)
    }

    /// Nothing inside the app takes the item: dropping it back on the capsule cancels the drag.
    func draggingSession(_ session: NSDraggingSession,
                         sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .withinApplication ? [] : [.copy, .move, .generic]
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        scopedURL?.stopAccessingSecurityScopedResource()
        scopedURL = nil
        if operation != [], let id = draggedID {
            controller?.pile.remove(id: id)
            Self.log.info("Dragged item out of the pile")
        }
        draggedID = nil
        controller?.send(.dragOutEnded)
    }

    private func aspectFitFrame(for image: NSImage?) -> NSRect {
        guard let size = image?.size, size.width > 0, size.height > 0 else { return bounds }
        let scale = min(bounds.width / size.width, bounds.height / size.height)
        let fitted = NSSize(width: size.width * scale, height: size.height * scale)
        return NSRect(x: bounds.midX - fitted.width / 2, y: bounds.midY - fitted.height / 2,
                      width: fitted.width, height: fitted.height)
    }

    /// The tile placeholder as an image: the SF Symbol on the tile's background, 56 pt.
    static func placeholder(_ symbol: String) -> NSImage {
        NSImage(size: NSSize(width: ItemTile.side, height: ItemTile.side), flipped: false) { rect in
            NSColor(white: 0.08, alpha: 1).setFill()
            NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8).fill()
            let config = NSImage.SymbolConfiguration(pointSize: 24, weight: .regular)
                .applying(NSImage.SymbolConfiguration(paletteColors: [.white.withAlphaComponent(0.85)]))
            guard let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(config) else { return true }
            image.draw(in: NSRect(x: rect.midX - image.size.width / 2, y: rect.midY - image.size.height / 2,
                                  width: image.size.width, height: image.size.height))
            return true
        }
    }
}

struct DragOutSource: NSViewRepresentable {
    let controller: AppController
    let item: PileItem
    let url: URL?
    let isMissing: Bool
    let image: NSImage
    let onDragStart: () -> Void

    func makeNSView(context: Context) -> DragOutSourceView { DragOutSourceView() }

    func updateNSView(_ view: DragOutSourceView, context: Context) {
        view.controller = controller
        view.item = item
        view.url = url
        view.isMissing = isMissing
        view.image = image
        view.onDragStart = onDragStart
    }
}
