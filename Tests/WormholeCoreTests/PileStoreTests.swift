import Testing
import Foundation
@testable import WormholeCore

struct PileStoreTests {
    private func makeDir() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("PileStoreTests-\(UUID().uuidString)")
    }

    @Test func roundTrip() throws {
        let dir = makeDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = PileStore(directory: dir)
        let items = [
            PileItem(kind: .file(bookmark: Data([1, 2, 3]), path: "/tmp/a.txt")),
            PileItem(kind: .text("hola")),
            PileItem(kind: .image(fileName: "x.png")),
        ]
        store.save(items)
        #expect(store.load() == items)
    }

    @Test func missingFileLoadsEmpty() {
        let dir = makeDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(PileStore(directory: dir).load().isEmpty)
    }

    @Test func corruptJSONLoadsEmpty() throws {
        let dir = makeDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = PileStore(directory: dir)
        try "{nope".write(to: dir.appendingPathComponent("pile.json"), atomically: true, encoding: .utf8)
        #expect(store.load().isEmpty)
    }

    @Test func saveImageThenDelete() throws {
        let dir = makeDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = PileStore(directory: dir)
        let name = try store.saveImage(Data([9]))
        let url = store.imagesDirectory.appendingPathComponent(name)
        #expect(FileManager.default.fileExists(atPath: url.path))
        store.deleteImage(named: name)
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test func pruneRemovesOrphans() throws {
        let dir = makeDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = PileStore(directory: dir)
        let kept = try store.saveImage(Data([1]))
        let orphan = try store.saveImage(Data([2]))
        store.pruneOrphanImages(keeping: [PileItem(kind: .image(fileName: kept))])
        let fm = FileManager.default
        #expect(fm.fileExists(atPath: store.imagesDirectory.appendingPathComponent(kept).path))
        #expect(!fm.fileExists(atPath: store.imagesDirectory.appendingPathComponent(orphan).path))
    }

    @Test func imageURLRejectsTraversal() {
        let dir = makeDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = PileStore(directory: dir)
        for name in ["", ".", "..", "../x.png", "a/b.png"] { #expect(store.imageURL(named: name) == nil) }
        #expect(store.imageURL(named: "x.png") == store.imagesDirectory.appendingPathComponent("x.png"))
    }

    @Test func deleteImageDotDotKeepsStore() {
        let dir = makeDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = PileStore(directory: dir)
        store.save([])
        store.deleteImage(named: "..")
        #expect(FileManager.default.fileExists(atPath: store.imagesDirectory.path))
        #expect(FileManager.default.fileExists(atPath: dir.appendingPathComponent("pile.json").path))
    }
}
