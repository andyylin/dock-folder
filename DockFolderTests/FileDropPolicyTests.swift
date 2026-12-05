import XCTest
@testable import DockFolder

final class FileDropPolicyTests: XCTestCase {
    private let volumeA = NSObject()
    private let volumeB = NSObject()

    func testSameVolumeWithoutOptionMoves() {
        XCTAssertEqual(
            FileDropPolicy.transferKind(
                optionKeyDown: false,
                sourceVolumeIdentifier: volumeA,
                destinationVolumeIdentifier: volumeA
            ),
            .move
        )
    }

    func testOptionKeyCopiesOnSameVolume() {
        XCTAssertEqual(
            FileDropPolicy.transferKind(
                optionKeyDown: true,
                sourceVolumeIdentifier: volumeA,
                destinationVolumeIdentifier: volumeA
            ),
            .copy
        )
    }

    func testDifferentVolumeCopiesWithoutOption() {
        XCTAssertEqual(
            FileDropPolicy.transferKind(
                optionKeyDown: false,
                sourceVolumeIdentifier: volumeA,
                destinationVolumeIdentifier: volumeB
            ),
            .copy
        )
    }

    func testFolderCannotDropIntoItself() {
        let folder = URL(fileURLWithPath: "/tmp/project", isDirectory: true)
        XCTAssertTrue(FileDropPolicy.isInvalidFolderDrop(movedFolder: folder, into: folder))
    }

    func testFolderCannotDropIntoChild() {
        let parent = URL(fileURLWithPath: "/tmp/project", isDirectory: true)
        let child = URL(fileURLWithPath: "/tmp/project/nested", isDirectory: true)
        XCTAssertTrue(FileDropPolicy.isInvalidFolderDrop(movedFolder: parent, into: child))
    }

    func testBackgroundDropUsesShownFolder() {
        let shown = URL(fileURLWithPath: "/Users/me/Downloads", isDirectory: true)
        XCTAssertEqual(
            FileDropPolicy.backgroundDropDestination(shownFolder: shown).path,
            shown.standardizedFileURL.path
        )
    }
}