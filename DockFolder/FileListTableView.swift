import AppKit

final class FileListTableView: NSTableView {
    weak var menuProvider: FileListViewController?
    private var dragBeganThisClick = false

    func noteDragBegan() {
        dragBeganThisClick = true
    }

    override func mouseDown(with event: NSEvent) {
        dragBeganThisClick = false
        let row = row(at: convert(event.locationInWindow, from: nil))
        let flags = event.modifierFlags
        let secondary = event.type == .rightMouseDown || flags.contains(.control)
        super.mouseDown(with: event)
        guard !secondary, !dragBeganThisClick, row >= 0 else { return }
        if flags.contains(.command) || flags.contains(.shift) { return }
        menuProvider?.openFromPrimaryClick(listRow: row)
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