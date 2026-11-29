import AppKit

final class SettingsWindowController: NSWindowController {
    private let store = FolderSettingsStore.shared
    private let pathLabel = NSTextField(labelWithString: "")
    private var onFolderChanged: ((URL) -> Void)?

    convenience init(onFolderChanged: @escaping (URL) -> Void) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 440, height: 160),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Dock Folder Settings"
        self.init(window: window)
        self.onFolderChanged = onFolderChanged
        setupContent()
        updatePathLabel()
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

        content.addSubview(title)
        content.addSubview(pathLabel)
        content.addSubview(chooseButton)
        content.addSubview(useDownloads)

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
        ])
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
}