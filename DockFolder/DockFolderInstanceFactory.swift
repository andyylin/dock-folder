import AppKit
import Foundation

enum DockFolderInstanceError: LocalizedError {
    case missingHostExecutable
    case dockPlistInvalid
    case codesignFailed(String)
    case commandFailed(command: String, status: Int32)

    var errorDescription: String? {
        switch self {
        case .missingHostExecutable:
            return "Could not locate the Dock Folder executable in this app bundle."
        case .dockPlistInvalid:
            return "Could not read the Dock preferences export."
        case .codesignFailed(let detail):
            return "Code signing failed: \(detail)"
        case .commandFailed(let command, let status):
            return "Command failed (\(status)): \(command)"
        }
    }
}

enum DockFolderInstanceFactory {
    private static let executableName = "Dock Folder"
    private static let instancesDirectoryName = "Dock Folders"

    static func createInstance(for folderURL: URL) throws {
        let standardizedFolder = folderURL.standardizedFileURL
        let displayName = standardizedFolder.lastPathComponent
        let instanceID = newInstanceID()
        let bundleIdentifier = "\(DockFolderInstanceIdentity.primaryBundleIdentifier).\(instanceID)"

        let instancesDirectory = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications/\(instancesDirectoryName)", isDirectory: true)
        try FileManager.default.createDirectory(at: instancesDirectory, withIntermediateDirectories: true)

        let baseAppName = sanitizedAppBaseName(for: standardizedFolder)
        let appURL = uniqueAppURL(baseName: baseAppName, in: instancesDirectory)

        try writeAppBundle(
            at: appURL,
            folderDisplayName: displayName,
            instanceID: instanceID,
            bundleIdentifier: bundleIdentifier
        )
        try adHocSign(appURL: appURL, bundleIdentifier: bundleIdentifier)

        try DockPersistentAppsUpdater.addAppToPersistentAppsIfNeeded(
            appURL: appURL,
            fileLabel: displayName,
            bundleIdentifier: bundleIdentifier
        )
        restartDockOnce()
        try launchInstance(at: appURL, folderURL: standardizedFolder)
    }

    static func removeCurrentInstanceAndQuit() throws {
        guard let bundleIdentifier = Bundle.main.bundleIdentifier,
              bundleIdentifier != DockFolderInstanceIdentity.primaryBundleIdentifier else {
            return
        }

        let appURL = Bundle.main.bundleURL
        try DockPersistentAppsUpdater.removeAppFromPersistentApps(bundleIdentifier: bundleIdentifier)
        restartDockOnce()
        scheduleDeleteAfterQuit(appURL)
        NSApp.terminate(nil)
    }

    private static func writeAppBundle(
        at appURL: URL,
        folderDisplayName: String,
        instanceID: String,
        bundleIdentifier: String
    ) throws {
        let fm = FileManager.default
        let hostExecutable = Bundle.main.bundleURL
            .appendingPathComponent("Contents/MacOS/\(executableName)")
        guard fm.isExecutableFile(atPath: hostExecutable.path) else {
            throw DockFolderInstanceError.missingHostExecutable
        }

        let macOSDirectory = appURL.appendingPathComponent("Contents/MacOS", isDirectory: true)
        try fm.createDirectory(at: macOSDirectory, withIntermediateDirectories: true)
        let destinationExecutable = macOSDirectory.appendingPathComponent(executableName)
        if fm.fileExists(atPath: destinationExecutable.path) {
            try fm.removeItem(at: destinationExecutable)
        }
        try fm.copyItem(at: hostExecutable, to: destinationExecutable)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: destinationExecutable.path)

        let plist: [String: Any] = [
            "CFBundleDevelopmentRegion": "en",
            "CFBundleExecutable": executableName,
            "CFBundleIdentifier": bundleIdentifier,
            "CFBundleInfoDictionaryVersion": "6.0",
            "CFBundleName": folderDisplayName,
            "CFBundleDisplayName": folderDisplayName,
            "CFBundlePackageType": "APPL",
            "CFBundleShortVersionString": "1.0",
            "CFBundleVersion": "1",
            "LSMinimumSystemVersion": "26.0",
            "NSPrincipalClass": "NSApplication",
            "NSHighResolutionCapable": true,
            "DockFolderInstanceID": instanceID,
            "CFBundleDocumentTypes": [
                [
                    "CFBundleTypeName": "Folder",
                    "CFBundleTypeRole": "Viewer",
                    "LSHandlerRank": "Alternate",
                    "LSItemContentTypes": ["public.folder"],
                ],
            ],
        ]

        let plistURL = appURL.appendingPathComponent("Contents/Info.plist")
        let plistData = try PropertyListSerialization.data(
            fromPropertyList: plist,
            format: .xml,
            options: 0
        )
        try plistData.write(to: plistURL, options: .atomic)
    }

    private static func adHocSign(appURL: URL, bundleIdentifier: String) throws {
        try runCodesign(arguments: ["--force", "--sign", "-", "--identifier", bundleIdentifier, appURL.path])
        try runCodesign(arguments: ["-v", appURL.path])
    }

    private static func runCodesign(arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        process.arguments = arguments
        let errorPipe = Pipe()
        process.standardError = errorPipe
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let detail = String(data: errorPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            throw DockFolderInstanceError.codesignFailed(detail.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    private static func launchInstance(at appURL: URL, folderURL: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-a", appURL.path, folderURL.path]
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw DockFolderInstanceError.commandFailed(
                command: "open \(appURL.path) \(folderURL.path)",
                status: process.terminationStatus
            )
        }
    }

    private static func scheduleDeleteAfterQuit(_ appURL: URL) {
        let quoted = "'" + appURL.path.replacingOccurrences(of: "'", with: "'\\''") + "'"
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "nohup sh -c \"sleep 2; rm -rf \(quoted)\" >/dev/null 2>&1 &"]
        try? process.run()
        process.waitUntilExit()
    }

    private static func restartDockOnce() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        process.arguments = ["Dock"]
        try? process.run()
        process.waitUntilExit()
    }

    private static func newInstanceID() -> String {
        UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
    }

    private static func sanitizedAppBaseName(for folderURL: URL) -> String {
        var name = folderURL.lastPathComponent
        name = name.replacingOccurrences(of: "/", with: "")
        name = name.replacingOccurrences(of: ":", with: "")
        if name.isEmpty {
            return "Folder"
        }
        return name
    }

    private static func uniqueAppURL(baseName: String, in directory: URL) -> URL {
        let fm = FileManager.default
        let first = directory.appendingPathComponent("\(baseName).app", isDirectory: true)
        if !fm.fileExists(atPath: first.path) {
            return first
        }
        var index = 2
        while true {
            let candidate = directory.appendingPathComponent("\(baseName) \(index).app", isDirectory: true)
            if !fm.fileExists(atPath: candidate.path) {
                return candidate
            }
            index += 1
        }
    }
}