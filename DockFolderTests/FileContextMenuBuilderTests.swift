import XCTest
@testable import DockFolder

final class FileContextMenuBuilderTests: XCTestCase {
    func testSingleFileMenuTitlesInOrder() throws {
        let temp = FileManager.default.temporaryDirectory
        let file = temp.appendingPathComponent("dock-folder-menu-test-\(UUID().uuidString).txt")
        try "sample".write(to: file, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: file) }

        let builder = FileContextMenuBuilder()
        let menu = builder.buildMenu(for: [file])
        let titles = builder.topLevelTitles(in: menu)
        let expected = FileContextMenuBuilder.expectedTopLevelTitles(singleSelection: true)

        XCTAssertEqual(titles, expected, "Menu titles must match the required order")
        XCTAssertGreaterThan(titles.count, 1, "Move to Trash must not be the only menu item")
        XCTAssertEqual(titles.last, "Services")
        XCTAssertTrue(titles.contains("Move to Trash"))
    }

    func testRenameDisabledForMultipleSelection() throws {
        let temp = FileManager.default.temporaryDirectory
        let file1 = temp.appendingPathComponent("dock-folder-a-\(UUID().uuidString).txt")
        let file2 = temp.appendingPathComponent("dock-folder-b-\(UUID().uuidString).txt")
        try "a".write(to: file1, atomically: true, encoding: .utf8)
        try "b".write(to: file2, atomically: true, encoding: .utf8)
        defer {
            try? FileManager.default.removeItem(at: file1)
            try? FileManager.default.removeItem(at: file2)
        }

        let builder = FileContextMenuBuilder()
        let menu = builder.buildMenu(for: [file1, file2])
        let rename = menu.items.first { $0.title == "Rename" }
        XCTAssertNotNil(rename)
        XCTAssertFalse(rename!.isEnabled)
    }
}