import AppKit
import Foundation

/// Delegate callbacks for menu actions — wired by the file list UI.
protocol FileContextMenuDelegate: AnyObject {
    func contextMenuOpen(urls: [URL])
    func contextMenuOpenWith(appURL: URL, urls: [URL])
    func contextMenuOpenWithOther(urls: [URL])
    func contextMenuQuickLook(urls: [URL], initial: URL)
    func contextMenuShowInFinder(urls: [URL])
    func contextMenuGetInfo(urls: [URL])
    func contextMenuRename(urls: [URL])
    func contextMenuCopy(urls: [URL])
    func contextMenuDuplicate(urls: [URL])
    func contextMenuMakeAlias(urls: [URL])
    func contextMenuCompress(urls: [URL])
    func contextMenuShare(service: NSSharingService, urls: [URL])
    func contextMenuSetTags(_ tags: [String], on url: URL)
    func contextMenuMoveToTrash(urls: [URL])
}

/// Builds the Finder-style shortcut menu for the file list.
final class FileContextMenuBuilder: NSObject {
    weak var delegate: FileContextMenuDelegate?
    private let requestor = ServicesMenuRequestor()

    override init() {
        super.init()
    }

    func buildMenu(for urls: [URL]) -> NSMenu {
        guard let primary = urls.first else {
            return NSMenu()
        }

        let menu = NSMenu()
        menu.addItem(item(title: "Open", action: #selector(handleOpen(_:)), target: self, urls: urls))
        menu.addItem(openWithItem(urls: urls, primary: primary))
        menu.addItem(item(title: "Quick Look", action: #selector(handleQuickLook(_:)), key: " ", urls: urls))

        menu.addItem(.separator())

        menu.addItem(item(title: "Show in Finder", action: #selector(handleShowInFinder(_:)), target: self, urls: urls))
        menu.addItem(item(title: "Get Info", action: #selector(handleGetInfo(_:)), key: "i", urls: urls, modifier: [.command]))

        let rename = item(title: "Rename", action: #selector(handleRename(_:)), key: "", urls: urls)
        rename.isEnabled = urls.count == 1
        menu.addItem(rename)

        menu.addItem(.separator())

        menu.addItem(item(title: "Copy", action: #selector(handleCopy(_:)), key: "c", urls: urls, modifier: [.command]))
        menu.addItem(item(title: "Duplicate", action: #selector(handleDuplicate(_:)), key: "d", urls: urls, modifier: [.command]))
        menu.addItem(item(title: "Make Alias", action: #selector(handleMakeAlias(_:)), target: self, urls: urls))
        menu.addItem(item(title: "Compress", action: #selector(handleCompress(_:)), target: self, urls: urls))

        menu.addItem(shareItem(urls: urls))
        menu.addItem(tagsItem(urls: urls))

        menu.addItem(.separator())

        menu.addItem(item(title: "Move to Trash", action: #selector(handleTrash(_:)), key: "\u{7f}", urls: urls, modifier: [.command]))

        menu.addItem(.separator())

        let servicesItem = NSMenuItem(title: "Services", action: nil, keyEquivalent: "")
        servicesItem.submenu = ServicesMenuBuilder.makeServicesSubmenu(requestor: requestor, urls: urls)
        menu.addItem(servicesItem)

        return menu
    }

    /// Top-level menu item titles in order (submenu parents included; not separator titles).
    static func expectedTopLevelTitles(singleSelection: Bool) -> [String] {
        var titles = [
            "Open",
            "Open With",
            "Quick Look",
            "Show in Finder",
            "Get Info",
            "Rename",
            "Copy",
            "Duplicate",
            "Make Alias",
            "Compress",
            "Share",
            "Tags",
            "Move to Trash",
            "Services",
        ]
        if !singleSelection {
            _ = titles
        }
        return titles
    }

    func topLevelTitles(in menu: NSMenu) -> [String] {
        menu.items.compactMap { item in
            if item.isSeparatorItem { return nil }
            return item.title
        }
    }

    private func item(
        title: String,
        action: Selector,
        target: AnyObject? = nil,
        key: String = "",
        urls: [URL],
        modifier: NSEvent.ModifierFlags = []
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = target ?? self
        item.representedObject = urls
        if !modifier.isEmpty {
            item.keyEquivalentModifierMask = modifier
        }
        return item
    }

    private func openWithItem(urls: [URL], primary: URL) -> NSMenuItem {
        let parent = NSMenuItem(title: "Open With", action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        for appURL in FileOperations.applications(forOpening: primary) {
            let name = (try? appURL.resourceValues(forKeys: [.localizedNameKey]))?.localizedName
                ?? appURL.deletingPathExtension().lastPathComponent
            let sub = NSMenuItem(title: name, action: #selector(handleOpenWithApp(_:)), keyEquivalent: "")
            sub.target = self
            sub.representedObject = MenuPayload(urls: urls, appURL: appURL)
            submenu.addItem(sub)
        }
        let other = NSMenuItem(title: "Other…", action: #selector(handleOpenWithOther(_:)), keyEquivalent: "")
        other.target = self
        other.representedObject = urls
        submenu.addItem(other)
        parent.submenu = submenu
        return parent
    }

    private func shareItem(urls: [URL]) -> NSMenuItem {
        let parent = NSMenuItem(title: "Share", action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        for service in NSSharingService.sharingServices(forItems: urls) {
            let sub = NSMenuItem(title: service.title, action: #selector(handleShare(_:)), keyEquivalent: "")
            sub.target = self
            sub.representedObject = MenuPayload(urls: urls, service: service)
            if let image = service.image {
                sub.image = image
            }
            submenu.addItem(sub)
        }
        if submenu.items.isEmpty {
            let disabled = NSMenuItem(title: "No Share Services", action: nil, keyEquivalent: "")
            disabled.isEnabled = false
            submenu.addItem(disabled)
        }
        parent.submenu = submenu
        return parent
    }

    private func tagsItem(urls: [URL]) -> NSMenuItem {
        let parent = NSMenuItem(title: "Tags", action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        guard urls.count == 1 else {
            let multi = NSMenuItem(title: "Select one item for tags", action: nil, keyEquivalent: "")
            multi.isEnabled = false
            submenu.addItem(multi)
            parent.submenu = submenu
            return parent
        }
        let url = urls[0]
        let current = Set(FileOperations.readTags(for: url))
        let favoriteTags = UserDefaults.standard.stringArray(forKey: "NSFavoriteTagNames") ?? []
        let allTags = Array(Set(favoriteTags + Array(current))).sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        for tag in allTags {
            let sub = NSMenuItem(title: tag, action: #selector(handleToggleTag(_:)), keyEquivalent: "")
            sub.target = self
            sub.representedObject = MenuPayload(urls: [url], tag: tag)
            sub.state = current.contains(tag) ? .on : .off
            if let color = TagColors.color(for: tag) {
                sub.image = TagColors.swatch(color: color)
            }
            submenu.addItem(sub)
        }
        if allTags.isEmpty {
            let none = NSMenuItem(title: "No Tags", action: nil, keyEquivalent: "")
            none.isEnabled = false
            submenu.addItem(none)
        }
        parent.submenu = submenu
        return parent
    }

    private final class MenuPayload: NSObject {
        let urls: [URL]
        var appURL: URL?
        var service: NSSharingService?
        var tag: String?

        init(urls: [URL], appURL: URL? = nil, service: NSSharingService? = nil, tag: String? = nil) {
            self.urls = urls
            self.appURL = appURL
            self.service = service
            self.tag = tag
        }
    }

  @objc private func handleOpen(_ sender: NSMenuItem) {
        guard let urls = sender.representedObject as? [URL] else { return }
        delegate?.contextMenuOpen(urls: urls)
    }

  @objc private func handleOpenWithApp(_ sender: NSMenuItem) {
        guard let payload = sender.representedObject as? MenuPayload,
              let appURL = payload.appURL else { return }
        delegate?.contextMenuOpenWith(appURL: appURL, urls: payload.urls)
    }

  @objc private func handleOpenWithOther(_ sender: NSMenuItem) {
        guard let urls = sender.representedObject as? [URL] else { return }
        delegate?.contextMenuOpenWithOther(urls: urls)
    }

  @objc private func handleQuickLook(_ sender: NSMenuItem) {
        guard let urls = sender.representedObject as? [URL], let first = urls.first else { return }
        delegate?.contextMenuQuickLook(urls: urls, initial: first)
    }

  @objc private func handleShowInFinder(_ sender: NSMenuItem) {
        guard let urls = sender.representedObject as? [URL] else { return }
        delegate?.contextMenuShowInFinder(urls: urls)
    }

  @objc private func handleGetInfo(_ sender: NSMenuItem) {
        guard let urls = sender.representedObject as? [URL] else { return }
        delegate?.contextMenuGetInfo(urls: urls)
    }

  @objc private func handleRename(_ sender: NSMenuItem) {
        guard let urls = sender.representedObject as? [URL] else { return }
        delegate?.contextMenuRename(urls: urls)
    }

  @objc private func handleCopy(_ sender: NSMenuItem) {
        guard let urls = sender.representedObject as? [URL] else { return }
        delegate?.contextMenuCopy(urls: urls)
    }

  @objc private func handleDuplicate(_ sender: NSMenuItem) {
        guard let urls = sender.representedObject as? [URL] else { return }
        delegate?.contextMenuDuplicate(urls: urls)
    }

  @objc private func handleMakeAlias(_ sender: NSMenuItem) {
        guard let urls = sender.representedObject as? [URL] else { return }
        delegate?.contextMenuMakeAlias(urls: urls)
    }

  @objc private func handleCompress(_ sender: NSMenuItem) {
        guard let urls = sender.representedObject as? [URL] else { return }
        delegate?.contextMenuCompress(urls: urls)
    }

  @objc private func handleShare(_ sender: NSMenuItem) {
        guard let payload = sender.representedObject as? MenuPayload,
              let service = payload.service else { return }
        delegate?.contextMenuShare(service: service, urls: payload.urls)
    }

  @objc private func handleToggleTag(_ sender: NSMenuItem) {
        guard let payload = sender.representedObject as? MenuPayload,
              let tag = payload.tag,
              let url = payload.urls.first else { return }
        var tags = FileOperations.readTags(for: url)
        if tags.contains(tag) {
            tags.removeAll { $0 == tag }
        } else {
            tags.append(tag)
        }
        delegate?.contextMenuSetTags(tags, on: url)
    }

  @objc private func handleTrash(_ sender: NSMenuItem) {
        guard let urls = sender.representedObject as? [URL] else { return }
        delegate?.contextMenuMoveToTrash(urls: urls)
    }
}

enum TagColors {
    static func color(for tag: String) -> NSColor? {
        let index = (UserDefaults.standard.stringArray(forKey: "NSFavoriteTagNames") ?? []).firstIndex(of: tag)
        guard let index else { return .controlAccentColor }
        switch index % 8 {
        case 0: return .systemGray
        case 1: return .systemPurple
        case 2: return .systemBlue
        case 3: return .systemYellow
        case 4: return .systemGreen
        case 5: return .systemOrange
        case 6: return .systemRed
        default: return .systemBrown
        }
    }

    static func swatch(color: NSColor) -> NSImage {
        let size = NSSize(width: 12, height: 12)
        let image = NSImage(size: size)
        image.lockFocus()
        color.setFill()
        NSBezierPath(ovalIn: NSRect(origin: .zero, size: size)).fill()
        image.unlockFocus()
        return image
    }
}