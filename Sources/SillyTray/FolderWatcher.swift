import Dispatch
import Foundation

@MainActor
final class FolderWatcher {
    private final class WatchedDirectory: @unchecked Sendable {
        let url: URL
        var fileDescriptor: Int32 = -1
        var source: DispatchSourceFileSystemObject?

        init(url: URL) {
            self.url = url
        }
    }

    private var entries: [WatchedDirectory] = []
    private var debounceTask: Task<Void, Never>?
    private let onChange: @MainActor () -> Void

    init(urls: [URL], onChange: @escaping @MainActor () -> Void) {
        self.onChange = onChange
        for url in urls {
            startWatching(url: url)
        }
    }

    deinit {
        debounceTask?.cancel()
        for entry in entries {
            entry.source?.cancel()
            entry.source = nil
        }
    }

    func stop() {
        debounceTask?.cancel()
        debounceTask = nil
        for entry in entries {
            entry.source?.cancel()
            entry.source = nil
        }
        entries.removeAll()
    }

    private func startWatching(url: URL) {
        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else { return }

        let entry = WatchedDirectory(url: url)
        entry.fileDescriptor = fd

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename, .delete, .extend, .attrib],
            queue: DispatchQueue.main
        )

        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                self?.scheduleRefresh()
            }
        }

        source.setCancelHandler { [fd] in
            close(fd)
        }

        entry.source = source
        entries.append(entry)
        source.resume()
    }

    private func scheduleRefresh() {
        debounceTask?.cancel()
        debounceTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            self?.onChange()
        }
    }
}
