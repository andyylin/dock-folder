import AppKit
import Quartz

final class FileListViewController: NSViewController, FileContextMenuDelegate, NSTableViewDataSource, NSTableViewDelegate {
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
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 320, height: 420))
        self.view = container

        backButton.bezelStyle = .rounded
        backButton.target = self
        backButton.action = #selector(goBack)
        backButton.translatesAutoresizingMaskIntoConstraints = false

        headerLabel.font = .boldSystemFont(ofSize: 13)
        headerLabel.lineBreakMode = .byTruncatingMiddle
        headerLabel.translatesAutoresizingMaskIntoConstraints = false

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

        emptyLabel.alignment = .center
        emptyLabel.textColor = .secondaryLabelColor
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(backButton)
        container.addSubview(headerLabel)
        container.addSubview(scrollView)
        container.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            backButton.topAnchor.constraint(equalTo: container.topAnchor, constant: 10),
            backButton.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 10),
            headerLabel.centerYAnchor.constraint(equalTo: backButton.centerYAnchor),
            headerLabel.leadingAnchor.constraint(equalTo: backButton.trailingAnchor, constant: 12),
            headerLabel.trailingAnchor.constraint(lessThanOrEqualTo: container.trailingAnchor, constant: -10),
            scrollView.topAnchor.constraint(equalTo: backButton.bottomAnchor, constant: 8),
            scrollView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            emptyLabel.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor),
        ])

        reloadDirectory()
    }

    func refreshRootIfNeeded() {
        clampCurrentToRoot()
        reloadDirectory()
    }

    func beginClickOutsideMonitoring(for panel: NSPanel) {
        endClickOutsideMonitoring()
        clickOutsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self, weak panel] event in
            guard let self, let panel, panel.isVisible else { return }
            let screenPoint = event.locationInWindow
            let frame = panel.frame
            if !frame.contains(NSEvent.mouseLocation) {
                self.onDismiss?()
            }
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
        monitor?.stop()
        items = FileListSorter.sortedItems(in: currentFolderURL)
        emptyLabel.isHidden = !items.isEmpty
        tableView.reloadData()
        updateBackButton()

        monitor = DirectoryMonitor(url: currentFolderURL)
        monitor?.onChange = { [weak self] in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                self?.reloadDirectory()
            }
        }
        monitor?.start()
    }

    private func selectedURLs() -> [URL] {
        tableView.selectedRowIndexes.map { items[$0].url }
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