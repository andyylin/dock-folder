import AppKit

final class FileListTableView: NSTableView {
    weak var menuProvider: FileListViewController?
    private var dragBeganThisClick = false
    private var pendingOpenRow: Int?
    private var pendingOpenPoint: NSPoint?

    func noteDragBegan() {
        dragBeganThisClick = true
        pendingOpenRow = nil
        pendingOpenPoint = nil
    }

    override func mouseDown(with event: NSEvent) {
        dragBeganThisClick = false
        pendingOpenRow = nil
        pendingOpenPoint = nil
        let row = row(at: convert(event.locationInWindow, from: nil))
        let flags = event.modifierFlags
        let secondary = event.type == .rightMouseDown || flags.contains(.control)
        super.mouseDown(with: event)
        guard !secondary, row >= 0 else { return }
        if flags.contains(.command) || flags.contains(.shift) { return }
        if dragBeganThisClick || leftButtonIsDown || pointerMoved(from: event) {
            pendingOpenRow = row
            pendingOpenPoint = event.locationInWindow
            return
        }
        menuProvider?.openFromPrimaryClick(listRow: row)
    }

    override func mouseUp(with event: NSEvent) {
        let row = pendingOpenRow
        let start = pendingOpenPoint
        pendingOpenRow = nil
        pendingOpenPoint = nil
        super.mouseUp(with: event)
        guard let row, !dragBeganThisClick else { return }
        let flags = event.modifierFlags
        if flags.contains(.command) || flags.contains(.shift) || flags.contains(.control) { return }
        if moved(from: start, to: event.locationInWindow) { return }
        menuProvider?.openFromPrimaryClick(listRow: row)
    }

    private var leftButtonIsDown: Bool {
        (NSEvent.pressedMouseButtons & 1) != 0
    }

    private func pointerMoved(from event: NSEvent) -> Bool {
        guard let window = event.window else { return false }
        let now = window.convertPoint(fromScreen: NSEvent.mouseLocation)
        return moved(from: event.locationInWindow, to: now)
    }

    private func moved(from start: NSPoint?, to end: NSPoint) -> Bool {
        guard let start else { return false }
        let dx = end.x - start.x
        let dy = end.y - start.y
        return (dx * dx + dy * dy) > 16
    }

    var dropTargetRow: Int? {
        didSet {
            if let oldValue, oldValue != dropTargetRow {
                refreshDropHighlight(at: oldValue)
            }
            if let dropTargetRow {
                refreshDropHighlight(at: dropTargetRow)
            }
        }
    }

    private func refreshDropHighlight(at row: Int) {
        guard let rowView = rowView(atRow: row, makeIfNecessary: false) as? FileListTableRowView else { return }
        rowView.showsDropHighlight = row == dropTargetRow
    }

    override func didAdd(_ rowView: NSTableRowView, forRow row: Int) {
        super.didAdd(rowView, forRow: row)
        guard let view = rowView as? FileListTableRowView else { return }
        view.showsDropHighlight = row == dropTargetRow
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let point = convert(event.locationInWindow, from: nil)
        let row = row(at: point)
        guard row >= 0 else { return nil }
        if !selectedRowIndexes.contains(row) {
            selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        }
        return menuProvider?.contextMenuForSelection()
    }
}

final class FileListTableRowView: NSTableRowView {
    var showsDropHighlight = false {
        didSet { needsDisplay = true }
    }

    override func drawBackground(in dirtyRect: NSRect) {
        if showsDropHighlight {
            NSColor.controlAccentColor.withAlphaComponent(0.28).setFill()
            dirtyRect.fill()
            return
        }
        super.drawBackground(in: dirtyRect)
    }
}