import AppKit

final class FileListPanelController: NSObject {
    private var panel: NSPanel?
    private var listController: FileListViewController?
    private(set) var isVisible = false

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
        if isVisible {
            hide()
        } else {
            show()
        }
    }

    func show() {
        if panel == nil {
            buildPanel()
        }
        guard let panel, let listController else { return }
        positionPanel(panel)
        listController.reloadDirectoryIfNeeded()
        panel.orderFrontRegardless()
        listController.beginClickOutsideMonitoring(for: panel)
        isVisible = true
    }

    func hide() {
        listController?.endClickOutsideMonitoring()
        panel?.orderOut(nil)
        isVisible = false
    }

    private func buildPanel() {
        let controller = FileListViewController(rootFolderURL: rootFolderURL)
        controller.onDismiss = { [weak self] in self?.hide() }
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
        panel.contentViewController = controller
        panel.backgroundColor = .windowBackgroundColor
        self.panel = panel
    }

    private func positionPanel(_ panel: NSPanel) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        let size = panel.frame.size
        let x = visible.midX - size.width / 2
        let y = visible.minY + 8
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }
}

private extension FileListViewController {
    func reloadDirectoryIfNeeded() {
        refreshRootIfNeeded()
    }
}