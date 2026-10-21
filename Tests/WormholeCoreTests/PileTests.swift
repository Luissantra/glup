import Foundation
import Testing
@testable import WormholeCore

final class FakeStore: PileStoring {
    var saves = 0
    var deleted: [String] = []
    func save(_ items: [PileItem]) { saves += 1 }
    func deleteImage(named: String) { deleted.append(named) }
}

@MainActor
struct PileTests {
    let store = FakeStore()
    func make(_ items: [PileItem] = []) -> Pile { Pile(items: items, store: store) }
    func text(_ s: String = "t") -> PileItem { PileItem(kind: .text(s)) }
    func file(_ path: String) -> PileItem { PileItem(kind: .file(bookmark: Data(), path: path)) }

    @Test func addPutsNewestFirst() {
        let p = make(); let a = text(), b = text()
        p.add([a]); p.add([b])
        #expect(p.items.map(\.id) == [b.id, a.id])
    }

    @Test func capacityEvictsOldest() {
        let p = make(); let all = (0..<6).map { _ in text() }
        all.forEach { p.add([$0]) }
        #expect(p.items.count == 5)
        #expect(!p.items.contains { $0.id == all[0].id })
    }

    @Test func addingManyKeepsFirstFiveOfBatch() {
        let p = make(); let batch = (0..<7).map { _ in text() }
        p.add(batch)
        #expect(p.items.map(\.id) == batch.prefix(5).map(\.id))
    }

    @Test func sameFileTwiceMovesToFront() {
        let p = make(); let a = file("/x/a"), other = text(), a2 = file("/x/a")
        p.add([a]); p.add([other]); p.add([a2])
        #expect(p.items.map(\.id) == [a2.id, other.id])
    }

    @Test func evictedImageIsDeleted() {
        let img = PileItem(kind: .image(fileName: "x.png"))
        let p = make((0..<4).map { _ in text() } + [img])
        p.add([text()])
        #expect(store.deleted == ["x.png"])
    }

    @Test func removeDeletesImage() {
        let img = PileItem(kind: .image(fileName: "x.png"))
        let p = make([img]); p.remove(id: img.id)
        #expect(p.items.isEmpty); #expect(store.deleted == ["x.png"])
    }

    @Test func removeFileDoesNotDeleteAnything() {
        let f = file("/x/a"); let p = make([f]); p.remove(id: f.id)
        #expect(store.deleted.isEmpty)
    }

    @Test func everyMutationSaves() {
        let f = file("/x/a"); let p = make([f])
        p.add([text()]); #expect(store.saves == 1)
        p.updateBookmark(id: f.id, to: Data([1])); #expect(store.saves == 2)
        p.remove(id: f.id); #expect(store.saves == 3)
    }
}
