import AppKit
import ApplicationServices
import CoreGraphics

/// Finds the Dock Folder tile so the panel can sit on that icon.
enum DockIconLocator {
    static func appKitFrame(appName: String) -> NSRect? {
        if let ax = accessibilityFrame(appName), frameIsOnAScreen(ax) {
            return ax
        }
        if let estimated = estimatedFrame(appName: appName), frameIsOnAScreen(estimated) {
            return estimated
        }
        if let fallback = plistFrame(appName: appName), frameIsOnAScreen(fallback) {
            return fallback
        }
        return nil
    }

    static func dockScreen() -> NSScreen? {
        NSScreen.screens.max { lhs, rhs in
            dockInset(lhs) < dockInset(rhs)
        }
    }

    static func dockStrip(on screen: NSScreen) -> NSRect {
        let frame = screen.frame
        let visible = screen.visibleFrame
        let height = max(visible.minY - frame.minY, 0)
        return NSRect(x: frame.minX, y: frame.minY, width: frame.width, height: height)
    }

    /// The click that opens us lands on the Dock icon, which sits just under the panel.
    /// The magnified icon also sticks up into the gap, so a click there is still ours.
    static func isOwnIconClick(_ point: NSPoint, panelFrame: NSRect) -> Bool {
        guard let screen = dockScreen() else { return false }
        let strip = dockStrip(on: screen)
        let reach = max(panelFrame.minY, strip.maxY)
        let zone = NSRect(x: strip.minX, y: strip.minY, width: strip.width, height: reach - strip.minY)
        guard zone.contains(point) else { return false }
        return point.x >= panelFrame.minX - 12 && point.x <= panelFrame.maxX + 12
    }

    /// Bottom of the panel. Clears the magnified hover icon, not just the Dock bar.
    static func panelBottom(on screen: NSScreen) -> CGFloat {
        let aboveDock = screen.visibleFrame.minY + 6
        guard let plist = dockPlist() else { return aboveDock }
        let mag = plist["magnification"]
        let on = (mag as? Bool) == true || (mag as? Int) == 1 || (mag as? NSNumber)?.intValue == 1
        guard on, (plist["orientation"] as? String ?? "bottom") == "bottom" else { return aboveDock }
        let large = cgFloat(plist["largesize"])
        let iconTop = screen.frame.minY + (large > 1 ? large : 128) + 8
        return max(aboveDock, iconTop)
    }
    static func iconAnchor() -> NSPoint? {
        if let screen = dockScreen() {
            let mouse = NSEvent.mouseLocation
            let strip = dockStrip(on: screen).insetBy(dx: 0, dy: -30)
            if strip.contains(mouse) {
                return mouse
            }
        }
        if let icon = appKitFrame(appName: "Dock Folder") {
            return NSPoint(x: icon.midX, y: icon.midY)
        }
        return nil
    }

    private static func dockInset(_ screen: NSScreen) -> CGFloat {
        let frame = screen.frame
        let visible = screen.visibleFrame
        return max(visible.minY - frame.minY, visible.minX - frame.minX, frame.maxX - visible.maxX)
    }

    /// Used when Accessibility and the Dock window list are both unavailable.
    private static func plistFrame(appName: String) -> NSRect? {
        guard let screen = dockScreen() else { return nil }
        guard let index = persistentAppIndex(named: appName) else { return nil }
        let frame = screen.frame
        let visible = screen.visibleFrame
        let bottom = visible.minY - frame.minY
        guard bottom > 20 else { return nil }
        let pitch = tilePitch()
        let apps = persistentCount("persistent-apps")
        let others = persistentCount("persistent-others")
        let divider: CGFloat = 14
        let total = pitch * CGFloat(apps + others + 1) + divider * 2
        let start = visible.midX - total / 2
        let x = start + pitch * CGFloat(index)
        let side = min(bottom, pitch)
        return NSRect(x: x, y: frame.minY, width: side, height: bottom)
    }

    private static func tilePitch() -> CGFloat {
        guard let plist = dockPlist() else { return 46 }
        let size = plist["tilesize"] as? Double ?? 36
        return CGFloat(size) + 10
    }

    private static func persistentCount(_ key: String) -> Int {
        (dockPlist()?[key] as? [Any])?.count ?? 0
    }

    private static func dockPlist() -> [String: Any]? {
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Preferences/com.apple.dock.plist")
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
    }

    static func promptForAccessIfNeeded() {
        guard !AXIsProcessTrusted() else { return }
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    private static func accessibilityFrame(_ appName: String) -> NSRect? {
        guard AXIsProcessTrusted() else { return nil }
        let docks = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock")
        guard let dock = docks.first else { return nil }
        let app = AXUIElementCreateApplication(dock.processIdentifier)
        return search(app, appName: appName, depth: 0)
    }

    private static func search(_ element: AXUIElement, appName: String, depth: Int) -> NSRect? {
        guard depth < 8 else { return nil }
        if let title = stringAttribute(element, kAXTitleAttribute), title == appName {
            if let frame = frameOf(element) {
                return frame
            }
        }
        guard let children = childrenOf(element) else { return nil }
        for child in children {
            if let found = search(child, appName: appName, depth: depth + 1) {
                return found
            }
        }
        return nil
    }

    private static func childrenOf(_ element: AXUIElement) -> [AXUIElement]? {
        var value: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value)
        guard err == .success, let value else { return nil }
        return value as? [AXUIElement]
    }

    private static func stringAttribute(_ element: AXUIElement, _ name: String) -> String? {
        var value: CFTypeRef?
        let err = AXUIElementCopyAttributeValue(element, name as CFString, &value)
        guard err == .success else { return nil }
        return value as? String
    }

    private static func frameOf(_ element: AXUIElement) -> NSRect? {
        var posValue: CFTypeRef?
        var sizeValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &posValue) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeValue) == .success,
              let posValue, let sizeValue else { return nil }
        var point = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(posValue as! AXValue, .cgPoint, &point),
              AXValueGetValue(sizeValue as! AXValue, .cgSize, &size) else { return nil }
        return appKitRect(fromAX: CGRect(origin: point, size: size))
    }

    /// Accessibility coordinates start at the top left. AppKit starts at the bottom left.
    static func appKitRect(fromAX rect: CGRect) -> NSRect {
        let primaryHeight = NSScreen.screens.map(\.frame.maxY).max() ?? 0
        return NSRect(
            x: rect.origin.x,
            y: primaryHeight - rect.origin.y - rect.height,
            width: rect.width,
            height: rect.height
        )
    }

    private static func estimatedFrame(appName: String) -> NSRect? {
        guard let bar = dockBarFrame() else { return nil }
        let index = persistentAppIndex(named: appName) ?? 0
        let count = max(tileCount(), 1)
        let slot = bar.width / CGFloat(count)
        let side = min(bar.height, 48)
        let x = bar.minX + slot * CGFloat(index) + (slot - side) / 2
        return NSRect(x: x, y: bar.minY, width: side, height: bar.height)
    }

    private static func dockBarFrame() -> NSRect? {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }
        var best: NSRect?
        var bestWidth: CGFloat = 0
        for window in list {
            guard (window[kCGWindowOwnerName as String] as? String) == "Dock" else { continue }
            guard let bounds = window[kCGWindowBounds as String] as? [String: Any] else { continue }
            let x = cgFloat(bounds["X"])
            let y = cgFloat(bounds["Y"])
            let w = cgFloat(bounds["Width"])
            let h = cgFloat(bounds["Height"])
            guard w > 180, h > 20, h < 160, w > bestWidth else { continue }
            bestWidth = w
            best = appKitRect(fromAX: CGRect(x: x, y: y, width: w, height: h))
        }
        return best
    }

    private static func cgFloat(_ value: Any?) -> CGFloat {
        if let n = value as? CGFloat { return n }
        if let n = value as? Double { return CGFloat(n) }
        if let n = value as? Int { return CGFloat(n) }
        return 0
    }

    private static func persistentAppIndex(named name: String) -> Int? {
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Preferences/com.apple.dock.plist")
        guard let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let apps = plist["persistent-apps"] as? [[String: Any]] else { return nil }
        for (index, app) in apps.enumerated() {
            let tile = app["tile-data"] as? [String: Any]
            if tile?["file-label"] as? String == name {
                return index
            }
        }
        return nil
    }

    private static func tileCount() -> Int {
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Preferences/com.apple.dock.plist")
        guard let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return 1
        }
        let apps = (plist["persistent-apps"] as? [Any])?.count ?? 0
        let others = (plist["persistent-others"] as? [Any])?.count ?? 0
        return apps + others + 1
    }

    private static func frameIsOnAScreen(_ rect: NSRect) -> Bool {
        NSScreen.screens.contains { $0.frame.intersects(rect) }
    }
}
