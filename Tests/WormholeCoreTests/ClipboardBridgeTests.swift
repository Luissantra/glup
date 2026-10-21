import AppKit
import Testing
@testable import WormholeCore

@MainActor
@Suite struct ClipboardBridgeTests {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("wh-cb-\(UUID())", isDirectory: true)
    let store: PileStore
    let pb = NSPasteboard(name: .init("wormhole-test-\(UUID())"))

    init() throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        store = PileStore(directory: dir)
    }

    private func tmpFile(_ name: String) throws -> URL {
        let url = dir.appendingPathComponent(name)
        try Data("x".utf8).write(to: url)
        return url
    }

    private func paths(_ items: [PileItem]) -> [String] {
        items.compactMap { if case .file(_, let p) = $0.kind { p } else { nil } }
    }

    @Test func readsMultipleFiles() throws {
        let a = try tmpFile("a.txt"), b = try tmpFile("b.txt")
        pb.clearContents(); pb.writeObjects([a as NSURL, b as NSURL])
        let items = ClipboardBridge.items(from: pb, store: store)
        #expect(paths(items) == [a.path, b.path])
        pb.releaseGlobally()
    }

    @Test func readsFolderAsFile() throws {
        let folder = dir.appendingPathComponent("folder", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        pb.clearContents(); pb.writeObjects([folder as NSURL])
        #expect(paths(ClipboardBridge.items(from: pb, store: store)) == [folder.path])
        pb.releaseGlobally()
    }

    @Test func filesWinOverText() throws {
        let a = try tmpFile("a.txt")
        pb.clearContents(); pb.writeObjects([a as NSURL]); pb.setString("hola", forType: .string)
        let items = ClipboardBridge.items(from: pb, store: store)
        #expect(items.count == 1 && paths(items) == [a.path])
        pb.releaseGlobally()
    }

    @Test func readsImageAsPNG() throws {
        let image = NSImage(size: NSSize(width: 10, height: 10), flipped: false) { rect in
            NSColor.red.setFill(); rect.fill(); return true
        }
        pb.clearContents(); pb.writeObjects([image])
        let items = ClipboardBridge.items(from: pb, store: store)
        #expect(items.count == 1)
        guard case .image(let name) = items.first?.kind else { Issue.record("not an image"); return }
        #expect(FileManager.default.fileExists(atPath: store.imagesDirectory.appendingPathComponent(name).path))
        pb.releaseGlobally()
    }

    @Test func readsText() {
        pb.clearContents(); pb.setString("hola", forType: .string)
        #expect(ClipboardBridge.items(from: pb, store: store).map(\.kind) == [.text("hola")])
        pb.releaseGlobally()
    }

    @Test func unsupportedIsEmpty() {
        let type = NSPasteboard.PasteboardType("com.example.x")
        pb.clearContents(); pb.setData(Data("x".utf8), forType: type)
        #expect(ClipboardBridge.items(from: pb, store: store).isEmpty)
        pb.releaseGlobally()
    }

    @Test func writeTextRoundTrips() {
        #expect(ClipboardBridge.write(PileItem(kind: .text("hola")), fileURL: nil, to: pb, store: store))
        #expect(pb.string(forType: .string) == "hola")
        pb.releaseGlobally()
    }

    @Test func writeFileRoundTrips() throws {
        let a = try tmpFile("a.txt")
        let item = PileItem(kind: .file(bookmark: try FileReference.bookmark(for: a), path: a.path))
        #expect(ClipboardBridge.write(item, fileURL: a, to: pb, store: store))
        let urls = pb.readObjects(forClasses: [NSURL.self]) as? [URL]
        #expect(urls?.map(\.path).contains(a.path) == true)
        pb.releaseGlobally()
    }

    @Test func imageWriterIsATempCopy() throws {
        let png = Data([0x89, 0x50, 0x4E, 0x47, 1, 2, 3])
        let name = try store.saveImage(png)
        let stored = store.imagesDirectory.appendingPathComponent(name)
        let writer = ClipboardBridge.pasteboardWriter(for: PileItem(kind: .image(fileName: name)), fileURL: nil, store: store)
        let url = try #require((writer as? NSURL) as URL?)
        #expect(url != stored)
        #expect(url.lastPathComponent == "Imagen.png")
        #expect(try Data(contentsOf: url) == png)
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }
}
