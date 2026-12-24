import Foundation

/// Tells the screenshots and screen recordings macOS saves in a folder from everything else that changes in it.
public struct ScreenshotFolder: Sendable {
    private struct Entry: Hashable { var name: String; var inode: UInt64 }

    private let url: URL
    private var known: Set<Entry>
    /// A new screenshot was just written; an old one moved here was not.
    private static let maxAge: TimeInterval = 120

    /// What is already in the folder is not new.
    public init(url: URL) {
        self.url = url
        known = Self.entries(of: url)
    }

    /// The screenshots that appeared since the last call, oldest first. One that is renamed or edited is not new.
    public mutating func newScreenshots(now: Date = .now) -> [URL] {
        let current = Self.entries(of: url)
        let names = Set(known.map(\.name)), inodes = Set(known.map(\.inode))
        let new = current.filter { !names.contains($0.name) && !inodes.contains($0.inode) }
        known = current
        return new.compactMap { entry -> (URL, Date)? in
            let file = url.appendingPathComponent(entry.name)
            guard Self.isScreenshot(file),
                  let written = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
                  now.timeIntervalSince(written) < Self.maxAge else { return nil }
            return (file, written)
        }
        .sorted { $0.1 < $1.1 }.map(\.0)
    }

    /// Hidden files are left out: macOS writes each screenshot under a hidden name first.
    private static func entries(of url: URL) -> Set<Entry> {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
        return Set(names.filter { !$0.hasPrefix(".") }.compactMap { name in
            var info = stat()
            guard lstat(url.appendingPathComponent(name).path, &info) == 0 else { return nil }
            return Entry(name: name, inode: info.st_ino)
        })
    }

    static let mark = "com.apple.metadata:kMDItemIsScreenCapture"

    private static func isScreenshot(_ url: URL) -> Bool { getxattr(url.path, mark, nil, 0, 0, 0) >= 0 }
}
