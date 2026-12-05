import AppKit
import Quartz

final class ClickOutsideGate {
    var openingFinished = false
}

final class FileListViewController: NSViewController, FileContextMenuDelegate, NSTableViewDataSource, NSTableViewDelegate, NSCollectionViewDataSource, NSCollectionViewDelegate {
    var rootFolderURL: URL { didSet { clampCurrentToRoot() } }
    private(set) var currentFolderURL: URL
    private var items: [FileListItem] = []
    private var monitor: DirectoryMonitor?
    private let menuBuilder = FileContextMenuBuilder()
    private var clickOutsideMonitor: Any?

    private let backButton = NSButton(title: "Back", target: nil, action: nil)
    private let headerLabel = NSTextField(labelWithString: "")
    private let tableView = FileListTableView()
    private let scrollView = NSScrollView()
    private let emptyLabel = NSTextField(labelWithString: "This folder is empty.")

    var onDismiss: (() -> Void)?
    var onLayoutChange: (() -> Void)?
    var onSortUIChanged: (() -> Void)?

    private let viewSwitcher = NSSegmentedControl(labels: ["List", "Icons", "Thumbnails"], trackingMode: .selectOne, target: nil, action: nil)
    private let sortButton = NSButton(title: "Name ↑", target: nil, action: nil)
    private let gridView = FileGridCollectionView()
    private let gridScrollView = NSScrollView()
    private let gridLayout = NSCollectionViewFlowLayout()

    init(rootFolderURL: URL) {
        self.rootFolderURL = rootFolderURL.standardizedFileURL
        self.currentFolderURL = rootFolderURL.standardizedFileURL
        super.init(nibName: nil, bundle: nil)
        menuBuilder.delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        DockFolderTrace.log("loadView enter")
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 320, height: 420))
        self.view = container

        backButton.bezelStyle = .rounded
        backButton.target = self
        backButton.action = #selector(goBack)
        backButton.translatesAutoresizingMaskIntoConstraints = false

        headerLabel.font = .boldSystemFont(ofSize: 13)
        headerLabel.lineBreakMode = .byTruncatingMiddle
        headerLabel.translatesAutoresizingMaskIntoConstraints = false

        viewSwitcher.target = self
        viewSwitcher.action = #selector(viewModeChanged(_:))
        viewSwitcher.segmentStyle = .rounded
        viewSwitcher.translatesAutoresizingMaskIntoConstraints = false
        selectSwitcherSegment(FolderSettingsStore.shared.viewMode)

        sortButton.target = self
        sortButton.action = #selector(showSortMenu(_:))
        sortButton.bezelStyle = .rounded
        sortButton.font = .systemFont(ofSize: 12)
        sortButton.toolTip = "Sort this view"
        sortButton.translatesAutoresizingMaskIntoConstraints = false
        sortButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        sortButton.setContentHuggingPriority(.required, for: .horizontal)
        headerLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        sortButton.title = FolderSettingsStore.shared.sortMethod(for: FolderSettingsStore.shared.viewMode).buttonTitle

        tableView.menuProvider = self
        tableView.headerView = nil
        tableView.usesAlternatingRowBackgroundColors = true
        tableView.allowsMultipleSelection = true
        tableView.focusRingType = .none
        tableView.dataSource = self
        tableView.delegate = self
        tableView.action = #selector(rowClicked(_:))
        tableView.target = self
        tableView.menu = nil

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("name"))
        column.resizingMask = .autoresizingMask
        tableView.addTableColumn(column)

        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        gridLayout.minimumInteritemSpacing = 8
        gridLayout.minimumLineSpacing = 8
        gridLayout.sectionInset = NSEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        gridLayout.itemSize = FolderViewMode.icons.itemSize
        gridView.collectionViewLayout = gridLayout
        gridView.dataSource = self
        gridView.delegate = self
        gridView.menuProvider = self
        gridView.isSelectable = true
        gridView.allowsMultipleSelection = true
        gridView.backgroundColors = [.clear]
        gridView.register(FileGridItem.self, forItemWithIdentifier: FileGridItem.reuseID)
        gridScrollView.documentView = gridView
        gridScrollView.hasVerticalScroller = true
        gridScrollView.autohidesScrollers = true
        gridScrollView.translatesAutoresizingMaskIntoConstraints = false

        emptyLabel.alignment = .center
        emptyLabel.textColor = .secondaryLabelColor
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(backButton)
        container.addSubview(headerLabel)
        container.addSubview(sortButton)
        container.addSubview(viewSwitcher)
        container.addSubview(scrollView)
        container.addSubview(gridScrollView)
        container.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            backButton.topAnchor.constraint(equalTo: container.topAnchor, constant: 10),
            backButton.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 10),
            headerLabel.centerYAnchor.constraint(equalTo: backButton.centerYAnchor),
            headerLabel.leadingAnchor.constraint(equalTo: backButton.trailingAnchor, constant: 12),
            headerLabel.trailingAnchor.constraint(lessThanOrEqualTo: sortButton.leadingAnchor, constant: -8),
            sortButton.centerYAnchor.constraint(equalTo: backButton.centerYAnchor),
            sortButton.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -10),
            viewSwitcher.topAnchor.constraint(equalTo: backButton.bottomAnchor, constant: 8),
            viewSwitcher.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 10),
            viewSwitcher.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -10),
            scrollView.topAnchor.constraint(equalTo: viewSwitcher.bottomAnchor, constant: 8),
            scrollView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            gridScrollView.topAnchor.constraint(equalTo: scrollView.topAnchor),
            gridScrollView.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor),
            gridScrollView.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor),
            gridScrollView.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor),
            emptyLabel.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor),
        ])

        configureDragAndDrop()
        applyViewMode()
        DockFolderTrace.log("loadView exit")
    }

    func refreshRootIfNeeded() {
        clampCurrentToRoot()
        reloadDirectory()
    }

    func beginClickOutsideMonitoring(for panel: NSPanel) {
        endClickOutsideMonitoring()
        let gate = ClickOutsideGate()
        gate.openingFinished = NSEvent.pressedMouseButtons == 0
        let shownAt = Date()
        clickOutsideMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .leftMouseUp, .rightMouseUp]
        ) { [weak self, weak panel] event in
            guard let self, let panel, panel.isVisible else { return }
            let isUp = event.type == .leftMouseUp || event.type == .rightMouseUp
            if PanelDragGuard.shared.blocksClickOutsideDismiss {
                return
            }
            if isUp {
                if PanelDragGuard.shared.consumeMouseUpIfNeeded() {
                    gate.openingFinished = true
                    return
                }
                gate.openingFinished = true
                return
            }
            if panel.frame.contains(NSEvent.mouseLocation) { return }
            if DockIconLocator.isOwnIconClick(NSEvent.mouseLocation, panelFrame: panel.frame) { return }
            let pastOpeningClick = Date().timeIntervalSince(shownAt) > 0.35 && gate.openingFinished
            guard pastOpeningClick else { return }
            DockFolderTrace.log("click-outside mouse=\(NSEvent.mouseLocation) frame=\(panel.frame)")
            self.onDismiss?()
        }
    }

    func endClickOutsideMonitoring() {
        if let monitor = clickOutsideMonitor {
            NSEvent.removeMonitor(monitor)
            clickOutsideMonitor = nil
        }
    }

    private func clampCurrentToRoot() {
        let root = rootFolderURL.standardizedFileURL.path
        var current = currentFolderURL.standardizedFileURL.path
        if !current.hasPrefix(root) {
            currentFolderURL = rootFolderURL
        }
        while current != root, !isSubdirectory(current, of: root) {
            currentFolderURL.deleteLastPathComponent()
            current = currentFolderURL.path
        }
        updateBackButton()
    }

    private func isSubdirectory(_ path: String, of root: String) -> Bool {
        path == root || path.hasPrefix(root + "/")
    }

    private func updateBackButton() {
        let atRoot = currentFolderURL.standardizedFileURL == rootFolderURL.standardizedFileURL
        backButton.isEnabled = !atRoot
        headerLabel.stringValue = currentFolderURL.lastPathComponent
    }

    @objc private func goBack() {
        guard currentFolderURL.standardizedFileURL != rootFolderURL.standardizedFileURL else { return }
        currentFolderURL.deleteLastPathComponent()
        reloadDirectory()
    }

    private func reloadDirectory() {
        DockFolderTrace.log("reload \(currentFolderURL.path)")
        monitor?.stop()
        monitor = nil
        let url = currentFolderURL
        emptyLabel.stringValue = "Loading..."
        emptyLabel.isHidden = false
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let found = FileListSorter.items(in: url)
            DispatchQueue.main.async {
                guard let self, self.currentFolderURL.standardizedFileURL == url.standardizedFileURL else { return }
                self.items = found
                self.emptyLabel.stringValue = "This folder is empty."
                self.emptyLabel.isHidden = !found.isEmpty
                self.resortVisibleItems()
                self.updateBackButton()
                let watcher = DirectoryMonitor(url: url)
                watcher.onChange = { [weak self] in
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        self?.reloadDirectory()
                    }
                }
                watcher.start()
                self.monitor = watcher
                DockFolderTrace.log("reload done \(found.count)")
            }
        }
    }

    var preferredPanelSize: NSSize {
        FolderSettingsStore.shared.viewMode.panelSize
    }

    @objc private func viewModeChanged(_ sender: NSSegmentedControl) {
        let mode: FolderViewMode
        switch sender.selectedSegment {
        case 1:
            mode = .icons
        case 2:
            mode = .thumbnails
        default:
            mode = .list
        }
        FolderSettingsStore.shared.viewMode = mode
        applyViewMode()
        resortVisibleItems()
        onLayoutChange?()
        onSortUIChanged?()
    }

    func resortVisibleItems() {
        let store = FolderSettingsStore.shared
        let method = store.sortMethod(for: store.viewMode)
        items = FileListSorter.ordered(items, by: method, grouping: store.sortGrouping)
        sortButton.title = method.buttonTitle
        tableView.reloadData()
        gridView.reloadData()
    }

    @objc private func showSortMenu(_ sender: NSButton) {
        sortMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: 0), in: sender)
    }

    @objc private func sortOptionChosen(_ sender: NSMenuItem) {
        let mode = FolderSettingsStore.shared.viewMode
        var method = FolderSettingsStore.shared.sortMethod(for: mode)
        if let key = FileSortKey(menuTag: sender.tag) {
            method.key = key
        } else if let direction = FileSortDirection(menuTag: sender.tag) {
            method.direction = direction
        } else {
            return
        }
        FolderSettingsStore.shared.setSortMethod(method, for: mode)
        resortVisibleItems()
        onSortUIChanged?()
    }

    private func sortMenu() -> NSMenu {
        let method = FolderSettingsStore.shared.sortMethod(for: FolderSettingsStore.shared.viewMode)
        let menu = NSMenu()
        menu.autoenablesItems = false
        for key in FileSortKey.allCases {
            let item = NSMenuItem(title: key.title, action: #selector(sortOptionChosen(_:)), keyEquivalent: "")
            item.target = self
            item.tag = key.menuTag
            item.state = key == method.key ? .on : .off
            menu.addItem(item)
        }
        menu.addItem(.separator())
        for direction in FileSortDirection.allCases {
            let item = NSMenuItem(title: direction.title, action: #selector(sortOptionChosen(_:)), keyEquivalent: "")
            item.target = self
            item.tag = direction.menuTag
            item.state = direction == method.direction ? .on : .off
            menu.addItem(item)
        }
        return menu
    }

    private func selectSwitcherSegment(_ mode: FolderViewMode) {
        switch mode {
        case .list:
            viewSwitcher.selectedSegment = 0
        case .icons:
            viewSwitcher.selectedSegment = 1
        case .thumbnails:
            viewSwitcher.selectedSegment = 2
        }
    }

    private func applyViewMode() {
        let mode = FolderSettingsStore.shared.viewMode
        selectSwitcherSegment(mode)
        let showList = mode == .list
        scrollView.isHidden = !showList
        gridScrollView.isHidden = showList
        let size = showList ? FolderViewMode.icons.itemSize : mode.itemSize
        if size.width > 0, size.height > 0 {
            gridLayout.itemSize = size
        }
        if !showList, gridView.window != nil {
            gridLayout.invalidateLayout()
        }
    }

    private func selectedURLs() -> [URL] {
        if FolderSettingsStore.shared.viewMode == .list {
            return tableView.selectedRowIndexes.compactMap { index in
                items.indices.contains(index) ? items[index].url : nil
            }
        }
        return gridView.selectionIndexPaths.sorted { $0.item < $1.item }.compactMap { path in
            items.indices.contains(path.item) ? items[path.item].url : nil
        }
    }

    @objc private func rowClicked(_ sender: Any?) {
        let row = tableView.clickedRow
        guard row >= 0, row < items.count else { return }
        if let event = NSApp.currentEvent,
           event.modifierFlags.contains(.command) || event.modifierFlags.contains(.shift) {
            return
        }
        let item = items[row]
        if item.isDirectory {
            currentFolderURL = item.url
            reloadDirectory()
        } else {
            FileOperations.openDefault(url: item.url)
        }
    }

    private func openSelection() {
        let urls = selectedURLs()
        guard !urls.isEmpty else { return }
        if urls.count == 1, let item = items.first(where: { $0.url == urls[0] }), item.isDirectory {
            currentFolderURL = item.url
            reloadDirectory()
            return
        }
        for url in urls {
            if (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                currentFolderURL = url
                reloadDirectory()
                return
            }
        }
        urls.forEach { FileOperations.openDefault(url: $0) }
    }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 36: // Return
            openSelection()
        case 49: // Space
            quickLookSelected()
        case 51 where event.modifierFlags.contains(.command): // Cmd-Delete
            try? FileOperations.moveToTrash(urls: selectedURLs())
            reloadDirectory()
        case 8 where event.modifierFlags.contains(.command): // Cmd-C
            FileOperations.copyToPasteboard(urls: selectedURLs())
        case 2 where event.modifierFlags.contains(.command): // Cmd-D
            try? FileOperations.duplicate(urls: selectedURLs())
            reloadDirectory()
        case 34 where event.modifierFlags.contains(.command): // Cmd-I
            FileOperations.getInfo(urls: selectedURLs())
        default:
            super.keyDown(with: event)
        }
    }

    private func quickLookSelected() {
        let urls = selectedURLs()
        guard let first = urls.first else { return }
        FileOperations.quickLook(urls: urls, initial: first)
    }

    func contextMenuForSelection() -> NSMenu? {
        let urls = selectedURLs()
        guard !urls.isEmpty else { return nil }
        return menuBuilder.buildMenu(for: urls)
    }

    // MARK: - Table view

    func numberOfRows(in tableView: NSTableView) -> Int {
        items.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let identifier = NSUserInterfaceItemIdentifier("cell")
        let item = items[row]
        let cell = tableView.makeView(withIdentifier: identifier, owner: self) as? NSTableCellView ?? {
            let view = NSTableCellView()
            view.identifier = identifier
            let image = NSImageView()
            image.translatesAutoresizingMaskIntoConstraints = false
            let text = NSTextField(labelWithString: "")
            text.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(image)
            view.addSubview(text)
            view.imageView = image
            view.textField = text
            NSLayoutConstraint.activate([
                image.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 4),
                image.centerYAnchor.constraint(equalTo: view.centerYAnchor),
                image.widthAnchor.constraint(equalToConstant: 20),
                image.heightAnchor.constraint(equalToConstant: 20),
                text.leadingAnchor.constraint(equalTo: image.trailingAnchor, constant: 6),
                text.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -4),
                text.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            ])
            return view
        }()
        cell.imageView?.image = item.icon
        cell.textField?.stringValue = item.name
        return cell
    }

    func tableView(_ tableView: NSTableView, shouldShowCellExpansionFor tableColumn: NSTableColumn?, row: Int) -> Bool {
        true
    }

    func tableView(_ tableView: NSTableView, didClick tableColumn: NSTableColumn) {}

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        FileListTableRowView()
    }

    func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int {
        items.count
    }

    func collectionView(_ collectionView: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath) -> NSCollectionViewItem {
        let raw = collectionView.makeItem(withIdentifier: FileGridItem.reuseID, for: indexPath)
        let item = items[indexPath.item]
        raw.representedObject = item.url
        if let gridItem = raw as? FileGridItem {
            gridItem.show(item: item, mode: FolderSettingsStore.shared.viewMode)
        }
        return raw
    }

    func collectionView(_ collectionView: NSCollectionView, didSelectItemsAt indexPaths: Set<IndexPath>) {
        guard indexPaths.count == 1, let indexPath = indexPaths.first else { return }
        guard let event = NSApp.currentEvent else { return }
        if event.type == .rightMouseDown || event.type == .rightMouseUp { return }
        if event.modifierFlags.contains(.command) || event.modifierFlags.contains(.shift) { return }
        openItem(at: indexPath.item)
    }

    private func openItem(at index: Int) {
        guard items.indices.contains(index) else { return }
        let item = items[index]
        if item.isDirectory {
            currentFolderURL = item.url
            reloadDirectory()
        } else {
            FileOperations.openDefault(url: item.url)
        }
    }

    // MARK: - Inline rename

    private var renameField: NSTextField?

    private func beginInlineRename(for url: URL) {
        guard let row = items.firstIndex(where: { $0.url == url }) else { return }
        tableView.scrollRowToVisible(row)
        tableView.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        guard let cell = tableView.view(atColumn: 0, row: row, makeIfNecessary: true) as? NSTableCellView,
              let label = cell.textField else { return }

        let field = NSTextField(string: label.stringValue)
        field.frame = label.frame
        field.font = label.font
        field.isBordered = true
        field.focusRingType = .default
        field.delegate = self
        cell.addSubview(field)
        cell.textField?.isHidden = true
        renameField = field
        view.window?.makeFirstResponder(field)
        field.selectText(nil)
        field.tag = row
    }

    // MARK: - FileContextMenuDelegate

    func contextMenuOpen(urls: [URL]) {
        urls.forEach { FileOperations.openDefault(url: $0) }
    }

    func contextMenuOpenWith(appURL: URL, urls: [URL]) {
        urls.forEach { FileOperations.openWith(appURL: appURL, fileURL: $0) }
    }

    func contextMenuOpenWithOther(urls: [URL]) {
        FileOperations.pickApplicationAndOpen(urls: urls)
    }

    func contextMenuQuickLook(urls: [URL], initial: URL) {
        FileOperations.quickLook(urls: urls, initial: initial)
    }

    func contextMenuShowInFinder(urls: [URL]) {
        FileOperations.showInFinder(urls: urls)
    }

    func contextMenuGetInfo(urls: [URL]) {
        FileOperations.getInfo(urls: urls)
    }

    func contextMenuRename(urls: [URL]) {
        guard let url = urls.first, urls.count == 1 else { return }
        beginInlineRename(for: url)
    }

    func contextMenuCopy(urls: [URL]) {
        FileOperations.copyToPasteboard(urls: urls)
    }

    func contextMenuDuplicate(urls: [URL]) {
        try? FileOperations.duplicate(urls: urls)
        reloadDirectory()
    }

    func contextMenuMakeAlias(urls: [URL]) {
        urls.forEach { try? FileOperations.makeAlias(for: $0) }
        reloadDirectory()
    }

    func contextMenuCompress(urls: [URL]) {
        try? FileOperations.compress(urls: urls)
        reloadDirectory()
    }

    func contextMenuShare(service: NSSharingService, urls: [URL]) {
        service.perform(withItems: urls)
    }

    func contextMenuSetTags(_ tags: [String], on url: URL) {
        try? FileOperations.setTags(tags, on: url)
        reloadDirectory()
    }

    func contextMenuMoveToTrash(urls: [URL]) {
        try? FileOperations.moveToTrash(urls: urls)
        reloadDirectory()
    }
}

extension FileListViewController: NSTextFieldDelegate {
    func controlTextDidEndEditing(_ obj: Notification) {
        guard let field = renameField, field === obj.object as? NSTextField else { return }
        let row = field.tag
        guard row >= 0, row < items.count else { finishRenameCleanup(); return }
        let item = items[row]
        let newName = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if !newName.isEmpty, newName != item.name {
            _ = try? FileOperations.rename(from: item.url, to: newName)
        }
        finishRenameCleanup()
        reloadDirectory()
    }

    private func finishRenameCleanup() {
        renameField?.removeFromSuperview()
        renameField = nil
        tableView.enumerateAvailableRowViews { cell, _ in
            if let c = cell as? NSTableCellView {
                c.textField?.isHidden = false
            }
        }
    }
}