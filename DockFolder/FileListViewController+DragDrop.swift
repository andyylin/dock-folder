import AppKit

private enum OutboundDragState {
    static var sourceURLs: [URL] = []
    static var panelAcceptedDrop = false
}

extension FileListViewController {
    func configureDragAndDrop() {
        let fileURL = NSPasteboard.PasteboardType.fileURL
        tableView.registerForDraggedTypes([fileURL])
        tableView.setDraggingSourceOperationMask([.copy, .move], forLocal: true)
        tableView.setDraggingSourceOperationMask([.copy, .move], forLocal: false)
        gridView.registerForDraggedTypes([fileURL])
        gridView.setDraggingSourceOperationMask([.copy, .move], forLocal: true)
        gridView.setDraggingSourceOperationMask([.copy, .move], forLocal: false)
    }

    func importDroppedURLs(_ urls: [URL], optionKeyDown: Bool) {
        let destination = FileDropPolicy.backgroundDropDestination(shownFolder: currentFolderURL)
        performDrop(sourceURLs: urls, into: destination, optionKeyDown: optionKeyDown)
    }

    private func performDrop(sourceURLs: [URL], into destinationFolder: URL, optionKeyDown: Bool) {
        let destVolume = FileOperations.volumeIdentifier(for: destinationFolder)
        for source in sourceURLs {
            let kind = FileDropPolicy.transferKind(
                optionKeyDown: optionKeyDown,
                sourceVolumeIdentifier: FileOperations.volumeIdentifier(for: source),
                destinationVolumeIdentifier: destVolume
            )
            try? FileOperations.importDroppedItem(from: source, to: destinationFolder, kind: kind)
        }
        reloadDirectory()
    }

    // MARK: - Table dragging source

    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> (any NSPasteboardWriting)? {
        let urls = urlsToDrag(listRow: row)
        return urls.first as NSURL?
    }

    func tableView(
        _ tableView: NSTableView,
        draggingSession session: NSDraggingSession,
        willBeginAt screenPoint: NSPoint,
        forRowIndexes rowIndexes: IndexSet
    ) {
        let urls = urlsToDrag(listRow: rowIndexes.first ?? 0)
        OutboundDragState.sourceURLs = urls
        OutboundDragState.panelAcceptedDrop = false
        writeOutboundFileURLsToPasteboard(session: session, urls: urls)
        self.tableView.noteDragBegan()
        DockFolderTrace.log("drag begin list rows=\(rowIndexes.count)")
        PanelDragGuard.shared.outboundDragWillBegin()
    }

    func tableView(
        _ tableView: NSTableView,
        draggingSession session: NSDraggingSession,
        endedAt screenPoint: NSPoint,
        operation: NSDragOperation
    ) {
        finalizeOutboundDrag(operation: operation)
        PanelDragGuard.shared.outboundDragEnded()
    }

    // MARK: - Table drop destination

    func tableView(
        _ tableView: NSTableView,
        validateDrop info: any NSDraggingInfo,
        proposedRow row: UnsafeMutablePointer<Int>,
        proposedDropOperation dropOperation: UnsafeMutablePointer<NSTableView.DropOperation>
    ) -> NSDragOperation {
        guard let destination = tableDropDestination(proposedRow: row.pointee, dropOperation: dropOperation.pointee) else {
            clearTableDropTarget()
            return []
        }
        let urls = draggedFileURLs(from: info)
        guard !urls.isEmpty else {
            clearTableDropTarget()
            return []
        }
        if urls.containsInvalidDirectoryDrop(into: destination) {
            clearTableDropTarget()
            return []
        }
        if isInternalPanelDrag(info), isTableBackgroundDrop(proposedRow: row.pointee, dropOperation: dropOperation.pointee) {
            clearTableDropTarget()
            return []
        }

        dropOperation.pointee = .on
        if let highlightRow = tableFolderRowForHighlight(proposedRow: row.pointee, dropOperation: dropOperation.pointee) {
            self.tableView.dropTargetRow = highlightRow
        } else {
            clearTableDropTarget()
        }
        return preferredDragOperation(for: urls, destinationFolder: destination, info: info)
    }

    func tableView(
        _ tableView: NSTableView,
        acceptDrop info: any NSDraggingInfo,
        row: Int,
        dropOperation: NSTableView.DropOperation
    ) -> Bool {
        clearTableDropTarget()
        guard let destination = tableDropDestination(proposedRow: row, dropOperation: dropOperation) else { return false }
        let urls = draggedFileURLs(from: info)
        guard !urls.isEmpty, !urls.containsInvalidDirectoryDrop(into: destination) else { return false }
        if isInternalPanelDrag(info), isTableBackgroundDrop(proposedRow: row, dropOperation: dropOperation) {
            return false
        }
        OutboundDragState.panelAcceptedDrop = true
        let option = NSEvent.modifierFlags.contains(.option)
        performDrop(sourceURLs: urls, into: destination, optionKeyDown: option)
        return true
    }

    private func tableDropDestination(proposedRow row: Int, dropOperation: NSTableView.DropOperation) -> URL? {
        if row >= 0, row < items.count {
            let item = items[row]
            if item.isDirectory, dropOperation == .on {
                return item.url.standardizedFileURL
            }
            return nil
        }
        return FileDropPolicy.backgroundDropDestination(shownFolder: currentFolderURL)
    }

    private func isTableBackgroundDrop(proposedRow row: Int, dropOperation: NSTableView.DropOperation) -> Bool {
        if row >= 0, row < items.count, items[row].isDirectory, dropOperation == .on {
            return false
        }
        return true
    }

    private func tableFolderRowForHighlight(proposedRow row: Int, dropOperation: NSTableView.DropOperation) -> Int? {
        guard row >= 0, row < items.count, items[row].isDirectory, dropOperation == .on else { return nil }
        return row
    }

    private func clearTableDropTarget() {
        tableView.dropTargetRow = nil
    }

    // MARK: - Collection dragging source

    func collectionView(
        _ collectionView: NSCollectionView,
        pasteboardWriterForItemAt indexPath: IndexPath
    ) -> (any NSPasteboardWriting)? {
        let urls = urlsToDrag(gridItem: indexPath.item)
        return urls.first as NSURL?
    }

    func collectionView(
        _ collectionView: NSCollectionView,
        draggingSession session: NSDraggingSession,
        willBeginAt screenPoint: NSPoint,
        forItemsAt indexPaths: Set<IndexPath>
    ) {
        let index = indexPaths.first?.item ?? 0
        let urls = urlsToDrag(gridItem: index)
        OutboundDragState.sourceURLs = urls
        OutboundDragState.panelAcceptedDrop = false
        writeOutboundFileURLsToPasteboard(session: session, urls: urls)
        self.gridView.noteDragBegan()
        DockFolderTrace.log("drag begin grid items=\(indexPaths.count)")
        PanelDragGuard.shared.outboundDragWillBegin()
    }

    func collectionView(
        _ collectionView: NSCollectionView,
        draggingSession session: NSDraggingSession,
        endedAt screenPoint: NSPoint,
        operation: NSDragOperation
    ) {
        finalizeOutboundDrag(operation: operation)
        PanelDragGuard.shared.outboundDragEnded()
    }

    // MARK: - Collection drop destination

    func collectionView(
        _ collectionView: NSCollectionView,
        validateDrop draggingInfo: any NSDraggingInfo,
        proposedIndexPath indexPath: AutoreleasingUnsafeMutablePointer<IndexPath?>,
        dropOperation: UnsafeMutablePointer<NSCollectionView.DropOperation>
    ) -> NSDragOperation {
        guard let destination = collectionDropDestination(
            proposedIndexPath: indexPath.pointee,
            dropOperation: dropOperation.pointee
        ) else {
            clearGridDropTarget()
            return []
        }
        let urls = draggedFileURLs(from: draggingInfo)
        guard !urls.isEmpty else {
            clearGridDropTarget()
            return []
        }
        if urls.containsInvalidDirectoryDrop(into: destination) {
            clearGridDropTarget()
            return []
        }
        if isInternalPanelDrag(draggingInfo), isCollectionBackgroundDrop(
            proposedIndexPath: indexPath.pointee,
            dropOperation: dropOperation.pointee
        ) {
            clearGridDropTarget()
            return []
        }

        dropOperation.pointee = .on
        if let highlight = collectionFolderIndexPath(
            proposedIndexPath: indexPath.pointee,
            dropOperation: dropOperation.pointee
        ) {
            gridView.dropTargetIndexPath = highlight
        } else {
            clearGridDropTarget()
        }
        return preferredDragOperation(for: urls, destinationFolder: destination, info: draggingInfo)
    }

    func collectionView(
        _ collectionView: NSCollectionView,
        acceptDrop draggingInfo: any NSDraggingInfo,
        indexPath: IndexPath,
        dropOperation: NSCollectionView.DropOperation
    ) -> Bool {
        clearGridDropTarget()
        let proposedIndexPath = collectionProposedIndexPath(for: indexPath, dropOperation: dropOperation)
        guard let destination = collectionDropDestination(
            proposedIndexPath: proposedIndexPath,
            dropOperation: dropOperation
        ) else { return false }
        let urls = draggedFileURLs(from: draggingInfo)
        guard !urls.isEmpty, !urls.containsInvalidDirectoryDrop(into: destination) else { return false }
        if isInternalPanelDrag(draggingInfo), isCollectionBackgroundDrop(
            proposedIndexPath: proposedIndexPath,
            dropOperation: dropOperation
        ) {
            return false
        }
        OutboundDragState.panelAcceptedDrop = true
        let option = NSEvent.modifierFlags.contains(.option)
        performDrop(sourceURLs: urls, into: destination, optionKeyDown: option)
        return true
    }

    private func collectionDropDestination(
        proposedIndexPath indexPath: IndexPath?,
        dropOperation: NSCollectionView.DropOperation
    ) -> URL? {
        if let indexPath, indexPath.item < items.count, dropOperation == .on {
            let item = items[indexPath.item]
            if item.isDirectory {
                return item.url.standardizedFileURL
            }
            return nil
        }
        return FileDropPolicy.backgroundDropDestination(shownFolder: currentFolderURL)
    }

    private func isCollectionBackgroundDrop(
        proposedIndexPath indexPath: IndexPath?,
        dropOperation: NSCollectionView.DropOperation
    ) -> Bool {
        guard let indexPath, indexPath.item < items.count, dropOperation == .on else { return true }
        return !items[indexPath.item].isDirectory
    }

    private func collectionFolderIndexPath(
        proposedIndexPath indexPath: IndexPath?,
        dropOperation: NSCollectionView.DropOperation
    ) -> IndexPath? {
        guard let indexPath, indexPath.item < items.count, items[indexPath.item].isDirectory, dropOperation == .on else {
            return nil
        }
        return indexPath
    }

    private func collectionProposedIndexPath(
        for indexPath: IndexPath,
        dropOperation: NSCollectionView.DropOperation
    ) -> IndexPath? {
        guard dropOperation == .on, indexPath.item < items.count, items[indexPath.item].isDirectory else {
            return nil
        }
        return indexPath
    }

    private func clearGridDropTarget() {
        gridView.dropTargetIndexPath = nil
    }

    // MARK: - Shared helpers

    private func urlsToDrag(listRow row: Int) -> [URL] {
        if tableView.selectedRowIndexes.contains(row) {
            return selectedURLs()
        }
        guard items.indices.contains(row) else { return [] }
        return [items[row].url]
    }

    private func urlsToDrag(gridItem index: Int) -> [URL] {
        let path = IndexPath(item: index, section: 0)
        if gridView.selectionIndexPaths.contains(path) {
            return selectedURLs()
        }
        guard items.indices.contains(index) else { return [] }
        return [items[index].url]
    }

    private func draggedFileURLs(from info: any NSDraggingInfo) -> [URL] {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        let objects = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options)
        return objects?.compactMap { $0 as? URL } ?? []
    }

    private func isInternalPanelDrag(_ info: any NSDraggingInfo) -> Bool {
        guard let sourceView = info.draggingSource as? NSView else { return false }
        return sourceView === tableView
            || sourceView === gridView
            || sourceView.isDescendant(of: tableView)
            || sourceView.isDescendant(of: gridView)
    }

    private func preferredDragOperation(
        for sourceURLs: [URL],
        destinationFolder: URL,
        info: any NSDraggingInfo
    ) -> NSDragOperation {
        let destVolume = FileOperations.volumeIdentifier(for: destinationFolder)
        let option = NSEvent.modifierFlags.contains(.option)
        let wantsCopy = sourceURLs.contains { url in
            FileDropPolicy.transferKind(
                optionKeyDown: option,
                sourceVolumeIdentifier: FileOperations.volumeIdentifier(for: url),
                destinationVolumeIdentifier: destVolume
            ) == .copy
        }
        return wantsCopy ? .copy : .move
    }

    private func writeOutboundFileURLsToPasteboard(session: NSDraggingSession, urls: [URL]) {
        guard !urls.isEmpty else { return }
        session.draggingPasteboard.clearContents()
        session.draggingPasteboard.writeObjects(urls as [NSURL])
    }

    private func finalizeOutboundDrag(operation: NSDragOperation) {
        let urls = OutboundDragState.sourceURLs
        let acceptedInside = OutboundDragState.panelAcceptedDrop
        OutboundDragState.sourceURLs = []
        OutboundDragState.panelAcceptedDrop = false
        guard operation == .move, !acceptedInside else { return }

        let fileManager = FileManager.default
        var removedAny = false
        for url in urls where fileManager.fileExists(atPath: url.path) {
            if (try? fileManager.removeItem(at: url)) != nil {
                removedAny = true
            }
        }
        if removedAny {
            reloadDirectory()
        }
    }

}

private extension Array where Element == URL {
    func containsInvalidDirectoryDrop(into destinationFolder: URL) -> Bool {
        for url in self {
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
                continue
            }
            if FileDropPolicy.isInvalidFolderDrop(movedFolder: url, into: destinationFolder) {
                return true
            }
        }
        return false
    }
}