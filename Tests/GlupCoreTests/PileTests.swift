import Foundation
import Testing
@testable import GlupCore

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
    func ref(_ path: String) -> FileRef { FileRef(bookmark: Data(), path: path) }
    func group(_ paths: String...) -> PileItem { PileItem(kind: .files(paths.map(ref))) }
    func file(_ path: String) -> PileItem { group(path) }

    @Test func addPutsNewestFirst() {
        let p = make(); let a = text(), b = text()
        p.add(a); p.add(b)
        #expect(p.items.map(\.id) == [b.id, a.id])
    }

    @Test func capacityEvictsOldest() {
        let p = make(); let all = (0..<6).map { _ in text() }
        all.forEach { p.add($0) }
        #expect(p.items.count == 5)
        #expect(!p.items.contains { $0.id == all[0].id })
    }

    @Test func sameFileTwiceMovesToFront() {
        let p = make(); let a = file("/x/a"), other = text(), a2 = file("/x/a")
        p.add(a); p.add(other); p.add(a2)
        #expect(p.items.map(\.id) == [a2.id, other.id])
    }


    @Test func loweringCapacityEvictsOldestAndTheirImages() {
        let img = PileItem(kind: .image(fileName: "x.png")), kept = (0..<5).map { _ in text() }
        let p = Pile(items: kept + [text(), img], store: store, capacity: 10)
        p.setCapacity(5)
        #expect(p.items == kept && store.deleted == ["x.png"] && store.saves == 1)
        p.setCapacity(10); p.add(text())
        #expect(p.items.count == 6)
    }




    @Test func everyMutationSaves() {
        let f = file("/x/a"); let p = make([f])
        p.add(text()); #expect(store.saves == 1)
        p.updateBookmarks([f.files[0].id: Data([1])]); #expect(store.saves == 2)
        p.remove(id: f.id); #expect(store.saves == 3)
    }

    @Test func groupTakesOneSlot() {
        let oldest = text(), p = make((0..<4).map { _ in text() } + [oldest])
        let g = group("/1", "/2", "/3", "/4", "/5", "/6", "/7", "/8")
        p.add(g)
        #expect(p.items.count == 5 && p.items[0] == g)
        #expect(!p.items.contains(oldest))
    }

    @Test func readdedFileLeavesItsGroup() {
        let g = group("/a", "/b"), single = file("/c"), p = make([g, single])
        let again = group("/a", "/c")
        p.add(again)
        #expect(p.items.map(\.id) == [again.id, g.id])
        #expect(p.items[1].files.map(\.path) == ["/b"])
        #expect(!p.items[1].isGroup)
    }

    @Test func removingSomeFilesKeepsTheRest() {
        let g = group("/a", "/b", "/c"), p = make([g])
        p.removeFiles([g.files[0].id, g.files[2].id])
        #expect(p.items.map(\.files) == [[g.files[1]]])
        #expect(store.saves == 1)
    }

    @Test func removingEveryFileRemovesTheItem() {
        let g = group("/a", "/b"), t = text(), p = make([g, t])
        p.removeFiles(Set(g.files.map(\.id)))
        #expect(p.items == [t])
    }

    @Test func promisedFilesJoinTheirEntry() {
        let entry = UUID(), t = text(), p = make()
        p.add(ref("/a"), toEntry: entry); p.add(t); p.add(ref("/b"), toEntry: entry)
        #expect(p.items.map(\.id) == [t.id, entry])
        #expect(p.items[1].files.map(\.path) == ["/a", "/b"])
    }

    @Test func lateFileOfAGoneEntryStartsANewItem() {
        let entry = UUID(), p = make()
        p.add(ref("/a"), toEntry: entry); p.remove(id: entry); p.add(ref("/b"), toEntry: entry)
        #expect(p.items.map { $0.files.map(\.path) } == [["/b"]])
    }

    @Test func readdingAFileToAFullPileEvictsNothing() {
        let last = file("/a"), p = make((0..<4).map { _ in text() } + [last])
        #expect(p.add(file("/a")).isEmpty)
        let oldest = p.items[4]
        #expect(p.add(text()) == [oldest])
    }

    @Test func undoAndRedoWalkTheSteps() {
        let kept = (0..<5).map { _ in text() }, p = make(kept), new = text()
        p.add(new)
        p.edit { p.remove(id: new.id); p.remove(id: kept[0].id) }
        p.undo()
        #expect(p.items == [new] + kept.dropLast())
        p.undo()
        #expect(p.items == kept && !p.canUndo)
        p.redo()
        #expect(p.items == [new] + kept.dropLast() && p.canRedo)
        p.removeAll()
        #expect(!p.canRedo)
    }

    @Test func imageIsDeletedOnceItCannotBeUndone() {
        let p = make([PileItem(kind: .image(fileName: "x.png"))])
        p.removeAll()
        for _ in 1..<Pile.historyLimit { p.add(text()) }
        #expect(store.deleted.isEmpty)
        p.add(text())
        #expect(store.deleted == ["x.png"])
    }

    @Test func screenshotsShareASlot() {
        let mine = text(), p = make([mine])
        p.addScreenshot(ref("/1"), joining: false)
        p.addScreenshot(ref("/2"), joining: true)
        #expect(p.items.map { $0.files.map(\.path) } == [["/2", "/1"], []])
        p.addScreenshot(ref("/3"), joining: false)
        #expect(p.items.map { $0.files.map(\.path) } == [["/3"], []])
    }
}
