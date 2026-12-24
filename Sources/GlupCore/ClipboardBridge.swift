import AppKit
import os

/// Converts between pasteboards (⌘V, drag destination) and pile items.
@MainActor public enum ClipboardBridge {
    private nonisolated static let log = Logger(subsystem: "com.luissantra.Glup", category: "ClipboardBridge")

    /// Priority: file URLs (all of them) > text with its graphic rendering (Office) > image (any NSImage type, saved as
    /// PNG) > text > link. nil = not supported.
    public static func item(from pb: NSPasteboard, store: PileStore) -> PileItem? {
        let urls = (pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        if !urls.isEmpty {
            var seen = Set<String>()
            let files = urls.filter { seen.insert($0.path).inserted }.compactMap { url in
                do {
                    return FileRef(bookmark: try FileReference.bookmark(for: url), path: url.path)
                } catch {
                    log.error("Cannot bookmark \(url.path, privacy: .private): \(error.localizedDescription, privacy: .public)")
                    return nil
                }
            }
            return files.isEmpty ? nil : PileItem(kind: .files(files))
        }
        if let image = image(in: pb) { return save(ownPNG(in: pb) ?? png(from: image), store: store) }
        if let text = text(in: pb) { return PileItem(kind: .text(text)) }
        let links = (pb.readObjects(forClasses: [NSURL.self]) as? [URL]) ?? []
        return links.isEmpty ? nil : PileItem(kind: .text(links.map(\.absoluteString).joined(separator: "\n")))
    }

    private static func text(in pb: NSPasteboard) -> String? {
        pb.string(forType: .string).flatMap { $0.isEmpty ? nil : $0 }
    }

    /// Text next to an image is the real content (the image is its rendering), unless the pasteboard also carries
    /// a URL: then it is an image from a web page and the text is just its address.
    private static func image(in pb: NSPasteboard) -> NSImage? {
        guard text(in: pb) == nil || pb.availableType(from: [.URL]) != nil else { return nil }
        return NSImage(pasteboard: pb)
    }

    /// The PNG the source app wrote, if any: there is nothing to convert.
    private static func ownPNG(in pb: NSPasteboard) -> Data? {
        pb.data(forType: .png).flatMap { NSBitmapImageRep(data: $0) == nil ? nil : $0 }
    }

    private nonisolated static func png(from image: NSImage?) -> Data? {
        image?.tiffRepresentation.flatMap(NSBitmapImageRep.init)?.representation(using: .png, properties: [:])
    }

    private nonisolated static func save(_ png: Data?, store: PileStore) -> PileItem? {
        guard let png else {
            log.error("Cannot encode pasteboard image as PNG")
            return nil
        }
        do {
            return PileItem(kind: .image(fileName: try store.saveImage(png)))
        } catch {
            log.error("Cannot save image: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// Pixels from which converting an image to PNG would freeze the interface: about 50 ms.
    static let largeImage = 2_000_000

    /// Converts a large image away from the main thread. Returns false if there is none or `item(from:)` reads it at
    /// once. Otherwise `onReceived` gets its item, or nil when it cannot be converted.
    public static func receiveLargeImage(from pb: NSPasteboard, store: PileStore,
                                         onReceived: @escaping @MainActor (PileItem?) -> Void) -> Bool {
        guard pb.availableType(from: [.fileURL]) == nil, let image = image(in: pb),
              image.representations.contains(where: { $0.pixelsWide * $0.pixelsHigh > largeImage }),
              ownPNG(in: pb) == nil,
              let type = pb.availableType(from: NSImage.imageTypes.map { NSPasteboard.PasteboardType($0) }),
              let data = pb.data(forType: type) else { return false }
        Task {
            onReceived(await Task.detached(priority: .userInitiated) { save(png(from: NSImage(data: data)), store: store) }.value)
        }
        return true
    }

    /// Files the source app only writes once dropped (Mail attachments, photos). Works only while handling a drop.
    /// Returns false if the pasteboard promises none or `item(from:)` reads it better: real files, or web content,
    /// which carries its URL. Otherwise `onReceived` gets each file as it arrives, or nil when the source fails.
    public static func receivePromises(from pb: NSPasteboard, store: PileStore,
                                       onReceived: @escaping @MainActor (FileRef?) -> Void) -> Bool {
        guard pb.availableType(from: [.fileURL, .URL]) == nil,
              let receivers = pb.readObjects(forClasses: [NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver],
              !receivers.isEmpty else { return false }
        return receive(receivers, store: store, onReceived: onReceived)
    }

    /// Apart from the pasteboard so tests can stand in for AppKit, which delivers promises only during a real drag.
    static func receive(_ receivers: [NSFilePromiseReceiver], store: PileStore,
                        onReceived: @escaping @MainActor (FileRef?) -> Void) -> Bool {
        let folder: URL
        do {
            folder = try store.makeReceivedFolder()
        } catch {
            log.error("Cannot create folder for promised files: \(error.localizedDescription, privacy: .public)")
            return false
        }
        // Not the main queue: the reader waits there until the source app has written the file.
        let queue = OperationQueue()
        for receiver in receivers {
            receiver.receivePromisedFiles(atDestination: folder, options: [:], operationQueue: queue) { @Sendable url, error in
                var file: FileRef?
                do {
                    if let error { throw error }
                    file = FileRef(bookmark: try FileReference.bookmark(for: url), path: url.path)
                } catch {
                    log.error("Cannot receive promised file: \(error.localizedDescription, privacy: .public)")
                }
                Task { @MainActor [file] in onReceived(file) }
            }
        }
        return true
    }

    /// Writes items to the pasteboard, all at once: files -> their resolved URLs, text -> String, image -> NSImage of
    /// the PNG. False, leaving the pasteboard alone, if there is nothing to write.
    public static func write(_ items: [(item: PileItem, fileURLs: [URL])], to pb: NSPasteboard, store: PileStore) -> Bool {
        let objects = items.flatMap { item, urls -> [any NSPasteboardWriting] in
            switch item.kind {
            case .text(let s): [s as NSString]
            case .files: urls.map { $0 as NSURL }
            case .image(let name): store.imageURL(named: name).flatMap(NSImage.init(contentsOf:)).map { [$0] } ?? []
            }
        }
        guard !objects.isEmpty else { return false }
        pb.clearContents()
        return pb.writeObjects(objects)
    }

    /// One object per NSDraggingItem: NSURL (each file, or the PNG) or NSString. [] = nothing to drag.
    /// The image is a fresh temporary copy: the stored PNG is deleted when a successful drag-out removes the item.
    public static func pasteboardWriters(for item: PileItem, fileURLs: [URL], store: PileStore) -> [any NSPasteboardWriting] {
        switch item.kind {
        case .text(let s): return [s as NSString]
        case .files: return fileURLs.map { $0 as NSURL }
        case .image(let name):
            guard let source = store.imageURL(named: name) else { return [] }
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            let copy = folder.appendingPathComponent(String(localized: "Image") + ".png")
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try FileManager.default.copyItem(at: source, to: copy)
                return [copy as NSURL]
            } catch {
                log.error("Cannot copy image for drag: \(error.localizedDescription, privacy: .public)")
                return []
            }
        }
    }
}
