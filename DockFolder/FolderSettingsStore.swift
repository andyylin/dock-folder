import Foundation

/// Persists the user’s chosen root folder (security-scoped bookmark when available).
final class FolderSettingsStore {
    static let shared = FolderSettingsStore()

    private let bookmarkKey = "com.andyylin.dockfolder.rootBookmark"
    private let pathFallbackKey = "com.andyylin.dockfolder.rootPath"
    private let viewModeKey = "com.andyylin.dockfolder.viewMode"
    private let sortCriterionKey = "com.andyylin.dockfolder.sortCriterion"
    private let sortDirectionKey = "com.andyylin.dockfolder.sortDirection"

    private init() {}

    var sortCriterion: FileSortCriterion {
        get {
            let raw = UserDefaults.standard.string(forKey: sortCriterionKey) ?? FileSortCriterion.name.rawValue
            return FileSortCriterion(rawValue: raw) ?? .name
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: sortCriterionKey)
        }
    }

    var sortDirection: FileSortDirection {
        get {
            let raw = UserDefaults.standard.string(forKey: sortDirectionKey) ?? FileSortDirection.ascending.rawValue
            return FileSortDirection(rawValue: raw) ?? .ascending
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: sortDirectionKey)
        }
    }

    var viewMode: FolderViewMode {
        get {
            let raw = UserDefaults.standard.string(forKey: viewModeKey) ?? FolderViewMode.list.rawValue
            return FolderViewMode(rawValue: raw) ?? .list
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: viewModeKey)
        }
    }

    var rootFolderURL: URL {
        if let url = resolvedBookmarkURL() {
            return url
        }
        if let path = UserDefaults.standard.string(forKey: pathFallbackKey) {
            let url = URL(fileURLWithPath: path, isDirectory: true)
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }
        return FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first!
    }

    func setRootFolder(_ url: URL) {
        let standardized = url.standardizedFileURL
        UserDefaults.standard.set(standardized.path, forKey: pathFallbackKey)
        do {
            let data = try standardized.bookmarkData(
                options: .withSecurityScope,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            UserDefaults.standard.set(data, forKey: bookmarkKey)
        } catch {
            UserDefaults.standard.removeObject(forKey: bookmarkKey)
        }
    }

    private func resolvedBookmarkURL() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: bookmarkKey) else { return nil }
        var stale = false
        do {
            let url = try URL(
                resolvingBookmarkData: data,
                options: .withSecurityScope,
                relativeTo: nil,
                bookmarkDataIsStale: &stale
            )
            if stale {
                setRootFolder(url)
            }
            _ = url.startAccessingSecurityScopedResource()
            return url
        } catch {
            return nil
        }
    }
}