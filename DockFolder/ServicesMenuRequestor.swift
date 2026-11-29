import AppKit
import Foundation

/// Supplies file URLs to the system Services menu when the submenu opens.
final class ServicesMenuRequestor: NSObject, NSServicesMenuRequestor {
    var fileURLs: [URL] = []

  @objc func validRequestor(forSendType sendType: NSPasteboard.PasteboardType?, returnType: NSPasteboard.PasteboardType?) -> Any? {
        self
    }

  @objc func writeSelection(to pboard: NSPasteboard, types: [NSPasteboard.PasteboardType]) -> Bool {
        guard !fileURLs.isEmpty else { return false }
        if types.contains(.fileURL) {
            return pboard.writeObjects(fileURLs as [NSURL])
        }
        let filenames = NSPasteboard.PasteboardType("NSFilenamesPboardType")
        if types.contains(filenames) {
            return pboard.setPropertyList(fileURLs.map(\.path), forType: filenames)
        }
        return false
    }
}

enum ServicesMenuBuilder {
    static func makeServicesSubmenu(requestor: ServicesMenuRequestor, urls: [URL]) -> NSMenu {
        requestor.fileURLs = urls
        NSApp.servicesProvider = requestor
        let submenu = NSMenu(title: "Services")
        let helper = ServicesMenuDelegate(requestor: requestor)
        objc_setAssociatedObject(submenu, &AssociatedKeys.delegateKey, helper, .OBJC_ASSOCIATION_RETAIN)
        submenu.delegate = helper
        return submenu
    }
}

private enum AssociatedKeys {
    static var delegateKey: UInt8 = 0
}

private final class ServicesMenuDelegate: NSObject, NSMenuDelegate {
    private let requestor: ServicesMenuRequestor

    init(requestor: ServicesMenuRequestor) {
        self.requestor = requestor
    }

    func menuWillOpen(_ menu: NSMenu) {
        NSApp.servicesProvider = requestor
        NSApp.servicesMenu = menu
        let pb = NSPasteboard(name: .drag)
        pb.clearContents()
        pb.writeObjects(requestor.fileURLs as [NSURL])
    }
}