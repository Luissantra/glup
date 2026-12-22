import AppKit
import Testing
@testable import WormholeCore

/// Mail attachments and photos are dragged as promises: the source app writes the file only once it is dropped.
@MainActor
@Suite struct FilePromiseTests {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("wh-promise-\(UUID())", isDirectory: true)
    let store: PileStore
    let pb = NSPasteboard(name: .init("wormhole-test-\(UUID())"))

    init() { store = PileStore(directory: dir) }

    /// Stands for AppKit and the source app: real receivers throw outside a drag session.
    private final class Source: NSFilePromiseReceiver {
        var name = ""
        var fails = false

        override func receivePromisedFiles(atDestination folder: URL, options: [AnyHashable: Any], operationQueue: OperationQueue,
                                           reader: @escaping (URL, (any Error)?) -> Void) {
            nonisolated(unsafe) let reader = reader
            let url = folder.appendingPathComponent(name)
            operationQueue.addOperation { [name, fails] in
                if fails { return reader(url, CocoaError(.fileWriteUnknown)) }
                do {
                    try Data(name.utf8).write(to: url)
                    reader(url, nil)
                } catch {
                    reader(url, error)
                }
            }
        }
    }

    private func source(_ name: String, fails: Bool = false) -> Source {
        let source = Source()
        source.name = name
        source.fails = fails
        return source
    }

    private func receive(_ sources: [Source]) async -> [PileItem?] {
        var received: [PileItem?] = []
        guard ClipboardBridge.receive(sources, store: store, onReceived: { received.append($0) }) else { return [] }
        let deadline = Date.now.addingTimeInterval(10)
        while received.count < sources.count, .now < deadline { try? await Task.sleep(for: .milliseconds(20)) }
        return received
    }

    @Test func promisedFilesBecomeFileItems() async throws {
        let items = await receive([source("a.pdf"), source("b.pdf")])
        #expect(Set(items.compactMap { $0?.displayName }) == ["a.pdf", "b.pdf"])
        for item in items {
            guard case .file(let bookmark, _)? = item?.kind, case .ok(let url) = FileReference.resolve(bookmark) else {
                Issue.record("not a resolvable file"); continue
            }
            #expect(try Data(contentsOf: url) == Data(url.lastPathComponent.utf8))
        }
        pb.releaseGlobally()
        try? FileManager.default.removeItem(at: dir)
    }

    @Test func failedPromiseReportsNil() async {
        let items = await receive([source("a.pdf", fails: true)])
        #expect(items.count == 1 && items.first == .some(nil))
        pb.releaseGlobally()
        try? FileManager.default.removeItem(at: dir)
    }

    /// A real file, or a web image with its address, is read directly.
    @Test func otherContentIsNotAPromise() {
        for (value, type) in [("hola", NSPasteboard.PasteboardType.string), ("https://example.com", .URL),
                              (dir.absoluteString, .fileURL)] {
            pb.clearContents(); pb.setString(value, forType: type)
            let taken = ClipboardBridge.receivePromises(from: pb, store: store) { _ in }
            #expect(!taken)
        }
        pb.releaseGlobally()
        try? FileManager.default.removeItem(at: dir)
    }

    @Test func loadKeepsReceivedFilesInUseAndClearsTheRest() throws {
        func received(_ name: String) throws -> URL {
            let url = try store.makeReceivedFolder().appendingPathComponent(name)
            try Data("x".utf8).write(to: url)
            return url
        }
        let kept = try received("a.pdf"), orphan = try received("b.pdf")
        store.save([PileItem(kind: .file(bookmark: try FileReference.bookmark(for: kept), path: kept.path))])
        _ = store.load()
        #expect(FileManager.default.fileExists(atPath: kept.path))
        #expect(!FileManager.default.fileExists(atPath: orphan.path))
        try? FileManager.default.removeItem(at: dir)
    }
}
