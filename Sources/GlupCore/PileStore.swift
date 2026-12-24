import Foundation
import os

/// Persists the pile to `pile.json`, keeps pasted/dropped images as PNGs in `Images/` and files received from other
/// apps, which have no original on disk, in `Received/`.
/// Holds only immutable URLs, so it is Sendable.
public final class PileStore: PileStoring, Sendable {
    private static let log = Logger(subsystem: "com.luissantra.Glup", category: "PileStore")
    private let directory: URL
    private var pileURL: URL { directory.appendingPathComponent("pile.json") }
    public let imagesDirectory: URL
    private var receivedDirectory: URL { directory.appendingPathComponent("Received", isDirectory: true) }

    public init(directory: URL) {
        self.directory = directory
        self.imagesDirectory = directory.appendingPathComponent("Images", isDirectory: true)
        createDirectories()
    }

    private func createDirectories() {
        do {
            try FileManager.default.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
        } catch {
            Self.log.error("Cannot create store directories: \(error.localizedDescription, privacy: .public)")
        }
    }

    public static func appDefault() -> PileStore {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return PileStore(directory: base.appendingPathComponent("Glup"))
    }

    /// False until the first launch saves one.
    public var hasSavedPile: Bool { FileManager.default.fileExists(atPath: pileURL.path) }

    /// The saved pile. Clears leftovers no item refers to, but only after a good read: an unreadable pile says
    /// nothing about what is still needed, so it is set aside whole instead.
    public func load() -> [PileItem] {
        guard hasSavedPile else { return [] }
        do {
            let items = try Self.decode(Data(contentsOf: pileURL))
            pruneOrphans(keeping: items)
            return items
        } catch {
            Self.log.error("Cannot load pile: \(error.localizedDescription, privacy: .public)")
            setAsideDamagedPile()
            return []
        }
    }

    private static func decode(_ data: Data) throws -> [PileItem] {
        do {
            return try JSONDecoder().decode([PileItem].self, from: data)
        } catch {
            guard let legacy = try? JSONDecoder().decode([LegacyItem].self, from: data) else { throw error }
            return legacy.map(\.item)
        }
    }

    /// An item as saved before groups existed: one file each.
    private struct LegacyItem: Decodable {
        enum Kind: Decodable {
            case file(bookmark: Data, path: String)
            case text(String)
            case image(fileName: String)
        }

        let id: UUID
        let kind: Kind

        var item: PileItem {
            switch kind {
            case .file(let bookmark, let path): PileItem(id: id, kind: .files([FileRef(bookmark: bookmark, path: path)]))
            case .text(let text): PileItem(id: id, kind: .text(text))
            case .image(let name): PileItem(id: id, kind: .image(fileName: name))
            }
        }
    }

    /// Moves everything stored to `Damaged-<id>/`, so the next save cannot overwrite it and it can be recovered by hand.
    private func setAsideDamagedPile() {
        let fm = FileManager.default
        let damaged = directory.appendingPathComponent("Damaged-\(UUID().uuidString)", isDirectory: true)
        do {
            try fm.createDirectory(at: damaged, withIntermediateDirectories: true)
            for source in [pileURL, imagesDirectory, receivedDirectory] where fm.fileExists(atPath: source.path) {
                try fm.moveItem(at: source, to: damaged.appendingPathComponent(source.lastPathComponent))
            }
            Self.log.error("Damaged pile set aside in \(damaged.lastPathComponent, privacy: .public)")
        } catch {
            Self.log.error("Cannot set aside damaged pile: \(error.localizedDescription, privacy: .public)")
        }
        createDirectories()
    }

    public func save(_ items: [PileItem]) {
        do {
            try JSONEncoder().encode(items).write(to: pileURL, options: .atomic)
        } catch {
            Self.log.error("Cannot save pile: \(error.localizedDescription, privacy: .public)")
        }
    }

    public func saveImage(_ png: Data) throws -> String {
        let name = "\(UUID().uuidString).png"
        try png.write(to: imagesDirectory.appendingPathComponent(name), options: .atomic)
        return name
    }

    /// URL of a stored image; nil for any name that is not a plain file name (path traversal from a tampered pile.json).
    public func imageURL(named name: String) -> URL? {
        guard name == (name as NSString).lastPathComponent, !["", ".", ".."].contains(name) else { return nil }
        return imagesDirectory.appendingPathComponent(name)
    }

    public func deleteImage(named name: String) {
        guard let url = imageURL(named: name) else {
            Self.log.error("Refusing to delete invalid image name")
            return
        }
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            Self.log.error("Cannot delete image: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// A new folder for the files of one drop, or for the copy of an image that leaves, so equal names never collide.
    /// ponytail: cleared at the next launch, not when an item leaves the pile, because the app it was dropped on may
    /// still be reading it; clear on discard too if disk use matters.
    func makeReceivedFolder() throws -> URL {
        let folder = receivedDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func pruneOrphans(keeping items: [PileItem]) {
        let keep = Set(items.compactMap { item -> String? in
            if case .image(let name) = item.kind { return name }
            return nil
        })
        let files = (try? FileManager.default.contentsOfDirectory(atPath: imagesDirectory.path)) ?? []
        for file in files where !keep.contains(file) { deleteImage(named: file) }

        let paths = items.flatMap(\.files).map(\.path)
        let folders = (try? FileManager.default.contentsOfDirectory(at: receivedDirectory, includingPropertiesForKeys: nil)) ?? []
        for folder in folders where !paths.contains(where: { $0.contains("/\(folder.lastPathComponent)/") }) {
            do {
                try FileManager.default.removeItem(at: folder)
            } catch {
                Self.log.error("Cannot delete received files: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}
