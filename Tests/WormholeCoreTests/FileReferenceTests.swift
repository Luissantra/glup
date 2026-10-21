import Foundation
import Testing
@testable import WormholeCore

struct FileReferenceTests {
    private func makeDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("wh-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test func bookmarkResolvesToSameFile() throws {
        let dir = try makeDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("a.txt")
        try "hi".write(to: file, atomically: true, encoding: .utf8)
        let data = try FileReference.bookmark(for: file)
        guard case .ok(let url) = FileReference.resolve(data) else { Issue.record("not ok"); return }
        #expect(url.standardizedFileURL == file.standardizedFileURL)
    }

    @Test func bookmarkFollowsMovedFile() throws {
        let dir = try makeDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("a.txt")
        let moved = dir.appendingPathComponent("b.txt")
        try "hi".write(to: file, atomically: true, encoding: .utf8)
        let data = try FileReference.bookmark(for: file)
        try FileManager.default.moveItem(at: file, to: moved)
        switch FileReference.resolve(data) {
        case .ok(let url), .refreshed(let url, _):
            #expect(url.standardizedFileURL == moved.standardizedFileURL)
        case .missing: Issue.record("missing")
        }
    }

    @Test func deletedFileIsMissing() throws {
        let dir = try makeDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("a.txt")
        try "hi".write(to: file, atomically: true, encoding: .utf8)
        let data = try FileReference.bookmark(for: file)
        try FileManager.default.removeItem(at: file)
        #expect(FileReference.resolve(data) == .missing)
    }

    @Test func folderCanBeBookmarked() throws {
        let dir = try makeDir(); defer { try? FileManager.default.removeItem(at: dir) }
        let data = try FileReference.bookmark(for: dir)
        guard case .ok = FileReference.resolve(data) else { Issue.record("not ok"); return }
    }
}
