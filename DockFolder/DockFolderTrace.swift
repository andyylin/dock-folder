import Darwin
import Foundation

enum DockFolderTrace {
    static func log(_ message: String) {
        let line = "\(Date()) \(message)\n"
        guard let data = line.data(using: .utf8) else { return }
        let path = "/tmp/dock-folder-trace.log"
        let fd = open(path, O_WRONLY | O_CREAT | O_APPEND, 0o644)
        guard fd >= 0 else { return }
        data.withUnsafeBytes { raw in
            if let base = raw.baseAddress {
                _ = write(fd, base, raw.count)
            }
        }
        close(fd)
    }
}
