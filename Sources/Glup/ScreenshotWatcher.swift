import Foundation
import GlupCore

/// Reports the screenshots that macOS saves in a folder the user chose, for as long as it lives.
@MainActor final class ScreenshotWatcher {
    private let url: URL
    private let isScoped: Bool
    private let source: any DispatchSourceFileSystemObject
    private var folder: ScreenshotFolder
    private var scan: Task<Void, Never>?

    /// Nil if the folder cannot be opened.
    init?(folder url: URL, onNew: @escaping ([URL]) -> Void) {
        isScoped = url.startAccessingSecurityScopedResource()
        let descriptor = open(url.path, O_EVTONLY)
        guard descriptor >= 0 else {
            if isScoped { url.stopAccessingSecurityScopedResource() }
            return nil
        }
        self.url = url
        folder = ScreenshotFolder(url: url)
        source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
        source.setCancelHandler { close(descriptor) }
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.changed(onNew) }
        }
        source.resume()
    }

    isolated deinit {
        scan?.cancel()
        source.cancel()
        if isScoped { url.stopAccessingSecurityScopedResource() }
    }

    /// A moment later, once macOS has finished writing, and away from the main thread: the folder may be large.
    private func changed(_ onNew: @escaping ([URL]) -> Void) {
        scan?.cancel()
        scan = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled, let folder = self?.folder else { return }
            let (seen, new) = await Task.detached(priority: .userInitiated) {
                var folder = folder
                let new = folder.newScreenshots()
                return (folder, new)
            }.value
            guard let self else { return }
            self.folder = seen
            if !new.isEmpty { onNew(new) }
        }
    }
}
