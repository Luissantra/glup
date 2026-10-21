import Foundation
import Observation

public protocol PileStoring: AnyObject {
    func save(_ items: [PileItem])
    func deleteImage(named: String)
}

@MainActor @Observable public final class Pile {
    public static let capacity = 5
    public private(set) var items: [PileItem]
    @ObservationIgnored private let store: PileStoring

    public init(items: [PileItem], store: PileStoring) {
        self.items = items
        self.store = store
    }

    public func add(_ newItems: [PileItem]) {
        var merged = newItems
        let newPaths = Set(newItems.compactMap(Self.path))
        // Existing items that are replaced by a same-path file are dropped (no image there, nothing to delete).
        merged += items.filter { Self.path($0).map { !newPaths.contains($0) } ?? true }
        for evicted in merged.dropFirst(Self.capacity) { deleteImageIfNeeded(evicted) }
        items = Array(merged.prefix(Self.capacity))
        store.save(items)
    }

    public func remove(id: UUID) {
        guard let item = items.first(where: { $0.id == id }) else { return }
        items.removeAll { $0.id == id }
        deleteImageIfNeeded(item)
        store.save(items)
    }

    public func updateBookmark(id: UUID, to bookmark: Data) {
        guard let i = items.firstIndex(where: { $0.id == id }),
              case .file(_, let path) = items[i].kind else { return }
        items[i].kind = .file(bookmark: bookmark, path: path)
        store.save(items)
    }

    private static func path(_ item: PileItem) -> String? {
        if case .file(_, let path) = item.kind { path } else { nil }
    }

    private func deleteImageIfNeeded(_ item: PileItem) {
        if case .image(let name) = item.kind { store.deleteImage(named: name) }
    }
}
