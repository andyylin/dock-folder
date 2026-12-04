import Foundation

/// Persists the user’s chosen root folder (security-scoped bookmark when available).
final class FolderSettingsStore {
    static let shared = FolderSettingsStore()

    private let defaults: UserDefaults
    private let bookmarkKey = "com.andyylin.dockfolder.rootBookmark"
    private let pathFallbackKey = "com.andyylin.dockfolder.rootPath"
    private let viewModeKey = "com.andyylin.dockfolder.viewMode"
    private let sortGroupingKey = "com.andyylin.dockfolder.sortGrouping"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    static func sortKey(for mode: FolderViewMode) -> String {
        "com.andyylin.dockfolder.sort.\(mode.rawValue)"
    }

    var viewMode: FolderViewMode {
        get {
            let raw = defaults.string(forKey: viewModeKey) ?? FolderViewMode.list.rawValue
            return FolderViewMode(rawValue: raw) ?? .list
        }
        set {
            defaults.set(newValue.rawValue, forKey: viewModeKey)
        }
    }

    func sortMethod(for mode: FolderViewMode) -> FileSortMethod {
        guard let raw = defaults.string(forKey: Self.sortKey(for: mode)),
              let method = FileSortMethod(rawValue: raw) else {
            return .default
        }
        return method
    }

    func setSortMethod(_ method: FileSortMethod, for mode: FolderViewMode) {
        defaults.set(method.rawValue, forKey: Self.sortKey(for: mode))
    }

    var sortGrouping: FileSortGrouping {
        get {
            guard let raw = defaults.string(forKey: sortGroupingKey),
                  let grouping = FileSortGrouping(rawValue: raw) else {
                return .together
            }
            return grouping
        }
        set {
            defaults.set(newValue.rawValue, forKey: sortGroupingKey)
        }
    }

    var rootFolderURL: URL {
        if let url = resolvedBookmarkURL() {
            return url
        }
        if let path = defaults.string(forKey: pathFallbackKey) {
            let url = URL(fileURLWithPath: path, isDirectory: true)
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }
        return FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first!
    }

    func setRootFolder(_ url: URL) {
        let standardized = url.standardizedFileURL
        defaults.set(standardized.path, forKey: pathFallbackKey)
        do {
            let data = try standardized.bookmarkData(
                options: .withSecurityScope,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            defaults.set(data, forKey: bookmarkKey)
        } catch {
            defaults.removeObject(forKey: bookmarkKey)
        }
    }

    private func resolvedBookmarkURL() -> URL? {
        guard let data = defaults.data(forKey: bookmarkKey) else { return nil }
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