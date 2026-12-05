import Foundation

/// Keeps the floating panel open while an outbound drag is active and through its ending mouse-up.
final class PanelDragGuard {
    static let shared = PanelDragGuard()

    private(set) var dragInProgress = false
    private var suppressDismissForEndingMouseUp = false

    private init() {}

    func outboundDragWillBegin() {
        dragInProgress = true
    }

    func outboundDragEnded() {
        dragInProgress = false
        suppressDismissForEndingMouseUp = true
    }

  /// Returns `true` when click-outside handling should ignore this event.
    func consumeMouseUpIfNeeded() -> Bool {
        guard suppressDismissForEndingMouseUp else { return false }
        suppressDismissForEndingMouseUp = false
        return true
    }

    var blocksClickOutsideDismiss: Bool {
        dragInProgress
    }
}