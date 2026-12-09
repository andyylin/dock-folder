import Foundation

enum DockPersistentAppsUpdater {
    private static let dockDomain = "com.apple.dock"
    private static let dockPreferencesURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Preferences/com.apple.dock.plist")

    static func backupDockPreferencesBeforeWrite() throws {
        let fm = FileManager.default
        guard fm.fileExists(atPath: dockPreferencesURL.path) else { return }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        let backupDirectory = fm.homeDirectoryForCurrentUser
            .appendingPathComponent(
                "Downloads/OK TO DELETE Dock Folder dock \(formatter.string(from: Date()))",
                isDirectory: true
            )
        try fm.createDirectory(at: backupDirectory, withIntermediateDirectories: true)
        let backupURL = backupDirectory.appendingPathComponent("com.apple.dock.plist")
        if fm.fileExists(atPath: backupURL.path) {
            try fm.removeItem(at: backupURL)
        }
        try fm.copyItem(at: dockPreferencesURL, to: backupURL)
    }

    static func addAppToPersistentAppsIfNeeded(
        appURL: URL,
        fileLabel: String,
        bundleIdentifier: String
    ) throws {
        let appFileURL = appURL.standardizedFileURL
        try backupDockPreferencesBeforeWrite()

        let exported = try exportDockPlist()
        var plist = exported
        var persistentApps = plist["persistent-apps"] as? [[String: Any]] ?? []

        let targetString = urlStringForDock(appFileURL)
        if persistentApps.contains(where: { tileContainsAppURL($0, targetString: targetString) }) {
            return
        }

        persistentApps.append(fileTileEntry(
            appURL: appFileURL,
            fileLabel: fileLabel,
            bundleIdentifier: bundleIdentifier
        ))
        plist["persistent-apps"] = persistentApps
        try importDockPlist(plist)
    }

    static func removeAppFromPersistentApps(bundleIdentifier: String) throws {
        try backupDockPreferencesBeforeWrite()

        var plist = try exportDockPlist()
        guard var persistentApps = plist["persistent-apps"] as? [[String: Any]] else {
            return
        }

        persistentApps.removeAll { tile in
            guard let tileData = tile["tile-data"] as? [String: Any],
                  let identifier = tileData["bundle-identifier"] as? String else {
                return false
            }
            return identifier == bundleIdentifier
        }
        plist["persistent-apps"] = persistentApps
        try importDockPlist(plist)
    }

    private static func fileTileEntry(
        appURL: URL,
        fileLabel: String,
        bundleIdentifier: String
    ) -> [String: Any] {
        var tileData: [String: Any] = [
            "file-data": [
                "_CFURLString": urlStringForDock(appURL),
                "_CFURLStringType": 15,
            ],
            "file-label": fileLabel,
            "bundle-identifier": bundleIdentifier,
            "dock-extra": false,
            "file-type": 41,
            "is-beta": false,
            "file-mod-date": 0,
            "parent-mod-date": 0,
        ]
        if let book = try? appURL.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil),
           !book.isEmpty {
            tileData["book"] = book
        }
        return [
            "tile-data": tileData,
            "tile-type": "file-tile",
        ]
    }

    private static func urlStringForDock(_ url: URL) -> String {
        url.absoluteString
    }

    private static func tileContainsAppURL(_ tile: [String: Any], targetString: String) -> Bool {
        guard let tileData = tile["tile-data"] as? [String: Any],
              let fileData = tileData["file-data"] as? [String: Any],
              let urlString = fileData["_CFURLString"] as? String else {
            return false
        }
        return urlString == targetString
    }

    private static func exportDockPlist() throws -> [String: Any] {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("dock-folder-dock-export-\(UUID().uuidString).plist")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        try runCommand(executable: "/usr/bin/defaults", arguments: ["export", dockDomain, tempURL.path])

        let data = try Data(contentsOf: tempURL)
        var format = PropertyListSerialization.PropertyListFormat.xml
        guard let plist = try PropertyListSerialization.propertyList(
            from: data,
            options: [],
            format: &format
        ) as? [String: Any] else {
            throw DockFolderInstanceError.dockPlistInvalid
        }
        return plist
    }

    private static func importDockPlist(_ plist: [String: Any]) throws {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("dock-folder-dock-import-\(UUID().uuidString).plist")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let data = try PropertyListSerialization.data(
            fromPropertyList: plist,
            format: .xml,
            options: 0
        )
        try data.write(to: tempURL, options: .atomic)
        try runCommand(executable: "/usr/bin/defaults", arguments: ["import", dockDomain, tempURL.path])
    }

    private static func runCommand(executable: String, arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw DockFolderInstanceError.commandFailed(
                command: ([executable] + arguments).joined(separator: " "),
                status: process.terminationStatus
            )
        }
    }
}