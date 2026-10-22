import Foundation
import os

/// Persists the pile to `pile.json` and keeps pasted/dropped images as PNGs in `Images/`.
/// Holds only immutable URLs, so it is Sendable.
public final class PileStore: PileStoring, Sendable {
    private static let log = Logger(subsystem: "com.luissantra.Wormhole", category: "PileStore")
    private let directory: URL
    private var pileURL: URL { directory.appendingPathComponent("pile.json") }
    public let imagesDirectory: URL

    public init(directory: URL) {
        self.directory = directory
        self.imagesDirectory = directory.appendingPathComponent("Images", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
        } catch {
            Self.log.error("Cannot create store directories: \(error.localizedDescription, privacy: .public)")
        }
    }

    public static func appDefault() -> PileStore {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return PileStore(directory: base.appendingPathComponent("Wormhole"))
    }

    public func load() -> [PileItem] {
        guard FileManager.default.fileExists(atPath: pileURL.path) else { return [] }
        do {
            return try JSONDecoder().decode([PileItem].self, from: Data(contentsOf: pileURL))
        } catch {
            Self.log.error("Cannot load pile: \(error.localizedDescription, privacy: .public)")
            return []
        }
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

    public func pruneOrphanImages(keeping items: [PileItem]) {
        let keep = Set(items.compactMap { item -> String? in
            if case .image(let name) = item.kind { return name }
            return nil
        })
        let files = (try? FileManager.default.contentsOfDirectory(atPath: imagesDirectory.path)) ?? []
        for file in files where !keep.contains(file) { deleteImage(named: file) }
    }
}
