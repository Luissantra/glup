import Foundation
import Testing
@testable import WormholeCore

struct PickRowTests {
    private func group(_ paths: String...) -> PileItem {
        PileItem(kind: .files(paths.map { FileRef(bookmark: Data(), path: $0) }))
    }
    private let text = PileItem(kind: .text("t"))

    @Test func openGroupShowsItsFiles() {
        let g = group("/a", "/b"), items = [text, g]
        var row = PickRow()
        #expect(row.tiles(in: items) == items)
        let opened = row.open(g.id, in: items)
        #expect(opened)
        #expect(row.tiles(in: items).map(\.files) == g.files.map { [$0] })
        #expect(row.selection(in: items) == 0)
    }

    @Test func onlyGroupsOpen() {
        let single = group("/a"), items = [text, single]
        var row = PickRow()
        let opened = [row.open(text.id, in: items), row.open(single.id, in: items)]
        #expect(opened == [false, false])
        #expect(row.tiles(in: items) == items)
    }

    @Test func closingSelectsTheGroup() {
        let g = group("/a", "/b"), items = [text, g]
        var row = PickRow()
        let closedNothing = row.closeGroup(in: items)
        _ = row.open(g.id, in: items)
        let closed = row.closeGroup(in: items)
        #expect(!closedNothing && closed)
        #expect(row.tiles(in: items) == items && row.selection(in: items) == 1)
    }

    @Test func groupLeftWithOneFileCloses() {
        let g = group("/a", "/b"), items = [text, g]
        var row = PickRow()
        _ = row.open(g.id, in: items)
        let after = [text, PileItem(id: g.id, kind: .files([g.files[1]]))]
        row.pileChanged(from: items, to: after)
        #expect(row.openGroup == nil && row.selection(in: after) == 1)
    }

    @Test func selectionFollowsItsTile() {
        let g = group("/a"), items = [g, text]
        var row = PickRow()
        row.select(1, in: items)
        row.pileChanged(from: items, to: [group("/new")] + items)
        #expect(row.selection(in: [group("/new")] + items) == 2)
    }

    @Test func removingTheLastTileSelectsThePrevious() {
        let g = group("/a", "/b", "/c"), items = [g]
        var row = PickRow()
        _ = row.open(g.id, in: items)
        row.select(9, in: items)
        #expect(row.selection(in: items) == 2)
        let after = [PileItem(id: g.id, kind: .files(Array(g.files.prefix(2))))]
        row.pileChanged(from: items, to: after)
        #expect(row.selection(in: after) == 1)
        row.pileChanged(from: after, to: [])
        #expect(row.selection(in: []) == 0)
    }
}
