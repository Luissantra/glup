import AppKit
import os
import QuickLookThumbnailing
import SwiftUI
import WormholeCore

/// A file of the pile found on disk.
struct ResolvedFile: Equatable {
    let id: UUID
    let url: URL
}

/// One tile of the open capsule: 56 pt thumbnail at the factory size, name below, × on hover. A group shows its first file on a stack.
struct ItemTile: View {
    /// At the factory size; `scale` multiplies it and everything in the tile.
    static let side: CGFloat = 56
    /// Thumbnail of a group: smaller, so the files behind it show inside the same 56 pt.
    private static let groupSide: CGFloat = 48

    let controller: AppController
    let item: PileItem
    let scale: CGFloat
    /// Those of the item's files that were found; empty for text and images.
    let files: [ResolvedFile]
    /// How many of the item's files were not.
    let missing: Int
    let isSelected: Bool

    @State private var isHovering = false
    /// Bumped when a drag of this tile starts, playing the emerge animation.
    @State private var emerges = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale

    private var side: CGFloat { Self.side * scale }

    var body: some View {
        VStack(spacing: 4 * scale) {
            face
                .frame(width: side, height: side)
                .clipShape(RoundedRectangle(cornerRadius: 8 * scale))
                .overlay {
                    DragOutSource(controller: controller, item: item, files: files,
                                  image: thumbnail ?? DragOutSourceView.placeholder(for: item),
                                  onDragStart: { emerges += 1 })
                }
                .overlay {
                    if isSelected { RoundedRectangle(cornerRadius: 8 * scale).stroke(.white.opacity(0.85), lineWidth: 1) }
                }
                .overlay(alignment: .bottomTrailing) {
                    if item.isGroup { counter }
                }
                .overlay(alignment: .topTrailing) {
                    if isHovering {
                        Button(action: discard) {
                            Image(systemName: "xmark.circle.fill")
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white.opacity(0.85), .black)
                        }
                        .buttonStyle(.plain)
                        .padding(3)  // inside the tile: never over the notch band nor outside the hover area
                    }
                }
            Text(name)
                .font(.system(size: Self.nameSize * scale))
                .lineLimit(1)
                .minimumScaleFactor(isMissing ? 0.8 : 1)  // "No encontrado", the longest, fits whole; names truncate
                .truncationMode(.middle)
                .frame(width: side + 8 * scale)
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
        .task(id: preview?.url) {
            guard let preview, controller.thumbnails[preview.id] == nil else { return }
            let image = await Self.thumbnail(for: preview.url, scale: displayScale)
            if !Task.isCancelled { controller.thumbnails[preview.id] = image }  // a removed item gets no entry back
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenName)
        .accessibilityValue(isMissing ? String(localized: "Not found") : missing > 0 ? String(localized: "\(missing) missing") : "")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityActions {
            if item.isGroup { Button("Open group") { controller.click(item) } }
            Button("Discard", action: discard)
        }
    }

    private func discard() { controller.remove(item) }

    private var isMissing: Bool { missing > 0 && files.isEmpty }

    private var name: String {
        if isMissing { return String(localized: "Not found") }
        if case .text = item.kind { return String(localized: "Text") }  // the tile already shows how it starts
        return missing > 0 ? String(localized: "\(files.count) of \(item.files.count)") : item.displayName
    }

    private var spokenName: String {
        guard item.isGroup else { return item.displayName }
        let names = item.files.prefix(3).map(\.displayName).joined(separator: ", ")
        return String(localized: "Group of \(item.files.count) files: \(names)")
    }

    /// What the thumbnail shows: the first file found or the stored PNG; nil for text and missing files.
    private var preview: ResolvedFile? {
        if case .image(let name) = item.kind {
            return controller.store.imageURL(named: name).map { ResolvedFile(id: item.id, url: $0) }
        }
        return files.first
    }

    /// Cached on the controller so a reopening shows it at once; none while the file cannot be resolved.
    private var thumbnail: NSImage? { preview.flatMap { controller.thumbnails[$0.id] } }

    @ViewBuilder private var face: some View {
        if item.isGroup {
            ZStack(alignment: .leading) {
                sheet(inset: 6, white: 0.22).offset(x: 8 * scale)
                sheet(inset: 3, white: 0.32).offset(x: 4 * scale)
                picture
                    .frame(width: Self.groupSide * scale, height: Self.groupSide * scale)
                    .background(Color(white: 0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 7 * scale))
                    .overlay { RoundedRectangle(cornerRadius: 7 * scale).strokeBorder(.black, lineWidth: 1) }
            }
            .frame(width: side, height: side, alignment: .leading)
        } else {
            picture
        }
    }

    /// A file behind the first one, of which only the right edge shows.
    private func sheet(inset: CGFloat, white: Double) -> some View {
        RoundedRectangle(cornerRadius: 7 * scale)
            .fill(Color(white: white))
            .strokeBorder(.black, lineWidth: 1)
            .frame(width: Self.groupSide * scale, height: (Self.groupSide - 2 * inset) * scale)
    }

    private var counter: some View {
        Text("\(item.files.count)")
            .font(.system(size: Self.nameSize * scale, weight: .semibold)).monospacedDigit()
            .foregroundStyle(.black)
            .padding(.horizontal, 4 * scale)
            .frame(minWidth: 16 * scale, minHeight: 16 * scale)
            .background(Color(white: 0.85), in: Capsule())
            .background(Capsule().fill(.black).padding(-1))  // separates it from the thumbnail
            .allowsHitTesting(false)
    }

    @ViewBuilder private var picture: some View {
        if let thumbnail {
            Image(nsImage: thumbnail).resizable().scaledToFit()
        } else if case .text(let text) = item.kind {
            // The text itself, so notes can be told apart.
            Text(Self.excerpt(text))
                .font(.system(size: Self.excerptSize * scale))
                .multilineTextAlignment(.leading)
                .padding(6 * scale)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(.white.opacity(0.08))
        } else {
            Image(systemName: Self.placeholderSymbol(item.kind))
                .font(.system(size: 24 * scale))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.white.opacity(0.08))
        }
    }

    static let excerptSize: CGFloat = 9
    /// That of `.caption2`, which does not scale.
    private static let nameSize: CGFloat = 10

    /// What fits in a tile, without the blank lines or indentation it may start with.
    static func excerpt(_ text: String) -> String {
        String(text.prefix(400).trimmingCharacters(in: .whitespacesAndNewlines).prefix(80))
    }

    static func placeholderSymbol(_ kind: PileItem.Kind) -> String {
        switch kind {
        case .files: "doc"
        case .image: "photo"
        case .text: "text.alignleft"
        }
    }

    private static func thumbnail(for url: URL, scale: CGFloat) async -> NSImage? {
        // Needed for bookmarked files; a no-op returning false for the app's own stored PNGs.
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        // Large enough for the largest tile: thumbnails are kept when the size changes.
        let side = side * 1.5
        let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: side, height: side),
                                                   scale: scale, representationTypes: .all)
        return try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).nsImage
    }
}

/// Starts the system drag of one tile, all its files together; a drop that takes them removes them from the pile.
final class DragOutSourceView: NSView, NSDraggingSource {
    private static let log = Logger(subsystem: "com.luissantra.Wormhole", category: "DragOutSourceView")

    weak var controller: AppController?
    var item: PileItem?
    var files: [ResolvedFile] = []
    var image: NSImage?
    var onDragStart: (() -> Void)?

    /// The tile being dragged, those of its files that go in the drag, and the security scopes it holds open.
    private var dragged: (item: PileItem, files: Set<UUID>)?
    private var scopedURLs: [URL] = []
    private var gestureStarted = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        gestureStarted = false
        dragged = nil  // self-heals if a previous session never reported endedAt
    }

    override func mouseUp(with event: NSEvent) {
        if !gestureStarted, let item { controller?.click(item) }
    }

    override func mouseDragged(with event: NSEvent) {
        guard !gestureStarted, dragged == nil, let item, let controller else { return }
        let writers = ClipboardBridge.pasteboardWriters(for: item, fileURLs: files.map(\.url), store: controller.store)
        guard !writers.isEmpty else { return }  // nothing found on disk
        gestureStarted = true
        scopedURLs = files.map(\.url).filter { $0.startAccessingSecurityScopedResource() }
        dragged = (item, Set(files.map(\.id)))
        let draggingItems = writers.enumerated().map { i, writer in
            let draggingItem = NSDraggingItem(pasteboardWriter: writer)
            let image = i == 0 ? image : controller.thumbnails[files[i].id] ?? Self.placeholder(for: item)
            draggingItem.setDraggingFrame(aspectFitFrame(for: image), contents: image)
            return draggingItem
        }
        // Before the session starts, so the capsule is already in draggingOut when the cursor leaves it.
        controller.send(.dragOutBegan)
        onDragStart?()
        let session = beginDraggingSession(with: draggingItems, event: event, source: self)
        if draggingItems.count > 1 { session.draggingFormation = .pile }
    }

    /// Nothing inside the app takes the item: dropping it back on the capsule cancels the drag.
    func draggingSession(_ session: NSDraggingSession,
                         sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .withinApplication ? [] : [.copy, .move, .generic]
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        scopedURLs.forEach { $0.stopAccessingSecurityScopedResource() }
        scopedURLs = []
        if operation != [], let dragged {
            controller?.taken(dragged.item, files: dragged.files)
            Self.log.info("Dragged item out of the pile")
        }
        dragged = nil
        controller?.send(.dragOutEnded)
    }

    private func aspectFitFrame(for image: NSImage?) -> NSRect {
        guard let size = image?.size, size.width > 0, size.height > 0 else { return bounds }
        let scale = min(bounds.width / size.width, bounds.height / size.height)
        let fitted = NSSize(width: size.width * scale, height: size.height * scale)
        return NSRect(x: bounds.midX - fitted.width / 2, y: bounds.midY - fitted.height / 2,
                      width: fitted.width, height: fitted.height)
    }

    /// The tile without a thumbnail as an image: the start of a text, or the kind's symbol, on the tile's background.
    static func placeholder(for item: PileItem) -> NSImage {
        NSImage(size: NSSize(width: ItemTile.side, height: ItemTile.side), flipped: false) { rect in
            NSColor(white: 0.08, alpha: 1).setFill()
            NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8).fill()
            if case .text(let text) = item.kind {
                (ItemTile.excerpt(text) as NSString).draw(in: rect.insetBy(dx: 6, dy: 6), withAttributes: [
                    .font: NSFont.systemFont(ofSize: ItemTile.excerptSize),
                    .foregroundColor: NSColor.white.withAlphaComponent(0.85),
                ])
                return true
            }
            let config = NSImage.SymbolConfiguration(pointSize: 24, weight: .regular)
                .applying(NSImage.SymbolConfiguration(paletteColors: [.white.withAlphaComponent(0.85)]))
            guard let image = NSImage(systemSymbolName: ItemTile.placeholderSymbol(item.kind), accessibilityDescription: nil)?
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
    let files: [ResolvedFile]
    let image: NSImage
    let onDragStart: () -> Void

    func makeNSView(context: Context) -> DragOutSourceView { DragOutSourceView() }

    func updateNSView(_ view: DragOutSourceView, context: Context) {
        view.controller = controller
        view.item = item
        view.files = files
        view.image = image
        view.onDragStart = onDragStart
    }
}
