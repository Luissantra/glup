import AppKit
import os

/// Converts between pasteboards (⌘V, drag destination) and pile items.
@MainActor public enum ClipboardBridge {
    private nonisolated static let log = Logger(subsystem: "com.luissantra.Wormhole", category: "ClipboardBridge")

    /// Prioridad: URLs de archivo (todas) > texto con su representación gráfica (Office) > imagen (cualquier tipo
    /// NSImage, guardada como PNG) > texto > enlace. nil = no soportado.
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
        let text = pb.string(forType: .string).flatMap { $0.isEmpty ? nil : $0 }
        // Text next to an image is the real content (the image is its rendering), unless the pasteboard also carries
        // a URL: then it is an image from a web page and the text is just its address.
        if text == nil || pb.availableType(from: [.URL]) != nil, let image = NSImage(pasteboard: pb) {
            guard let tiff = image.tiffRepresentation,
                  let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else {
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
        if let text { return PileItem(kind: .text(text)) }
        let links = (pb.readObjects(forClasses: [NSURL.self]) as? [URL]) ?? []
        return links.isEmpty ? nil : PileItem(kind: .text(links.map(\.absoluteString).joined(separator: "\n")))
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

    /// Escribe un elemento al pasteboard: archivos -> URL resueltas, texto -> String, imagen -> NSImage del PNG.
    public static func write(_ item: PileItem, fileURLs: [URL], to pb: NSPasteboard, store: PileStore) -> Bool {
        switch item.kind {
        case .text(let s):
            pb.clearContents()
            return pb.setString(s, forType: .string)
        case .files:
            guard !fileURLs.isEmpty else { return false }
            pb.clearContents()
            return pb.writeObjects(fileURLs.map { $0 as NSURL })
        case .image(let name):
            guard let url = store.imageURL(named: name), let image = NSImage(contentsOf: url) else { return false }
            pb.clearContents()
            return pb.writeObjects([image])
        }
    }

    /// Un objeto por NSDraggingItem: NSURL (cada archivo, o el PNG) o NSString. [] = nada que arrastrar.
    /// The image is a fresh temporary copy: the stored PNG is deleted when a successful drag-out removes the item.
    public static func pasteboardWriters(for item: PileItem, fileURLs: [URL], store: PileStore) -> [any NSPasteboardWriting] {
        switch item.kind {
        case .text(let s): return [s as NSString]
        case .files: return fileURLs.map { $0 as NSURL }
        case .image(let name):
            guard let source = store.imageURL(named: name) else { return [] }
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            let copy = folder.appendingPathComponent("Imagen.png")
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
