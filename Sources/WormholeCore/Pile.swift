import Foundation
import Observation

public protocol PileStoring: AnyObject {
    func save(_ items: [PileItem])
    func deleteImage(named: String)
}

@MainActor @Observable public final class Pile {
    public private(set) var capacity: Int
    public private(set) var items: [PileItem]
    @ObservationIgnored private let store: PileStoring

    public init(items: [PileItem], store: PileStoring, capacity: Int = 5) {
        self.items = items
        self.capacity = capacity
        self.store = store
    }

    /// Puts `item` first and evicts the oldest beyond capacity. A file is in the pile only once: one that enters
    /// again leaves the item it was in. Returns the evicted items.
    @discardableResult public func add(_ item: PileItem) -> [PileItem] {
        let newPaths = Set(item.files.map(\.path))
        let merged = [item] + Self.filterFiles(of: items) { !newPaths.contains($0.path) }
        return keep(merged)
    }

    /// Evicts the oldest beyond the new capacity.
    public func setCapacity(_ capacity: Int) {
        self.capacity = capacity
        if items.count > capacity { keep(items) }
    }

    public func removeAll() {
        items.forEach(deleteImageIfNeeded)
        items = []
        store.save(items)
    }

    /// Leaves in the pile what fits of `all`; returns the rest.
    @discardableResult private func keep(_ all: [PileItem]) -> [PileItem] {
        let evicted = Array(all.dropFirst(capacity))
        evicted.forEach(deleteImageIfNeeded)
        items = Array(all.prefix(capacity))
        store.save(items)
        return evicted
    }

    /// Adds a file that arrives on its own to the item of the entry it belongs to, or starts that item.
    @discardableResult public func add(_ file: FileRef, toEntry id: UUID) -> [PileItem] {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return add(PileItem(id: id, kind: .files([file]))) }
        items[i].kind = .files(items[i].files + [file])
        store.save(items)
        return []
    }

    public func remove(id: UUID) {
        guard let item = items.first(where: { $0.id == id }) else { return }
        items.removeAll { $0.id == id }
        deleteImageIfNeeded(item)
        store.save(items)
    }

    /// Removes files by their own id, from whichever items hold them.
    public func removeFiles(_ ids: Set<UUID>) {
        items = Self.filterFiles(of: items) { !ids.contains($0.id) }
        store.save(items)
    }

    /// `fresh` is keyed by file id.
    public func updateBookmarks(_ fresh: [UUID: Data]) {
        guard !fresh.isEmpty else { return }
        for i in items.indices where !items[i].files.isEmpty {
            items[i].kind = .files(items[i].files.map { file in
                var file = file
                file.bookmark = fresh[file.id] ?? file.bookmark
                return file
            })
        }
        store.save(items)
    }

    /// Keeps only matching files; an item left without files disappears. Text and images are untouched.
    private static func filterFiles(of items: [PileItem], _ keep: (FileRef) -> Bool) -> [PileItem] {
        items.compactMap { item in
            guard case .files(let files) = item.kind else { return item }
            let kept = files.filter(keep)
            return kept.isEmpty ? nil : PileItem(id: item.id, kind: .files(kept))
        }
    }

    private func deleteImageIfNeeded(_ item: PileItem) {
        if case .image(let name) = item.kind { store.deleteImage(named: name) }
    }
}
