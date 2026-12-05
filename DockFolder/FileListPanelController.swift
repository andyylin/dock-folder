import AppKit

final class FileListPanelController: NSObject {
    private var panel: NSPanel?
    private var listController: FileListViewController?
    private(set) var isVisible = false
    var onSortUIChanged: (() -> Void)?

    var rootFolderURL: URL {
        didSet {
            listController?.rootFolderURL = rootFolderURL
            listController?.refreshRootIfNeeded()
        }
    }

    init(rootFolderURL: URL) {
        self.rootFolderURL = rootFolderURL
        super.init()
    }

    func toggle() {
        DockFolderTrace.log("toggle visible=\(isVisible)")
        if isVisible {
            hide()
        } else {
            show()
        }
    }

    func show() {
        DockFolderTrace.log("show enter panelNil=\(panel == nil)")
        if panel == nil {
            buildPanel()
        }
        DockFolderTrace.log("show after build panelNil=\(panel == nil) listNil=\(listController == nil)")
        guard let panel, let listController else { return }
        positionPanel(panel)
        panel.orderFrontRegardless()
        positionPanel(panel)
        DockFolderTrace.log("shown frame=\(panel.frame)")
        listController.beginClickOutsideMonitoring(for: panel)
        isVisible = true
        DockFolderTrace.log("shown frame=\(panel.frame)")
        DispatchQueue.main.async { [weak self] in
            guard let self, let panel = self.panel, self.isVisible else { return }
            listController.reloadDirectoryIfNeeded()
            self.positionPanel(panel)
        }
    }

    func resort(ifMode mode: FolderViewMode) {
        guard mode == FolderSettingsStore.shared.viewMode else { return }
        listController?.resortVisibleItems()
    }

    func resortCurrentView() {
        listController?.resortVisibleItems()
    }

    func importDroppedURLs(_ urls: [URL], optionKeyDown: Bool) {
        listController?.importDroppedURLs(urls, optionKeyDown: optionKeyDown)
    }

    var shownFolderURL: URL {
        listController?.currentFolderURL ?? rootFolderURL
    }

    func hide() {
        DockFolderTrace.log("hide")
        listController?.endClickOutsideMonitoring()
        panel?.orderOut(nil)
        isVisible = false
    }

    private func buildPanel() {
        DockFolderTrace.log("build enter")
        let controller = FileListViewController(rootFolderURL: rootFolderURL)
        controller.onDismiss = { [weak self] in self?.hide() }
        controller.onLayoutChange = { [weak self] in
            guard let self, let panel = self.panel, self.isVisible else { return }
            self.positionPanel(panel)
        }
        controller.onSortUIChanged = { [weak self] in
            self?.onSortUIChanged?()
        }
        listController = controller

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 420),
            styleMask: [.nonactivatingPanel, .titled, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.backgroundColor = .windowBackgroundColor
        DockFolderTrace.log("build before content")
        panel.contentViewController = controller
        DockFolderTrace.log("build after content")
        self.panel = panel
        DockFolderTrace.log("build exit")
    }

    private func positionPanel(_ panel: NSPanel) {
        let size = listController?.preferredPanelSize ?? FolderViewMode.list.panelSize
        guard let screen = DockIconLocator.dockScreen() ?? NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        let bottom = DockIconLocator.panelBottom(on: screen)
        var origin = NSPoint(x: visible.midX - size.width / 2, y: bottom)
        if let anchor = DockIconLocator.iconAnchor() {
            origin = NSPoint(x: anchor.x - size.width / 2, y: bottom)
        }
        origin.x = min(max(origin.x, visible.minX + 4), visible.maxX - size.width - 4)
        origin.y = min(max(origin.y, visible.minY + 4), visible.maxY - size.height - 4)
        DockFolderTrace.log("position mouse=\(NSEvent.mouseLocation) anchor=\(String(describing: DockIconLocator.iconAnchor())) origin=\(origin)")
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
    }
}

private extension FileListViewController {
    func reloadDirectoryIfNeeded() {
        refreshRootIfNeeded()
    }
}