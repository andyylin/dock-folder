import AppKit

final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let store = FolderSettingsStore.shared
    private let pathLabel = NSTextField(labelWithString: "")
    private let sortHeading = NSTextField(labelWithString: "Sort")
    private let sortKeyPopup = NSPopUpButton()
    private let sortDirectionPopup = NSPopUpButton()
    private let sortGroupingPopup = NSPopUpButton()
    private var displayedSortMode: FolderViewMode?
    private var onFolderChanged: ((URL) -> Void)?
    private var onSortChanged: ((FolderViewMode) -> Void)?
    private var onSortGroupingChanged: (() -> Void)?

    convenience init(
        onFolderChanged: @escaping (URL) -> Void,
        onSortChanged: @escaping (FolderViewMode) -> Void,
        onSortGroupingChanged: @escaping () -> Void
    ) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 440, height: 270),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Dock Folder Settings"
        window.collectionBehavior = [.moveToActiveSpace, .canJoinAllSpaces]
        self.init(window: window)
        self.onFolderChanged = onFolderChanged
        self.onSortChanged = onSortChanged
        self.onSortGroupingChanged = onSortGroupingChanged
        window.delegate = self
        setupContent()
        updatePathLabel()
        refreshFromStore()
    }

    private func setupContent() {
        guard let content = window?.contentView else { return }

        let title = NSTextField(labelWithString: "Folder shown on the Dock icon")
        title.font = .boldSystemFont(ofSize: 13)
        title.translatesAutoresizingMaskIntoConstraints = false

        pathLabel.lineBreakMode = .byTruncatingMiddle
        pathLabel.translatesAutoresizingMaskIntoConstraints = false

        let chooseButton = NSButton(title: "Choose Folder…", target: self, action: #selector(chooseFolder))
        chooseButton.translatesAutoresizingMaskIntoConstraints = false

        let useDownloads = NSButton(title: "Use Downloads", target: self, action: #selector(useDownloads))
        useDownloads.translatesAutoresizingMaskIntoConstraints = false

        sortHeading.font = .boldSystemFont(ofSize: 13)
        sortHeading.translatesAutoresizingMaskIntoConstraints = false
        fillSortPopups()
        fillSortGroupingPopup()

        content.addSubview(title)
        content.addSubview(pathLabel)
        content.addSubview(chooseButton)
        content.addSubview(useDownloads)
        content.addSubview(sortHeading)
        content.addSubview(sortKeyPopup)
        content.addSubview(sortDirectionPopup)
        content.addSubview(sortGroupingPopup)

        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            title.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            title.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            pathLabel.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 10),
            pathLabel.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            pathLabel.trailingAnchor.constraint(equalTo: title.trailingAnchor),
            chooseButton.topAnchor.constraint(equalTo: pathLabel.bottomAnchor, constant: 16),
            chooseButton.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            useDownloads.centerYAnchor.constraint(equalTo: chooseButton.centerYAnchor),
            useDownloads.leadingAnchor.constraint(equalTo: chooseButton.trailingAnchor, constant: 12),
            sortHeading.topAnchor.constraint(equalTo: chooseButton.bottomAnchor, constant: 20),
            sortHeading.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            sortHeading.trailingAnchor.constraint(equalTo: title.trailingAnchor),
            sortKeyPopup.topAnchor.constraint(equalTo: sortHeading.bottomAnchor, constant: 8),
            sortKeyPopup.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            sortDirectionPopup.centerYAnchor.constraint(equalTo: sortKeyPopup.centerYAnchor),
            sortDirectionPopup.leadingAnchor.constraint(equalTo: sortKeyPopup.trailingAnchor, constant: 12),
            sortDirectionPopup.trailingAnchor.constraint(lessThanOrEqualTo: content.trailingAnchor, constant: -20),
            sortGroupingPopup.topAnchor.constraint(equalTo: sortKeyPopup.bottomAnchor, constant: 10),
            sortGroupingPopup.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            sortGroupingPopup.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -20),
        ])
    }

    private func fillSortGroupingPopup() {
        sortGroupingPopup.translatesAutoresizingMaskIntoConstraints = false
        for grouping in FileSortGrouping.allCases {
            sortGroupingPopup.addItem(withTitle: grouping.title)
            sortGroupingPopup.lastItem?.tag = grouping == .together ? 1 : 2
        }
        sortGroupingPopup.target = self
        sortGroupingPopup.action = #selector(sortGroupingChanged(_:))
    }

    private func fillSortPopups() {
        sortKeyPopup.translatesAutoresizingMaskIntoConstraints = false
        sortKeyPopup.setContentHuggingPriority(.required, for: .horizontal)
        for key in FileSortKey.allCases {
            sortKeyPopup.addItem(withTitle: key.title)
            sortKeyPopup.lastItem?.tag = key.menuTag
        }
        sortKeyPopup.target = self
        sortKeyPopup.action = #selector(sortPopupChanged(_:))

        sortDirectionPopup.translatesAutoresizingMaskIntoConstraints = false
        sortDirectionPopup.setContentHuggingPriority(.required, for: .horizontal)
        for direction in FileSortDirection.allCases {
            sortDirectionPopup.addItem(withTitle: direction.title)
            sortDirectionPopup.lastItem?.tag = direction.menuTag
        }
        sortDirectionPopup.target = self
        sortDirectionPopup.action = #selector(sortPopupChanged(_:))
    }

    func refreshFromStore() {
        let mode = store.viewMode
        displayedSortMode = mode
        sortHeading.stringValue = "Sort for \(viewModeTitle(mode))"
        let method = store.sortMethod(for: mode)
        sortKeyPopup.selectItem(withTag: method.key.menuTag)
        sortDirectionPopup.selectItem(withTag: method.direction.menuTag)
        let groupingTag = store.sortGrouping == .together ? 1 : 2
        sortGroupingPopup.selectItem(withTag: groupingTag)
    }

    private func viewModeTitle(_ mode: FolderViewMode) -> String {
        switch mode {
        case .list:
            return "List"
        case .icons:
            return "Icons"
        case .thumbnails:
            return "Thumbnails"
        }
    }

    override func showWindow(_ sender: Any?) {
        updatePathLabel()
        refreshFromStore()
        super.showWindow(sender)
    }

    func windowDidBecomeKey(_ notification: Notification) {
        updatePathLabel()
        refreshFromStore()
    }

    private func updatePathLabel() {
        pathLabel.stringValue = store.rootFolderURL.path
    }

  @objc private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        panel.directoryURL = store.rootFolderURL
        if panel.runModal() == .OK, let url = panel.url {
            applyFolder(url)
        }
    }

  @objc private func useDownloads() {
        if let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first {
            applyFolder(downloads)
        }
    }

    private func applyFolder(_ url: URL) {
        store.setRootFolder(url)
        updatePathLabel()
        onFolderChanged?(url)
    }

    @objc private func sortPopupChanged(_ sender: NSPopUpButton) {
        guard let mode = displayedSortMode,
              let key = FileSortKey(menuTag: sortKeyPopup.selectedTag()),
              let direction = FileSortDirection(menuTag: sortDirectionPopup.selectedTag()) else { return }
        store.setSortMethod(FileSortMethod(key: key, direction: direction), for: mode)
        onSortChanged?(mode)
    }

    @objc private func sortGroupingChanged(_ sender: NSPopUpButton) {
        let grouping: FileSortGrouping = sender.selectedTag() == 2 ? .foldersFirst : .together
        store.sortGrouping = grouping
        onSortGroupingChanged?()
    }
}