import Foundation

/// Notifies when the watched directory changes on disk.
final class DirectoryMonitor {
    var onChange: (() -> Void)?

    private let url: URL
    private var source: DispatchSourceFileSystemObject?
    private let fileDescriptor: Int32

    init(url: URL) {
        self.url = url
        self.fileDescriptor = open(url.path, O_EVTONLY)
    }

    deinit {
        stop()
        if fileDescriptor >= 0 {
            close(fileDescriptor)
        }
    }

    func start() {
        guard fileDescriptor >= 0, source == nil else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fileDescriptor,
            eventMask: [.write, .delete, .rename, .link],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            self?.onChange?()
        }
        source.resume()
        self.source = source
    }

    func stop() {
        source?.cancel()
        source = nil
    }
}