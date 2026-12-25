import Foundation
import AppKit

enum PanelViewLayout: String {
    case list = "list"
    case compact = "compact"
    case grid = "grid"
}

protocol FilePanelDelegate: AnyObject {
    func filePanelDidBecomeActive(_ panel: FilePanel)
    func filePanelSelectionDidChange(_ panel: FilePanel)
    func filePanelLoadingStateChanged(_ panel: FilePanel, isLoading: Bool)
    func filePanelLayoutDidChange(_ panel: FilePanel, layout: PanelViewLayout)
    func filePanel(_ panel: FilePanel, didRequestAction action: String)
    func filePanel(_ panel: FilePanel, didDropFiles paths: [String])
}

// MARK: - Modern Hoverable Pill Navigation Button (<, >, ↑)

final class ModernNavButton: NSButton {
    private let tintAccent: NSColor
    private var trackingRef: NSTrackingArea?
    private var isHovered = false
    var isSelectedState: Bool = false {
        didSet { updateVisual() }
    }

    init(symbol: String, tip: String, colorHex: String, target: AnyObject?, action: Selector) {
        self.tintAccent = NSColor(hex: colorHex)
        super.init(frame: .zero)
        self.isBordered = false
        self.wantsLayer = true
        self.layer?.cornerRadius = 7
        self.layer?.borderWidth = 1.0
        self.toolTip = tip
        self.target = target
        self.action = action

        let cfg = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .semibold)
        if let img = NSImage(systemSymbolName: symbol, accessibilityDescription: tip) {
            self.image = img.withSymbolConfiguration(cfg) ?? img
        }
        self.contentTintColor = tintAccent
        updateVisual()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isEnabled: Bool {
        didSet { updateVisual() }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tr = trackingRef { removeTrackingArea(tr) }
        let tr = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self, userInfo: nil)
        addTrackingArea(tr)
        trackingRef = tr
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        updateVisual()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        updateVisual()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateVisual()
    }

    private func updateVisual() {
        if !isEnabled {
            contentTintColor = .tertiaryLabelColor
            layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.03).cgColor
            layer?.borderColor = NSColor.separatorColor.withAlphaComponent(0.45).cgColor
        } else if isSelectedState {
            contentTintColor = .white
            layer?.backgroundColor = tintAccent.cgColor
            layer?.borderColor = tintAccent.cgColor
        } else if isHovered {
            contentTintColor = tintAccent
            layer?.backgroundColor = tintAccent.withAlphaComponent(0.20).cgColor
            layer?.borderColor = tintAccent.withAlphaComponent(0.50).cgColor
        } else {
            contentTintColor = tintAccent
            layer?.backgroundColor = tintAccent.withAlphaComponent(0.10).cgColor
            layer?.borderColor = tintAccent.withAlphaComponent(0.28).cgColor
        }
    }
}

// MARK: - Responsive Grid Tile View (Razor-Sharp Retina Icon Grid Layout)

final class GridTileView: NSView {
    let rowIndex: Int
    var isSelectedTile: Bool = false {
        didSet { updateSelectionVisual() }
    }
    var onClick: ((Int, Bool) -> Void)?
    var onDoubleClick: ((Int) -> Void)?

    private let iconView = NSImageView()
    private let nameLabel = NSTextField(labelWithString: "")
    private let subLabel = NSTextField(labelWithString: "")
    private var trackingRef: NSTrackingArea?
    private var isHovered = false

    private static func sharpVectorIcon(for item: FileRowItem) -> NSImage? {
        // For real files/folders on disk, use Apple's 512px Retina macOS Finder icon!
        if item.internalPath == nil && FileManager.default.fileExists(atPath: item.fullPath) {
            let icon = NSWorkspace.shared.icon(forFile: item.fullPath)
            icon.size = NSSize(width: 56, height: 56)
            return icon
        }
        // Inside archives, render crisp 42pt vector SF Symbols (100% sharp on Retina!)
        let (sym, hex): (String, String)
        if item.isDir {
            (sym, hex) = ("folder.fill", "#38BDF8")
        } else if item.isArchive {
            (sym, hex) = ("archivebox.fill", "#F59E0B")
        } else if item.name.lowercased().hasSuffix(".pdf") {
            (sym, hex) = ("doc.richtext.fill", "#EF4444")
        } else if ArchiveHelpers.isImageFile(item.name) {
            (sym, hex) = ("photo.fill", "#10B981")
        } else if ArchiveHelpers.isCodeFile(item.name) {
            (sym, hex) = ("chevron.left.forwardslash.chevron.right", "#6366F1")
        } else {
            (sym, hex) = ("doc.fill", "#64748B")
        }
        let cfg = NSImage.SymbolConfiguration(pointSize: 40, weight: .regular)
            .applying(.init(hierarchicalColor: NSColor(hex: hex)))
        return NSImage(systemSymbolName: sym, accessibilityDescription: item.name)?.withSymbolConfiguration(cfg)
    }

    init(index: Int, item: FileRowItem, contextMenu: NSMenu?) {
        self.rowIndex = index
        super.init(frame: NSRect(x: 0, y: 0, width: 118, height: 118))
        self.menu = contextMenu
        wantsLayer = true
        layer?.cornerRadius = 10

        iconView.frame = NSRect(x: 31, y: 10, width: 56, height: 56)
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.wantsLayer = true
        iconView.layer?.cornerRadius = 6
        iconView.layer?.masksToBounds = true
        iconView.image = GridTileView.sharpVectorIcon(for: item)
        addSubview(iconView)

        nameLabel.frame = NSRect(x: 6, y: 70, width: 106, height: 28)
        nameLabel.stringValue = item.name
        nameLabel.font = NSFont.systemFont(ofSize: 11.5, weight: item.isDir ? .semibold : .regular)
        nameLabel.alignment = .center
        nameLabel.lineBreakMode = .byTruncatingMiddle
        nameLabel.maximumNumberOfLines = 2
        addSubview(nameLabel)

        subLabel.frame = NSRect(x: 6, y: 98, width: 106, height: 15)
        subLabel.stringValue = item.isDir ? "Folder" : item.sizeText
        subLabel.font = NSFont.systemFont(ofSize: 10)
        subLabel.textColor = .secondaryLabelColor
        subLabel.alignment = .center
        addSubview(subLabel)

        // Load high-DPI Retina (256px) ImageIO thumbnail asynchronously for image files
        if !item.isDir && item.internalPath == nil && ArchiveHelpers.isImageFile(item.name) {
            let path = item.fullPath
            DispatchQueue.global(qos: .utility).async { [weak self] in
                if let thumb = ImageIOAssetLoader.shared.loadThumbnail(for: URL(fileURLWithPath: path), maxPixelSize: 256) {
                    DispatchQueue.main.async {
                        self?.iconView.image = thumb
                    }
                }
            }
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tr = trackingRef { removeTrackingArea(tr) }
        let tr = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self, userInfo: nil)
        addTrackingArea(tr)
        trackingRef = tr
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        updateSelectionVisual()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        updateSelectionVisual()
    }

    override func mouseDown(with event: NSEvent) {
        let extend = event.modifierFlags.contains(.command) || event.modifierFlags.contains(.shift)
        onClick?(rowIndex, extend)
        if event.clickCount == 2 {
            onDoubleClick?(rowIndex)
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        if !isSelectedTile {
            onClick?(rowIndex, false)
        }
        super.rightMouseDown(with: event)
    }

    private func updateSelectionVisual() {
        if isSelectedTile {
            layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.22).cgColor
            layer?.borderWidth = 1.5
            layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.7).cgColor
        } else if isHovered {
            layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.07).cgColor
            layer?.borderWidth = 0
        } else {
            layer?.backgroundColor = NSColor.clear.cgColor
            layer?.borderWidth = 0
        }
    }
}

// MARK: - Responsive Flipped Grid Canvas

final class GridCanvasView: NSView {
    override var isFlipped: Bool { true }
    var tileViews: [GridTileView] = []

    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        layoutTiles()
    }

    func layoutTiles() {
        let pad: CGFloat = 12
        let tileW: CGFloat = 118
        let tileH: CGFloat = 118
        let gap: CGFloat = 10
        let availW = max(tileW + pad * 2, bounds.width)
        let cols = max(1, Int((availW - pad * 2 + gap) / (tileW + gap)))

        for (i, tv) in tileViews.enumerated() {
            let col = i % cols
            let row = i / cols
            let x = pad + CGFloat(col) * (tileW + gap)
            let y = pad + CGFloat(row) * (tileH + gap)
            tv.frame = NSRect(x: x, y: y, width: tileW, height: tileH)
        }
        let totalRows = (tileViews.count + cols - 1) / cols
        let totalH = max(superview?.bounds.height ?? 300, pad * 2 + CGFloat(totalRows) * (tileH + gap))
        if abs(frame.height - totalH) > 1 {
            frame.size.height = totalH
        }
    }
}

// MARK: - FilePanel

final class FilePanel: NSView, NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate {
    weak var delegate: FilePanelDelegate?
    let engine: ArchiveEngine

    var currentDir: String
    var archivePath: String?
    var archiveSubdir: String = ""
    var archivePassword: String = ""
    var showHidden: Bool = false
    var filterQuery: String = ""
    private(set) var viewLayout: PanelViewLayout = .list

    private var backHistory: [String] = []
    private var forwardHistory: [String] = []

    private var cachedArchiveEntries: [ArchiveEntry] = []
    private var allRows: [FileRowItem] = []
    private(set) var rows: [FileRowItem] = []
    private var gridSelectedIndexes: IndexSet = []

    private var sortColumn: String = "name"
    private var sortAscending: Bool = true

    private let ioQueue = DispatchQueue(label: "com.local.sevenzip.panel.io", qos: .userInitiated)
    private var loadGeneration: Int = 0

    // Header bar
    private let headerBar = NSView()
    private var backButton: ModernNavButton!
    private var forwardButton: ModernNavButton!
    private var upButton: ModernNavButton!
    private let pathField = NSTextField()
    private var layoutListButton: ModernNavButton!
    private var layoutCompactButton: ModernNavButton!
    private var layoutGridButton: ModernNavButton!

    // Archive banner
    private let archiveBanner = NSView()
    private let archiveLabel = NSTextField(labelWithString: "")
    private let quickExtractBtn = NSButton()
    private let exitArchiveBtn = NSButton()
    private var archiveBannerHeightConstraint: NSLayoutConstraint?

    // List/Compact view
    private let scrollView = NSScrollView()
    let tableView = NSTableView()

    // Grid view
    private let gridScrollView = NSScrollView()
    private let gridCanvas = GridCanvasView()
    private var sharedContextMenu: NSMenu!

    var isInsideArchive: Bool { archivePath != nil }

    init(engine: ArchiveEngine, initialPath: String, initialLayout: PanelViewLayout = .list) {
        self.engine = engine
        self.currentDir = initialPath
        self.viewLayout = initialLayout
        super.init(frame: .zero)
        ImageIOAssetLoader.shared.prewarmRowIcons()
        setupUI()
        applyLayoutMode(initialLayout, notify: false)
        registerForDraggedTypes([.fileURL])
        refresh()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.borderWidth = 1.0
        layer?.borderColor = NSColor.separatorColor.cgColor

        sharedContextMenu = buildContextMenu()

        // Header bar (Bigger <- -> Up + Path Field + Layout Switcher)
        headerBar.translatesAutoresizingMaskIntoConstraints = false
        addSubview(headerBar)

        backButton = ModernNavButton(symbol: "chevron.left", tip: "Back", colorHex: "#4F46E5", target: self, action: #selector(goBack))
        forwardButton = ModernNavButton(symbol: "chevron.right", tip: "Forward", colorHex: "#4F46E5", target: self, action: #selector(goForward))
        upButton = ModernNavButton(symbol: "arrow.up", tip: "Go Up One Level", colorHex: "#059669", target: self, action: #selector(goUp))
        for b in [backButton!, forwardButton!, upButton!] {
            b.translatesAutoresizingMaskIntoConstraints = false
            headerBar.addSubview(b)
        }
        backButton.isEnabled = false
        forwardButton.isEnabled = false

        pathField.translatesAutoresizingMaskIntoConstraints = false
        pathField.font = NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular)
        pathField.bezelStyle = .roundedBezel
        pathField.delegate = self
        pathField.lineBreakMode = .byTruncatingHead
        headerBar.addSubview(pathField)

        // Layout Switcher (List / Compact / Icon Grid — exact same 32x28 size & style as <, >, ↑)
        layoutListButton = ModernNavButton(symbol: "list.bullet", tip: "List View", colorHex: "#2563EB", target: self, action: #selector(selectListLayout))
        layoutCompactButton = ModernNavButton(symbol: "list.dash", tip: "Compact View", colorHex: "#7C3AED", target: self, action: #selector(selectCompactLayout))
        layoutGridButton = ModernNavButton(symbol: "square.grid.2x2", tip: "Icon Grid View", colorHex: "#0284C7", target: self, action: #selector(selectGridLayout))
        for lb in [layoutListButton!, layoutCompactButton!, layoutGridButton!] {
            lb.translatesAutoresizingMaskIntoConstraints = false
            headerBar.addSubview(lb)
        }

        // Archive Mode Banner
        archiveBanner.translatesAutoresizingMaskIntoConstraints = false
        archiveBanner.wantsLayer = true
        archiveBanner.layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.12).cgColor
        addSubview(archiveBanner)

        archiveLabel.translatesAutoresizingMaskIntoConstraints = false
        archiveLabel.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        archiveLabel.textColor = .controlAccentColor
        archiveLabel.lineBreakMode = .byTruncatingMiddle
        archiveBanner.addSubview(archiveLabel)

        quickExtractBtn.translatesAutoresizingMaskIntoConstraints = false
        quickExtractBtn.title = "Extract All…"
        quickExtractBtn.bezelStyle = .rounded
        quickExtractBtn.controlSize = .small
        quickExtractBtn.target = self
        quickExtractBtn.action = #selector(bannerExtractClicked)
        archiveBanner.addSubview(quickExtractBtn)

        exitArchiveBtn.translatesAutoresizingMaskIntoConstraints = false
        exitArchiveBtn.title = "Close Archive"
        exitArchiveBtn.bezelStyle = .rounded
        exitArchiveBtn.controlSize = .small
        exitArchiveBtn.target = self
        exitArchiveBtn.action = #selector(bannerCloseArchiveClicked)
        archiveBanner.addSubview(exitArchiveBtn)

        let bannerHeight = archiveBanner.heightAnchor.constraint(equalToConstant: 0)
        self.archiveBannerHeightConstraint = bannerHeight
        archiveBanner.isHidden = true

        // TableView (List & Compact)
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = true
        addSubview(scrollView)

        tableView.style = .inset
        tableView.usesAlternatingRowBackgroundColors = true
        tableView.allowsMultipleSelection = true
        tableView.allowsColumnReordering = true
        tableView.allowsColumnResizing = true
        tableView.rowHeight = 28
        tableView.intercellSpacing = NSSize(width: 6, height: 2)
        tableView.gridStyleMask = []
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.doubleAction = #selector(handleDoubleClick)

        let columns: [(String, String, CGFloat)] = [
            ("name", "Name", 320),
            ("size", "Size", 95),
            ("packed", "Packed", 95),
            ("modified", "Date Modified", 150),
            ("attrs", "Kind", 95)
        ]

        for (id, title, width) in columns {
            let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
            col.title = title
            col.width = width
            col.minWidth = 60
            col.sortDescriptorPrototype = NSSortDescriptor(key: id, ascending: true)
            tableView.addTableColumn(col)
        }

        tableView.menu = sharedContextMenu
        scrollView.documentView = tableView

        // Icon Grid View
        gridScrollView.translatesAutoresizingMaskIntoConstraints = false
        gridScrollView.hasVerticalScroller = true
        gridScrollView.borderType = .noBorder
        gridScrollView.drawsBackground = true
        gridScrollView.isHidden = true
        gridCanvas.autoresizingMask = [.width]
        gridCanvas.frame = NSRect(x: 0, y: 0, width: 600, height: 400)
        gridScrollView.documentView = gridCanvas
        addSubview(gridScrollView)

        NSLayoutConstraint.activate([
            headerBar.topAnchor.constraint(equalTo: topAnchor),
            headerBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            headerBar.trailingAnchor.constraint(equalTo: trailingAnchor),
            headerBar.heightAnchor.constraint(equalToConstant: 44),

            backButton.leadingAnchor.constraint(equalTo: headerBar.leadingAnchor, constant: 8),
            backButton.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor),
            backButton.widthAnchor.constraint(equalToConstant: 32),
            backButton.heightAnchor.constraint(equalToConstant: 28),

            forwardButton.leadingAnchor.constraint(equalTo: backButton.trailingAnchor, constant: 4),
            forwardButton.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor),
            forwardButton.widthAnchor.constraint(equalToConstant: 32),
            forwardButton.heightAnchor.constraint(equalToConstant: 28),

            upButton.leadingAnchor.constraint(equalTo: forwardButton.trailingAnchor, constant: 6),
            upButton.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor),
            upButton.widthAnchor.constraint(equalToConstant: 32),
            upButton.heightAnchor.constraint(equalToConstant: 28),

            pathField.leadingAnchor.constraint(equalTo: upButton.trailingAnchor, constant: 8),
            pathField.trailingAnchor.constraint(equalTo: layoutListButton.leadingAnchor, constant: -8),
            pathField.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor),

            layoutListButton.trailingAnchor.constraint(equalTo: layoutCompactButton.leadingAnchor, constant: -4),
            layoutListButton.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor),
            layoutListButton.widthAnchor.constraint(equalToConstant: 32),
            layoutListButton.heightAnchor.constraint(equalToConstant: 28),

            layoutCompactButton.trailingAnchor.constraint(equalTo: layoutGridButton.leadingAnchor, constant: -4),
            layoutCompactButton.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor),
            layoutCompactButton.widthAnchor.constraint(equalToConstant: 32),
            layoutCompactButton.heightAnchor.constraint(equalToConstant: 28),

            layoutGridButton.trailingAnchor.constraint(equalTo: headerBar.trailingAnchor, constant: -8),
            layoutGridButton.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor),
            layoutGridButton.widthAnchor.constraint(equalToConstant: 32),
            layoutGridButton.heightAnchor.constraint(equalToConstant: 28),

            archiveBanner.topAnchor.constraint(equalTo: headerBar.bottomAnchor),
            archiveBanner.leadingAnchor.constraint(equalTo: leadingAnchor),
            archiveBanner.trailingAnchor.constraint(equalTo: trailingAnchor),
            bannerHeight,

            archiveLabel.leadingAnchor.constraint(equalTo: archiveBanner.leadingAnchor, constant: 12),
            archiveLabel.centerYAnchor.constraint(equalTo: archiveBanner.centerYAnchor),
            archiveLabel.trailingAnchor.constraint(lessThanOrEqualTo: quickExtractBtn.leadingAnchor, constant: -8),

            exitArchiveBtn.trailingAnchor.constraint(equalTo: archiveBanner.trailingAnchor, constant: -10),
            exitArchiveBtn.centerYAnchor.constraint(equalTo: archiveBanner.centerYAnchor),

            quickExtractBtn.trailingAnchor.constraint(equalTo: exitArchiveBtn.leadingAnchor, constant: -6),
            quickExtractBtn.centerYAnchor.constraint(equalTo: archiveBanner.centerYAnchor),

            scrollView.topAnchor.constraint(equalTo: archiveBanner.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),

            gridScrollView.topAnchor.constraint(equalTo: archiveBanner.bottomAnchor),
            gridScrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            gridScrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            gridScrollView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    // MARK: - Layout Mode Switching

    @objc private func selectListLayout() { applyLayoutMode(.list, notify: true) }
    @objc private func selectCompactLayout() { applyLayoutMode(.compact, notify: true) }
    @objc private func selectGridLayout() { applyLayoutMode(.grid, notify: true) }

    func applyLayoutMode(_ mode: PanelViewLayout, notify: Bool) {
        viewLayout = mode
        layoutListButton.isSelectedState = (mode == .list)
        layoutCompactButton.isSelectedState = (mode == .compact)
        layoutGridButton.isSelectedState = (mode == .grid)
        switch mode {
        case .list:
            scrollView.isHidden = false
            gridScrollView.isHidden = true
            tableView.rowHeight = 28
            for col in tableView.tableColumns { col.isHidden = false }
            tableView.reloadData()
        case .compact:
            scrollView.isHidden = false
            gridScrollView.isHidden = true
            tableView.rowHeight = 22
            for col in tableView.tableColumns {
                let id = col.identifier.rawValue
                col.isHidden = (id == "packed" || id == "attrs")
            }
            tableView.reloadData()
        case .grid:
            scrollView.isHidden = true
            gridScrollView.isHidden = false
            rebuildGridView()
        }
        if notify {
            delegate?.filePanelLayoutDidChange(self, layout: mode)
        }
        delegate?.filePanelSelectionDidChange(self)
    }

    private func rebuildGridView() {
        for v in gridCanvas.tileViews { v.removeFromSuperview() }
        gridCanvas.tileViews.removeAll()
        gridSelectedIndexes.removeAll()

        var tiles: [GridTileView] = []
        tiles.reserveCapacity(rows.count)
        for (i, item) in rows.enumerated() {
            let tv = GridTileView(index: i, item: item, contextMenu: sharedContextMenu)
            tv.onClick = { [weak self] idx, extend in
                guard let self = self else { return }
                self.delegate?.filePanelDidBecomeActive(self)
                if extend {
                    if self.gridSelectedIndexes.contains(idx) {
                        self.gridSelectedIndexes.remove(idx)
                    } else {
                        self.gridSelectedIndexes.insert(idx)
                    }
                } else {
                    self.gridSelectedIndexes = IndexSet(integer: idx)
                }
                for tile in self.gridCanvas.tileViews {
                    tile.isSelectedTile = self.gridSelectedIndexes.contains(tile.rowIndex)
                }
                self.delegate?.filePanelSelectionDidChange(self)
            }
            tv.onDoubleClick = { [weak self] idx in
                self?.openRow(at: idx)
            }
            gridCanvas.addSubview(tv)
            tiles.append(tv)
        }
        gridCanvas.tileViews = tiles
        gridCanvas.frame.size.width = gridScrollView.contentSize.width
        gridCanvas.layoutTiles()
    }

    func setActiveAppearance(_ active: Bool) {
        layer?.borderColor = active ? NSColor.controlAccentColor.withAlphaComponent(0.75).cgColor : NSColor.separatorColor.cgColor
        layer?.borderWidth = active ? 1.5 : 1.0
    }

    @objc private func bannerExtractClicked() {
        delegate?.filePanelDidBecomeActive(self)
        delegate?.filePanel(self, didRequestAction: "extract")
    }

    @objc private func bannerCloseArchiveClicked() {
        delegate?.filePanelDidBecomeActive(self)
        closeArchive()
    }

    // MARK: - Context Menu

    private func buildContextMenu() -> NSMenu {
        let menu = NSMenu()
        let items: [(String, String)] = [
            ("Open", "open"),
            ("Extract Here", "extract_here"),
            ("Extract to Folder…", "extract_to_folder"),
            ("Extract…", "extract"),
            ("-", ""),
            ("Add to Archive…", "add"),
            ("Compress to .zip", "quick_zip"),
            ("Compress to .tar.gz", "quick_targz"),
            ("Compress to .7z", "quick_7z"),
            ("-", ""),
            ("Test Archive", "test"),
            ("Info & ImageIO Preview", "info"),
            ("Calculate Checksums (CRC/SHA)", "checksum"),
            ("-", ""),
            ("Rename…", "rename"),
            ("Move to Trash / Delete", "delete")
        ]
        for (title, actionKey) in items {
            if title == "-" {
                menu.addItem(.separator())
            } else {
                let item = NSMenuItem(title: title, action: #selector(contextMenuTriggered(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = actionKey
                menu.addItem(item)
            }
        }
        return menu
    }

    @objc private func contextMenuTriggered(_ sender: NSMenuItem) {
        delegate?.filePanelDidBecomeActive(self)
        if let key = sender.representedObject as? String {
            delegate?.filePanel(self, didRequestAction: key)
        }
    }

    // MARK: - Navigation & History

    private func updateHistoryButtons() {
        backButton.isEnabled = !backHistory.isEmpty
        forwardButton.isEnabled = !forwardHistory.isEmpty
    }

    @objc func goBack() {
        delegate?.filePanelDidBecomeActive(self)
        guard let prev = backHistory.popLast() else { return }
        forwardHistory.append(currentDir)
        archivePath = nil
        archiveSubdir = ""
        cachedArchiveEntries = []
        currentDir = prev
        updateHistoryButtons()
        refresh()
    }

    @objc func goForward() {
        delegate?.filePanelDidBecomeActive(self)
        guard let next = forwardHistory.popLast() else { return }
        backHistory.append(currentDir)
        archivePath = nil
        archiveSubdir = ""
        cachedArchiveEntries = []
        currentDir = next
        updateHistoryButtons()
        refresh()
    }

    func navigateTo(_ path: String, recordHistory: Bool = true) {
        let expanded = (path as NSString).expandingTildeInPath
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: expanded, isDirectory: &isDir) else { return }
        if isDir.boolValue {
            if recordHistory && expanded != currentDir {
                backHistory.append(currentDir)
                forwardHistory.removeAll()
                updateHistoryButtons()
            }
            archivePath = nil
            archiveSubdir = ""
            archivePassword = ""
            cachedArchiveEntries = []
            currentDir = expanded
            refresh()
        } else if ArchiveHelpers.isArchiveFile(expanded) {
            openArchive(at: expanded)
        }
    }

    func openArchive(at path: String, password: String = "") {
        loadGeneration += 1
        let gen = loadGeneration
        delegate?.filePanelLoadingStateChanged(self, isLoading: true)

        ioQueue.async {
            do {
                let entries = try self.engine.listArchive(at: path, password: password)
                DispatchQueue.main.async {
                    guard gen == self.loadGeneration else { return }
                    self.archivePath = path
                    self.archiveSubdir = ""
                    self.archivePassword = password
                    self.cachedArchiveEntries = entries
                    self.currentDir = (path as NSString).deletingLastPathComponent
                    self.delegate?.filePanelLoadingStateChanged(self, isLoading: false)
                    self.refresh()
                }
            } catch {
                DispatchQueue.main.async {
                    guard gen == self.loadGeneration else { return }
                    self.delegate?.filePanelLoadingStateChanged(self, isLoading: false)
                    let alert = NSAlert()
                    alert.messageText = "Unable to Open Archive"
                    alert.informativeText = ArchiveError.compactMessage(error.localizedDescription)
                    alert.alertStyle = .warning
                    alert.runModal()
                }
            }
        }
    }

    func closeArchive() {
        archivePath = nil
        archiveSubdir = ""
        archivePassword = ""
        cachedArchiveEntries = []
        refresh()
    }

    @objc func goUp() {
        delegate?.filePanelDidBecomeActive(self)
        if archivePath != nil {
            if archiveSubdir.isEmpty {
                closeArchive()
            } else {
                var parts = archiveSubdir.split(separator: "/").map(String.init)
                parts.removeLast()
                archiveSubdir = parts.joined(separator: "/")
                refresh()
            }
            return
        }
        let parent = (currentDir as NSString).deletingLastPathComponent
        if !parent.isEmpty && parent != currentDir {
            navigateTo(parent)
        }
    }

    // MARK: - Instant Live Filtering

    func applyFilter(_ query: String) {
        filterQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        rebuildVisibleRows()
        reloadCurrentView()
        delegate?.filePanelSelectionDidChange(self)
    }

    private func reloadCurrentView() {
        if viewLayout == .grid {
            rebuildGridView()
        } else {
            tableView.reloadData()
        }
    }

    // MARK: - Asynchronous Non-Blocking Refresh

    func refresh() {
        loadGeneration += 1
        let gen = loadGeneration

        if let arch = archivePath {
            let archName = (arch as NSString).lastPathComponent
            pathField.stringValue = archiveSubdir.isEmpty ? arch : "\(arch)/\(archiveSubdir)"
            archiveLabel.stringValue = "Archive: \(archName) (\(cachedArchiveEntries.count) entries)"
            archiveBanner.isHidden = false
            archiveBannerHeightConstraint?.constant = 34

            let entriesSnapshot = cachedArchiveEntries
            let subdirSnapshot = archiveSubdir
            ioQueue.async {
                let built = Self.buildArchiveRows(entries: entriesSnapshot, archivePath: arch, archiveSubdir: subdirSnapshot)
                DispatchQueue.main.async {
                    guard gen == self.loadGeneration else { return }
                    self.allRows = built
                    self.rebuildVisibleRows()
                    self.reloadCurrentView()
                    self.delegate?.filePanelSelectionDidChange(self)
                }
            }
        } else {
            pathField.stringValue = currentDir
            archiveBanner.isHidden = true
            archiveBannerHeightConstraint?.constant = 0

            let dirSnapshot = currentDir
            let hiddenSnapshot = showHidden
            delegate?.filePanelLoadingStateChanged(self, isLoading: true)

            ioQueue.async {
                let built = Self.buildFilesystemRows(dir: dirSnapshot, showHidden: hiddenSnapshot)
                DispatchQueue.main.async {
                    guard gen == self.loadGeneration else { return }
                    self.delegate?.filePanelLoadingStateChanged(self, isLoading: false)
                    self.allRows = built
                    self.rebuildVisibleRows()
                    self.reloadCurrentView()
                    self.delegate?.filePanelSelectionDidChange(self)
                }
            }
        }
    }

    private static func buildFilesystemRows(dir: String, showHidden: Bool) -> [FileRowItem] {
        var list: [FileRowItem] = []

        let fm = FileManager.default
        let url = URL(fileURLWithPath: dir)
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]
        let opts: FileManager.DirectoryEnumerationOptions = showHidden ? [] : [.skipsHiddenFiles]
        guard let contents = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: keys, options: opts) else {
            return list
        }

        let df = ArchiveHelpers.makeDateFormatter()
        list.reserveCapacity(contents.count + 1)

        for itemURL in contents {
            let name = itemURL.lastPathComponent
            let vals = try? itemURL.resourceValues(forKeys: Set(keys))
            let isDir = vals?.isDirectory ?? false
            let size = isDir ? -1 : Int64(vals?.fileSize ?? 0)
            let modDate = vals?.contentModificationDate ?? Date(timeIntervalSince1970: 0)
            let modStr = df.string(from: modDate)
            let isArch = !isDir && ArchiveHelpers.isArchiveFile(name)
            let ext = itemURL.pathExtension.uppercased()
            let attrs = isDir ? "Folder" : (ext.isEmpty ? "File" : ext)
            let sizeTxt = size >= 0 ? ArchiveHelpers.formatHumanSize(size) : "—"
            let key = ArchiveHelpers.iconKeyForItem(name: name, isDir: isDir, isArchive: isArch, isParentLink: false)

            list.append(FileRowItem(
                name: name,
                fullPath: itemURL.path,
                internalPath: nil,
                isDir: isDir,
                isArchive: isArch,
                isParentLink: false,
                size: size,
                packedSize: size,
                sizeText: sizeTxt,
                packedText: size >= 0 ? sizeTxt : "",
                modified: modStr,
                modifiedTimestamp: modDate.timeIntervalSince1970,
                attributes: attrs,
                encrypted: false,
                iconKey: key
            ))
        }
        return list
    }

    private static func buildArchiveRows(entries: [ArchiveEntry], archivePath: String, archiveSubdir: String) -> [FileRowItem] {
        var list: [FileRowItem] = []

        let prefix = archiveSubdir.isEmpty ? "" : archiveSubdir + "/"
        var seenDirs: Set<String> = []

        for entry in entries {
            var norm = entry.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            while norm.hasPrefix("./") { norm = String(norm.dropFirst(2)) }
            if norm.isEmpty || norm == "." { continue }
            if !prefix.isEmpty && !norm.hasPrefix(prefix) { continue }
            let rest = String(norm.dropFirst(prefix.count))
            if rest.isEmpty { continue }

            if let slashIdx = rest.firstIndex(of: "/") {
                let dirName = String(rest[..<slashIdx])
                if seenDirs.insert(dirName).inserted {
                    list.append(FileRowItem(
                        name: dirName,
                        fullPath: archivePath,
                        internalPath: prefix + dirName,
                        isDir: true,
                        isArchive: false,
                        isParentLink: false,
                        size: -1,
                        packedSize: -1,
                        sizeText: "—",
                        packedText: "",
                        modified: entry.modified,
                        modifiedTimestamp: 0,
                        attributes: "Folder",
                        encrypted: entry.encrypted,
                        iconKey: "row_folder"
                    ))
                }
            } else if entry.isDir {
                if seenDirs.insert(rest).inserted {
                    list.append(FileRowItem(
                        name: rest,
                        fullPath: archivePath,
                        internalPath: norm,
                        isDir: true,
                        isArchive: false,
                        isParentLink: false,
                        size: -1,
                        packedSize: -1,
                        sizeText: "—",
                        packedText: "",
                        modified: entry.modified,
                        modifiedTimestamp: 0,
                        attributes: "Folder",
                        encrypted: entry.encrypted,
                        iconKey: "row_folder"
                    ))
                }
            } else {
                let isArch = ArchiveHelpers.isArchiveFile(rest)
                let key = ArchiveHelpers.iconKeyForItem(name: rest, isDir: false, isArchive: isArch, isParentLink: false)
                list.append(FileRowItem(
                    name: rest,
                    fullPath: archivePath,
                    internalPath: norm,
                    isDir: false,
                    isArchive: isArch,
                    isParentLink: false,
                    size: entry.size,
                    packedSize: entry.packedSize,
                    sizeText: ArchiveHelpers.formatHumanSize(entry.size),
                    packedText: ArchiveHelpers.formatHumanSize(entry.packedSize),
                    modified: entry.modified,
                    modifiedTimestamp: 0,
                    attributes: entry.encrypted ? "\(entry.attributes) 🔒" : entry.attributes,
                    encrypted: entry.encrypted,
                    iconKey: key
                ))
            }
        }
        return list
    }

    private func rebuildVisibleRows() {
        let parentRows = allRows.filter { $0.isParentLink }
        var normalRows = allRows.filter { !$0.isParentLink }

        if !filterQuery.isEmpty {
            normalRows = normalRows.filter { $0.name.lowercased().contains(filterQuery) }
        }

        normalRows.sort { a, b in
            if a.isDir != b.isDir { return a.isDir }
            let cmp: Bool
            switch sortColumn {
            case "size": cmp = a.size < b.size
            case "packed": cmp = a.packedSize < b.packedSize
            case "modified":
                if a.modifiedTimestamp != b.modifiedTimestamp {
                    cmp = a.modifiedTimestamp < b.modifiedTimestamp
                } else {
                    cmp = a.modified < b.modified
                }
            case "attrs": cmp = a.attributes.localizedCaseInsensitiveCompare(b.attributes) == .orderedAscending
            default: cmp = a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
            }
            return sortAscending ? cmp : !cmp
        }
        rows = parentRows + normalRows
    }

    func selectedItems() -> [FileRowItem] {
        let indexes = (viewLayout == .grid) ? gridSelectedIndexes : tableView.selectedRowIndexes
        var result: [FileRowItem] = []
        for idx in indexes where idx >= 0 && idx < rows.count {
            let item = rows[idx]
            if !item.isParentLink { result.append(item) }
        }
        return result
    }

    func selectAllItems() {
        var set = IndexSet()
        for (i, r) in rows.enumerated() where !r.isParentLink { set.insert(i) }
        if viewLayout == .grid {
            gridSelectedIndexes = set
            for tile in gridCanvas.tileViews { tile.isSelectedTile = set.contains(tile.rowIndex) }
            delegate?.filePanelSelectionDidChange(self)
        } else {
            tableView.selectRowIndexes(set, byExtendingSelection: false)
        }
    }

    func deselectAllItems() {
        if viewLayout == .grid {
            gridSelectedIndexes.removeAll()
            for tile in gridCanvas.tileViews { tile.isSelectedTile = false }
            delegate?.filePanelSelectionDidChange(self)
        } else {
            tableView.deselectAll(nil)
        }
    }

    func invertSelection() {
        let current = (viewLayout == .grid) ? gridSelectedIndexes : tableView.selectedRowIndexes
        var next = IndexSet()
        for (i, r) in rows.enumerated() where !r.isParentLink {
            if !current.contains(i) { next.insert(i) }
        }
        if viewLayout == .grid {
            gridSelectedIndexes = next
            for tile in gridCanvas.tileViews { tile.isSelectedTile = next.contains(tile.rowIndex) }
            delegate?.filePanelSelectionDidChange(self)
        } else {
            tableView.selectRowIndexes(next, byExtendingSelection: false)
        }
    }

    // MARK: - Double-Click & Path Enter

    @objc func handleDoubleClick() {
        delegate?.filePanelDidBecomeActive(self)
        let row = (viewLayout == .grid)
            ? (gridSelectedIndexes.first ?? -1)
            : (tableView.clickedRow >= 0 ? tableView.clickedRow : tableView.selectedRow)
        openRow(at: row)
    }

    private func openRow(at row: Int) {
        guard row >= 0 && row < rows.count else { return }
        let item = rows[row]
        if item.isParentLink {
            goUp()
            return
        }
        if isInsideArchive {
            if item.isDir, let internalPath = item.internalPath {
                archiveSubdir = internalPath
                refresh()
            } else if let arch = archivePath, let internalPath = item.internalPath {
                previewArchivedFile(archivePath: arch, internalPath: internalPath)
            }
        } else {
            if item.isDir {
                navigateTo(item.fullPath)
            } else if item.isArchive {
                openArchive(at: item.fullPath)
            } else {
                NSWorkspace.shared.open(URL(fileURLWithPath: item.fullPath))
            }
        }
    }

    private func previewArchivedFile(archivePath: String, internalPath: String) {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("7zip_preview_\(UUID().uuidString)", isDirectory: true)
        ioQueue.async {
            do {
                try self.engine.extractArchive(options: .init(
                    archivePath: archivePath,
                    destDir: tempDir.path,
                    selectedItems: [internalPath],
                    pathMode: .flat,
                    overwriteMode: .overwrite,
                    eliminateDuplicateRoot: false,
                    password: self.archivePassword
                ))
                let fileName = (internalPath as NSString).lastPathComponent
                let extractedURL = tempDir.appendingPathComponent(fileName)
                DispatchQueue.main.async {
                    if FileManager.default.fileExists(atPath: extractedURL.path) {
                        NSWorkspace.shared.open(extractedURL)
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    let alert = NSAlert()
                    alert.messageText = "Preview Failed"
                    alert.informativeText = ArchiveError.compactMessage(error.localizedDescription)
                    alert.runModal()
                }
            }
        }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            navigateTo(pathField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines))
            return true
        }
        return false
    }

    // MARK: - NSTableViewDataSource & Delegate

    func numberOfRows(in tableView: NSTableView) -> Int {
        rows.count
    }

    func tableView(_ tableView: NSTableView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]) {
        if let sd = tableView.sortDescriptors.first, let key = sd.key {
            sortColumn = key
            sortAscending = sd.ascending
            rebuildVisibleRows()
            reloadCurrentView()
        }
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        delegate?.filePanelDidBecomeActive(self)
        delegate?.filePanelSelectionDidChange(self)
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard row >= 0 && row < rows.count, let colId = tableColumn?.identifier.rawValue else { return nil }
        let item = rows[row]
        let cellId = NSUserInterfaceItemIdentifier("cell_\(colId)")

        if colId == "name" {
            let cell = (tableView.makeView(withIdentifier: cellId, owner: self) as? NSTableCellView) ?? {
                let c = NSTableCellView()
                c.identifier = cellId
                let iv = NSImageView()
                iv.translatesAutoresizingMaskIntoConstraints = false
                let tf = NSTextField(labelWithString: "")
                tf.translatesAutoresizingMaskIntoConstraints = false
                tf.lineBreakMode = .byTruncatingTail
                c.addSubview(iv)
                c.addSubview(tf)
                c.imageView = iv
                c.textField = tf
                NSLayoutConstraint.activate([
                    iv.leadingAnchor.constraint(equalTo: c.leadingAnchor, constant: 4),
                    iv.centerYAnchor.constraint(equalTo: c.centerYAnchor),
                    iv.widthAnchor.constraint(equalToConstant: 18),
                    iv.heightAnchor.constraint(equalToConstant: 18),
                    tf.leadingAnchor.constraint(equalTo: iv.trailingAnchor, constant: 8),
                    tf.trailingAnchor.constraint(equalTo: c.trailingAnchor, constant: -4),
                    tf.centerYAnchor.constraint(equalTo: c.centerYAnchor)
                ])
                return c
            }()
            cell.textField?.stringValue = item.name
            cell.textField?.font = item.isDir ? NSFont.systemFont(ofSize: 13, weight: .medium) : NSFont.systemFont(ofSize: 13)
            cell.imageView?.image = ImageIOAssetLoader.shared.loadIcon(named: item.iconKey, size: NSSize(width: 18, height: 18))
            return cell
        } else {
            let cell = (tableView.makeView(withIdentifier: cellId, owner: self) as? NSTableCellView) ?? {
                let c = NSTableCellView()
                c.identifier = cellId
                let tf = NSTextField(labelWithString: "")
                tf.translatesAutoresizingMaskIntoConstraints = false
                tf.lineBreakMode = .byTruncatingTail
                tf.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
                tf.textColor = .secondaryLabelColor
                c.addSubview(tf)
                c.textField = tf
                NSLayoutConstraint.activate([
                    tf.leadingAnchor.constraint(equalTo: c.leadingAnchor, constant: 4),
                    tf.trailingAnchor.constraint(equalTo: c.trailingAnchor, constant: -6),
                    tf.centerYAnchor.constraint(equalTo: c.centerYAnchor)
                ])
                return c
            }()
            switch colId {
            case "size":
                cell.textField?.alignment = .right
                cell.textField?.stringValue = item.sizeText
            case "packed":
                cell.textField?.alignment = .right
                cell.textField?.stringValue = item.packedText
            case "modified":
                cell.textField?.alignment = .left
                cell.textField?.stringValue = item.modified
            case "attrs":
                cell.textField?.alignment = .left
                cell.textField?.stringValue = item.attributes
            default:
                cell.textField?.stringValue = ""
            }
            return cell
        }
    }

    // MARK: - Drag & Drop Support

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { .copy }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: nil) as? [URL],
              !urls.isEmpty else {
            return false
        }
        delegate?.filePanelDidBecomeActive(self)
        delegate?.filePanel(self, didDropFiles: urls.map { $0.path })
        return true
    }

    override func mouseDown(with event: NSEvent) {
        delegate?.filePanelDidBecomeActive(self)
        super.mouseDown(with: event)
    }
}
