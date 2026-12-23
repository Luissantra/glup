import Foundation

public enum FileResolution: Equatable, Sendable {
    case ok(URL)
    case refreshed(URL, Data)
    case missing

    /// Where the file is; nil if missing.
    public var url: URL? {
        switch self {
        case .ok(let url), .refreshed(let url, _): url
        case .missing: nil
        }
    }
}

public enum FileReference {
    public static func bookmark(for url: URL) throws -> Data {
        try url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    public static func resolve(_ bookmark: Data) -> FileResolution {
        var stale = false
        // Never mounts a network or external volume just to resolve: an unmounted volume reads as missing.
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: [.withSecurityScope, .withoutMounting],
                                 relativeTo: nil, bookmarkDataIsStale: &stale) else {
            return .missing
        }
        let path = url.path
        guard FileManager.default.fileExists(atPath: path),
              !url.pathComponents.contains(".Trash") else { return .missing }
        if stale {
            // Re-bookmarking a security-scoped file needs its scope open.
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let fresh = try? self.bookmark(for: url) { return .refreshed(url, fresh) }
        }
        return .ok(url)
    }
}
