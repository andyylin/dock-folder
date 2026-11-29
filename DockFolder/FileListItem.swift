import AppKit
import Foundation

struct FileListItem: Identifiable, Equatable {
    let url: URL
    let name: String
    let isDirectory: Bool
    let icon: NSImage

    var id: String { url.path }
}

enum FileListSorter {
    static func sortedItems(in directory: URL) -> [FileListItem] {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: directory.path) else {
            return []
        }
        let items: [FileListItem] = names.compactMap { name -> FileListItem? in
            let url = directory.appendingPathComponent(name)
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { return nil }
            let displayName = fm.displayName(atPath: url.path)
            let icon = NSWorkspace.shared.icon(forFile: url.path)
            return FileListItem(url: url, name: displayName, isDirectory: isDir.boolValue, icon: icon)
        }
        return items.sorted { lhs, rhs in
            if lhs.isDirectory != rhs.isDirectory {
                return lhs.isDirectory && !rhs.isDirectory
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }
}