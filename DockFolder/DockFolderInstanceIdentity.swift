import Foundation

enum DockFolderInstanceIdentity {
    static let primaryBundleIdentifier = "com.andyylin.dockfolder"

    static var isPrimaryInstance: Bool {
        Bundle.main.bundleIdentifier == primaryBundleIdentifier
    }
}