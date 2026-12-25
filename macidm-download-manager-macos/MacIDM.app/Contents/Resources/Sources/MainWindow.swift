import Foundation
import AppKit

// MARK: - MacIDM Theme Palette (Exact Light & Dark Design System)

struct IDMTheme {
    let isDark: Bool

    let windowBg: NSColor
    let toolbarTop: NSColor
    let toolbarMid1: NSColor
    let toolbarMid2: NSColor
    let toolbarBottom: NSColor
    let toolbarBorder: NSColor
    let toolbarText: NSColor
    let toolbarSep: NSColor

    let btnHoverTop: NSColor
    let btnHoverBottom: NSColor
    let btnHoverBorder: NSColor
    let btnPressedBg: NSColor
    let btnPressedBorder: NSColor

    let sidebarBg: NSColor
    let sidebarBorder: NSColor
    let sidebarSelectBg: NSColor
    let sidebarSelectBorder: NSColor
    let sidebarSelectText: NSColor

    let tableBg: NSColor
    let tableAltBg: NSColor
    let gridColor: NSColor

    let statusBarBg: NSColor
    let statusBarBorder: NSColor
    let statusBarText: NSColor

    let text: NSColor
    let muted: NSColor
    let accent: NSColor
    let success: NSColor
    let warning: NSColor
    let error: NSColor

    let segBg: NSColor
    let segBorder: NSColor
    let segDone: NSColor
    let segActive: NSColor
    let segDiv: NSColor

    let badgeBg: NSColor
    let badgeText: NSColor

    static let light = IDMTheme(
        isDark: false,
        windowBg: NSColor(hex: "#F4F6F9"),
        toolbarTop: NSColor(hex: "#FAFCFF"),
        toolbarMid1: NSColor(hex: "#EAF2FB"),
        toolbarMid2: NSColor(hex: "#DCE9F8"),
        toolbarBottom: NSColor(hex: "#CBE0F5"),
        toolbarBorder: NSColor(hex: "#9CB6D4"),
        toolbarText: NSColor(hex: "#162333"),
        toolbarSep: NSColor(hex: "#B2C6DD"),
        btnHoverTop: NSColor(hex: "#FFFFFF"),
        btnHoverBottom: NSColor(hex: "#D5E8FD"),
        btnHoverBorder: NSColor(hex: "#7DA2CE"),
        btnPressedBg: NSColor(hex: "#C2DDFB"),
        btnPressedBorder: NSColor(hex: "#5685BD"),
        sidebarBg: NSColor(hex: "#FFFFFF"),
        sidebarBorder: NSColor(hex: "#B7C6D8"),
        sidebarSelectBg: NSColor(hex: "#CCE8FF"),
        sidebarSelectBorder: NSColor(hex: "#99D1FF"),
        sidebarSelectText: NSColor(hex: "#0D233D"),
        tableBg: NSColor(hex: "#FFFFFF"),
        tableAltBg: NSColor(hex: "#F6FAFF"),
        gridColor: NSColor(hex: "#E3EAF2"),
        statusBarBg: NSColor(hex: "#EEF3F8"),
        statusBarBorder: NSColor(hex: "#B7C6D8"),
        statusBarText: NSColor(hex: "#263648"),
        text: NSColor(hex: "#1A2433"),
        muted: NSColor(hex: "#4A5B70"),
        accent: NSColor(hex: "#125CC4"),
        success: NSColor(hex: "#14762E"),
        warning: NSColor(hex: "#B45309"),
        error: NSColor(hex: "#C62828"),
        segBg: NSColor(hex: "#E6EDF5"),
        segBorder: NSColor(hex: "#8FA4BC"),
        segDone: NSColor(hex: "#1FA844"),
        segActive: NSColor(hex: "#1D74D8"),
        segDiv: NSColor(hex: "#FFFFFF"),
        badgeBg: NSColor(hex: "#E4EEF9"),
        badgeText: NSColor(hex: "#2B4666")
    )

    static let dark = IDMTheme(
        isDark: true,
        windowBg: NSColor(hex: "#161B22"),
        toolbarTop: NSColor(hex: "#212834"),
        toolbarMid1: NSColor(hex: "#1E2530"),
        toolbarMid2: NSColor(hex: "#1B222D"),
        toolbarBottom: NSColor(hex: "#191F29"),
        toolbarBorder: NSColor(hex: "#2F3A4A"),
        toolbarText: NSColor(hex: "#DCE6F2"),
        toolbarSep: NSColor(hex: "#2F3A4A"),
        btnHoverTop: NSColor(hex: "#2E394B"),
        btnHoverBottom: NSColor(hex: "#263040"),
        btnHoverBorder: NSColor(hex: "#485B78"),
        btnPressedBg: NSColor(hex: "#354358"),
        btnPressedBorder: NSColor(hex: "#60B2FF"),
        sidebarBg: NSColor(hex: "#1C222B"),
        sidebarBorder: NSColor(hex: "#2D3746"),
        sidebarSelectBg: NSColor(hex: "#244874"),
        sidebarSelectBorder: NSColor(hex: "#4A8BE0"),
        sidebarSelectText: NSColor(hex: "#FFFFFF"),
        tableBg: NSColor(hex: "#1A2029"),
        tableAltBg: NSColor(hex: "#1F2631"),
        gridColor: NSColor(hex: "#2A3442"),
        statusBarBg: NSColor(hex: "#1C222B"),
        statusBarBorder: NSColor(hex: "#2D3746"),
        statusBarText: NSColor(hex: "#B8C6D8"),
        text: NSColor(hex: "#E6EDF5"),
        muted: NSColor(hex: "#9AA8BA"),
        accent: NSColor(hex: "#60B2FF"),
        success: NSColor(hex: "#44D674"),
        warning: NSColor(hex: "#F59E0B"),
        error: NSColor(hex: "#FF6B70"),
        segBg: NSColor(hex: "#1B212B"),
        segBorder: NSColor(hex: "#3A4659"),
        segDone: NSColor(hex: "#38C968"),
        segActive: NSColor(hex: "#4CA3FF"),
        segDiv: NSColor(hex: "#141820"),
        badgeBg: NSColor(hex: "#273244"),
        badgeText: NSColor(hex: "#B8C9DF")
    )

    static func forName(_ name: String) -> IDMTheme {
        return name == "light" ? .light : .dark
    }
}

// MARK: - Gradient Toolbar Strip

private final class IDMToolbarView: NSView {
    var theme: IDMTheme = .dark { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let grad: NSGradient?
        if theme.isDark {
            grad = NSGradient(starting: theme.toolbarTop, ending: theme.toolbarBottom)
        } else {
            grad = NSGradient(colorsAndLocations:
                (theme.toolbarTop, 0.0),
                (theme.toolbarMid1, 0.48),
                (theme.toolbarMid2, 0.52),
                (theme.toolbarBottom, 1.0)
            )
        }
        // In AppKit default (non-flipped) coords, 270 deg draws top -> bottom
        grad?.draw(in: bounds, angle: 270)

        // Crisp 1pt bottom border
        theme.toolbarBorder.setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill()
    }
}

// MARK: - Toolbar Vertical Group Separator

private final class IDMToolbarSeparator: NSView {
    var theme: IDMTheme = .dark { didSet { needsDisplay = true } }

    override var intrinsicContentSize: NSSize { NSSize(width: 9, height: 46) }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        theme.toolbarSep.withAlphaComponent(0.75).setFill()
        let x = floor(bounds.midX)
        NSRect(x: x, y: 4, width: 1, height: max(1, bounds.height - 8)).fill()
    }
}

// MARK: - Classic IDM Interactive Toolbar Button (Icon Above Text + Hover Pill)

private final class IDMToolButton: NSView {
    let id: String
    let iconName: String
    private weak var targetObject: AnyObject?
    private let actionSelector: Selector

    var theme: IDMTheme = .dark { didSet { updateLabelStyle(); needsDisplay = true } }
    var isActiveHighlight: Bool = false { didSet { updateLabelStyle(); needsDisplay = true } }
    var titleText: String {
        didSet { labelField.stringValue = titleText }
    }
    var iconImage: NSImage? {
        didSet { imageView.image = iconImage }
    }

    private let imageView = NSImageView()
    private let labelField = NSTextField(labelWithString: "")
    private var isHovered = false
    private var isPressed = false
    private var trackingArea: NSTrackingArea?

    init(id: String, title: String, iconName: String, width: CGFloat, tooltip: String, target: AnyObject?, action: Selector) {
        self.id = id
        self.titleText = title
        self.iconName = iconName
        self.targetObject = target
        self.actionSelector = action
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 60))
        self.toolTip = tooltip
        self.translatesAutoresizingMaskIntoConstraints = false

        imageView.imageScaling = .scaleProportionallyDown
        imageView.translatesAutoresizingMaskIntoConstraints = false

        labelField.stringValue = title
        labelField.alignment = .center
        labelField.font = .systemFont(ofSize: 10.5, weight: .semibold)
        labelField.lineBreakMode = .byClipping
        labelField.translatesAutoresizingMaskIntoConstraints = false

        addSubview(imageView)
        addSubview(labelField)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: width),
            heightAnchor.constraint(equalToConstant: 60),
            imageView.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            imageView.centerXAnchor.constraint(equalTo: centerXAnchor),
            imageView.widthAnchor.constraint(equalToConstant: 30),
            imageView.heightAnchor.constraint(equalToConstant: 30),
            labelField.topAnchor.constraint(equalTo: imageView.bottomAnchor, constant: 3),
            labelField.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            labelField.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2)
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    private func updateLabelStyle() {
        labelField.textColor = isActiveHighlight ? theme.accent : theme.toolbarText
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        isPressed = false
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        isPressed = true
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        let wasPressed = isPressed
        isPressed = false
        needsDisplay = true
        let pt = convert(event.locationInWindow, from: nil)
        if wasPressed && bounds.contains(pt) {
            NSApp.sendAction(actionSelector, to: targetObject, from: self)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let rect = bounds.insetBy(dx: 1, dy: 1)
        let path = NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6)

        if isPressed {
            theme.btnPressedBg.setFill()
            path.fill()
            theme.btnPressedBorder.setStroke()
            path.lineWidth = 1
            path.stroke()
        } else if isHovered {
            let g = NSGradient(starting: theme.btnHoverTop, ending: theme.btnHoverBottom)
            g?.draw(in: path, angle: 270)
            theme.btnHoverBorder.setStroke()
            path.lineWidth = 1
            path.stroke()
        } else if isActiveHighlight {
            theme.accent.withAlphaComponent(theme.isDark ? 0.16 : 0.12).setFill()
            path.fill()
            theme.accent.withAlphaComponent(0.45).setStroke()
            path.lineWidth = 1
            path.stroke()
        }

        // Small green active indicator dot when toggled ON (e.g. Speed Limiter)
        if isActiveHighlight {
            theme.success.setFill()
            NSBezierPath(ovalIn: NSRect(x: bounds.maxX - 11, y: bounds.maxY - 11, width: 6, height: 6)).fill()
        }
    }
}

// MARK: - Styled Status Bar

private final class IDMStatusBarView: NSView {
    var theme: IDMTheme = .dark { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        theme.statusBarBg.setFill()
        bounds.fill()
        theme.statusBarBorder.setFill()
        NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1).fill()
    }
}

// MARK: - Custom Row View (Exact MacIDM Alternating Rows & Selection Highlight)

private final class IDMRowView: NSTableRowView {
    var theme: IDMTheme = .dark
    var isSidebar: Bool = false
    var rowIndex: Int = 0

    override func drawBackground(in dirtyRect: NSRect) {
        let bg: NSColor
        if isSidebar {
            bg = theme.sidebarBg
        } else {
            bg = (rowIndex % 2 == 0) ? theme.tableBg : theme.tableAltBg
        }
        bg.setFill()
        dirtyRect.fill()
    }

    override func drawSelection(in dirtyRect: NSRect) {
        guard selectionHighlightStyle != .none else { return }
        if isSidebar {
            let r = bounds.insetBy(dx: 5, dy: 1.5)
            let p = NSBezierPath(roundedRect: r, xRadius: 5, yRadius: 5)
            theme.sidebarSelectBg.setFill()
            p.fill()
            theme.sidebarSelectBorder.withAlphaComponent(0.85).setStroke()
            p.lineWidth = 1
            p.stroke()
        } else {
            theme.sidebarSelectBg.setFill()
            bounds.fill()
        }
    }
}

// MARK: - Inline Mini Progress Bar for Status Cell

private final class IDMInlineProgressBar: NSView {
    var progress: Double = 0.0 { didSet { needsDisplay = true } }
    var fillColor: NSColor = NSColor(hex: "#4CA3FF") { didSet { needsDisplay = true } }
    var trackColor: NSColor = NSColor(hex: "#1B212B") { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let track = NSBezierPath(roundedRect: bounds, xRadius: 2, yRadius: 2)
        trackColor.setFill()
        track.fill()
        let clamped = max(0.0, min(1.0, progress))
        if clamped > 0.005 {
            let fillRect = NSRect(x: 0, y: 0, width: bounds.width * CGFloat(clamped), height: bounds.height)
            let fillPath = NSBezierPath(roundedRect: fillRect, xRadius: 2, yRadius: 2)
            fillColor.setFill()
            fillPath.fill()
        }
    }
}

// MARK: - Empty State Welcome Overlay

private final class IDMEmptyStateView: NSView {
    private let card = NSView()
    private let iconView = NSImageView()
    private let titleLbl = NSTextField(labelWithString: "No Downloads Yet")
    private let subLbl = NSTextField(labelWithString: "Paste an HTTP/HTTPS link or drop a .torrent / magnet link to accelerate downloads.")
    let addUrlBtn = NSButton(title: "Add URL", target: nil, action: nil)
    let addTorrentBtn = NSButton(title: "Add Torrent / Magnet", target: nil, action: nil)

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false

        card.wantsLayer = true
        card.layer?.cornerRadius = 12
        card.layer?.borderWidth = 1
        card.translatesAutoresizingMaskIntoConstraints = false

        iconView.image = IconLoader.shared.loadAppIcon(size: NSSize(width: 56, height: 56))
        iconView.translatesAutoresizingMaskIntoConstraints = false

        titleLbl.font = .systemFont(ofSize: 16, weight: .semibold)
        titleLbl.alignment = .center
        titleLbl.translatesAutoresizingMaskIntoConstraints = false

        subLbl.font = .systemFont(ofSize: 12.5)
        subLbl.alignment = .center
        subLbl.maximumNumberOfLines = 2
        subLbl.lineBreakMode = .byWordWrapping
        subLbl.translatesAutoresizingMaskIntoConstraints = false

        addUrlBtn.bezelStyle = .rounded
        addUrlBtn.controlSize = .large
        addUrlBtn.keyEquivalent = "\r"
        addUrlBtn.translatesAutoresizingMaskIntoConstraints = false

        addTorrentBtn.bezelStyle = .rounded
        addTorrentBtn.controlSize = .large
        addTorrentBtn.translatesAutoresizingMaskIntoConstraints = false

        let btnRow = NSStackView(views: [addUrlBtn, addTorrentBtn])
        btnRow.orientation = .horizontal
        btnRow.spacing = 10
        btnRow.translatesAutoresizingMaskIntoConstraints = false

        card.addSubview(iconView)
        card.addSubview(titleLbl)
        card.addSubview(subLbl)
        card.addSubview(btnRow)
        addSubview(card)

        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -10),
            card.widthAnchor.constraint(equalToConstant: 410),

            iconView.topAnchor.constraint(equalTo: card.topAnchor, constant: 24),
            iconView.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 56),
            iconView.heightAnchor.constraint(equalToConstant: 56),

            titleLbl.topAnchor.constraint(equalTo: iconView.bottomAnchor, constant: 12),
            titleLbl.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
            titleLbl.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20),

            subLbl.topAnchor.constraint(equalTo: titleLbl.bottomAnchor, constant: 6),
            subLbl.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 24),
            subLbl.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -24),

            btnRow.topAnchor.constraint(equalTo: subLbl.bottomAnchor, constant: 18),
            btnRow.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            btnRow.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -24)
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func applyTheme(_ theme: IDMTheme, filterTitle: String) {
        titleLbl.stringValue = filterTitle == "All Downloads" ? "No Downloads Yet" : "No Items in \(filterTitle)"
        titleLbl.textColor = theme.text
        subLbl.textColor = theme.muted
        card.layer?.backgroundColor = (theme.isDark ? theme.sidebarBg : theme.windowBg).withAlphaComponent(0.92).cgColor
        card.layer?.borderColor = theme.gridColor.cgColor
    }
}

// MARK: - Sidebar Category Item

private final class CategoryNode: NSObject {
    let title: String
    let filterType: String   // "all", "category", "unfinished", "finished", "queues", "queue"
    let filterValue: String
    let iconName: String
    var children: [CategoryNode]

    init(title: String, filterType: String, filterValue: String = "", iconName: String, children: [CategoryNode] = []) {
        self.title = title
        self.filterType = filterType
        self.filterValue = filterValue
        self.iconName = iconName
        self.children = children
    }
}

// MARK: - Main Window Controller (Authentic Classic MacIDM Layout in Native AppKit)

final class MainWindowController: NSWindowController, NSWindowDelegate, NSTableViewDataSource, NSTableViewDelegate, NSOutlineViewDataSource, NSOutlineViewDelegate {
    private let storage: AppStorage
    private let manager: DownloadManager
    private let scheduler: QueueScheduler

    private var currentTheme: String
    private var theme: IDMTheme
    private var activeFilterType = "all"
    private var activeFilterValue = ""
    private var activeFilterTitle = "All Downloads"
    private var displayedRecords: [DownloadRecord] = []
    private var allRecordsCache: [DownloadRecord] = []
    private var livePayloads: [Int: ProgressPayload] = [:]
    private var progressWindows: [Int: DownloadProgressWindow] = [:]

    private let toolbarView = IDMToolbarView()
    private let toolbarStack = NSStackView()
    private var toolbarButtons: [IDMToolButton] = []
    private var toolbarSeparators: [IDMToolbarSeparator] = []

    private let leftScroll = NSScrollView()
    private let rightScroll = NSScrollView()
    private let rightContainer = NSView()
    private let emptyStateView = IDMEmptyStateView()
    private let outlineView = NSOutlineView()
    private let tableView = NSTableView()

    private let statusBarView = IDMStatusBarView()
    private let statusLeftLbl = NSTextField(labelWithString: "")
    private let statusRightLbl = NSTextField(labelWithString: "")
    private var categoryRoots: [CategoryNode] = []

    private var clipboardTimer: Timer?
    private var lastClipboardText: String = ""

    init(storage: AppStorage, manager: DownloadManager, scheduler: QueueScheduler) {
        self.storage = storage
        self.manager = manager
        self.scheduler = scheduler
        let savedTheme = storage.getSettings().theme
        self.currentTheme = (savedTheme == "light") ? "light" : "dark"
        self.theme = IDMTheme.forName(self.currentTheme)

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1180, height: 700),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        win.title = "\(IDMConstants.appName) \(IDMConstants.appVersion)"
        win.minSize = NSSize(width: 960, height: 540)
        win.center()
        win.isReleasedWhenClosed = false
        super.init(window: win)
        win.delegate = self

        buildCategoryTree()
        buildUI()
        buildMenuBar()
        applyTheme(currentTheme, save: false)
        wireCallbacks()
        refreshTable()
        updateStatusBar()
        startClipboardMonitor()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func buildCategoryTree() {
        let catChildren = IDMConstants.categories.map { cat -> CategoryNode in
            let icon: String
            switch cat {
            case "Compressed": icon = "cat_compressed"
            case "Documents": icon = "cat_documents"
            case "Music": icon = "cat_music"
            case "Programs": icon = "cat_programs"
            case "Video": icon = "cat_video"
            case "Torrents": icon = "cat_compressed"
            default: icon = "cat_all"
            }
            return CategoryNode(title: cat, filterType: "category", filterValue: cat, iconName: icon)
        }
        let queueChildren = IDMConstants.defaultQueues.map { q in
            CategoryNode(title: q, filterType: "queue", filterValue: q, iconName: "cat_queues")
        }
        categoryRoots = [
            CategoryNode(title: "All Downloads", filterType: "all", iconName: "cat_all", children: catChildren),
            CategoryNode(title: "Unfinished", filterType: "unfinished", iconName: "cat_unfinished"),
            CategoryNode(title: "Finished", filterType: "finished", iconName: "cat_finished"),
            CategoryNode(title: "Queues", filterType: "queues", iconName: "cat_queues", children: queueChildren)
        ]
    }

    private func buildUI() {
        guard let root = window?.contentView else { return }
        root.wantsLayer = true

        // 1. Classic IDM Gradient Toolbar with 5 Logical Groups & Separators
        toolbarView.translatesAutoresizingMaskIntoConstraints = false

        toolbarStack.orientation = .horizontal
        toolbarStack.alignment = .centerY
        toolbarStack.spacing = 2
        toolbarStack.edgeInsets = NSEdgeInsets(top: 6, left: 10, bottom: 6, right: 10)
        toolbarStack.translatesAutoresizingMaskIntoConstraints = false
        toolbarView.addSubview(toolbarStack)

        // Grouped exactly like original MacIDM + native Torrent button in group 1
        let groups: [[(id: String, title: String, icon: String, width: CGFloat, tip: String, sel: Selector)]] = [
            [
                ("add", "Add URL", "add_url", 64, "Add a new HTTP/HTTPS download (⌘N)", #selector(actionAddURL)),
                ("torrent", "Torrent", "add_torrent", 62, "Add a .torrent file or magnet link (⇧⌘T)", #selector(actionAddTorrent)),
                ("resume", "Resume", "resume", 62, "Resume selected downloads (⌘R)", #selector(actionResumeSelected)),
                ("stop", "Stop", "stop", 54, "Pause / stop selected downloads (⌘.)", #selector(actionStopSelected)),
                ("stop_all", "Stop All", "stop_all", 60, "Stop all active downloads", #selector(actionStopAll))
            ],
            [
                ("del", "Delete", "delete", 58, "Delete selected downloads", #selector(actionDeleteSelected)),
                ("del_comp", "Del Done", "delete_completed", 64, "Delete all completed downloads", #selector(actionDeleteCompleted))
            ],
            [
                ("opts", "Options", "options", 62, "Open MacIDM settings (⌘,)", #selector(actionOptions)),
                ("sched", "Scheduler", "scheduler", 68, "Configure queue scheduler", #selector(actionScheduler)),
                ("start_q", "Start Q", "start_queue", 58, "Start active download queue", #selector(actionStartQueue)),
                ("stop_q", "Stop Q", "stop_queue", 58, "Stop active download queue", #selector(actionStopQueue))
            ],
            [
                ("grab", "Grabber", "grabber", 62, "Open Site Grabber (⌘G)", #selector(actionGrabber)),
                ("limit", "Limiter", "speed_limiter", 60, "Configure Speed Limiter (⌘L)", #selector(actionSpeedLimiter))
            ],
            [
                ("theme", "Light", "theme_light", 58, "Toggle Dark / Light theme (⌘T)", #selector(toggleTheme))
            ]
        ]

        for (gIdx, group) in groups.enumerated() {
            if gIdx > 0 {
                let sep = IDMToolbarSeparator()
                sep.translatesAutoresizingMaskIntoConstraints = false
                toolbarStack.addArrangedSubview(sep)
                toolbarSeparators.append(sep)
            }
            for item in group {
                let btn = IDMToolButton(
                    id: item.id,
                    title: item.title,
                    iconName: item.icon,
                    width: item.width,
                    tooltip: item.tip,
                    target: self,
                    action: item.sel
                )
                toolbarStack.addArrangedSubview(btn)
                toolbarButtons.append(btn)
            }
        }

        // 2. Two-Pane Split View: Category Sidebar + 8-Column Downloads Table
        let split = NSSplitView()
        split.isVertical = true
        split.dividerStyle = .thin
        split.translatesAutoresizingMaskIntoConstraints = false

        // Left Sidebar
        leftScroll.hasVerticalScroller = true
        leftScroll.autohidesScrollers = true
        leftScroll.borderType = .noBorder
        leftScroll.drawsBackground = true
        let catCol = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("cat"))
        catCol.title = "Categories"
        catCol.width = 200
        outlineView.addTableColumn(catCol)
        outlineView.outlineTableColumn = catCol
        outlineView.headerView = nil
        outlineView.dataSource = self
        outlineView.delegate = self
        outlineView.rowHeight = 27
        outlineView.indentationPerLevel = 14
        outlineView.intercellSpacing = NSSize(width: 0, height: 1)
        outlineView.selectionHighlightStyle = .regular
        leftScroll.documentView = outlineView
        leftScroll.widthAnchor.constraint(greaterThanOrEqualToConstant: 195).isActive = true

        // Right Table Container (holds Table + Empty State Overlay)
        rightContainer.translatesAutoresizingMaskIntoConstraints = false

        rightScroll.hasVerticalScroller = true
        rightScroll.hasHorizontalScroller = true
        rightScroll.autohidesScrollers = true
        rightScroll.borderType = .noBorder
        rightScroll.drawsBackground = true
        rightScroll.translatesAutoresizingMaskIntoConstraints = false

        // Exact 8 Original MacIDM Columns
        let colDefs: [(id: String, title: String, width: CGFloat, minW: CGFloat, align: NSTextAlignment)] = [
            ("filename", "File Name", 260, 140, .left),
            ("q", "Q", 34, 28, .center),
            ("size", "Size", 92, 68, .right),
            ("status", "Status", 135, 95, .left),
            ("eta", "Time left", 92, 68, .right),
            ("speed", "Transfer rate", 105, 78, .right),
            ("date", "Last Try Date", 136, 100, .left),
            ("desc", "Description", 170, 90, .left)
        ]
        for def in colDefs {
            let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(def.id))
            col.title = def.title
            col.width = def.width
            col.minWidth = def.minW
            col.headerCell.alignment = def.align
            col.resizingMask = .userResizingMask
            tableView.addTableColumn(col)
        }
        tableView.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        tableView.dataSource = self
        tableView.delegate = self
        tableView.usesAlternatingRowBackgroundColors = false // Custom IDMRowView draws exact alternating colors
        tableView.gridStyleMask = [.solidHorizontalGridLineMask, .solidVerticalGridLineMask]
        tableView.intercellSpacing = NSSize(width: 0, height: 1)
        tableView.allowsMultipleSelection = true
        tableView.rowHeight = 27
        tableView.doubleAction = #selector(onTableDoubleClick)
        tableView.target = self
        tableView.menu = buildTableContextMenu()
        rightScroll.documentView = tableView

        emptyStateView.addUrlBtn.target = self
        emptyStateView.addUrlBtn.action = #selector(actionAddURL)
        emptyStateView.addTorrentBtn.target = self
        emptyStateView.addTorrentBtn.action = #selector(actionAddTorrent)

        rightContainer.addSubview(rightScroll)
        rightContainer.addSubview(emptyStateView)

        NSLayoutConstraint.activate([
            rightScroll.topAnchor.constraint(equalTo: rightContainer.topAnchor),
            rightScroll.bottomAnchor.constraint(equalTo: rightContainer.bottomAnchor),
            rightScroll.leadingAnchor.constraint(equalTo: rightContainer.leadingAnchor),
            rightScroll.trailingAnchor.constraint(equalTo: rightContainer.trailingAnchor),

            emptyStateView.topAnchor.constraint(equalTo: rightContainer.topAnchor, constant: 28),
            emptyStateView.bottomAnchor.constraint(equalTo: rightContainer.bottomAnchor),
            emptyStateView.leadingAnchor.constraint(equalTo: rightContainer.leadingAnchor),
            emptyStateView.trailingAnchor.constraint(equalTo: rightContainer.trailingAnchor)
        ])

        split.addArrangedSubview(leftScroll)
        split.addArrangedSubview(rightContainer)
        split.setHoldingPriority(.defaultHigh, forSubviewAt: 0)

        // 3. Styled Bottom Status Bar
        statusBarView.translatesAutoresizingMaskIntoConstraints = false
        statusLeftLbl.font = .systemFont(ofSize: 11.5, weight: .medium)
        statusLeftLbl.translatesAutoresizingMaskIntoConstraints = false
        statusRightLbl.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
        statusRightLbl.alignment = .right
        statusRightLbl.translatesAutoresizingMaskIntoConstraints = false
        statusBarView.addSubview(statusLeftLbl)
        statusBarView.addSubview(statusRightLbl)

        for v in [toolbarView, split, statusBarView] {
            root.addSubview(v)
        }

        NSLayoutConstraint.activate([
            toolbarView.topAnchor.constraint(equalTo: root.topAnchor),
            toolbarView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            toolbarView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            toolbarView.heightAnchor.constraint(equalToConstant: 74),

            toolbarStack.topAnchor.constraint(equalTo: toolbarView.topAnchor),
            toolbarStack.bottomAnchor.constraint(equalTo: toolbarView.bottomAnchor, constant: -1),
            toolbarStack.leadingAnchor.constraint(equalTo: toolbarView.leadingAnchor),

            split.topAnchor.constraint(equalTo: toolbarView.bottomAnchor),
            split.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            split.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            split.bottomAnchor.constraint(equalTo: statusBarView.topAnchor),

            statusBarView.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            statusBarView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            statusBarView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            statusBarView.heightAnchor.constraint(equalToConstant: 26),

            statusLeftLbl.leadingAnchor.constraint(equalTo: statusBarView.leadingAnchor, constant: 12),
            statusLeftLbl.centerYAnchor.constraint(equalTo: statusBarView.centerYAnchor),
            statusRightLbl.trailingAnchor.constraint(equalTo: statusBarView.trailingAnchor, constant: -12),
            statusRightLbl.centerYAnchor.constraint(equalTo: statusBarView.centerYAnchor)
        ])

        outlineView.reloadData()
        outlineView.expandItem(categoryRoots[0])
        outlineView.expandItem(categoryRoots[3])
        outlineView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        split.setPosition(216, ofDividerAt: 0)
    }

    private func buildTableContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: "Resume Download", action: #selector(actionResumeSelected), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Stop / Pause", action: #selector(actionStopSelected), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Show Progress Window", action: #selector(actionShowProgress), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Open File", action: #selector(actionOpenFile), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Reveal in Finder", action: #selector(actionOpenFolder), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Delete…", action: #selector(actionDeleteSelected), keyEquivalent: "").target = self
        return menu
    }

    private func buildMenuBar() {
        let mainMenu = NSMenu()

        // App Menu
        let appItem = NSMenuItem(); mainMenu.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About \(IDMConstants.appName)", action: #selector(actionAbout), keyEquivalent: "").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Options…", action: #selector(actionOptions), keyEquivalent: ",").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide \(IDMConstants.appName)", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "Quit \(IDMConstants.appName)", action: #selector(quitCleanly), keyEquivalent: "q").target = self
        appItem.submenu = appMenu

        // Tasks Menu
        let tasksItem = NSMenuItem(); mainMenu.addItem(tasksItem)
        let tasksMenu = NSMenu(title: "Tasks")
        tasksMenu.addItem(withTitle: "Add New Download…", action: #selector(actionAddURL), keyEquivalent: "n").target = self
        let torItem = tasksMenu.addItem(withTitle: "Add Torrent File / Magnet…", action: #selector(actionAddTorrent), keyEquivalent: "t")
        torItem.keyEquivalentModifierMask = [.command, .shift]
        torItem.target = self
        tasksMenu.addItem(withTitle: "Site Grabber…", action: #selector(actionGrabber), keyEquivalent: "g").target = self
        tasksMenu.addItem(.separator())
        tasksMenu.addItem(withTitle: "Resume Selected", action: #selector(actionResumeSelected), keyEquivalent: "r").target = self
        tasksMenu.addItem(withTitle: "Stop Selected", action: #selector(actionStopSelected), keyEquivalent: ".").target = self
        tasksMenu.addItem(withTitle: "Stop All", action: #selector(actionStopAll), keyEquivalent: "").target = self
        tasksMenu.addItem(.separator())
        tasksMenu.addItem(withTitle: "Delete Selected…", action: #selector(actionDeleteSelected), keyEquivalent: "\u{8}").target = self
        tasksMenu.addItem(withTitle: "Delete All Completed", action: #selector(actionDeleteCompleted), keyEquivalent: "").target = self
        tasksItem.submenu = tasksMenu

        // Downloads Menu
        let dlItem = NSMenuItem(); mainMenu.addItem(dlItem)
        let dlMenu = NSMenu(title: "Downloads")
        dlMenu.addItem(withTitle: "Speed Limiter…", action: #selector(actionSpeedLimiter), keyEquivalent: "l").target = self
        dlMenu.addItem(withTitle: "Scheduler…", action: #selector(actionScheduler), keyEquivalent: "").target = self
        dlMenu.addItem(.separator())
        dlMenu.addItem(withTitle: "Start Main Queue", action: #selector(actionStartQueue), keyEquivalent: "").target = self
        dlMenu.addItem(withTitle: "Stop Main Queue", action: #selector(actionStopQueue), keyEquivalent: "").target = self
        dlItem.submenu = dlMenu

        // View Menu
        let viewItem = NSMenuItem(); mainMenu.addItem(viewItem)
        let viewMenu = NSMenu(title: "View")
        viewMenu.addItem(withTitle: "Toggle Dark / Light Mode", action: #selector(toggleTheme), keyEquivalent: "t").target = self
        viewItem.submenu = viewMenu

        // Window Menu
        let winItem = NSMenuItem(); mainMenu.addItem(winItem)
        let winMenu = NSMenu(title: "Window")
        winMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        winMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        winItem.submenu = winMenu

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = winMenu
    }

    private func makeTorrentToolbarIcon() -> NSImage? {
        let sz = NSSize(width: 30, height: 30)
        let img = NSImage(size: sz)
        img.lockFocus()
        let rect = NSRect(x: 2, y: 2, width: 26, height: 26)
        let circle = NSBezierPath(ovalIn: rect)
        let topCol = theme.isDark ? NSColor(hex: "#22C55E") : NSColor(hex: "#16A34A")
        let botCol = theme.isDark ? NSColor(hex: "#0D9488") : NSColor(hex: "#0F766E")
        NSGradient(starting: topCol, ending: botCol)?.draw(in: circle, angle: 270)

        // Draw crisp white download arrow + magnet arc accent
        NSColor.white.setStroke()
        NSColor.white.setFill()
        let arrow = NSBezierPath()
        arrow.lineWidth = 2.4
        arrow.lineCapStyle = .round
        arrow.lineJoinStyle = .round
        arrow.move(to: NSPoint(x: 15, y: 21))
        arrow.line(to: NSPoint(x: 15, y: 10.5))
        arrow.stroke()

        let head = NSBezierPath()
        head.lineWidth = 2.4
        head.lineCapStyle = .round
        head.lineJoinStyle = .round
        head.move(to: NSPoint(x: 10.5, y: 14))
        head.line(to: NSPoint(x: 15, y: 9.5))
        head.line(to: NSPoint(x: 19.5, y: 14))
        head.stroke()

        // Base tray line
        let base = NSBezierPath()
        base.lineWidth = 2.0
        base.lineCapStyle = .round
        base.move(to: NSPoint(x: 9.5, y: 7.5))
        base.line(to: NSPoint(x: 20.5, y: 7.5))
        base.stroke()

        img.unlockFocus()
        return img
    }

    private func applyTheme(_ themeName: String, save: Bool) {
        currentTheme = (themeName == "light") ? "light" : "dark"
        theme = IDMTheme.forName(currentTheme)
        if save {
            storage.updateSettings { $0.theme = self.currentTheme }
        }
        let appAppear = NSAppearance(named: currentTheme == "dark" ? .darkAqua : .aqua)
        NSApp.appearance = appAppear
        window?.appearance = appAppear
        window?.backgroundColor = theme.windowBg
        window?.contentView?.layer?.backgroundColor = theme.windowBg.cgColor

        toolbarView.theme = theme
        for sep in toolbarSeparators { sep.theme = theme }

        let settings = storage.getSettings()
        for btn in toolbarButtons {
            btn.theme = theme
            if btn.id == "torrent" {
                btn.iconImage = makeTorrentToolbarIcon()
            } else {
                let iconKey = btn.id == "theme" ? (currentTheme == "dark" ? "theme_light" : "theme_dark") : btn.iconName
                btn.iconImage = IconLoader.shared.loadIcon(named: iconKey, theme: currentTheme, size: NSSize(width: 30, height: 30))
                if btn.id == "theme" {
                    btn.titleText = currentTheme == "dark" ? "Light" : "Dark"
                }
            }
            if btn.id == "limit" {
                btn.isActiveHighlight = settings.speedLimitEnabled && settings.speedLimitKBps > 0
            }
        }

        leftScroll.backgroundColor = theme.sidebarBg
        outlineView.backgroundColor = theme.sidebarBg
        rightScroll.backgroundColor = theme.tableBg
        tableView.backgroundColor = theme.tableBg
        tableView.gridColor = theme.gridColor

        statusBarView.theme = theme
        statusLeftLbl.textColor = theme.statusBarText
        statusRightLbl.textColor = theme.statusBarText

        emptyStateView.applyTheme(theme, filterTitle: activeFilterTitle)

        let savedSidebarRow = outlineView.selectedRow
        outlineView.reloadData()
        if savedSidebarRow >= 0 && savedSidebarRow < outlineView.numberOfRows {
            outlineView.selectRowIndexes(IndexSet(integer: savedSidebarRow), byExtendingSelection: false)
        }
        tableView.reloadData()
    }

    private func wireCallbacks() {
        manager.onProgress = { [weak self] payload in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.livePayloads[payload.downloadId] = payload
                if let pw = self.progressWindows[payload.downloadId] {
                    pw.update(payload: payload)
                }
                self.refreshRowOrTable(downloadId: payload.downloadId)
                self.updateStatusBar()
            }
        }
        manager.onComplete = { [weak self] dlId, _ in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.livePayloads.removeValue(forKey: dlId)
                self.refreshTable()
                self.updateStatusBar()
                if self.storage.getSettings().showCompleteDialog,
                   let rec = self.storage.getDownload(id: dlId) {
                    DownloadCompleteDialog.show(record: rec)
                }
            }
        }
        manager.onError = { [weak self] dlId, _ in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.refreshTable()
                self.updateStatusBar()
            }
        }
        scheduler.onQueueStateChanged = { [weak self] _, _ in
            DispatchQueue.main.async {
                self?.updateStatusBar()
            }
        }
    }

    private func startClipboardMonitor() {
        lastClipboardText = NSPasteboard.general.string(forType: .string) ?? ""
        clipboardTimer = Timer.scheduledTimer(withTimeInterval: 1.4, repeats: true) { [weak self] _ in
            self?.checkClipboard()
        }
    }

    private func checkClipboard() {
        guard storage.getSettings().clipboardMonitor else { return }
        guard let text = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty, text != lastClipboardText else { return }
        lastClipboardText = text

        let lower = text.lowercased()
        if lower.hasPrefix("magnet:?xt=urn:btih:") {
            NSApp.activate()
            window?.makeKeyAndOrderFront(nil)
            openExternalTorrentOrMagnet(text)
            return
        }
        guard (lower.hasPrefix("http://") || lower.hasPrefix("https://")),
              let url = URL(string: text) else { return }
        let ext = "." + url.pathExtension.lowercased()
        if ext == ".torrent" {
            NSApp.activate()
            window?.makeKeyAndOrderFront(nil)
            openExternalTorrentOrMagnet(text)
            return
        }
        guard IDMConstants.allDownloadableExtensions.contains(ext) else { return }

        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        openAddURLFlow(prefill: text)
    }

    // MARK: - Filtering & Table Refresh

    private func matchesFilter(_ rec: DownloadRecord, type: String, value: String) -> Bool {
        switch type {
        case "all": return true
        case "category": return rec.category == value
        case "unfinished": return rec.status != IDMConstants.statusComplete
        case "finished": return rec.status == IDMConstants.statusComplete
        case "queues": return true
        case "queue": return rec.queueName == value
        default: return true
        }
    }

    private func countForNode(_ node: CategoryNode) -> Int {
        allRecordsCache.filter { matchesFilter($0, type: node.filterType, value: node.filterValue) }.count
    }

    private func refreshTable(reloadSidebar: Bool = true) {
        let selectedIds = Set(selectedDownloadIds())
        allRecordsCache = storage.listDownloads()
        displayedRecords = allRecordsCache.filter { matchesFilter($0, type: activeFilterType, value: activeFilterValue) }
        tableView.reloadData()
        if reloadSidebar {
            let savedSidebarRow = outlineView.selectedRow
            outlineView.reloadData()
            if savedSidebarRow >= 0 && savedSidebarRow < outlineView.numberOfRows {
                outlineView.selectRowIndexes(IndexSet(integer: savedSidebarRow), byExtendingSelection: false)
            }
        }
        emptyStateView.isHidden = !displayedRecords.isEmpty
        emptyStateView.applyTheme(theme, filterTitle: activeFilterTitle)

        if !selectedIds.isEmpty {
            var idxs = IndexSet()
            for (i, rec) in displayedRecords.enumerated() where selectedIds.contains(rec.id) {
                idxs.insert(i)
            }
            tableView.selectRowIndexes(idxs, byExtendingSelection: false)
        }
    }

    private func refreshRowOrTable(downloadId: Int) {
        if let row = displayedRecords.firstIndex(where: { $0.id == downloadId }) {
            if let fresh = storage.getDownload(id: downloadId) {
                displayedRecords[row] = fresh
            }
            let cols = IndexSet(integersIn: 0..<tableView.numberOfColumns)
            tableView.reloadData(forRowIndexes: IndexSet(integer: row), columnIndexes: cols)
        } else {
            refreshTable()
        }
    }

    private func updateStatusBar() {
        let active = manager.activeCount()
        let speed = manager.totalSpeedBps()
        let s = storage.getSettings()
        let limOn = s.speedLimitEnabled && s.speedLimitKBps > 0
        let limStr = limOn ? "\(s.speedLimitKBps) KB/s" : "Off"

        var leftParts = ["Downloads: \(displayedRecords.count)"]
        if active > 0 { leftParts.append("Active: \(active)") }
        if scheduler.anyQueueRunning() { leftParts.append("Queue: Running") }
        statusLeftLbl.stringValue = leftParts.joined(separator: "   •   ")

        let speedText = speed > 0 ? IDMConstants.formatSpeed(speed) : "0 KB/sec"
        statusRightLbl.stringValue = "Transfer rate: \(speedText)   |   Speed Limiter: \(limStr)"

        if let limBtn = toolbarButtons.first(where: { $0.id == "limit" }) {
            limBtn.isActiveHighlight = limOn
        }
    }

    private func selectedDownloadIds() -> [Int] {
        tableView.selectedRowIndexes.compactMap { row in
            row >= 0 && row < displayedRecords.count ? displayedRecords[row].id : nil
        }
    }

    // MARK: - Actions

    @objc private func toggleTheme() {
        applyTheme(currentTheme == "dark" ? "light" : "dark", save: true)
    }

    @objc private func actionAddURL() {
        let clip = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let prefill = (clip.lowercased().hasPrefix("http://") || clip.lowercased().hasPrefix("https://")) ? clip : ""
        openAddURLFlow(prefill: prefill)
    }

    @objc private func actionAddTorrent() {
        let clip = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let prefill = IDMConstants.isTorrentSource(clip) ? clip : ""
        openExternalTorrentOrMagnet(prefill)
    }

    func openExternalTorrentOrMagnet(_ source: String) {
        guard let spec = AddTorrentDialog.runModal(initialSource: source, storage: storage) else { return }
        let rec = storage.addDownload(
            url: spec.source,
            filename: spec.name,
            savePath: spec.savePath,
            category: "Torrents",
            queueName: spec.queueName,
            totalSize: spec.totalSize,
            resumable: true,
            numSegments: 8,
            description: spec.description,
            status: spec.startImmediately ? IDMConstants.statusConnecting : IDMConstants.statusQueued
        )
        refreshTable()
        updateStatusBar()
        if spec.startImmediately {
            manager.startDownload(id: rec.id)
            showProgressWindow(for: rec.id)
        }
    }

    private func openAddURLFlow(prefill: String) {
        guard let input = AddUrlDialog.runModal(initialURL: prefill, parentWindow: window) else { return }
        if IDMConstants.isTorrentSource(input.url) {
            openExternalTorrentOrMagnet(input.url)
            return
        }
        guard let spec = DownloadInfoDialog.runModal(url: input.url, authUser: input.user, authPass: input.pass, storage: storage) else { return }

        let maxConn = storage.getSettings().maxConnections
        let rec = storage.addDownload(
            url: spec.url,
            filename: spec.filename,
            savePath: spec.savePath,
            category: spec.category,
            queueName: spec.queueName,
            totalSize: spec.totalSize,
            resumable: spec.resumable,
            numSegments: maxConn,
            description: spec.description,
            authUser: input.user,
            authPass: input.pass,
            status: spec.startImmediately ? IDMConstants.statusConnecting : IDMConstants.statusQueued
        )
        refreshTable()
        updateStatusBar()

        if spec.startImmediately {
            manager.startDownload(id: rec.id)
            showProgressWindow(for: rec.id)
        }
    }

    private func showProgressWindow(for id: Int) {
        if let existing = progressWindows[id] {
            existing.showWindow(nil)
            existing.window?.makeKeyAndOrderFront(nil)
            return
        }
        guard let rec = storage.getDownload(id: id) else { return }
        let pw = DownloadProgressWindow(record: rec, storage: storage, manager: manager)
        progressWindows[id] = pw
        pw.showWindow(nil)
        if let p = livePayloads[id] { pw.update(payload: p) }
    }

    @objc private func actionResumeSelected() {
        for id in selectedDownloadIds() {
            if let rec = storage.getDownload(id: id), rec.status != IDMConstants.statusComplete {
                manager.startDownload(id: id)
            }
        }
    }

    @objc private func actionStopSelected() {
        for id in selectedDownloadIds() {
            manager.pauseDownload(id: id)
        }
        refreshTable()
        updateStatusBar()
    }

    @objc private func actionStopAll() {
        scheduler.stopQueue(nil)
        manager.stopAll()
        refreshTable()
        updateStatusBar()
    }

    @objc private func actionDeleteSelected() {
        let ids = selectedDownloadIds()
        guard !ids.isEmpty else { return }
        let alert = NSAlert()
        alert.messageText = "Delete \(ids.count) selected download(s)?"
        alert.informativeText = "Choose whether to remove only from the list or also delete downloaded files from disk."
        alert.addButton(withTitle: "Remove from List")
        alert.addButton(withTitle: "Delete List & File")
        alert.addButton(withTitle: "Cancel")
        let resp = alert.runModal()
        guard resp != .alertThirdButtonReturn else { return }
        let deleteFiles = (resp == .alertSecondButtonReturn)
        for id in ids {
            progressWindows[id]?.close()
            progressWindows.removeValue(forKey: id)
            manager.removeDownload(id: id, deleteFile: deleteFiles)
        }
        refreshTable()
        updateStatusBar()
    }

    @objc private func actionDeleteCompleted() {
        let removed = storage.deleteCompleted()
        for id in removed {
            progressWindows[id]?.close()
            progressWindows.removeValue(forKey: id)
        }
        refreshTable()
        updateStatusBar()
    }

    @objc private func actionOptions() {
        OptionsDialog.runModal(storage: storage, manager: manager, initialTab: 0) { [weak self] newTheme in
            self?.applyTheme(newTheme, save: false)
            self?.updateStatusBar()
        }
    }

    @objc private func actionSpeedLimiter() {
        OptionsDialog.runModal(storage: storage, manager: manager, initialTab: 2) { [weak self] newTheme in
            self?.applyTheme(newTheme, save: false)
            self?.updateStatusBar()
        }
    }

    @objc private func actionScheduler() {
        SchedulerDialog.runModal(scheduler: scheduler)
        updateStatusBar()
    }

    @objc private func actionStartQueue() {
        let q = (activeFilterType == "queue") ? activeFilterValue : "Main Download Queue"
        scheduler.startQueue(q)
        updateStatusBar()
    }

    @objc private func actionStopQueue() {
        let q = (activeFilterType == "queue") ? activeFilterValue : "Main Download Queue"
        scheduler.stopQueue(q)
        updateStatusBar()
    }

    @objc private func actionGrabber() {
        let chosen = SiteGrabberDialog.runModal()
        guard !chosen.isEmpty else { return }
        let settings = storage.getSettings()
        for link in chosen {
            let savePath = URL(fileURLWithPath: settings.downloadDir, isDirectory: true)
                .appendingPathComponent(link.category, isDirectory: true)
                .appendingPathComponent(link.filename).path
            storage.addDownload(
                url: link.url,
                filename: link.filename,
                savePath: savePath,
                category: link.category,
                queueName: "Main Download Queue",
                numSegments: settings.maxConnections,
                status: IDMConstants.statusQueued
            )
        }
        refreshTable()
        updateStatusBar()
    }

    @objc private func actionOpenFile() {
        guard let id = selectedDownloadIds().first, let rec = storage.getDownload(id: id) else { return }
        if FileManager.default.fileExists(atPath: rec.savePath) {
            NSWorkspace.shared.open(URL(fileURLWithPath: rec.savePath))
        }
    }

    @objc private func actionOpenFolder() {
        guard let id = selectedDownloadIds().first, let rec = storage.getDownload(id: id) else { return }
        let url = URL(fileURLWithPath: rec.savePath)
        if FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else {
            NSWorkspace.shared.open(url.deletingLastPathComponent())
        }
    }

    @objc private func actionShowProgress() {
        if let id = selectedDownloadIds().first {
            showProgressWindow(for: id)
        }
    }

    @objc private func onTableDoubleClick() {
        guard let id = selectedDownloadIds().first, let rec = storage.getDownload(id: id) else { return }
        if rec.status == IDMConstants.statusComplete && FileManager.default.fileExists(atPath: rec.savePath) {
            NSWorkspace.shared.open(URL(fileURLWithPath: rec.savePath))
        } else {
            showProgressWindow(for: id)
        }
    }

    @objc private func actionAbout() {
        let alert = NSAlert()
        if let icon = IconLoader.shared.loadAppIcon(size: NSSize(width: 64, height: 64)) {
            alert.icon = icon
        }
        alert.messageText = "\(IDMConstants.appName) \(IDMConstants.appVersion)"
        alert.informativeText = """
        Pure Native Apple Swift + AppKit + ImageIO + CryptoKit Download Manager
        Zero External Dependencies · Universal (Apple Silicon + Intel)

        Multi-segment HTTP/HTTPS accelerator (up to 16 connections),
        Native BitTorrent (.torrent & magnet:), Pause & Resume, Speed Limiter,
        Queue Scheduler, Site Grabber, and Authentic Light/Dark themes.
        """
        alert.runModal()
    }

    @objc private func quitCleanly() {
        clipboardTimer?.invalidate()
        scheduler.shutdown()
        manager.stopAll()
        NSApp.terminate(nil)
    }

    func windowWillClose(_ notification: Notification) {
        quitCleanly()
    }

    // MARK: - NSOutlineViewDataSource & Delegate (Styled Category Sidebar)

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        if let node = item as? CategoryNode { return node.children.count }
        return categoryRoots.count
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        if let node = item as? CategoryNode { return node.children[index] }
        return categoryRoots[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        (item as? CategoryNode)?.children.isEmpty == false
    }

    func outlineView(_ outlineView: NSOutlineView, rowViewForItem item: Any) -> NSTableRowView? {
        let rv = IDMRowView()
        rv.theme = theme
        rv.isSidebar = true
        return rv
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let node = item as? CategoryNode else { return nil }
        let cell = NSTableCellView()

        let iv = NSImageView()
        iv.image = IconLoader.shared.loadIcon(named: node.iconName, theme: currentTheme, size: NSSize(width: 16, height: 16))
        iv.translatesAutoresizingMaskIntoConstraints = false

        let tf = NSTextField(labelWithString: node.title)
        tf.font = .systemFont(ofSize: 12.5, weight: node.children.isEmpty ? .regular : .semibold)
        tf.textColor = theme.text
        tf.lineBreakMode = .byTruncatingTail
        tf.translatesAutoresizingMaskIntoConstraints = false

        cell.addSubview(iv)
        cell.addSubview(tf)

        let count = countForNode(node)
        if count > 0 {
            let badge = NSTextField(labelWithString: "\(count)")
            badge.font = .monospacedDigitSystemFont(ofSize: 10.5, weight: .semibold)
            badge.alignment = .center
            badge.textColor = theme.badgeText
            badge.wantsLayer = true
            badge.layer?.backgroundColor = theme.badgeBg.cgColor
            badge.layer?.cornerRadius = 7
            badge.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(badge)

            NSLayoutConstraint.activate([
                iv.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
                iv.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                iv.widthAnchor.constraint(equalToConstant: 16),
                iv.heightAnchor.constraint(equalToConstant: 16),

                tf.leadingAnchor.constraint(equalTo: iv.trailingAnchor, constant: 7),
                tf.trailingAnchor.constraint(lessThanOrEqualTo: badge.leadingAnchor, constant: -6),
                tf.centerYAnchor.constraint(equalTo: cell.centerYAnchor),

                badge.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -8),
                badge.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                badge.widthAnchor.constraint(greaterThanOrEqualToConstant: 20),
                badge.heightAnchor.constraint(equalToConstant: 16)
            ])
        } else {
            NSLayoutConstraint.activate([
                iv.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
                iv.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                iv.widthAnchor.constraint(equalToConstant: 16),
                iv.heightAnchor.constraint(equalToConstant: 16),

                tf.leadingAnchor.constraint(equalTo: iv.trailingAnchor, constant: 7),
                tf.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -6),
                tf.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
            ])
        }
        return cell
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        let row = outlineView.selectedRow
        guard row >= 0, let node = outlineView.item(atRow: row) as? CategoryNode else { return }
        activeFilterType = node.filterType
        activeFilterValue = node.filterValue
        activeFilterTitle = node.title
        refreshTable(reloadSidebar: false)
        updateStatusBar()
    }

    // MARK: - NSTableViewDataSource & Delegate (8-Column Classic IDM Downloads List)

    func numberOfRows(in tableView: NSTableView) -> Int { displayedRecords.count }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        let rv = IDMRowView()
        rv.theme = theme
        rv.isSidebar = false
        rv.rowIndex = row
        return rv
    }

    private func categoryIconName(for category: String) -> String {
        switch category {
        case "Compressed": return "cat_compressed"
        case "Documents": return "cat_documents"
        case "Music": return "cat_music"
        case "Programs": return "cat_programs"
        case "Video": return "cat_video"
        case "Torrents": return "cat_compressed"
        default: return "cat_all"
        }
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard row < displayedRecords.count, let colId = tableColumn?.identifier.rawValue else { return nil }
        let rec = displayedRecords[row]
        let live = livePayloads[rec.id]

        let totalSize = live?.totalSize ?? rec.totalSize
        let dlSize = live?.downloadedSize ?? rec.downloadedSize
        let status = live?.status ?? rec.status
        let speedBps = live?.speedBps ?? 0
        let etaSec = live?.etaSec

        if colId == "filename" {
            let cell = NSTableCellView()
            let iv = NSImageView()
            iv.image = IconLoader.shared.loadIcon(named: categoryIconName(for: rec.category), theme: currentTheme, size: NSSize(width: 15, height: 15))
            iv.translatesAutoresizingMaskIntoConstraints = false

            let tf = NSTextField(labelWithString: rec.filename)
            tf.font = .systemFont(ofSize: 12, weight: .medium)
            tf.textColor = theme.text
            tf.lineBreakMode = .byTruncatingMiddle
            tf.translatesAutoresizingMaskIntoConstraints = false

            cell.addSubview(iv)
            cell.addSubview(tf)
            NSLayoutConstraint.activate([
                iv.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 6),
                iv.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
                iv.widthAnchor.constraint(equalToConstant: 15),
                iv.heightAnchor.constraint(equalToConstant: 15),
                tf.leadingAnchor.constraint(equalTo: iv.trailingAnchor, constant: 6),
                tf.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -6),
                tf.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
            ])
            return cell
        }

        if colId == "status" {
            let cell = NSTableCellView()
            let pct: Double = (totalSize > 0) ? min(1.0, Double(dlSize) / Double(totalSize)) : 0.0
            let showBar = (status == IDMConstants.statusDownloading || status == IDMConstants.statusPaused || status == IDMConstants.statusMerging) && totalSize > 0

            let text: String
            let color: NSColor
            switch status {
            case IDMConstants.statusComplete:
                text = "Complete"
                color = theme.success
            case IDMConstants.statusDownloading:
                text = totalSize > 0 ? String(format: "%.1f%%", pct * 100.0) : "Downloading"
                color = theme.accent
            case IDMConstants.statusConnecting:
                text = "Connecting…"
                color = theme.accent
            case IDMConstants.statusMerging:
                text = "Merging…"
                color = theme.accent
            case IDMConstants.statusPaused:
                text = totalSize > 0 ? String(format: "Paused (%.0f%%)", pct * 100.0) : "Paused"
                color = theme.warning
            case IDMConstants.statusError:
                text = "Error"
                color = theme.error
            default:
                text = status
                color = theme.muted
            }

            let tf = NSTextField(labelWithString: text)
            tf.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
            tf.textColor = color
            tf.lineBreakMode = .byTruncatingTail
            tf.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(tf)

            if showBar {
                let bar = IDMInlineProgressBar()
                bar.progress = pct
                bar.fillColor = (status == IDMConstants.statusPaused) ? theme.warning : theme.segActive
                bar.trackColor = theme.segBg
                bar.translatesAutoresizingMaskIntoConstraints = false
                cell.addSubview(bar)

                NSLayoutConstraint.activate([
                    tf.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 6),
                    tf.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -6),
                    tf.topAnchor.constraint(equalTo: cell.topAnchor, constant: 2),

                    bar.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 6),
                    bar.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -8),
                    bar.bottomAnchor.constraint(equalTo: cell.bottomAnchor, constant: -3),
                    bar.heightAnchor.constraint(equalToConstant: 4)
                ])
            } else {
                NSLayoutConstraint.activate([
                    tf.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 6),
                    tf.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -6),
                    tf.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
                ])
            }
            return cell
        }

        let text: String
        var align: NSTextAlignment = .left
        var color: NSColor = theme.text
        var useMonoDigits = false

        switch colId {
        case "q":
            align = .center
            if rec.queueName.hasPrefix("Main") {
                text = "M"
            } else if rec.queueName.hasPrefix("Sync") {
                text = "S"
            } else {
                text = rec.queueName.isEmpty ? "" : String(rec.queueName.prefix(1)).uppercased()
            }
            color = theme.muted
        case "size":
            text = IDMConstants.formatSize(totalSize)
            align = .right
            useMonoDigits = true
        case "eta":
            text = status == IDMConstants.statusDownloading ? IDMConstants.formatETA(etaSec) : ""
            align = .right
            color = theme.muted
            useMonoDigits = true
        case "speed":
            text = speedBps > 0 ? IDMConstants.formatSpeed(speedBps) : ""
            align = .right
            color = speedBps > 0 ? theme.accent : theme.muted
            useMonoDigits = true
        case "date":
            text = rec.lastTryDate
            color = theme.muted
            useMonoDigits = true
        case "desc":
            text = rec.errorMessage.isEmpty ? rec.description : rec.errorMessage
            color = rec.errorMessage.isEmpty ? theme.muted : theme.error
        default:
            text = ""
        }

        let cell = NSTableCellView()
        let tf = NSTextField(labelWithString: text)
        tf.font = useMonoDigits ? .monospacedDigitSystemFont(ofSize: 12, weight: .regular) : .systemFont(ofSize: 12, weight: .regular)
        tf.textColor = color
        tf.alignment = align
        tf.lineBreakMode = .byTruncatingTail
        tf.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(tf)
        NSLayoutConstraint.activate([
            tf.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 6),
            tf.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -6),
            tf.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
        ])
        return cell
    }
}
