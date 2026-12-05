import AppKit
import Foundation
import Quartz

enum FileOperations {
    static func openDefault(url: URL) {
        NSWorkspace.shared.open(url)
    }

    static func openWith(appURL: URL, fileURL: URL) {
        let config = NSWorkspace.OpenConfiguration()
        NSWorkspace.shared.open([fileURL], withApplicationAt: appURL, configuration: config)
    }

    static func applications(forOpening url: URL) -> [URL] {
        NSWorkspace.shared.urlsForApplications(toOpen: url)
    }

    static func pickApplicationAndOpen(urls: [URL]) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.prompt = "Open"
        panel.message = "Choose an application."
        if panel.runModal() == .OK, let appURL = panel.url {
            for url in urls {
                openWith(appURL: appURL, fileURL: url)
            }
        }
    }

    static func quickLook(urls: [URL], initial: URL) {
        guard !urls.isEmpty else { return }
        if QLPreviewPanel.sharedPreviewPanelExists(), let panel = QLPreviewPanel.shared() {
            panel.makeKeyAndOrderFront(nil)
            return
        }
        let source = PreviewDataSource(urls: urls, initial: initial)
        PreviewDataSource.shared = source
        if let panel = QLPreviewPanel.shared() {
            panel.dataSource = source
            panel.currentPreviewItemIndex = urls.firstIndex(of: initial) ?? 0
            panel.makeKeyAndOrderFront(nil)
        }
    }

    static func showInFinder(urls: [URL]) {
        guard let first = urls.first else { return }
        NSWorkspace.shared.activateFileViewerSelecting([first] + urls.dropFirst())
    }

    static func getInfo(urls: [URL]) {
        for url in urls {
            let script = """
            tell application \"Finder\"
                open information window of (POSIX file \"\(url.path)\" as alias)
            end tell
            """
            if let appleScript = NSAppleScript(source: script) {
                var error: NSDictionary?
                appleScript.executeAndReturnError(&error)
            }
        }
    }

    static func copyToPasteboard(urls: [URL]) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects(urls as [NSURL])
    }

    static func duplicate(urls: [URL]) throws {
        let fm = FileManager.default
        for url in urls {
            let directory = url.deletingLastPathComponent()
            let base = url.deletingPathExtension().lastPathComponent
            let ext = url.pathExtension
            let name = duplicateName(base: base, ext: ext, in: directory, fm: fm)
            let dest = directory.appendingPathComponent(name)
            try fm.copyItem(at: url, to: dest)
        }
    }

    private static func duplicateName(base: String, ext: String, in directory: URL, fm: FileManager) -> String {
        var name = "\(base) copy"
        if !ext.isEmpty {
            name += ".\(ext)"
        }
        var counter = 2
        while fm.fileExists(atPath: directory.appendingPathComponent(name).path) {
            name = "\(base) copy \(counter)"
            if !ext.isEmpty {
                name += ".\(ext)"
            }
            counter += 1
        }
        return name
    }

    static func makeAlias(for url: URL) throws {
        let directory = url.deletingLastPathComponent()
        let base = url.deletingPathExtension().lastPathComponent
        let ext = url.pathExtension
        var name = "\(base) alias"
        if !ext.isEmpty {
            name += ".\(ext)"
        }
        let fm = FileManager.default
        var counter = 2
        while fm.fileExists(atPath: directory.appendingPathComponent(name).path) {
            name = "\(base) alias \(counter)"
            if !ext.isEmpty {
                name += ".\(ext)"
            }
            counter += 1
        }
        let dest = directory.appendingPathComponent(name)
        let data = try url.bookmarkData(
            options: .suitableForBookmarkFile,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        try data.write(to: dest)
    }

    static func compress(urls: [URL]) throws {
        guard let first = urls.first else { return }
        let directory = first.deletingLastPathComponent()
        let archiveName: String
        if urls.count == 1 {
            archiveName = first.deletingPathExtension().lastPathComponent + ".zip"
        } else {
            archiveName = "Archive.zip"
        }
        let dest = uniqueURL(in: directory, baseName: archiveName)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        var args = ["-c", "-k", "--sequesterRsrc", "--keepParent"]
        for url in urls {
            args.append(url.path)
        }
        args.append(dest.path)
        process.arguments = args
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw NSError(domain: "DockFolder", code: Int(process.terminationStatus), userInfo: [
                NSLocalizedDescriptionKey: "ditto failed to create archive",
            ])
        }
    }

    private static func uniqueURL(in directory: URL, baseName: String) -> URL {
        let fm = FileManager.default
        var url = directory.appendingPathComponent(baseName)
        var counter = 2
        let stem = (baseName as NSString).deletingPathExtension
        let ext = (baseName as NSString).pathExtension
        while fm.fileExists(atPath: url.path) {
            let name = ext.isEmpty ? "\(stem) \(counter)" : "\(stem) \(counter).\(ext)"
            url = directory.appendingPathComponent(name)
            counter += 1
        }
        return url
    }

    static func moveToTrash(urls: [URL]) throws {
        for url in urls {
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
        }
    }

    static func rename(from url: URL, to newName: String) throws -> URL {
        let dest = url.deletingLastPathComponent().appendingPathComponent(newName)
        try FileManager.default.moveItem(at: url, to: dest)
        return dest
    }

    static func setTags(_ tags: [String], on url: URL) throws {
        var mutable = url
        var resourceValues = URLResourceValues()
        resourceValues.tagNames = tags
        try mutable.setResourceValues(resourceValues)
    }

    static func readTags(for url: URL) -> [String] {
        (try? url.resourceValues(forKeys: [.tagNamesKey]))?.tagNames ?? []
    }

    static func volumeIdentifier(for url: URL) -> NSObject? {
        guard let values = try? url.resourceValues(forKeys: [.volumeIdentifierKey]) else {
            return nil
        }
        return values.volumeIdentifier as? NSObject
    }

    static func importDroppedItem(from source: URL, to destinationFolder: URL, kind: FileDropTransferKind) throws {
        let src = source.standardizedFileURL
        let directory = destinationFolder.standardizedFileURL
        if FileDropPolicy.isInvalidFolderDrop(movedFolder: src, into: directory) {
            return
        }
        let dest = uniqueItemURL(forSource: src, in: directory)
        let fm = FileManager.default
        switch kind {
        case .copy:
            try fm.copyItem(at: src, to: dest)
        case .move:
            try fm.moveItem(at: src, to: dest)
        }
    }

    static func uniqueItemURL(forSource source: URL, in directory: URL) -> URL {
        let fm = FileManager.default
        let baseName = source.lastPathComponent
        var target = directory.appendingPathComponent(baseName)
        if !fm.fileExists(atPath: target.path) {
            return target
        }
        let base = source.deletingPathExtension().lastPathComponent
        let ext = source.pathExtension
        let uniqueName = duplicateName(base: base, ext: ext, in: directory, fm: fm)
        return directory.appendingPathComponent(uniqueName)
    }
}

private final class PreviewDataSource: NSObject, QLPreviewPanelDataSource {
    static var shared: PreviewDataSource?
    private let urls: [URL]
    private let initial: URL

    init(urls: [URL], initial: URL) {
        self.urls = urls
        self.initial = initial
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        urls.count
    }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        urls[index] as NSURL
    }
}