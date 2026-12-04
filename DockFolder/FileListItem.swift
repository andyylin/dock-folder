import AppKit
import Darwin
import Foundation

struct FileListItem: Identifiable, Equatable {
    let url: URL
    let name: String
    let isDirectory: Bool
    let icon: NSImage
    let modified: Date?
    let added: Date?
    let size: Int64?
    let kind: String

    var id: String { url.path }
}

enum FileSortKey: String, CaseIterable {
    case name
    case dateModified
    case dateAdded
    case size
    case kind

    var title: String {
        switch self {
        case .name:
            return "Name"
        case .dateModified:
            return "Date Modified"
        case .dateAdded:
            return "Date Added"
        case .size:
            return "Size"
        case .kind:
            return "Kind"
        }
    }

    var menuTag: Int {
        switch self {
        case .name:
            return 1
        case .dateModified:
            return 2
        case .dateAdded:
            return 3
        case .size:
            return 4
        case .kind:
            return 5
        }
    }

    init?(menuTag: Int) {
        switch menuTag {
        case 1:
            self = .name
        case 2:
            self = .dateModified
        case 3:
            self = .dateAdded
        case 4:
            self = .size
        case 5:
            self = .kind
        default:
            return nil
        }
    }
}

enum FileSortDirection: String, CaseIterable {
    case ascending
    case descending

    var title: String {
        switch self {
        case .ascending:
            return "Ascending"
        case .descending:
            return "Descending"
        }
    }

    var symbol: String {
        switch self {
        case .ascending:
            return "↑"
        case .descending:
            return "↓"
        }
    }

    var menuTag: Int {
        switch self {
        case .ascending:
            return 11
        case .descending:
            return 12
        }
    }

    init?(menuTag: Int) {
        switch menuTag {
        case 11:
            self = .ascending
        case 12:
            self = .descending
        default:
            return nil
        }
    }
}

enum FileSortGrouping: String, CaseIterable {
    case together
    case foldersFirst

    var title: String {
        switch self {
        case .together:
            return "Together"
        case .foldersFirst:
            return "Folders first"
        }
    }
}

struct FileSortMethod: Equatable {
    var key: FileSortKey
    var direction: FileSortDirection

    /// Folders first, then name A→Z. This is the order the panel used before sorting was configurable.
    static let `default` = FileSortMethod(key: .name, direction: .ascending)

    var buttonTitle: String { "\(key.title) \(direction.symbol)" }

    var rawValue: String { "\(key.rawValue).\(direction.rawValue)" }

    init(key: FileSortKey, direction: FileSortDirection) {
        self.key = key
        self.direction = direction
    }

    init?(rawValue: String) {
        let parts = rawValue.split(separator: ".", maxSplits: 1).map(String.init)
        guard parts.count == 2,
              let key = FileSortKey(rawValue: parts[0]),
              let direction = FileSortDirection(rawValue: parts[1]) else {
            return nil
        }
        self.init(key: key, direction: direction)
    }
}

enum FileListSorter {
    static func items(in directory: URL) -> [FileListItem] {
        guard let dir = opendir(directory.path) else { return [] }
        defer { closedir(dir) }
        var items: [FileListItem] = []
        while let entry = readdir(dir) {
            let name = Self.entryName(entry)
            if name == "." || name == ".." || name.hasPrefix(".") { continue }
            let isDir = entry.pointee.d_type == DT_DIR
            let url = directory.appendingPathComponent(name)
            let icon = fastIcon(isDirectory: isDir, pathExtension: url.pathExtension)
            let attributes = fileAttributes(for: url, isDirectory: isDir)
            items.append(FileListItem(
                url: url,
                name: name,
                isDirectory: isDir,
                icon: icon,
                modified: attributes.modified,
                added: attributes.added,
                size: attributes.size,
                kind: attributes.kind
            ))
        }
        return items
    }

    /// `grouping` chooses whether folders and files share one list or folders stay ahead.
    /// Equal keys fall back to name A→Z. Missing dates and sizes come before real values when ascending.
    static func ordered(
        _ items: [FileListItem],
        by method: FileSortMethod,
        grouping: FileSortGrouping
    ) -> [FileListItem] {
        items.sorted { comesBefore($0, $1, method: method, grouping: grouping) }
    }

    private static func comesBefore(
        _ lhs: FileListItem,
        _ rhs: FileListItem,
        method: FileSortMethod,
        grouping: FileSortGrouping
    ) -> Bool {
        if grouping == .foldersFirst, lhs.isDirectory != rhs.isDirectory {
            return lhs.isDirectory
        }
        let primary = primaryComparison(lhs, rhs, key: method.key)
        if primary != .orderedSame {
            switch method.direction {
            case .ascending:
                return primary == .orderedAscending
            case .descending:
                return primary == .orderedDescending
            }
        }
        return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
    }

    private static func primaryComparison(_ lhs: FileListItem, _ rhs: FileListItem, key: FileSortKey) -> ComparisonResult {
        switch key {
        case .name:
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name)
        case .dateModified:
            return compareOptional(lhs.modified, rhs.modified)
        case .dateAdded:
            return compareOptional(lhs.added, rhs.added)
        case .size:
            return compareOptional(lhs.size, rhs.size)
        case .kind:
            return lhs.kind.localizedCaseInsensitiveCompare(rhs.kind)
        }
    }

    private static func compareOptional<T: Comparable>(_ lhs: T?, _ rhs: T?) -> ComparisonResult {
        if let left = lhs, let right = rhs {
            if left == right { return .orderedSame }
            return left < right ? .orderedAscending : .orderedDescending
        }
        if lhs == nil && rhs == nil { return .orderedSame }
        return lhs == nil ? .orderedAscending : .orderedDescending
    }

    private static func fileAttributes(for url: URL, isDirectory: Bool) -> (modified: Date?, added: Date?, size: Int64?, kind: String) {
        let keys: Set<URLResourceKey> = [
            .contentModificationDateKey,
            .addedToDirectoryDateKey,
            .fileSizeKey,
            .localizedTypeDescriptionKey,
        ]
        let values = try? url.resourceValues(forKeys: keys)
        let kind = values?.localizedTypeDescription ?? fallbackKind(isDirectory: isDirectory, pathExtension: url.pathExtension)
        let size = values?.fileSize.map(Int64.init)
        return (values?.contentModificationDate, values?.addedToDirectoryDate, size, kind)
    }

    private static func fallbackKind(isDirectory: Bool, pathExtension: String) -> String {
        if isDirectory { return "Folder" }
        if pathExtension.isEmpty { return "Document" }
        return pathExtension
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