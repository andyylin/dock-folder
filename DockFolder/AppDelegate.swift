import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var panelController: FileListPanelController!
    private var settingsController: SettingsWindowController?
    private let store = FolderSettingsStore.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.registerServicesMenuSendTypes([.fileURL], returnTypes: [])

        panelController = FileListPanelController(rootFolderURL: store.rootFolderURL)
        panelController.onSortUIChanged = { [weak self] in
            self?.settingsController?.refreshFromStore()
        }
        setupMainMenu()
        updateDockTileIcon()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        DockFolderTrace.log("reopen visible=\(flag)")
        panelController.toggle()
        return false
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        let openItem = menu.addItem(
            withTitle: "Open in Finder",
            action: #selector(openRootInFinder),
            keyEquivalent: ""
        )
        openItem.target = self
        menu.addItem(.separator())
        let settingsItem = menu.addItem(
            withTitle: "Settings…",
            action: #selector(openSettings),
            keyEquivalent: ""
        )
        settingsItem.target = self
        return menu
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if urls.count == 1, let folder = urls.first, folder.hasDirectoryPath {
            store.setRootFolder(folder)
            panelController.rootFolderURL = store.rootFolderURL
            updateDockTileIcon()
            panelController.show()
            return
        }
        guard !urls.isEmpty else { return }
        let optionKey = NSEvent.modifierFlags.contains(.option)
        panelController.show()
        panelController.importDroppedURLs(urls, optionKeyDown: optionKey)
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)

        let appMenu = NSMenu()
        let finderItem = appMenu.addItem(withTitle: "Open in Finder", action: #selector(openRootInFinder), keyEquivalent: "")
        finderItem.target = self
        let settingsItem = appMenu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Dock Folder", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        NSApp.mainMenu = mainMenu
    }

  @objc private func openRootInFinder() {
      NSWorkspace.shared.open(store.rootFolderURL)
  }

  @objc private func openSettings() {
        if settingsController == nil {
            settingsController = SettingsWindowController(
                onFolderChanged: { [weak self] url in
                    guard let self else { return }
                    self.panelController.rootFolderURL = url
                    self.updateDockTileIcon()
                },
                onSortChanged: { [weak self] mode in
                    self?.panelController.resort(ifMode: mode)
                },
                onSortGroupingChanged: { [weak self] in
                    self?.panelController.resortCurrentView()
                }
            )
        }
        settingsController?.showWindow(nil)
        settingsController?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func updateDockTileIcon() {
        let path = store.rootFolderURL.path
        let icon = NSWorkspace.shared.icon(forFile: path)
        NSApp.applicationIconImage = icon
        if let tile = NSApp.dockTile.contentView {
            tile.subviews.forEach { $0.removeFromSuperview() }
        }
        let imageView = NSImageView(frame: NSRect(x: 0, y: 0, width: 128, height: 128))
        imageView.image = icon
        imageView.imageScaling = .scaleProportionallyUpOrDown
        NSApp.dockTile.contentView = imageView
        NSApp.dockTile.display()
    }
}