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
            PileItem(kind: .files([FileRef(bookmark: Data([1, 2, 3]), path: "/tmp/a.txt"), FileRef(bookmark: Data([4]), path: "/tmp/b.txt")])),
            PileItem(kind: .text("hola")),
            PileItem(kind: .image(fileName: "x.png")),
        ]
        store.save(items)
        #expect(store.load() == items)
    }

    /// Literal pile.json of the version before groups, one file per item.
    @Test func loadsPileSavedBeforeGroups() throws {
        let dir = makeDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = PileStore(directory: dir)
        let ids = (0..<3).map { _ in UUID() }
        try Data("""
            [{"id":"\(ids[0])","kind":{"file":{"bookmark":"AQID","path":"/tmp/a.txt"}}},
             {"id":"\(ids[1])","kind":{"text":{"_0":"hola"}}},
             {"id":"\(ids[2])","kind":{"image":{"fileName":"x.png"}}}]
            """.utf8).write(to: dir.appendingPathComponent("pile.json"))
        let items = store.load()
        #expect(items.map(\.id) == ids)
        #expect(items.first?.files.map(\.path) == ["/tmp/a.txt"])
        #expect(items.first?.files.map(\.bookmark) == [Data([1, 2, 3])])
        #expect(items.dropFirst().map(\.kind) == [.text("hola"), .image(fileName: "x.png")])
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

    /// A launch loads and later saves: neither may destroy what an unreadable pile still referred to.
    @Test func corruptJSONIsSetAsideWithItsImages() throws {
        let dir = makeDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = PileStore(directory: dir)
        let name = try store.saveImage(Data([7]))
        try Data("{nope".utf8).write(to: dir.appendingPathComponent("pile.json"))

        #expect(store.load().isEmpty)
        store.save([])

        let folders = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        let damaged = try #require(folders.first { $0.lastPathComponent.hasPrefix("Damaged-") })
        #expect(try Data(contentsOf: damaged.appendingPathComponent("pile.json")) == Data("{nope".utf8))
        #expect(try Data(contentsOf: damaged.appendingPathComponent("Images/\(name)")) == Data([7]))
        // The store keeps working from a clean start.
        let fresh = try store.saveImage(Data([8]))
        #expect(FileManager.default.fileExists(atPath: store.imagesDirectory.appendingPathComponent(fresh).path))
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

    @Test func loadRemovesOrphans() throws {
        let dir = makeDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = PileStore(directory: dir)
        let kept = try store.saveImage(Data([1]))
        let orphan = try store.saveImage(Data([2]))
        store.save([PileItem(kind: .image(fileName: kept))])
        #expect(store.load().count == 1)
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
