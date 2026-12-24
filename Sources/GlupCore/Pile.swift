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

    /// The pile before each of the last steps, and after each undone one. In memory only: quitting forgets them.
    private var past: [[PileItem]] = []
    private var future: [[PileItem]] = []
    static let historyLimit = 20
    @ObservationIgnored private var isEditing = false
    /// Stored images of the pile and its history; one that leaves both is deleted.
    @ObservationIgnored private var images: Set<String>

    public init(items: [PileItem], store: PileStoring, capacity: Int = 5) {
        self.items = items
        self.capacity = capacity
        self.store = store
        images = Self.images(in: items)
    }

    // MARK: History

    public var canUndo: Bool { !past.isEmpty }
    public var canRedo: Bool { !future.isEmpty }

    /// Makes every change inside it a single step to undo.
    public func edit(_ change: () -> Void) {
        guard !isEditing else { return change() }
        isEditing = true
        let before = items
        change()
        isEditing = false
        guard items != before else { return }
        past = (past + [before]).suffix(Self.historyLimit)
        future = []
        commit()
    }

    public func undo() {
        guard let previous = past.popLast() else { return }
        future.append(items)
        items = previous
        commit()
    }

    public func redo() {
        guard let next = future.popLast() else { return }
        past.append(items)
        items = next
        commit()
    }

    private func commit() {
        store.save(items)
        let needed = Self.images(in: items + past.joined() + future.joined())
        images.subtracting(needed).forEach(store.deleteImage)
        images = needed
    }

    private static func images(in items: [PileItem]) -> Set<String> {
        Set(items.compactMap { if case .image(let name) = $0.kind { name } else { nil } })
    }

    // MARK: Changes

    /// Puts `item` first and evicts the oldest beyond capacity. A file is in the pile only once: one that enters
    /// again leaves the item it was in. Returns the evicted items.
    @discardableResult public func add(_ item: PileItem) -> [PileItem] {
        let newPaths = Set(item.files.map(\.path))
        return keep([item] + Self.filterFiles(of: items) { !newPaths.contains($0.path) })
    }

    /// Screenshots share one slot: this one joins those already there, or takes their place.
    @discardableResult public func addScreenshot(_ file: FileRef, joining: Bool) -> [PileItem] {
        let old = items.first { $0.isScreenshot }
        var item = PileItem(kind: .files([file] + (joining ? old?.files ?? [] : [])))
        item.isScreenshot = true
        var evicted: [PileItem] = []
        edit {
            items.removeAll { $0.id == old?.id }
            evicted = add(item)
        }
        return evicted
    }

    /// Evicts the oldest beyond the new capacity. Lowering it forgets the history, which could hold more than fits.
    public func setCapacity(_ capacity: Int) {
        let isLower = capacity < self.capacity
        self.capacity = capacity
        guard isLower else { return }
        isEditing = true  // not a step
        keep(items)
        isEditing = false
        forgetHistory()
    }

    public func forgetHistory() {
        (past, future) = ([], [])
        commit()
    }

    public func removeAll() { edit { items = [] } }

    /// Leaves in the pile what fits of `all`; returns the rest.
    @discardableResult private func keep(_ all: [PileItem]) -> [PileItem] {
        edit { items = Array(all.prefix(capacity)) }
        return Array(all.dropFirst(capacity))
    }

    /// Adds a file that arrives on its own to the item of the entry it belongs to, or starts that item.
    @discardableResult public func add(_ file: FileRef, toEntry id: UUID) -> [PileItem] {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return add(PileItem(id: id, kind: .files([file]))) }
        // Part of the step that started the item.
        items[i].kind = .files(items[i].files + [file])
        future = []
        commit()
        return []
    }

    public func remove(id: UUID) {
        edit { items.removeAll { $0.id == id } }
    }

    /// Removes files by their own id, from whichever items hold them.
    public func removeFiles(_ ids: Set<UUID>) {
        edit { items = Self.filterFiles(of: items) { !ids.contains($0.id) } }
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
            var item = item
            item.kind = .files(files.filter(keep))
            return item.files.isEmpty ? nil : item
        }
    }
}
