import Foundation

public enum FileResolution: Equatable {
    case ok(URL)
    case refreshed(URL, Data)
    case missing
}

public enum FileReference {
    public static func bookmark(for url: URL) throws -> Data {
        try url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    public static func resolve(_ bookmark: Data) -> FileResolution {
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &stale) else {
            return .missing
        }
        let path = url.path
        guard FileManager.default.fileExists(atPath: path),
              !url.pathComponents.contains(".Trash") else { return .missing }
        if stale, let fresh = try? self.bookmark(for: url) { return .refreshed(url, fresh) }
        return .ok(url)
    }
}
