import AppKit
import Testing
@testable import GlupCore

@MainActor
@Suite struct ClipboardBridgeTests {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("wh-cb-\(UUID())", isDirectory: true)
    let store: PileStore
    let pb = NSPasteboard(name: .init("glup-test-\(UUID())"))

    init() throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        store = PileStore(directory: dir)
    }

    private func tmpFile(_ name: String) throws -> URL {
        let url = dir.appendingPathComponent(name)
        try Data("x".utf8).write(to: url)
        return url
    }

    private func paths(_ item: PileItem?) -> [String] { item?.files.map(\.path) ?? [] }

    @Test func filesDroppedTogetherAreOneItem() throws {
        let files = try (0..<8).map { try tmpFile("\($0).txt") }
        pb.clearContents(); pb.writeObjects(files.map { $0 as NSURL })
        #expect(paths(ClipboardBridge.item(from: pb, store: store)) == files.map(\.path))
        pb.releaseGlobally()
    }

    @Test func sameFileTwiceInOneDropCountsOnce() throws {
        let a = try tmpFile("a.txt")
        pb.clearContents(); pb.writeObjects([a as NSURL, a as NSURL])
        #expect(paths(ClipboardBridge.item(from: pb, store: store)) == [a.path])
        pb.releaseGlobally()
    }

    @Test func readsFolderAsFile() throws {
        let folder = dir.appendingPathComponent("folder", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        pb.clearContents(); pb.writeObjects([folder as NSURL])
        #expect(paths(ClipboardBridge.item(from: pb, store: store)) == [folder.path])
        pb.releaseGlobally()
    }

    @Test func filesWinOverText() throws {
        let a = try tmpFile("a.txt")
        pb.clearContents(); pb.writeObjects([a as NSURL]); pb.setString("hola", forType: .string)
        #expect(paths(ClipboardBridge.item(from: pb, store: store)) == [a.path])
        pb.releaseGlobally()
    }

    @Test func readsImageAsPNG() throws {
        let image = NSImage(size: NSSize(width: 10, height: 10), flipped: false) { rect in
            NSColor.red.setFill(); rect.fill(); return true
        }
        pb.clearContents(); pb.writeObjects([image])
        guard case .image(let name) = ClipboardBridge.item(from: pb, store: store)?.kind else { Issue.record("not an image"); return }
        #expect(FileManager.default.fileExists(atPath: store.imagesDirectory.appendingPathComponent(name).path))
        pb.releaseGlobally()
    }

    @Test func largeImageArrivesConverted() async throws {
        let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 2000, pixelsHigh: 1500, bitsPerSample: 8,
                                                samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        pb.clearContents(); pb.setData(rep.tiffRepresentation, forType: .tiff)
        let item = await withCheckedContinuation { done in
            if !ClipboardBridge.receiveLargeImage(from: pb, store: store, onReceived: { done.resume(returning: $0) }) {
                done.resume(returning: nil)
            }
        }
        guard case .image(let name) = item?.kind else { Issue.record("not an image"); return }
        let saved = NSBitmapImageRep(data: try Data(contentsOf: store.imagesDirectory.appendingPathComponent(name)))
        #expect(saved?.pixelsWide == 2000)

        // With a PNG at hand there is nothing to convert: it is stored as it came.
        let png = try #require(rep.representation(using: .png, properties: [:]))
        pb.clearContents(); pb.setData(png, forType: .png)
        #expect(!ClipboardBridge.receiveLargeImage(from: pb, store: store) { _ in })
        guard case .image(let own) = ClipboardBridge.item(from: pb, store: store)?.kind else { Issue.record("not an image"); return }
        #expect(try Data(contentsOf: store.imagesDirectory.appendingPathComponent(own)) == png)
        pb.releaseGlobally()
    }

    @Test func readsText() {
        pb.clearContents(); pb.setString("hola", forType: .string)
        #expect(ClipboardBridge.item(from: pb, store: store)?.kind == .text("hola"))
        pb.releaseGlobally()
    }

    /// Office apps put a PDF or bitmap rendering next to the copied text.
    @Test func textWinsOverItsRendering() {
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 50, height: 20))
        pb.clearContents()
        pb.setString("hola", forType: .string)
        pb.setData(view.dataWithPDF(inside: view.bounds), forType: .pdf)
        #expect(ClipboardBridge.item(from: pb, store: store)?.kind == .text("hola"))
        pb.releaseGlobally()
    }

    /// Browsers put the image's address, also as text, next to a dragged or copied image.
    @Test func imageWinsOverItsAddress() {
        let image = NSImage(size: NSSize(width: 10, height: 10), flipped: false) { rect in
            NSColor.red.setFill(); rect.fill(); return true
        }
        pb.clearContents()
        pb.setData(image.tiffRepresentation, forType: .tiff)
        pb.setString("https://example.com/a.png", forType: .URL)
        pb.setString("https://example.com/a.png", forType: .string)
        guard case .image = ClipboardBridge.item(from: pb, store: store)?.kind else { Issue.record("not an image"); return }
        pb.releaseGlobally()
    }

    @Test func readsLinkWithoutTextAsText() {
        pb.clearContents(); pb.setString("https://example.com/a?b=1", forType: .URL)
        #expect(ClipboardBridge.item(from: pb, store: store)?.kind == .text("https://example.com/a?b=1"))
        pb.releaseGlobally()
    }

    @Test func unsupportedIsEmpty() {
        let type = NSPasteboard.PasteboardType("com.example.x")
        pb.clearContents(); pb.setData(Data("x".utf8), forType: type)
        #expect(ClipboardBridge.item(from: pb, store: store) == nil)
        pb.releaseGlobally()
    }

    @Test func writeTextRoundTrips() {
        #expect(ClipboardBridge.write([(PileItem(kind: .text("hola")), [])], to: pb, store: store))
        #expect(pb.string(forType: .string) == "hola")
        pb.releaseGlobally()
    }

    @Test func writesEveryFileOfAGroup() throws {
        let files = try [tmpFile("a.txt"), tmpFile("b.txt")]
        let item = PileItem(kind: .files(files.map { FileRef(bookmark: Data(), path: $0.path) }))
        #expect(ClipboardBridge.write([(item, files)], to: pb, store: store))
        let urls = pb.readObjects(forClasses: [NSURL.self]) as? [URL]
        #expect(urls?.map(\.path) == files.map(\.path))
        #expect(ClipboardBridge.pasteboardWriters(for: item, fileURLs: files, store: store).count == 2)
        #expect(!ClipboardBridge.write([(item, [])], to: pb, store: store))
        pb.releaseGlobally()
    }

    @Test func imageWriterIsATempCopy() throws {
        let png = Data([0x89, 0x50, 0x4E, 0x47, 1, 2, 3])
        let name = try store.saveImage(png)
        let stored = store.imagesDirectory.appendingPathComponent(name)
        let writer = ClipboardBridge.pasteboardWriters(for: PileItem(kind: .image(fileName: name)), fileURLs: [], store: store).first
        let url = try #require((writer as? NSURL) as URL?)
        #expect(url != stored)
        #expect(url.lastPathComponent == "Image.png")
        #expect(try Data(contentsOf: url) == png)
        // The next launch clears it.
        store.save([])
        _ = store.load()
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }
}
