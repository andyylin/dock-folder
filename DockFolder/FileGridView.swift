import AppKit
import QuickLookThumbnailing

enum FolderViewMode: String {
    case list
    case icons
    case thumbnails

    var panelSize: NSSize {
        switch self {
        case .list:
            return NSSize(width: 340, height: 460)
        case .icons:
            return NSSize(width: 460, height: 400)
        case .thumbnails:
            return NSSize(width: 520, height: 440)
        }
    }

    var itemSize: NSSize {
        switch self {
        case .list:
            return .zero
        case .icons:
            return NSSize(width: 96, height: 112)
        case .thumbnails:
            return NSSize(width: 156, height: 176)
        }
    }

    var imageSide: CGFloat {
        switch self {
        case .list:
            return 20
        case .icons:
            return 56
        case .thumbnails:
            return 124
        }
    }
}

final class FileGridCollectionView: NSCollectionView {
    weak var menuProvider: FileListViewController?
    private var dragBeganThisClick = false
    private var pendingOpenIndex: Int?
    private var pendingOpenPoint: NSPoint?

    func noteDragBegan() {
        dragBeganThisClick = true
        pendingOpenIndex = nil
        pendingOpenPoint = nil
    }

    override func mouseDown(with event: NSEvent) {
        dragBeganThisClick = false
        pendingOpenIndex = nil
        pendingOpenPoint = nil
        let index = indexPathForItem(at: convert(event.locationInWindow, from: nil))?.item
        let flags = event.modifierFlags
        let secondary = event.type == .rightMouseDown || flags.contains(.control)
        super.mouseDown(with: event)
        guard !secondary, let index else { return }
        if flags.contains(.command) || flags.contains(.shift) { return }
        if dragBeganThisClick || leftButtonIsDown || pointerMoved(from: event) {
            pendingOpenIndex = index
            pendingOpenPoint = event.locationInWindow
            return
        }
        menuProvider?.openFromPrimaryClick(gridIndex: index)
    }

    override func mouseUp(with event: NSEvent) {
        let index = pendingOpenIndex
        let start = pendingOpenPoint
        pendingOpenIndex = nil
        pendingOpenPoint = nil
        super.mouseUp(with: event)
        guard let index, !dragBeganThisClick else { return }
        let flags = event.modifierFlags
        if flags.contains(.command) || flags.contains(.shift) || flags.contains(.control) { return }
        if moved(from: start, to: event.locationInWindow) { return }
        menuProvider?.openFromPrimaryClick(gridIndex: index)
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

    var dropTargetIndexPath: IndexPath? {
        didSet {
            if let oldValue, oldValue != dropTargetIndexPath, let item = item(at: oldValue) as? FileGridItem {
                item.showsDropHighlight = false
            }
            if let dropTargetIndexPath, let item = item(at: dropTargetIndexPath) as? FileGridItem {
                item.showsDropHighlight = true
            }
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let point = convert(event.locationInWindow, from: nil)
        guard let indexPath = indexPathForItem(at: point) else { return nil }
        if !selectionIndexPaths.contains(indexPath) {
            selectionIndexPaths = [indexPath]
        }
        return menuProvider?.contextMenuForSelection()
    }
}

final class FileGridItem: NSCollectionViewItem {
    static let reuseID = NSUserInterfaceItemIdentifier("FileGridItem")

    var showsDropHighlight = false {
        didSet { updateHighlight() }
    }

    private let picture = NSImageView()
    private let nameField = NSTextField(wrappingLabelWithString: "")
    private var pictureWidth: NSLayoutConstraint?
    private var pictureHeight: NSLayoutConstraint?

    override func loadView() {
        let root = NSView()
        root.wantsLayer = true
        root.layer?.cornerRadius = 8
        view = root

        picture.imageScaling = .scaleProportionallyUpOrDown
        picture.translatesAutoresizingMaskIntoConstraints = false
        nameField.alignment = .center
        nameField.maximumNumberOfLines = 2
        nameField.lineBreakMode = .byTruncatingTail
        nameField.font = .systemFont(ofSize: 11)
        nameField.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(picture)
        root.addSubview(nameField)

        let width = picture.widthAnchor.constraint(equalToConstant: 56)
        let height = picture.heightAnchor.constraint(equalToConstant: 56)
        pictureWidth = width
        pictureHeight = height
        NSLayoutConstraint.activate([
            picture.topAnchor.constraint(equalTo: root.topAnchor, constant: 8),
            picture.centerXAnchor.constraint(equalTo: root.centerXAnchor),
            width,
            height,
            nameField.topAnchor.constraint(equalTo: picture.bottomAnchor, constant: 4),
            nameField.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 4),
            nameField.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -4),
        ])
        imageView = picture
        textField = nameField
    }

    private func updateHighlight() {
        if showsDropHighlight {
            view.layer?.borderWidth = 2
            view.layer?.borderColor = NSColor.controlAccentColor.cgColor
        } else {
            view.layer?.borderWidth = 0
            view.layer?.borderColor = NSColor.clear.cgColor
        }
    }

    func show(item: FileListItem, mode: FolderViewMode) {
        showsDropHighlight = false
        textField?.stringValue = item.name
        imageView?.image = item.icon
        pictureWidth?.constant = mode.imageSide
        pictureHeight?.constant = mode.imageSide
        guard mode == .thumbnails, !item.isDirectory else { return }
        let side = mode.imageSide * 2
        let request = QLThumbnailGenerator.Request(
            fileAt: item.url,
            size: CGSize(width: side, height: side),
            scale: 2,
            representationTypes: .all
        )
        let token = item.url
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak self] rep, _ in
            guard let image = rep?.nsImage else { return }
            DispatchQueue.main.async {
                guard let self, self.textField?.stringValue == item.name else { return }
                if self.representedObject as? URL == token {
                    self.imageView?.image = image
                }
            }
        }
    }

    override var isSelected: Bool {
        didSet {
            let color = isSelected
                ? NSColor.selectedContentBackgroundColor.withAlphaComponent(0.35).cgColor
                : NSColor.clear.cgColor
            view.layer?.backgroundColor = color
        }
    }
}
