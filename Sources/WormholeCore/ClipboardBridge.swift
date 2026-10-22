import AppKit
import os

/// Converts between pasteboards (⌘V, drag destination) and pile items.
@MainActor public enum ClipboardBridge {
    private static let log = Logger(subsystem: "com.luissantra.Wormhole", category: "ClipboardBridge")

    /// Prioridad: URLs de archivo (todas) > imagen (cualquier tipo NSImage, guardada como PNG) > texto. [] = no soportado.
    public static func items(from pb: NSPasteboard, store: PileStore) -> [PileItem] {
        let urls = (pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        if !urls.isEmpty {
            return urls.compactMap { url in
                do {
                    return PileItem(kind: .file(bookmark: try FileReference.bookmark(for: url), path: url.path))
                } catch {
                    log.error("Cannot bookmark \(url.path, privacy: .private): \(error.localizedDescription, privacy: .public)")
                    return nil
                }
            }
        }
        if let image = NSImage(pasteboard: pb) {
            guard let tiff = image.tiffRepresentation,
                  let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else {
                log.error("Cannot encode pasteboard image as PNG")
                return []
            }
            do {
                return [PileItem(kind: .image(fileName: try store.saveImage(png)))]
            } catch {
                log.error("Cannot save image: \(error.localizedDescription, privacy: .public)")
                return []
            }
        }
        if let text = pb.string(forType: .string), !text.isEmpty { return [PileItem(kind: .text(text))] }
        return []
    }

    /// Escribe un elemento al pasteboard: archivo -> URL resuelta, texto -> String, imagen -> NSImage del PNG.
    public static func write(_ item: PileItem, fileURL: URL?, to pb: NSPasteboard, store: PileStore) -> Bool {
        switch item.kind {
        case .text(let s):
            pb.clearContents()
            return pb.setString(s, forType: .string)
        case .file:
            guard let fileURL else { return false }
            pb.clearContents()
            return pb.writeObjects([fileURL as NSURL])
        case .image(let name):
            guard let url = store.imageURL(named: name), let image = NSImage(contentsOf: url) else { return false }
            pb.clearContents()
            return pb.writeObjects([image])
        }
    }

    /// Objeto para NSDraggingItem: NSURL (archivo o PNG) o NSString.
    /// The image is a fresh temporary copy: the stored PNG is deleted when a successful drag-out removes the item.
    public static func pasteboardWriter(for item: PileItem, fileURL: URL?, store: PileStore) -> NSPasteboardWriting? {
        switch item.kind {
        case .text(let s): return s as NSString
        case .file: return fileURL.map { $0 as NSURL }
        case .image(let name):
            guard let source = store.imageURL(named: name) else { return nil }
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            let copy = folder.appendingPathComponent("Imagen.png")
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try FileManager.default.copyItem(at: source, to: copy)
                return copy as NSURL
            } catch {
                log.error("Cannot copy image for drag: \(error.localizedDescription, privacy: .public)")
                return nil
            }
        }
    }
}
