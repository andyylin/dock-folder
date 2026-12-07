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

    private var spaceObserver: NSObjectProtocol?
    private var building = false

    init(rootFolderURL: URL) {
        self.rootFolderURL = rootFolderURL
        super.init()
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            DockFolderTrace.log("space changed")
            self?.hide()
        }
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
        if building {
            DockFolderTrace.log("show skipped reenter")
            return
        }
        building = true
        defer { building = false }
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
        // An ordered-out panel still belongs to the last Space. Dock activation follows it.
        panel?.orderOut(nil)
        panel?.contentViewController = nil
        panel = nil
        listController = nil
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
        panel.isReleasedWhenClosed = false
        // canJoinAllSpaces and moveToActiveSpace together throw, and the panel never appears.
        // moveToActiveSpace shows it here. Hiding destroys it, so a later click cannot jump back.
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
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
        guard let screen = screenForShow() else { return }
        let visible = screen.visibleFrame
        let bottom = DockIconLocator.panelBottom(on: screen)
        let mouse = NSEvent.mouseLocation
        let anchorX = panelAnchorX(on: screen, mouse: mouse, visible: visible)
        var origin = NSPoint(x: anchorX - size.width / 2, y: bottom)
        origin.x = min(max(origin.x, visible.minX + 4), visible.maxX - size.width - 4)
        origin.y = min(max(origin.y, visible.minY + 4), visible.maxY - size.height - 4)
        DockFolderTrace.log("position screen=\(screen.localizedName) mouse=\(mouse) origin=\(origin)")
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
    }

    /// The display under the pointer. The Dock inset screen can be the other monitor.
    private func screenForShow() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        if let hit = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) {
            return hit
        }
        return DockIconLocator.dockScreen() ?? NSScreen.main ?? NSScreen.screens.first
    }

    private func panelAnchorX(on screen: NSScreen, mouse: NSPoint, visible: NSRect) -> CGFloat {
        let strip = DockIconLocator.dockStrip(on: screen).insetBy(dx: 0, dy: -40)
        if strip.contains(mouse) {
            return mouse.x
        }
        if let icon = DockIconLocator.appKitFrame(appName: "Dock Folder"), screen.frame.intersects(icon) {
            return icon.midX
        }
        return visible.midX
    }
}

private extension FileListViewController {
    func reloadDirectoryIfNeeded() {
        refreshRootIfNeeded()
    }
}