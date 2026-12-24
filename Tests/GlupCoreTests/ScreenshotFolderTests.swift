import Foundation
import Testing
@testable import GlupCore

struct ScreenshotFolderTests {
    @Test func findsOnlyNewScreenshots() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("ScreenshotFolderTests-\(UUID().uuidString)")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        func write(_ name: String, marked: Bool = true, age: TimeInterval = 0) throws {
            let url = dir.appendingPathComponent(name)
            try Data([1]).write(to: url)
            if marked { setxattr(url.path, ScreenshotFolder.mark, [1], 1, 0, 0) }
            try fm.setAttributes([.modificationDate: Date.now - age], ofItemAtPath: url.path)
        }
        try write("before.png")
        var folder = ScreenshotFolder(url: dir)

        try write("second.png", age: 1)
        try write("first.png", age: 5)
        try write("notes.txt", marked: false)
        try write(".hidden.png")
        try write("moved here.png", age: 3600)
        #expect(folder.newScreenshots().map(\.lastPathComponent) == ["first.png", "second.png"])

        try fm.moveItem(at: dir.appendingPathComponent("first.png"), to: dir.appendingPathComponent("renamed.png"))
        try fm.removeItem(at: dir.appendingPathComponent("second.png"))
        #expect(folder.newScreenshots().isEmpty)
    }
}
