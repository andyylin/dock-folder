import AppKit
import Darwin
import Foundation
import UniformTypeIdentifiers

struct FileListItem: Identifiable, Equatable {
    let url: URL
    let name: String
    let isDirectory: Bool
    let icon: NSImage

    var id: String { url.path }
}

enum FileSortCriterion: String, CaseIterable {
    case name
    case dateModified
    case dateCreated
    case dateAdded
    case size
    case kind

    var menuTitle: String {
        switch self {
        case .name: return "Name"
        case .dateModified: return "Date Modified"
        case .dateCreated: return "Date Created"
        case .dateAdded: return "Date Added"
        case .size: return "Size"
        case .kind: return "Kind"
        }
    }
}

enum FileSortDirection: String {
    case ascending
    case descending

    var menuTitle: String {
        switch self {
        case .ascending: return "Ascending"
        case .descending: return "Descending"
        }
    }
}

enum FileListSorter {
    static func sortedItems(
        in directory: URL,
        criterion: FileSortCriterion,
        direction: FileSortDirection
    ) -> [FileListItem] {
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

        let ascending = direction == .ascending
        let enriched = items.map { item -> (FileListItem, SortKeys) in
            (item, sortKeys(for: item, criterion: criterion))
        }
        return enriched.sorted { lhs, rhs in
            let lk = lhs.1
            let rk = rhs.1
            if lk.isDirectory != rk.isDirectory {
                return lk.isDirectory && !rk.isDirectory
            }
            let primary = compare(lk, rk, criterion: criterion, ascending: ascending)
            if primary != .orderedSame { return primary == .orderedAscending }
            return lk.name.localizedCaseInsensitiveCompare(rk.name) == .orderedAscending
        }
        .map(\.0)
    }

    private struct SortKeys {
        let name: String
        let isDirectory: Bool
        var contentModificationDate: Date?
        var creationDate: Date?
        var addedToDirectoryDate: Date?
        var fileSize: Int64 = 0
        var kind: String = ""
    }

    private static func sortKeys(for item: FileListItem, criterion: FileSortCriterion) -> SortKeys {
        var keys = SortKeys(name: item.name, isDirectory: item.isDirectory)
        switch criterion {
        case .name:
            break
        case .kind:
            keys.kind = kindName(isDirectory: item.isDirectory, pathExtension: item.url.pathExtension)
        case .dateModified, .dateCreated, .dateAdded, .size:
            let resourceKeys: Set<URLResourceKey> = [
                .contentModificationDateKey,
                .creationDateKey,
                .addedToDirectoryDateKey,
                .fileSizeKey,
            ]
            if let values = try? item.url.resourceValues(forKeys: resourceKeys) {
                keys.contentModificationDate = values.contentModificationDate
                keys.creationDate = values.creationDate
                keys.addedToDirectoryDate = values.addedToDirectoryDate
                if item.isDirectory {
                    keys.fileSize = 0
                } else {
                    keys.fileSize = Int64(values.fileSize ?? 0)
                }
            }
        }
        return keys
    }

    private static func kindName(isDirectory: Bool, pathExtension: String) -> String {
        if isDirectory {
            return UTType.folder.localizedDescription ?? "Folder"
        }
        if pathExtension.isEmpty {
            return UTType.data.localizedDescription ?? "Data"
        }
        if let type = UTType(filenameExtension: pathExtension) {
            return type.localizedDescription ?? pathExtension
        }
        return pathExtension
    }

    private static func compare(
        _ lhs: SortKeys,
        _ rhs: SortKeys,
        criterion: FileSortCriterion,
        ascending: Bool
    ) -> ComparisonResult {
        switch criterion {
        case .name:
            let r = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
            return ascending ? r : flip(r)
        case .dateModified:
            return compareOptional(lhs.contentModificationDate, rhs.contentModificationDate, ascending: ascending)
        case .dateCreated:
            return compareOptional(lhs.creationDate, rhs.creationDate, ascending: ascending)
        case .dateAdded:
            return compareOptional(lhs.addedToDirectoryDate, rhs.addedToDirectoryDate, ascending: ascending)
        case .size:
            let l = lhs.fileSize
            let r = rhs.fileSize
            if l == r { return .orderedSame }
            let less = l < r
            if ascending { return less ? .orderedAscending : .orderedDescending }
            return less ? .orderedDescending : .orderedAscending
        case .kind:
            let r = lhs.kind.localizedCaseInsensitiveCompare(rhs.kind)
            return ascending ? r : flip(r)
        }
    }

    private static func compareOptional(_ lhs: Date?, _ rhs: Date?, ascending: Bool) -> ComparisonResult {
        switch (lhs, rhs) {
        case (let l?, let r?):
            if l == r { return .orderedSame }
            let less = l < r
            if ascending { return less ? .orderedAscending : .orderedDescending }
            return less ? .orderedDescending : .orderedAscending
        case (nil, nil):
            return .orderedSame
        case (nil, _?):
            return ascending ? .orderedDescending : .orderedAscending
        case (_?, nil):
            return ascending ? .orderedAscending : .orderedDescending
        }
    }

    private static func flip(_ result: ComparisonResult) -> ComparisonResult {
        switch result {
        case .orderedAscending: return .orderedDescending
        case .orderedDescending: return .orderedAscending
        case .orderedSame: return .orderedSame
        @unknown default: return result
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