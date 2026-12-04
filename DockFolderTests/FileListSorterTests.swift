import AppKit
import XCTest
@testable import DockFolder

final class FileListSorterTests: XCTestCase {
    func testSortMethodsPersistIndependentlyPerViewMode() throws {
        let suite = "DockFolderSortTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = FolderSettingsStore(defaults: defaults)

        XCTAssertEqual(FolderSettingsStore.sortKey(for: .list), "com.andyylin.dockfolder.sort.list")
        XCTAssertEqual(FolderSettingsStore.sortKey(for: .icons), "com.andyylin.dockfolder.sort.icons")
        XCTAssertEqual(FolderSettingsStore.sortKey(for: .thumbnails), "com.andyylin.dockfolder.sort.thumbnails")

        XCTAssertEqual(store.sortMethod(for: .list), .default)
        XCTAssertEqual(store.sortMethod(for: .icons), .default)
        XCTAssertEqual(store.sortMethod(for: .thumbnails), .default)

        store.setSortMethod(FileSortMethod(key: .size, direction: .descending), for: .list)
        store.setSortMethod(FileSortMethod(key: .dateAdded, direction: .ascending), for: .icons)

        XCTAssertEqual(store.sortMethod(for: .list), FileSortMethod(key: .size, direction: .descending))
        XCTAssertEqual(store.sortMethod(for: .icons), FileSortMethod(key: .dateAdded, direction: .ascending))
        XCTAssertEqual(store.sortMethod(for: .thumbnails), .default)
        XCTAssertEqual(defaults.string(forKey: FolderSettingsStore.sortKey(for: .list)), "size.descending")
        XCTAssertEqual(defaults.string(forKey: FolderSettingsStore.sortKey(for: .icons)), "dateAdded.ascending")
        XCTAssertNil(defaults.string(forKey: FolderSettingsStore.sortKey(for: .thumbnails)))

        defaults.set("not-a-sort", forKey: FolderSettingsStore.sortKey(for: .thumbnails))
        XCTAssertEqual(store.sortMethod(for: .thumbnails), .default)
        XCTAssertEqual(store.sortMethod(for: .list), FileSortMethod(key: .size, direction: .descending))
    }

    func testSortGroupingDefaultsToTogetherWhenMissing() throws {
        let suite = "DockFolderSortGroupingTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = FolderSettingsStore(defaults: defaults)

        XCTAssertEqual(store.sortGrouping, .together)
        XCTAssertNil(defaults.string(forKey: "com.andyylin.dockfolder.sortGrouping"))

        defaults.set("not-a-grouping", forKey: "com.andyylin.dockfolder.sortGrouping")
        XCTAssertEqual(store.sortGrouping, .together)

        store.sortGrouping = .foldersFirst
        XCTAssertEqual(defaults.string(forKey: "com.andyylin.dockfolder.sortGrouping"), "foldersFirst")
        XCTAssertEqual(store.sortGrouping, .foldersFirst)
    }

    func testTogetherMixesFoldersAndFilesBySortKey() {
        let items = [
            item(name: "big-folder", isDirectory: true, size: 100),
            item(name: "small.txt", size: 10),
        ]
        let ordered = FileListSorter.ordered(
            items,
            by: FileSortMethod(key: .size, direction: .ascending),
            grouping: .together
        )
        XCTAssertEqual(ordered.map(\.name), ["small.txt", "big-folder"])
    }

    func testOrdersFixtureForEachMethodAndDirection() {
        XCTAssertEqual(expectations.count, FileSortKey.allCases.count * FileSortDirection.allCases.count)
        let folderNames: Set<String> = ["c", "d"]
        for expected in expectations {
            let ordered = FileListSorter.ordered(fixture, by: expected.method, grouping: .foldersFirst).map(\.name)
            let label = "\(expected.method.key.rawValue) \(expected.method.direction.rawValue)"
            XCTAssertEqual(ordered, expected.names, label)
            XCTAssertEqual(Set(ordered.prefix(2)), folderNames, "folders stay first for \(label)")
        }
    }

    func testFoldersFirstOrderIsFoldersThenNameAscending() {
        XCTAssertEqual(FileSortMethod.default, FileSortMethod(key: .name, direction: .ascending))
        let ordered = FileListSorter.ordered(fixture, by: .default, grouping: .foldersFirst).map(\.name)
        XCTAssertEqual(ordered, ["c", "d", "a.txt", "b.txt"])
    }

    func testEqualKeysTieBreakByNameAscending() {
        let items = [
            item(name: "m.txt", size: 5),
            item(name: "a.txt", size: 5),
        ]
        let ordered = FileListSorter.ordered(
            items,
            by: FileSortMethod(key: .size, direction: .descending),
            grouping: .together
        )
        XCTAssertEqual(ordered.map(\.name), ["a.txt", "m.txt"])
    }

    func testMissingDatesAndSizesComeFirstWhenAscending() {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let dated = [
            item(name: "has.txt", modified: date, added: date, size: 4),
            item(name: "missing.txt"),
        ]
        for key in [FileSortKey.dateModified, .dateAdded, .size] {
            let ascending = FileListSorter.ordered(
                dated,
                by: FileSortMethod(key: key, direction: .ascending),
                grouping: .together
            ).map(\.name)
            let descending = FileListSorter.ordered(
                dated,
                by: FileSortMethod(key: key, direction: .descending),
                grouping: .together
            ).map(\.name)
            XCTAssertEqual(ascending, ["missing.txt", "has.txt"], key.rawValue)
            XCTAssertEqual(descending, ["has.txt", "missing.txt"], key.rawValue)
        }
    }

    private var expectations: [(method: FileSortMethod, names: [String])] {
        [
            (FileSortMethod(key: .name, direction: .ascending), ["c", "d", "a.txt", "b.txt"]),
            (FileSortMethod(key: .name, direction: .descending), ["d", "c", "b.txt", "a.txt"]),
            (FileSortMethod(key: .dateModified, direction: .ascending), ["c", "d", "b.txt", "a.txt"]),
            (FileSortMethod(key: .dateModified, direction: .descending), ["d", "c", "a.txt", "b.txt"]),
            (FileSortMethod(key: .dateAdded, direction: .ascending), ["d", "c", "a.txt", "b.txt"]),
            (FileSortMethod(key: .dateAdded, direction: .descending), ["c", "d", "b.txt", "a.txt"]),
            (FileSortMethod(key: .size, direction: .ascending), ["c", "d", "b.txt", "a.txt"]),
            (FileSortMethod(key: .size, direction: .descending), ["d", "c", "a.txt", "b.txt"]),
            (FileSortMethod(key: .kind, direction: .ascending), ["c", "d", "a.txt", "b.txt"]),
            (FileSortMethod(key: .kind, direction: .descending), ["c", "d", "b.txt", "a.txt"]),
        ]
    }

    private var fixture: [FileListItem] {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        return [
            item(name: "b.txt", modified: base, added: base.addingTimeInterval(30), size: 10, kind: "Text"),
            item(name: "a.txt", modified: base.addingTimeInterval(10), added: base, size: 30, kind: "Archive"),
            item(name: "c", isDirectory: true, modified: base.addingTimeInterval(5), added: base.addingTimeInterval(5), size: 1, kind: "Folder"),
            item(name: "d", isDirectory: true, modified: base.addingTimeInterval(50), added: base.addingTimeInterval(1), size: 100, kind: "Folder"),
        ]
    }

    private func item(
        name: String,
        isDirectory: Bool = false,
        modified: Date? = nil,
        added: Date? = nil,
        size: Int64? = nil,
        kind: String = ""
    ) -> FileListItem {
        FileListItem(
            url: URL(fileURLWithPath: "/tmp/\(name)"),
            name: name,
            isDirectory: isDirectory,
            icon: NSImage(size: NSSize(width: 1, height: 1)),
            modified: modified,
            added: added,
            size: size,
            kind: kind
        )
    }
}