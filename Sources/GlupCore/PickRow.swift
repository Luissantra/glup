import Foundation

/// What the open pick row shows, the pile or the files of one of its groups, and which tile is selected.
/// A file inside an open group is shown as an item of its own, so tiles behave the same at both levels.
public struct PickRow: Equatable, Sendable {
    public private(set) var openGroup: UUID?
    private var index = 0
    /// Tiles the user chose, by click or keyboard; empty until then, when only the one at `index` is selected.
    private var chosen: Set<UUID> = []

    public init() {}

    public func tiles(in items: [PileItem]) -> [PileItem] {
        guard let group = items.first(where: { $0.id == openGroup && $0.isGroup }) else { return items }
        return group.files.map { PileItem(id: $0.id, kind: .files([$0])) }
    }

    /// Always within the tiles; 0 when there are none.
    public func selection(in items: [PileItem]) -> Int {
        min(index, max(tiles(in: items).count - 1, 0))
    }

    /// Every selected tile, in the order they are shown.
    public func selectedTiles(in items: [PileItem]) -> [PileItem] {
        let tiles = tiles(in: items), several = tiles.filter { chosen.contains($0.id) }
        return several.isEmpty ? Array(tiles.dropFirst(index).prefix(1)) : several
    }

    /// Selects only that tile.
    public mutating func select(_ i: Int, in items: [PileItem]) {
        let tiles = tiles(in: items)
        index = max(0, min(i, tiles.count - 1))
        chosen = tiles.isEmpty ? [] : [tiles[index].id]
    }

    /// Adds a tile to the selection or takes it out; the last one stays.
    public mutating func toggle(_ id: UUID, in items: [PileItem]) {
        let tiles = tiles(in: items)
        guard let i = tiles.firstIndex(where: { $0.id == id }) else { return }
        if chosen.insert(id).inserted {
            index = i
        } else if chosen.count > 1 {
            chosen.remove(id)
            index = tiles.firstIndex { chosen.contains($0.id) } ?? 0
        }
    }

    public mutating func selectAll(in items: [PileItem]) { chosen = Set(tiles(in: items).map(\.id)) }

    /// False if `id` is not a group of the pile.
    public mutating func open(_ id: UUID, in items: [PileItem]) -> Bool {
        guard items.contains(where: { $0.id == id && $0.isGroup }) else { return false }
        openGroup = id
        (index, chosen) = (0, [])
        return true
    }

    /// Back to the pile with the group selected. False if no group was open.
    public mutating func closeGroup(in items: [PileItem]) -> Bool {
        guard let id = openGroup else { return false }
        openGroup = nil
        (index, chosen) = (items.firstIndex { $0.id == id } ?? 0, [])
        return true
    }

    /// Call after every change of the pile: keeps the same tile selected and leaves a group that is no longer one.
    public mutating func pileChanged(from old: [PileItem], to new: [PileItem]) {
        if let openGroup, !new.contains(where: { $0.id == openGroup && $0.isGroup }) {
            _ = closeGroup(in: new)
            return
        }
        let before = tiles(in: old), i = selection(in: old)
        let selected = before.indices.contains(i) ? before[i].id : nil
        let after = tiles(in: new)
        index = after.firstIndex { $0.id == selected } ?? max(0, min(i, after.count - 1))
        chosen.formIntersection(after.map(\.id))
    }
}
