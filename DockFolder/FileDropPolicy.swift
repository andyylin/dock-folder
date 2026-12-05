import Foundation

enum FileDropTransferKind: Equatable {
    case move
    case copy
}

enum FileDropPolicy {
    /// Same volume without Option → move; Option held or different volume → copy.
    static func transferKind(
        optionKeyDown: Bool,
        sourceVolumeIdentifier: NSObject?,
        destinationVolumeIdentifier: NSObject?
    ) -> FileDropTransferKind {
        if optionKeyDown {
            return .copy
        }
        guard let sourceVolumeIdentifier, let destinationVolumeIdentifier else {
            return .copy
        }
        return sourceVolumeIdentifier.isEqual(destinationVolumeIdentifier) ? .move : .copy
    }

    /// `true` when a directory would be dropped onto itself or into a folder inside it.
    static func isInvalidFolderDrop(movedFolder: URL, into destinationFolder: URL) -> Bool {
        let source = movedFolder.standardizedFileURL.path
        let destination = destinationFolder.standardizedFileURL.path
        if source == destination {
            return true
        }
        return destination.hasPrefix(source + "/")
    }

    static func backgroundDropDestination(shownFolder: URL) -> URL {
        shownFolder.standardizedFileURL
    }
}