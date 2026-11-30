import AppKit
import Darwin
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
        guard let dir = opendir(directory.path) else { return [] }
        defer { closedir(dir) }
        var items: [FileListItem] = []
        while let entry = readdir(dir) {
            let name = Self.entryName(entry)
            if name == "." || name == ".." || name.hasPrefix(".") { continue }
            let isDir = entry.pointee.d_type == DT_DIR
            let url = directory.appendingPathComponent(name)
            let icon = fastIcon(isDirectory: isDir, pathExtension: url.pathExtension)
            items.append(FileListItem(url: url, name: name, isDirectory: isDir, icon: icon))
        }
        return items.sorted { lhs, rhs in
            if lhs.isDirectory != rhs.isDirectory {
                return lhs.isDirectory && !rhs.isDirectory
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    private static func entryName(_ entry: UnsafeMutablePointer<dirent>) -> String {
        var name = entry.pointee.d_name
        return withUnsafePointer(to: &name) {
            $0.withMemoryRebound(to: CChar.self, capacity: Int(NAME_MAX)) {
                String(cString: $0)
            }
        }
    }

    /// File-type icons are cached. Per-file icons stall the click for seconds.
    private static func fastIcon(isDirectory: Bool, pathExtension: String) -> NSImage {
        if isDirectory {
            return NSWorkspace.shared.icon(forFileType: "public.folder")
        }
        if pathExtension.isEmpty {
            return NSWorkspace.shared.icon(forFileType: "public.data")
        }
        return NSWorkspace.shared.icon(forFileType: pathExtension)
    }
}