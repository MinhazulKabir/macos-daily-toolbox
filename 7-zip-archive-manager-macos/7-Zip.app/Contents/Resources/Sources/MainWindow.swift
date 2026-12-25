import Foundation
import AppKit
import ImageIO

// MARK: - Flipped Container View (Pins Sidebar Content Strictly to TOP-LEFT)

final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

// MARK: - Hex Color Helper (Matches Original 7-Zip Mac Theme Palette)

extension NSColor {
    convenience init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var rgb: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&rgb)
        let r = CGFloat((rgb >> 16) & 0xFF) / 255.0
        let g = CGFloat((rgb >> 8) & 0xFF) / 255.0
        let b = CGFloat(rgb & 0xFF) / 255.0
        self.init(srgbRed: r, green: g, blue: b, alpha: 1.0)
    }
}

// MARK: - Theme Palette (Exact Colors from Original 7-Zip for macOS)

struct AppPalette {
    let bgApp: NSColor
    let bgToolbar: NSColor
    let bgSidebar: NSColor
    let fgSidebar: NSColor
    let fgSidebarTitle: NSColor
    let fgSidebarMuted: NSColor
    let bgSidebarHover: NSColor
    let bgSidebarPill: NSColor
    let fgSidebarPill: NSColor
    let sidebarDivider: NSColor
    let border: NSColor
    let statusBg: NSColor
    let statusFg: NSColor

    static let light = AppPalette(
        bgApp: NSColor(hex: "#F8FAFC"),
        bgToolbar: NSColor(hex: "#FFFFFF"),
        bgSidebar: NSColor(hex: "#FFFFFF"),
        fgSidebar: NSColor(hex: "#1E293B"),
        fgSidebarTitle: NSColor(hex: "#0F172A"),
        fgSidebarMuted: NSColor(hex: "#94A3B8"),
        bgSidebarHover: NSColor(hex: "#EFF6FF"),
        bgSidebarPill: NSColor(hex: "#EFF6FF"),
        fgSidebarPill: NSColor(hex: "#2563EB"),
        sidebarDivider: NSColor(hex: "#F1F5F9"),
        border: NSColor(hex: "#E2E8F0"),
        statusBg: NSColor(hex: "#FFFFFF"),
        statusFg: NSColor(hex: "#475569")
    )

    static let dark = AppPalette(
        bgApp: NSColor(hex: "#0F172A"),
        bgToolbar: NSColor(hex: "#1E293B"),
        bgSidebar: NSColor(hex: "#111827"),
        fgSidebar: NSColor(hex: "#E2E8F0"),
        fgSidebarTitle: NSColor(hex: "#FFFFFF"),
        fgSidebarMuted: NSColor(hex: "#64748B"),
        bgSidebarHover: NSColor(hex: "#1E293B"),
        bgSidebarPill: NSColor(hex: "#1E3A8A"),
        fgSidebarPill: NSColor(hex: "#93C5FD"),
        sidebarDivider: NSColor(hex: "#1E293B"),
        border: NSColor(hex: "#334155"),
        statusBg: NSColor(hex: "#1E293B"),
        statusFg: NSColor(hex: "#CBD5E1")
    )
}

// MARK: - Original Pastel ColorCardButton (Native AppKit + ImageIO Icons)

final class ColorCardButton: NSControl {
    private let bgNormal: NSColor
    private let bgHover: NSColor
    private let fgColor: NSColor
    private let borderColor: NSColor
    private var isHovered = false
    private var trackingRef: NSTrackingArea?

    private let iconView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")

    init(
        title: String,
        iconName: String,
        sfFallback: String,
        bgHex: String,
        hoverHex: String,
        fgHex: String,
        borderHex: String,
        target: AnyObject?,
        action: Selector
    ) {
        self.bgNormal = NSColor(hex: bgHex)
        self.bgHover = NSColor(hex: hoverHex)
        self.fgColor = NSColor(hex: fgHex)
        self.borderColor = NSColor(hex: borderHex)
        super.init(frame: .zero)
        self.target = target
        self.action = action

        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.borderWidth = 1.0
        layer?.borderColor = borderColor.cgColor
        layer?.backgroundColor = bgNormal.cgColor

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.image = ImageIOAssetLoader.shared.loadIcon(named: iconName, size: NSSize(width: 22, height: 22), sfSymbolFallback: sfFallback)
        iconView.imageScaling = .scaleProportionallyDown
        addSubview(iconView)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.stringValue = title
        titleLabel.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        titleLabel.textColor = fgColor
        titleLabel.alignment = .center
        addSubview(titleLabel)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(greaterThanOrEqualToConstant: 68),
            heightAnchor.constraint(equalToConstant: 52),

            iconView.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 22),
            iconView.heightAnchor.constraint(equalToConstant: 22),

            titleLabel.topAnchor.constraint(equalTo: iconView.bottomAnchor, constant: 2),
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            titleLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            titleLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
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
        layer?.backgroundColor = bgHover.cgColor
        NSCursor.pointingHand.push()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        layer?.backgroundColor = bgNormal.cgColor
        NSCursor.pop()
    }

    override func mouseUp(with event: NSEvent) {
        let loc = convert(event.locationInWindow, from: nil)
        if bounds.contains(loc), let act = action {
            NSApp.sendAction(act, to: target, from: self)
        }
    }
}

// MARK: - Modern Colored SF Symbol Sidebar Row Button (Finder-Style Colored Icons)

final class SidebarDotButton: NSControl {
    let targetPath: String?
    private let iconView = NSImageView()
    private let textLabel = NSTextField(labelWithString: "")
    private var hoverColor: NSColor
    private var normalColor: NSColor
    private var trackingRef: NSTrackingArea?

    init(title: String, symbol: String, colorHex: String, path: String? = nil, palette: AppPalette, target: AnyObject?, action: Selector) {
        self.targetPath = path
        self.hoverColor = palette.bgSidebarHover
        self.normalColor = .clear
        super.init(frame: .zero)
        self.target = target
        self.action = action
        self.toolTip = path ?? title

        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.backgroundColor = normalColor.cgColor

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.imageScaling = .scaleProportionallyDown
        if let symImg = NSImage(systemSymbolName: symbol, accessibilityDescription: title) {
            let cfg = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
                .applying(.init(hierarchicalColor: NSColor(hex: colorHex)))
            iconView.image = symImg.withSymbolConfiguration(cfg) ?? symImg
        }
        addSubview(iconView)

        textLabel.translatesAutoresizingMaskIntoConstraints = false
        textLabel.stringValue = title
        textLabel.font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
        textLabel.textColor = palette.fgSidebar
        textLabel.lineBreakMode = .byTruncatingTail
        addSubview(textLabel)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 29),
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 18),
            iconView.heightAnchor.constraint(equalToConstant: 18),

            textLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 8),
            textLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            textLabel.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func applyPalette(_ palette: AppPalette) {
        hoverColor = palette.bgSidebarHover
        textLabel.textColor = palette.fgSidebar
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tr = trackingRef { removeTrackingArea(tr) }
        let tr = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self, userInfo: nil)
        addTrackingArea(tr)
        trackingRef = tr
    }

    override func mouseEntered(with event: NSEvent) {
        layer?.backgroundColor = hoverColor.cgColor
        NSCursor.pointingHand.push()
    }

    override func mouseExited(with event: NSEvent) {
        layer?.backgroundColor = normalColor.cgColor
        NSCursor.pop()
    }

    override func mouseUp(with event: NSEvent) {
        let loc = convert(event.locationInWindow, from: nil)
        if bounds.contains(loc), let act = action {
            NSApp.sendAction(act, to: target, from: self)
        }
    }
}

// MARK: - Main Window Controller

final class MainWindowController: NSWindowController, NSWindowDelegate, FilePanelDelegate, NSSearchFieldDelegate {
    let engine: ArchiveEngine
    var config: AppConfig

    private let mainSplit = NSSplitView()
    private let sidebarContainer = NSView()
    private let sidebarScroll = NSScrollView()
    private let sidebarDocView = FlippedView()
    private let sidebarStack = NSStackView()
    private var sidebarDotButtons: [SidebarDotButton] = []
    private var sidebarSectionLabels: [NSTextField] = []
    private var sidebarDividers: [NSView] = []
    private var brandTitleLabel: NSTextField?
    private var brandBadgeLabel: NSTextField?

    private let rightAreaView = NSView()
    private let toolbarBar = NSView()
    private let panelsContainer = NSView()
    private let panelsSplit = NSSplitView()
    private let statusBar = NSView()
    private let searchField = NSSearchField()

    let leftPanel: FilePanel
    var rightPanel: FilePanel?
    private(set) var activePanel: FilePanel

    private let loadingSpinner = NSProgressIndicator()
    private let statusLeftLabel = NSTextField(labelWithString: "")
    private let statusRightPill = NSTextField(labelWithString: "")
    private var favoritesMenu: NSMenu?

    // Active archive/zip operation tracking for single-instance handoff
    private var activeOperationID: UUID?
    private var activeOperationTitle: String?
    private var activeProgressPanel: ProgressPanel?
    private var cancelledOperationIDs: Set<UUID> = []
    private var isShowingSwitchPrompt = false

    var isArchiveOperationActive: Bool {
        return activeOperationID != nil || ProcessRunner.hasActiveProcesses
    }

    private func beginTrackedOperation(title: String, progressPanel: ProgressPanel) -> UUID {
        let opID = UUID()
        activeOperationID = opID
        activeOperationTitle = title
        activeProgressPanel = progressPanel
        return opID
    }

    private func endTrackedOperation(_ opID: UUID) {
        DispatchQueue.main.async {
            if self.activeOperationID == opID {
                self.activeOperationID = nil
                self.activeOperationTitle = nil
                self.activeProgressPanel = nil
            }
            self.cancelledOperationIDs.remove(opID)
        }
    }

    private func wasOperationCancelled(_ opID: UUID) -> Bool {
        return cancelledOperationIDs.contains(opID)
    }

    private func cancelActiveOperationForSwitch() {
        if let opID = activeOperationID {
            cancelledOperationIDs.insert(opID)
        }
        ProcessRunner.terminateAll()
        activeProgressPanel?.close()
        activeOperationID = nil
        activeOperationTitle = nil
        activeProgressPanel = nil
    }

    private var currentPalette: AppPalette {
        if config.theme == "dark" { return .dark }
        if config.theme == "light" { return .light }
        let isDark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return isDark ? .dark : .light
    }

    init(initialPath: String? = nil) {
        self.config = AppConfig.load()
        self.engine = ArchiveEngine(custom7zPath: config.custom7zPath.isEmpty ? nil : config.custom7zPath)
        let startDir = initialPath ?? NSHomeDirectory()
        let savedLayout = PanelViewLayout(rawValue: config.viewLayout) ?? .list
        self.leftPanel = FilePanel(engine: engine, initialPath: startDir, initialLayout: savedLayout)
        self.activePanel = leftPanel

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1200, height: 740),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "7-Zip for macOS"
        window.minSize = NSSize(width: 880, height: 540)
        window.center()

        super.init(window: window)
        window.delegate = self

        leftPanel.showHidden = config.showHidden
        leftPanel.delegate = self

        setupUI()
        applyTheme()
        if config.twoPanels {
            enableSecondPanel()
        }
        leftPanel.setActiveAppearance(true)
        updateStatusBar()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - UI Setup (Exact Layout of Original 7-Zip for macOS)

    private func setupUI() {
        guard let content = window?.contentView else { return }
        content.wantsLayer = true

        // Main SplitView: Left Sidebar (full height) + Right Workspace (Toolbar + Panels + Status Bar)
        mainSplit.translatesAutoresizingMaskIntoConstraints = false
        mainSplit.isVertical = true
        mainSplit.dividerStyle = .thin
        content.addSubview(mainSplit)

        // Left Sidebar Container
        sidebarContainer.translatesAutoresizingMaskIntoConstraints = false
        sidebarContainer.wantsLayer = true

        sidebarScroll.translatesAutoresizingMaskIntoConstraints = false
        sidebarScroll.drawsBackground = false
        sidebarScroll.hasVerticalScroller = true
        sidebarScroll.autohidesScrollers = true
        sidebarContainer.addSubview(sidebarScroll)

        // FlippedView guarantees all sidebar folders & tools stay pinned at the TOP!
        sidebarDocView.translatesAutoresizingMaskIntoConstraints = false
        sidebarStack.translatesAutoresizingMaskIntoConstraints = false
        sidebarStack.orientation = .vertical
        sidebarStack.alignment = .leading
        sidebarStack.spacing = 2
        sidebarStack.edgeInsets = NSEdgeInsets(top: 12, left: 10, bottom: 14, right: 10)
        sidebarDocView.addSubview(sidebarStack)
        sidebarScroll.documentView = sidebarDocView

        NSLayoutConstraint.activate([
            sidebarScroll.topAnchor.constraint(equalTo: sidebarContainer.topAnchor),
            sidebarScroll.leadingAnchor.constraint(equalTo: sidebarContainer.leadingAnchor),
            sidebarScroll.trailingAnchor.constraint(equalTo: sidebarContainer.trailingAnchor),
            sidebarScroll.bottomAnchor.constraint(equalTo: sidebarContainer.bottomAnchor),

            sidebarDocView.leadingAnchor.constraint(equalTo: sidebarScroll.contentView.leadingAnchor),
            sidebarDocView.widthAnchor.constraint(equalTo: sidebarScroll.contentView.widthAnchor),

            sidebarStack.topAnchor.constraint(equalTo: sidebarDocView.topAnchor),
            sidebarStack.leadingAnchor.constraint(equalTo: sidebarDocView.leadingAnchor),
            sidebarStack.trailingAnchor.constraint(equalTo: sidebarDocView.trailingAnchor),
            sidebarStack.bottomAnchor.constraint(equalTo: sidebarDocView.bottomAnchor)
        ])

        rebuildSidebar()

        // Right Workspace Container (Toolbar + Panels + Status Bar)
        rightAreaView.translatesAutoresizingMaskIntoConstraints = false
        rightAreaView.wantsLayer = true

        // Top Colored Card Toolbar (Exact 8 Cards + Search + Theme Card)
        toolbarBar.translatesAutoresizingMaskIntoConstraints = false
        toolbarBar.wantsLayer = true
        rightAreaView.addSubview(toolbarBar)

        let tbStack = NSStackView()
        tbStack.translatesAutoresizingMaskIntoConstraints = false
        tbStack.orientation = .horizontal
        tbStack.spacing = 6
        tbStack.alignment = .centerY
        toolbarBar.addSubview(tbStack)

        let cards: [(String, String, String, String, String, String, String, Selector)] = [
            ("Add",      "add",     "plus.circle.fill",            "#ECFDF5", "#D1FAE5", "#15803D", "#A7F3D0", #selector(cmdAdd)),
            ("Extract",  "extract", "arrow.down.doc.fill",         "#EFF6FF", "#DBEAFE", "#1D4ED8", "#BFDBFE", #selector(cmdExtract)),
            ("Test",     "test",    "checkmark.shield.fill",       "#F0FDFA", "#CCFBF1", "#0F766E", "#99F6E4", #selector(cmdTest)),
            ("Copy",     "copy",    "doc.on.doc.fill",             "#EEF2FF", "#E0E7FF", "#4338CA", "#C7D2FE", #selector(cmdCopy)),
            ("Move",     "move",    "arrow.right.doc.on.clipboard","#F5F3FF", "#EDE9FE", "#6D28D9", "#DDD6FE", #selector(cmdMove)),
            ("Delete",   "delete",  "trash.fill",                  "#FEF2F2", "#FEE2E2", "#B91C1C", "#FECACA", #selector(cmdDelete)),
            ("Info",     "info",    "info.circle.fill",            "#FFFBEB", "#FEF3C7", "#B45309", "#FDE68A", #selector(cmdInfo)),
            ("2 Panels", "panels",  "rectangle.split.2x1.fill",    "#F0F9FF", "#E0F2FE", "#0369A1", "#BAE6FD", #selector(cmdToggleTwoPanels))
        ]

        for (title, iconName, sfSym, bg, hbg, fg, bdr, sel) in cards {
            let card = ColorCardButton(
                title: title, iconName: iconName, sfFallback: sfSym,
                bgHex: bg, hoverHex: hbg, fgHex: fg, borderHex: bdr,
                target: self, action: sel
            )
            card.translatesAutoresizingMaskIntoConstraints = false
            tbStack.addArrangedSubview(card)
        }

        // Right-aligned Search + Theme Card
        searchField.translatesAutoresizingMaskIntoConstraints = false
        searchField.placeholderString = "Filter (⌘F)"
        searchField.delegate = self
        searchField.sendsSearchStringImmediately = true
        toolbarBar.addSubview(searchField)

        let themeCard = ColorCardButton(
            title: "Theme", iconName: "theme", sfFallback: "circle.lefthalf.filled",
            bgHex: "#F1F5F9", hoverHex: "#E2E8F0", fgHex: "#334155", borderHex: "#CBD5E1",
            target: self, action: #selector(cmdToggleTheme)
        )
        themeCard.translatesAutoresizingMaskIntoConstraints = false
        toolbarBar.addSubview(themeCard)

        let tbDiv = NSBox()
        tbDiv.boxType = .separator
        tbDiv.translatesAutoresizingMaskIntoConstraints = false
        toolbarBar.addSubview(tbDiv)

        // Panels Area
        panelsContainer.translatesAutoresizingMaskIntoConstraints = false
        panelsSplit.translatesAutoresizingMaskIntoConstraints = false
        panelsSplit.isVertical = true
        panelsSplit.dividerStyle = .thin
        panelsSplit.addArrangedSubview(leftPanel)
        panelsContainer.addSubview(panelsSplit)
        rightAreaView.addSubview(panelsContainer)

        // Bottom Status Bar
        statusBar.translatesAutoresizingMaskIntoConstraints = false
        statusBar.wantsLayer = true
        rightAreaView.addSubview(statusBar)

        let stDiv = NSBox()
        stDiv.boxType = .separator
        stDiv.translatesAutoresizingMaskIntoConstraints = false
        statusBar.addSubview(stDiv)

        loadingSpinner.translatesAutoresizingMaskIntoConstraints = false
        loadingSpinner.style = .spinning
        loadingSpinner.controlSize = .small
        loadingSpinner.isDisplayedWhenStopped = false
        statusBar.addSubview(loadingSpinner)

        statusLeftLabel.translatesAutoresizingMaskIntoConstraints = false
        statusLeftLabel.font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
        statusBar.addSubview(statusLeftLabel)

        statusRightPill.translatesAutoresizingMaskIntoConstraints = false
        statusRightPill.font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        statusRightPill.textColor = .controlAccentColor
        statusRightPill.alignment = .right
        statusBar.addSubview(statusRightPill)

        mainSplit.addArrangedSubview(sidebarContainer)
        mainSplit.addArrangedSubview(rightAreaView)
        mainSplit.setHoldingPriority(.defaultHigh, forSubviewAt: 0)

        NSLayoutConstraint.activate([
            mainSplit.topAnchor.constraint(equalTo: content.topAnchor),
            mainSplit.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            mainSplit.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            mainSplit.bottomAnchor.constraint(equalTo: content.bottomAnchor),

            sidebarContainer.widthAnchor.constraint(greaterThanOrEqualToConstant: 205),
            sidebarContainer.widthAnchor.constraint(lessThanOrEqualToConstant: 250),

            toolbarBar.topAnchor.constraint(equalTo: rightAreaView.topAnchor),
            toolbarBar.leadingAnchor.constraint(equalTo: rightAreaView.leadingAnchor),
            toolbarBar.trailingAnchor.constraint(equalTo: rightAreaView.trailingAnchor),
            toolbarBar.heightAnchor.constraint(equalToConstant: 68),

            tbStack.leadingAnchor.constraint(equalTo: toolbarBar.leadingAnchor, constant: 10),
            tbStack.centerYAnchor.constraint(equalTo: toolbarBar.centerYAnchor),

            themeCard.trailingAnchor.constraint(equalTo: toolbarBar.trailingAnchor, constant: -10),
            themeCard.centerYAnchor.constraint(equalTo: toolbarBar.centerYAnchor),

            searchField.trailingAnchor.constraint(equalTo: themeCard.leadingAnchor, constant: -10),
            searchField.centerYAnchor.constraint(equalTo: toolbarBar.centerYAnchor),
            searchField.widthAnchor.constraint(equalToConstant: 155),

            tbDiv.leadingAnchor.constraint(equalTo: toolbarBar.leadingAnchor),
            tbDiv.trailingAnchor.constraint(equalTo: toolbarBar.trailingAnchor),
            tbDiv.bottomAnchor.constraint(equalTo: toolbarBar.bottomAnchor),

            panelsContainer.topAnchor.constraint(equalTo: toolbarBar.bottomAnchor),
            panelsContainer.leadingAnchor.constraint(equalTo: rightAreaView.leadingAnchor),
            panelsContainer.trailingAnchor.constraint(equalTo: rightAreaView.trailingAnchor),
            panelsContainer.bottomAnchor.constraint(equalTo: statusBar.topAnchor),

            panelsSplit.topAnchor.constraint(equalTo: panelsContainer.topAnchor, constant: 8),
            panelsSplit.leadingAnchor.constraint(equalTo: panelsContainer.leadingAnchor, constant: 8),
            panelsSplit.trailingAnchor.constraint(equalTo: panelsContainer.trailingAnchor, constant: -8),
            panelsSplit.bottomAnchor.constraint(equalTo: panelsContainer.bottomAnchor, constant: -8),

            statusBar.leadingAnchor.constraint(equalTo: rightAreaView.leadingAnchor),
            statusBar.trailingAnchor.constraint(equalTo: rightAreaView.trailingAnchor),
            statusBar.bottomAnchor.constraint(equalTo: rightAreaView.bottomAnchor),
            statusBar.heightAnchor.constraint(equalToConstant: 30),

            stDiv.leadingAnchor.constraint(equalTo: statusBar.leadingAnchor),
            stDiv.trailingAnchor.constraint(equalTo: statusBar.trailingAnchor),
            stDiv.topAnchor.constraint(equalTo: statusBar.topAnchor),

            loadingSpinner.leadingAnchor.constraint(equalTo: statusBar.leadingAnchor, constant: 12),
            loadingSpinner.centerYAnchor.constraint(equalTo: statusBar.centerYAnchor),

            statusLeftLabel.leadingAnchor.constraint(equalTo: loadingSpinner.trailingAnchor, constant: 6),
            statusLeftLabel.centerYAnchor.constraint(equalTo: statusBar.centerYAnchor),

            statusRightPill.trailingAnchor.constraint(equalTo: statusBar.trailingAnchor, constant: -12),
            statusRightPill.centerYAnchor.constraint(equalTo: statusBar.centerYAnchor)
        ])

        mainSplit.setPosition(216, ofDividerAt: 0)
    }

    private func rebuildSidebar() {
        for v in sidebarStack.arrangedSubviews {
            sidebarStack.removeArrangedSubview(v)
            v.removeFromSuperview()
        }
        sidebarDotButtons.removeAll()
        sidebarSectionLabels.removeAll()
        sidebarDividers.removeAll()

        let p = currentPalette

        // Brand Header (7-Zip Mac + app_36 ImageIO icon + pill badge)
        let brandRow = NSView()
        brandRow.translatesAutoresizingMaskIntoConstraints = false
        let logoView = NSImageView()
        logoView.translatesAutoresizingMaskIntoConstraints = false
        logoView.image = ImageIOAssetLoader.shared.loadIcon(named: "app_36", size: NSSize(width: 34, height: 34), sfSymbolFallback: "archivebox.fill")
        brandRow.addSubview(logoView)

        let titleLbl = NSTextField(labelWithString: "7-Zip Mac")
        titleLbl.translatesAutoresizingMaskIntoConstraints = false
        titleLbl.font = NSFont.systemFont(ofSize: 15, weight: .bold)
        titleLbl.textColor = p.fgSidebarTitle
        brandRow.addSubview(titleLbl)
        self.brandTitleLabel = titleLbl

        let archTag: String
        #if arch(arm64)
        archTag = "v25.2 · Apple Silicon"
        #else
        archTag = "v25.2 · Intel x86_64"
        #endif
        let subLbl = NSTextField(labelWithString: " \(archTag) ")
        subLbl.translatesAutoresizingMaskIntoConstraints = false
        subLbl.font = NSFont.systemFont(ofSize: 9.5, weight: .bold)
        subLbl.textColor = p.fgSidebarPill
        subLbl.wantsLayer = true
        subLbl.layer?.backgroundColor = p.bgSidebarPill.cgColor
        subLbl.layer?.cornerRadius = 4
        brandRow.addSubview(subLbl)
        self.brandBadgeLabel = subLbl

        NSLayoutConstraint.activate([
            brandRow.heightAnchor.constraint(equalToConstant: 44),
            logoView.leadingAnchor.constraint(equalTo: brandRow.leadingAnchor, constant: 4),
            logoView.centerYAnchor.constraint(equalTo: brandRow.centerYAnchor),
            logoView.widthAnchor.constraint(equalToConstant: 34),
            logoView.heightAnchor.constraint(equalToConstant: 34),
            titleLbl.leadingAnchor.constraint(equalTo: logoView.trailingAnchor, constant: 10),
            titleLbl.topAnchor.constraint(equalTo: brandRow.topAnchor, constant: 3),
            subLbl.leadingAnchor.constraint(equalTo: logoView.trailingAnchor, constant: 10),
            subLbl.topAnchor.constraint(equalTo: titleLbl.bottomAnchor, constant: 2)
        ])
        sidebarStack.addArrangedSubview(brandRow)
        brandRow.widthAnchor.constraint(equalTo: sidebarStack.widthAnchor, constant: -20).isActive = true

        func addDivider() {
            let d = NSView()
            d.translatesAutoresizingMaskIntoConstraints = false
            d.wantsLayer = true
            d.layer?.backgroundColor = p.sidebarDivider.cgColor
            sidebarStack.addArrangedSubview(d)
            d.heightAnchor.constraint(equalToConstant: 1).isActive = true
            d.widthAnchor.constraint(equalTo: sidebarStack.widthAnchor, constant: -20).isActive = true
            sidebarDividers.append(d)
        }

        func addSectionHeader(_ text: String) {
            let spacer = NSView()
            spacer.translatesAutoresizingMaskIntoConstraints = false
            spacer.heightAnchor.constraint(equalToConstant: 6).isActive = true
            sidebarStack.addArrangedSubview(spacer)

            let lbl = NSTextField(labelWithString: text)
            lbl.font = NSFont.systemFont(ofSize: 10, weight: .bold)
            lbl.textColor = p.fgSidebarMuted
            sidebarStack.addArrangedSubview(lbl)
            sidebarSectionLabels.append(lbl)
        }

        func addFolderRow(_ title: String, symbol: String, colorHex: String, path: String) {
            guard FileManager.default.fileExists(atPath: path) else { return }
            let btn = SidebarDotButton(title: title, symbol: symbol, colorHex: colorHex, path: path, palette: p, target: self, action: #selector(sidebarFolderClicked(_:)))
            btn.translatesAutoresizingMaskIntoConstraints = false
            sidebarStack.addArrangedSubview(btn)
            btn.widthAnchor.constraint(equalTo: sidebarStack.widthAnchor, constant: -20).isActive = true
            sidebarDotButtons.append(btn)
        }

        func addToolRow(_ title: String, symbol: String, colorHex: String, sel: Selector) {
            let btn = SidebarDotButton(title: title, symbol: symbol, colorHex: colorHex, path: nil, palette: p, target: self, action: sel)
            btn.translatesAutoresizingMaskIntoConstraints = false
            sidebarStack.addArrangedSubview(btn)
            btn.widthAnchor.constraint(equalTo: sidebarStack.widthAnchor, constant: -20).isActive = true
            sidebarDotButtons.append(btn)
        }

        addDivider()

        // PLACES — Colored Finder-Style Icons for All macOS Folders
        addSectionHeader("PLACES")
        let home = NSHomeDirectory()
        let icloudPath = (home as NSString).appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs")
        let trashPath = (home as NSString).appendingPathComponent(".Trash")
        let places: [(String, String, String, String)] = [
            ("Applications", "square.grid.2x2.fill",   "#EC4899", "/Applications"),
            ("Desktop",      "menubar.dock.rectangle", "#7C3AED", (home as NSString).appendingPathComponent("Desktop")),
            ("Downloads",    "arrow.down.circle.fill", "#10B981", (home as NSString).appendingPathComponent("Downloads")),
            ("Documents",    "doc.text.fill",          "#F59E0B", (home as NSString).appendingPathComponent("Documents")),
            ("Movies",       "film.fill",              "#06B6D4", (home as NSString).appendingPathComponent("Movies")),
            ("Music",        "music.note",             "#8B5CF6", (home as NSString).appendingPathComponent("Music")),
            ("Pictures",     "photo.fill",             "#F43F5E", (home as NSString).appendingPathComponent("Pictures")),
            ("Home",         "house.fill",             "#2563EB", home),
            ("iCloud Drive", "icloud.fill",            "#3B82F6", icloudPath),
            ("Macintosh HD", "internaldrive.fill",     "#64748B", "/"),
            ("Trash",        "trash.fill",             "#EF4444", trashPath)
        ]
        var addedResolved = Set<String>()
        for (name, sym, hex, path) in places {
            if FileManager.default.fileExists(atPath: path) {
                let realPath = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
                if addedResolved.insert(realPath).inserted {
                    addFolderRow(name, symbol: sym, colorHex: hex, path: path)
                }
            }
        }

        // External / Mounted Volumes (deduplicated & excluding hidden system volumes)
        let hiddenSystemVols: Set<String> = ["Recovery", "Preboot", "VM", "Update", "Macintosh HD - Data"]
        if let vols = try? FileManager.default.contentsOfDirectory(atPath: "/Volumes") {
            for v in vols.sorted() where !v.hasPrefix(".") && !hiddenSystemVols.contains(v) {
                let vPath = "/Volumes/\(v)"
                let realPath = URL(fileURLWithPath: vPath).resolvingSymlinksInPath().path
                if addedResolved.insert(realPath).inserted {
                    addFolderRow(v, symbol: "externaldrive.fill", colorHex: "#14B8A6", path: vPath)
                }
            }
        }

        // User Favorites
        let customFavs = config.favorites.filter { path in
            guard FileManager.default.fileExists(atPath: path) else { return false }
            let realPath = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
            return !addedResolved.contains(realPath)
        }
        if !customFavs.isEmpty {
            addSectionHeader("FAVORITES")
            for fav in customFavs {
                let name = URL(fileURLWithPath: fav).lastPathComponent
                addFolderRow(name, symbol: "star.fill", colorHex: "#F59E0B", path: fav)
            }
        }

        addDivider()

        // TOOLS — Colored SF Symbol Icons
        addSectionHeader("TOOLS")
        addToolRow("CRC / SHA Hash",     symbol: "number.square.fill",               colorHex: "#0D9488", sel: #selector(cmdChecksum))
        addToolRow("Split File (.001)",  symbol: "scissors",                         colorHex: "#F59E0B", sel: #selector(cmdSplit))
        addToolRow("Combine Files",      symbol: "doc.on.doc.fill",                  colorHex: "#4F46E5", sel: #selector(cmdCombine))
        addToolRow("CPU Benchmark",      symbol: "gauge.with.dots.needle.67percent", colorHex: "#7C3AED", sel: #selector(cmdBenchmark))
        addToolRow("Finder Right-Click", symbol: "cursorarrow.click.2",              colorHex: "#10B981", sel: #selector(cmdInstallQuickActions))
        addToolRow("Run Self-Tests",     symbol: "checkmark.seal.fill",              colorHex: "#2563EB", sel: #selector(cmdSelfTest))
    }

    @objc private func sidebarFolderClicked(_ sender: SidebarDotButton) {
        if let path = sender.targetPath {
            activePanel.navigateTo(path)
            updateStatusBar()
        }
    }

    // MARK: - Live Search Delegate

    func controlTextDidChange(_ obj: Notification) {
        if (obj.object as? NSSearchField) === searchField {
            activePanel.applyFilter(searchField.stringValue)
        }
    }

    @objc func cmdFocusSearch() {
        window?.makeFirstResponder(searchField)
    }

    // MARK: - Menu Bar

    func buildMainMenu() -> NSMenu {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About 7-Zip for macOS", action: #selector(cmdAbout), keyEquivalent: "").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Options…", action: #selector(cmdOptions), keyEquivalent: ",").target = self
        appMenu.addItem(.separator())
        let quitItem = appMenu.addItem(withTitle: "Quit 7-Zip", action: #selector(cmdQuit), keyEquivalent: "q")
        quitItem.target = self
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        let fileItem = NSMenuItem()
        let fileMenu = NSMenu(title: "File")
        let fileActions: [(String, Selector, String)] = [
            ("Open Archive…", #selector(cmdOpenArchive), "o"),
            ("Add to Archive…", #selector(cmdAdd), "n"),
            ("Extract…", #selector(cmdExtract), "e"),
            ("Extract Here", #selector(cmdExtractHere), ""),
            ("Extract to Folder", #selector(cmdExtractToFolder), ""),
            ("Test Archive", #selector(cmdTest), "t"),
            ("Split File…", #selector(cmdSplit), ""),
            ("Combine Files…", #selector(cmdCombine), ""),
            ("New Folder…", #selector(cmdNewFolder), "N"),
            ("Rename…", #selector(cmdRename), ""),
            ("Delete", #selector(cmdDelete), "\u{8}"),
            ("Info & ImageIO Preview", #selector(cmdInfo), "i")
        ]
        for (title, sel, key) in fileActions {
            let mi = NSMenuItem(title: title, action: sel, keyEquivalent: key)
            mi.target = self
            fileMenu.addItem(mi)
        }
        fileItem.submenu = fileMenu
        mainMenu.addItem(fileItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Filter Files…", action: #selector(cmdFocusSearch), keyEquivalent: "f").target = self
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Select All", action: #selector(cmdSelectAll), keyEquivalent: "a").target = self
        editMenu.addItem(withTitle: "Deselect All", action: #selector(cmdDeselectAll), keyEquivalent: "").target = self
        editMenu.addItem(withTitle: "Invert Selection", action: #selector(cmdInvertSelection), keyEquivalent: "").target = self
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Copy to Other Panel", action: #selector(cmdCopy), keyEquivalent: "").target = self
        editMenu.addItem(withTitle: "Move to Other Panel", action: #selector(cmdMove), keyEquivalent: "").target = self
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)

        let viewItem = NSMenuItem()
        let viewMenu = NSMenu(title: "View")
        viewMenu.addItem(withTitle: "Layout: List View", action: #selector(cmdLayoutList), keyEquivalent: "1").target = self
        viewMenu.addItem(withTitle: "Layout: Compact View", action: #selector(cmdLayoutCompact), keyEquivalent: "3").target = self
        viewMenu.addItem(withTitle: "Layout: Icon Grid View", action: #selector(cmdLayoutGrid), keyEquivalent: "4").target = self
        viewMenu.addItem(.separator())
        viewMenu.addItem(withTitle: "Toggle 2 Panels", action: #selector(cmdToggleTwoPanels), keyEquivalent: "2").target = self
        viewMenu.addItem(withTitle: "Show/Hide Hidden Files", action: #selector(cmdToggleHidden), keyEquivalent: ".").target = self
        viewMenu.addItem(withTitle: "Cycle Theme (System / Light / Dark)", action: #selector(cmdToggleTheme), keyEquivalent: "").target = self
        viewMenu.addItem(withTitle: "Refresh", action: #selector(cmdRefresh), keyEquivalent: "r").target = self
        viewItem.submenu = viewMenu
        mainMenu.addItem(viewItem)

        let favItem = NSMenuItem()
        let favMenu = NSMenu(title: "Favorites")
        self.favoritesMenu = favMenu
        rebuildFavoritesMenu()
        favItem.submenu = favMenu
        mainMenu.addItem(favItem)

        let toolsItem = NSMenuItem()
        let toolsMenu = NSMenu(title: "Tools")
        toolsMenu.addItem(withTitle: "Calculate Checksums (CRC32/CRC64/SHA-256)", action: #selector(cmdChecksum), keyEquivalent: "k").target = self
        toolsMenu.addItem(withTitle: "CPU & Compression Benchmark", action: #selector(cmdBenchmark), keyEquivalent: "b").target = self
        toolsMenu.addItem(withTitle: "Run Built-In Self-Tests", action: #selector(cmdSelfTest), keyEquivalent: "").target = self
        toolsMenu.addItem(.separator())
        toolsMenu.addItem(withTitle: "Install Finder Right-Click Menu (7-Zip)", action: #selector(cmdInstallQuickActions), keyEquivalent: "").target = self
        toolsMenu.addItem(withTitle: "Uninstall 7-Zip Completely…", action: #selector(cmdUninstallCompletely), keyEquivalent: "").target = self
        toolsMenu.addItem(withTitle: "Options…", action: #selector(cmdOptions), keyEquivalent: "").target = self
        toolsItem.submenu = toolsMenu
        mainMenu.addItem(toolsItem)

        let helpItem = NSMenuItem()
        let helpMenu = NSMenu(title: "Help")
        helpMenu.addItem(withTitle: "Keyboard Shortcuts", action: #selector(cmdShortcuts), keyEquivalent: "?").target = self
        helpMenu.addItem(withTitle: "About 7-Zip for macOS", action: #selector(cmdAbout), keyEquivalent: "").target = self
        helpItem.submenu = helpMenu
        mainMenu.addItem(helpItem)

        return mainMenu
    }

    private func rebuildFavoritesMenu() {
        guard let favMenu = favoritesMenu else { return }
        favMenu.removeAllItems()
        let addItem = NSMenuItem(title: "Add Current Folder to Favorites", action: #selector(cmdAddFavorite), keyEquivalent: "d")
        addItem.target = self
        favMenu.addItem(addItem)
        favMenu.addItem(.separator())
        for path in config.favorites {
            let mi = NSMenuItem(title: path, action: #selector(goFavorite(_:)), keyEquivalent: "")
            mi.target = self
            mi.representedObject = path
            favMenu.addItem(mi)
        }
    }

    @objc private func goFavorite(_ sender: NSMenuItem) {
        if let path = sender.representedObject as? String {
            activePanel.navigateTo(path)
            updateStatusBar()
        }
    }

    // MARK: - FilePanelDelegate

    func filePanelDidBecomeActive(_ panel: FilePanel) {
        activePanel = panel
        leftPanel.setActiveAppearance(panel === leftPanel)
        rightPanel?.setActiveAppearance(panel === rightPanel)
        searchField.stringValue = panel.filterQuery
        updateStatusBar()
    }

    func filePanelSelectionDidChange(_ panel: FilePanel) {
        updateStatusBar()
    }

    func filePanelLoadingStateChanged(_ panel: FilePanel, isLoading: Bool) {
        if isLoading {
            loadingSpinner.startAnimation(nil)
        } else {
            loadingSpinner.stopAnimation(nil)
        }
    }

    func filePanelLayoutDidChange(_ panel: FilePanel, layout: PanelViewLayout) {
        config.viewLayout = layout.rawValue
        config.save()
    }

    func filePanel(_ panel: FilePanel, didRequestAction action: String) {
        switch action {
        case "open": panel.handleDoubleClick()
        case "extract": cmdExtract()
        case "extract_here": cmdExtractHere()
        case "extract_to_folder": cmdExtractToFolder()
        case "add": cmdAdd()
        case "quick_zip": quickCompress(format: "zip")
        case "quick_targz": quickCompress(format: "tar.gz")
        case "quick_7z": quickCompress(format: "7z")
        case "test": cmdTest()
        case "info": cmdInfo()
        case "checksum": cmdChecksum()
        case "rename": cmdRename()
        case "delete": cmdDelete()
        default: break
        }
    }

    func filePanel(_ panel: FilePanel, didDropFiles paths: [String]) {
        guard !paths.isEmpty else { return }
        if paths.count == 1 && ArchiveHelpers.isArchiveFile(paths[0]) {
            panel.openArchive(at: paths[0])
        } else {
            openAddDialog(sources: paths, destDir: panel.currentDir)
        }
    }

    // MARK: - Panel Helpers & Theme Application

    private func otherPanel() -> FilePanel? {
        guard let right = rightPanel else { return nil }
        return activePanel === leftPanel ? right : leftPanel
    }

    private func enableSecondPanel() {
        if rightPanel != nil { return }
        let rp = FilePanel(engine: engine, initialPath: leftPanel.currentDir, initialLayout: PanelViewLayout(rawValue: config.viewLayout) ?? .list)
        rp.showHidden = config.showHidden
        rp.delegate = self
        rightPanel = rp
        panelsSplit.addArrangedSubview(rp)
        let half = panelsSplit.bounds.width / 2
        if half > 100 {
            panelsSplit.setPosition(half, ofDividerAt: 0)
        }
    }

    func updateStatusBar() {
        let items = activePanel.selectedItems()
        let totalRows = activePanel.rows.filter { !$0.isParentLink }.count
        let selSize = items.reduce(Int64(0)) { $0 + max(0, $1.size) }
        if items.isEmpty {
            statusLeftLabel.stringValue = "\(totalRows) item(s)"
        } else {
            statusLeftLabel.stringValue = "\(items.count) of \(totalRows) selected • \(ArchiveHelpers.formatHumanSize(selSize))"
        }
        statusRightPill.stringValue = "⚡ \(engine.engineLabel)"
    }

    private func applyTheme() {
        switch config.theme {
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        default: NSApp.appearance = nil
        }

        let p = currentPalette
        window?.contentView?.layer?.backgroundColor = p.bgApp.cgColor
        rightAreaView.layer?.backgroundColor = p.bgApp.cgColor
        toolbarBar.layer?.backgroundColor = p.bgToolbar.cgColor
        sidebarContainer.layer?.backgroundColor = p.bgSidebar.cgColor
        statusBar.layer?.backgroundColor = p.statusBg.cgColor
        statusLeftLabel.textColor = p.statusFg

        brandTitleLabel?.textColor = p.fgSidebarTitle
        brandBadgeLabel?.textColor = p.fgSidebarPill
        brandBadgeLabel?.layer?.backgroundColor = p.bgSidebarPill.cgColor

        for btn in sidebarDotButtons { btn.applyPalette(p) }
        for lbl in sidebarSectionLabels { lbl.textColor = p.fgSidebarMuted }
        for d in sidebarDividers { d.layer?.backgroundColor = p.sidebarDivider.cgColor }
    }

    /// Always clamps alert text so OK/Cancel buttons can NEVER overflow off-screen!
    private func showAlert(title: String, message: String, style: NSAlert.Style = .informational) {
        let safeMsg = ArchiveError.compactMessage(message)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = safeMsg.isEmpty ? message : safeMsg
        alert.alertStyle = style
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    // MARK: - Commands

    @objc func cmdOpenArchive() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            activePanel.openArchive(at: url.path)
            updateStatusBar()
        }
    }

    func openAddDialog(sources: [String], destDir: String) {
        guard !sources.isEmpty else {
            showAlert(title: "No Files Selected", message: "Please select one or more files or folders to compress.")
            return
        }
        let dlg = AddArchiveDialog(sources: sources, destDir: destDir, has7z: engine.sevenzBinary != nil)
        guard let opts = dlg.run(over: window) else { return }

        let opTitle = "Creating \(URL(fileURLWithPath: opts.archivePath).lastPathComponent)"
        let prog = ProgressPanel(title: "Creating Archive", initialMessage: "Starting compression…")
        let opID = beginTrackedOperation(title: opTitle, progressPanel: prog)
        prog.show(over: window)

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try self.engine.createArchive(options: opts) { msg, pct in
                    prog.update(message: msg, percent: pct)
                }
                prog.close()
                DispatchQueue.main.async {
                    let cancelled = self.wasOperationCancelled(opID)
                    self.endTrackedOperation(opID)
                    if !cancelled {
                        self.leftPanel.refresh()
                        self.rightPanel?.refresh()
                        self.updateStatusBar()
                    }
                }
            } catch {
                prog.close()
                DispatchQueue.main.async {
                    let cancelled = self.wasOperationCancelled(opID)
                    self.endTrackedOperation(opID)
                    if !cancelled {
                        self.showAlert(title: "Archive Creation Failed", message: error.localizedDescription, style: .critical)
                    }
                }
            }
        }
    }

    @objc func cmdAdd() {
        if activePanel.isInsideArchive {
            showAlert(title: "Inside Archive", message: "Close the archive first to select files to compress.")
            return
        }
        let sel = activePanel.selectedItems().map { $0.fullPath }
        openAddDialog(sources: sel, destDir: activePanel.currentDir)
    }

    func quickCompress(format: String, explicitSources: [String]? = nil) {
        let sources = explicitSources ?? activePanel.selectedItems().map { $0.fullPath }
        guard !sources.isEmpty else {
            showAlert(title: "No Files Selected", message: "Select files or folders first.")
            return
        }
        let targetFmt = (format == "7z" && engine.sevenzBinary == nil) ? "zip" : format
        let parentDir = URL(fileURLWithPath: sources[0]).deletingLastPathComponent().path
        let stem = sources.count == 1
            ? URL(fileURLWithPath: sources[0]).deletingPathExtension().lastPathComponent
            : URL(fileURLWithPath: parentDir).lastPathComponent
        let outPath = (parentDir as NSString).appendingPathComponent("\(stem).\(targetFmt)")

        let opTitle = "Compressing \(stem).\(targetFmt)"
        let prog = ProgressPanel(title: "Compressing to .\(targetFmt)", initialMessage: "Compressing…")
        let opID = beginTrackedOperation(title: opTitle, progressPanel: prog)
        prog.show(over: window)

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try self.engine.createArchive(options: .init(
                    archivePath: outPath,
                    sources: sources,
                    format: targetFmt,
                    level: 5,
                    password: "",
                    encryptHeaders: false,
                    volumeSizeSpec: ""
                )) { msg, pct in
                    prog.update(message: msg, percent: pct)
                }
                prog.close()
                DispatchQueue.main.async {
                    let cancelled = self.wasOperationCancelled(opID)
                    self.endTrackedOperation(opID)
                    if !cancelled {
                        self.leftPanel.refresh()
                        self.rightPanel?.refresh()
                    }
                }
            } catch {
                prog.close()
                DispatchQueue.main.async {
                    let cancelled = self.wasOperationCancelled(opID)
                    self.endTrackedOperation(opID)
                    if !cancelled {
                        self.showAlert(title: "Compression Failed", message: error.localizedDescription, style: .critical)
                    }
                }
            }
        }
    }

    private func resolveExtractTarget() -> (archivePath: String, selectedInternal: [String]?, defaultDest: String)? {
        if let arch = activePanel.archivePath {
            let sel = activePanel.selectedItems().compactMap { $0.internalPath }
            let dest = otherPanel()?.currentDir ?? (arch as NSString).deletingLastPathComponent
            return (arch, sel.isEmpty ? nil : sel, dest)
        }
        let sel = activePanel.selectedItems().filter { $0.isArchive }
        guard let first = sel.first else {
            showAlert(title: "No Archive Selected", message: "Select an archive file or open an archive first.")
            return nil
        }
        let folderName = ArchiveHelpers.stripArchiveExtension(first.name)
        let dest = (activePanel.currentDir as NSString).appendingPathComponent(folderName)
        return (first.fullPath, nil, dest)
    }

    @objc func cmdExtract() {
        guard let target = resolveExtractTarget() else { return }
        let dlg = ExtractArchiveDialog(
            archivePath: target.archivePath,
            defaultDest: target.defaultDest,
            selectedItems: target.selectedInternal
        )
        guard let opts = dlg.run(over: window) else { return }
        performExtract(options: opts)
    }

    @objc func cmdExtractHere() {
        guard let target = resolveExtractTarget() else { return }
        let dest = (target.archivePath as NSString).deletingLastPathComponent
        performExtract(options: .init(
            archivePath: target.archivePath,
            destDir: dest,
            selectedItems: target.selectedInternal,
            pathMode: .full,
            overwriteMode: .overwrite,
            eliminateDuplicateRoot: false,
            password: activePanel.archivePassword
        ))
    }

    @objc func cmdExtractToFolder() {
        guard let target = resolveExtractTarget() else { return }
        let stem = ArchiveHelpers.stripArchiveExtension((target.archivePath as NSString).lastPathComponent)
        let parent = (target.archivePath as NSString).deletingLastPathComponent
        let dest = (parent as NSString).appendingPathComponent(stem)
        performExtract(options: .init(
            archivePath: target.archivePath,
            destDir: dest,
            selectedItems: target.selectedInternal,
            pathMode: .full,
            overwriteMode: .overwrite,
            eliminateDuplicateRoot: true,
            password: activePanel.archivePassword
        ))
    }

    func performExtract(options: ArchiveEngine.ExtractOptions) {
        let opTitle = "Extracting \(URL(fileURLWithPath: options.archivePath).lastPathComponent)"
        let prog = ProgressPanel(title: "Extracting Archive", initialMessage: "Preparing…")
        let opID = beginTrackedOperation(title: opTitle, progressPanel: prog)
        prog.show(over: window)

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try self.engine.extractArchive(options: options) { msg, pct in
                    prog.update(message: msg, percent: pct)
                }
                prog.close()
                DispatchQueue.main.async {
                    let cancelled = self.wasOperationCancelled(opID)
                    self.endTrackedOperation(opID)
                    if !cancelled {
                        self.leftPanel.refresh()
                        self.rightPanel?.refresh()
                        self.updateStatusBar()
                    }
                }
            } catch ArchiveError.wrongPassword {
                prog.close()
                DispatchQueue.main.async {
                    let cancelled = self.wasOperationCancelled(opID)
                    self.endTrackedOperation(opID)
                    if cancelled { return }
                    let alert = NSAlert()
                    alert.messageText = "Incorrect Password"
                    alert.informativeText = "The password you entered for \"\(URL(fileURLWithPath: options.archivePath).lastPathComponent)\" is incorrect."
                    alert.alertStyle = .warning
                    alert.addButton(withTitle: "Try Again")
                    alert.addButton(withTitle: "Cancel")
                    if alert.runModal() == .alertFirstButtonReturn {
                        let retryDlg = ExtractArchiveDialog(
                            archivePath: options.archivePath,
                            defaultDest: options.destDir,
                            selectedItems: options.selectedItems
                        )
                        if let retryOpts = retryDlg.run(over: self.window) {
                            self.performExtract(options: retryOpts)
                        }
                    }
                }
            } catch {
                prog.close()
                DispatchQueue.main.async {
                    let cancelled = self.wasOperationCancelled(opID)
                    self.endTrackedOperation(opID)
                    if !cancelled {
                        self.showAlert(title: "Extraction Failed", message: error.localizedDescription, style: .critical)
                    }
                }
            }
        }
    }

    @objc func cmdTest() {
        guard let target = resolveExtractTarget() else { return }
        let opTitle = "Testing \(URL(fileURLWithPath: target.archivePath).lastPathComponent)"
        let prog = ProgressPanel(title: "Testing Archive", initialMessage: "Verifying integrity…")
        let opID = beginTrackedOperation(title: opTitle, progressPanel: prog)
        prog.show(over: window)

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let output = try self.engine.testArchive(at: target.archivePath, password: self.activePanel.archivePassword)
                prog.close()
                DispatchQueue.main.async {
                    let cancelled = self.wasOperationCancelled(opID)
                    self.endTrackedOperation(opID)
                    if !cancelled {
                        ReportDialog(title: "Archive Test Result", content: output).show(over: self.window)
                    }
                }
            } catch {
                prog.close()
                DispatchQueue.main.async {
                    let cancelled = self.wasOperationCancelled(opID)
                    self.endTrackedOperation(opID)
                    if !cancelled {
                        self.showAlert(title: "Archive Test Failed", message: error.localizedDescription, style: .critical)
                    }
                }
            }
        }
    }

    @objc func cmdCopy() { copyOrMove(move: false) }
    @objc func cmdMove() { copyOrMove(move: true) }

    private func copyOrMove(move: Bool) {
        if activePanel.isInsideArchive {
            showAlert(title: "Use Extract", message: "Use Extract to copy files out of an archive.")
            return
        }
        let sel = activePanel.selectedItems()
        guard !sel.isEmpty else {
            showAlert(title: "No Selection", message: "Select items to \(move ? "move" : "copy").")
            return
        }
        let destDir: String
        if let other = otherPanel(), !other.isInsideArchive {
            destDir = other.currentDir
        } else {
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.canCreateDirectories = true
            panel.prompt = move ? "Move Here" : "Copy Here"
            guard panel.runModal() == .OK, let url = panel.url else { return }
            destDir = url.path
        }

        let prog = ProgressPanel(title: move ? "Moving Items" : "Copying Items", initialMessage: "Processing \(sel.count) item(s)…")
        prog.show(over: window)

        DispatchQueue.global(qos: .userInitiated).async {
            let fm = FileManager.default
            do {
                for (idx, item) in sel.enumerated() {
                    prog.update(message: "\(move ? "Moving" : "Copying") \(item.name)…", percent: Int(Double(idx + 1) / Double(sel.count) * 100.0))
                    let srcURL = URL(fileURLWithPath: item.fullPath)
                    let dstURL = URL(fileURLWithPath: destDir).appendingPathComponent(srcURL.lastPathComponent)
                    if srcURL.path == dstURL.path { continue }
                    if fm.fileExists(atPath: dstURL.path) { try fm.removeItem(at: dstURL) }
                    if move {
                        try fm.moveItem(at: srcURL, to: dstURL)
                    } else {
                        try fm.copyItem(at: srcURL, to: dstURL)
                    }
                }
                prog.close()
                DispatchQueue.main.async {
                    self.leftPanel.refresh()
                    self.rightPanel?.refresh()
                }
            } catch {
                prog.close()
                DispatchQueue.main.async {
                    self.showAlert(title: move ? "Move Failed" : "Copy Failed", message: error.localizedDescription, style: .critical)
                }
            }
        }
    }

    @objc func cmdDelete() {
        let sel = activePanel.selectedItems()
        guard !sel.isEmpty else { return }

        let alert = NSAlert()
        alert.messageText = "Confirm Delete"
        alert.informativeText = activePanel.isInsideArchive
            ? "Remove \(sel.count) item(s) from the archive?"
            : "Move \(sel.count) item(s) to Trash?"
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Delete")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        if let arch = activePanel.archivePath {
            let internals = sel.compactMap { $0.internalPath }
            let pwd = activePanel.archivePassword
            let opTitle = "Updating \(URL(fileURLWithPath: arch).lastPathComponent)"
            let prog = ProgressPanel(title: "Updating Archive", initialMessage: "Removing \(internals.count) item(s)…")
            let opID = beginTrackedOperation(title: opTitle, progressPanel: prog)
            prog.show(over: window)
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try self.engine.deleteFromArchive(archivePath: arch, internalPaths: internals, password: pwd)
                    prog.close()
                    DispatchQueue.main.async {
                        let cancelled = self.wasOperationCancelled(opID)
                        self.endTrackedOperation(opID)
                        if !cancelled {
                            self.activePanel.openArchive(at: arch, password: pwd)
                        }
                    }
                } catch {
                    prog.close()
                    DispatchQueue.main.async {
                        let cancelled = self.wasOperationCancelled(opID)
                        self.endTrackedOperation(opID)
                        if !cancelled {
                            self.showAlert(title: "Delete Failed", message: error.localizedDescription, style: .critical)
                        }
                    }
                }
            }
        } else {
            DispatchQueue.global(qos: .userInitiated).async {
                for item in sel {
                    try? FileManager.default.trashItem(at: URL(fileURLWithPath: item.fullPath), resultingItemURL: nil)
                }
                DispatchQueue.main.async {
                    self.leftPanel.refresh()
                    self.rightPanel?.refresh()
                }
            }
        }
    }

    @objc func cmdRename() {
        if activePanel.isInsideArchive { return }
        guard let first = activePanel.selectedItems().first else { return }
        let alert = NSAlert()
        alert.messageText = "Rename"
        alert.informativeText = "Enter new name for \"\(first.name)\":"
        let tf = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        tf.stringValue = first.name
        alert.accessoryView = tf
        alert.addButton(withTitle: "Rename")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let newName = tf.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !newName.isEmpty && newName != first.name else { return }
        let oldURL = URL(fileURLWithPath: first.fullPath)
        let newURL = oldURL.deletingLastPathComponent().appendingPathComponent(newName)
        do {
            try FileManager.default.moveItem(at: oldURL, to: newURL)
            activePanel.refresh()
        } catch {
            showAlert(title: "Rename Failed", message: error.localizedDescription, style: .critical)
        }
    }

    @objc func cmdNewFolder() {
        if activePanel.isInsideArchive { return }
        let alert = NSAlert()
        alert.messageText = "New Folder"
        alert.informativeText = "Enter folder name:"
        let tf = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24))
        tf.stringValue = "New Folder"
        alert.accessoryView = tf
        alert.addButton(withTitle: "Create")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let name = tf.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let newURL = URL(fileURLWithPath: activePanel.currentDir).appendingPathComponent(name)
        do {
            try FileManager.default.createDirectory(at: newURL, withIntermediateDirectories: true)
            activePanel.refresh()
        } catch {
            showAlert(title: "Create Folder Failed", message: error.localizedDescription, style: .critical)
        }
    }

    @objc func cmdInfo() {
        let sel = activePanel.selectedItems()
        guard let first = sel.first else {
            showAlert(title: "No Selection", message: "Select a file or folder to inspect.")
            return
        }
        let insideArchive = activePanel.isInsideArchive
        DispatchQueue.global(qos: .userInitiated).async {
            var lines: [String] = [
                "Name        : \(first.name)",
                "Path        : \(first.internalPath ?? first.fullPath)",
                "Type        : \(first.isDir ? "Folder" : (first.isArchive ? "Archive" : first.attributes))",
                "Size        : \(first.size >= 0 ? "\(ArchiveHelpers.formatHumanSize(first.size)) (\(ArchiveHelpers.formatSize(first.size)) bytes)" : "Folder")",
                "Modified    : \(first.modified)"
            ]
            var previewImg: NSImage? = nil

            if !insideArchive && !first.isDir {
                let url = URL(fileURLWithPath: first.fullPath)
                if ArchiveHelpers.isImageFile(first.name) {
                    if let imgMeta = ImageIOAssetLoader.shared.inspectImageMetadata(for: url) {
                        lines.append("")
                        lines.append("--- Apple ImageIO Metadata ---")
                        lines.append(imgMeta)
                    }
                    previewImg = ImageIOAssetLoader.shared.loadThumbnail(for: url, maxPixelSize: 400)
                }
                if first.isArchive, let entries = try? self.engine.listArchive(at: first.fullPath) {
                    let totalUncomp = entries.reduce(Int64(0)) { $0 + max(0, $1.size) }
                    let totalPacked = entries.reduce(Int64(0)) { $0 + max(0, $1.packedSize) }
                    lines.append("")
                    lines.append("--- Archive Summary ---")
                    lines.append("Entries     : \(entries.count)")
                    lines.append("Unpacked    : \(ArchiveHelpers.formatHumanSize(totalUncomp))")
                    lines.append("Packed      : \(ArchiveHelpers.formatHumanSize(totalPacked))")
                }
            }
            DispatchQueue.main.async {
                ReportDialog(title: "Info — \(first.name)", content: lines.joined(separator: "\n"), previewImage: previewImg).show(over: self.window)
            }
        }
    }

    @objc func cmdSplit() {
        guard !activePanel.isInsideArchive, let first = activePanel.selectedItems().first, !first.isDir else {
            showAlert(title: "Select a File", message: "Please select a single file to split.")
            return
        }
        let dlg = SplitFileDialog(sourceFile: first.fullPath, defaultDest: activePanel.currentDir)
        guard let res = dlg.run(over: window) else { return }
        let prog = ProgressPanel(title: "Splitting File", initialMessage: "Splitting into volumes…")
        prog.show(over: window)
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let parts = try self.engine.splitFile(sourceFile: first.fullPath, destDir: res.destDir, chunkBytes: res.chunkBytes)
                prog.close()
                DispatchQueue.main.async {
                    self.activePanel.refresh()
                    self.showAlert(title: "Split Complete", message: "Created \(parts.count) volume(s) in \(res.destDir).")
                }
            } catch {
                prog.close()
                DispatchQueue.main.async {
                    self.showAlert(title: "Split Failed", message: error.localizedDescription, style: .critical)
                }
            }
        }
    }

    @objc func cmdCombine() {
        guard !activePanel.isInsideArchive, let first = activePanel.selectedItems().first, !first.isDir else {
            showAlert(title: "Select .001 File", message: "Select the .001 volume file to combine.")
            return
        }
        let prog = ProgressPanel(title: "Combining Volumes", initialMessage: "Rebuilding file…")
        prog.show(over: window)
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let outPath = try self.engine.combineFiles(firstPart: first.fullPath, destDir: self.activePanel.currentDir)
                prog.close()
                DispatchQueue.main.async {
                    self.activePanel.refresh()
                    self.showAlert(title: "Combine Complete", message: "Restored: \(outPath)")
                }
            } catch {
                prog.close()
                DispatchQueue.main.async {
                    self.showAlert(title: "Combine Failed", message: error.localizedDescription, style: .critical)
                }
            }
        }
    }

    @objc func cmdChecksum() {
        guard !activePanel.isInsideArchive else { return }
        let files = activePanel.selectedItems().filter { !$0.isDir }
        guard !files.isEmpty else {
            showAlert(title: "Select File(s)", message: "Select one or more files to calculate checksums.")
            return
        }
        let prog = ProgressPanel(title: "Calculating Checksums", initialMessage: "Hashing \(files.count) file(s)…")
        prog.show(over: window)
        DispatchQueue.global(qos: .userInitiated).async {
            var blocks: [String] = []
            for (idx, item) in files.enumerated() {
                prog.update(message: "Hashing \(item.name)…", percent: Int(Double(idx + 1) / Double(files.count) * 100.0))
                if let res = try? ChecksumEngine.compute(for: item.fullPath) {
                    blocks.append("""
                    File   : \(item.name)
                    Size   : \(ArchiveHelpers.formatHumanSize(res.size)) (\(res.size) bytes)
                    CRC32  : \(res.crc32Hex)
                    CRC64  : \(res.crc64Hex)
                    MD5    : \(res.md5Hex)
                    SHA-256: \(res.sha256Hex)
                    SHA-512: \(res.sha512Hex)
                    """)
                }
            }
            prog.close()
            DispatchQueue.main.async {
                ReportDialog(title: "Checksums (Native Swift CryptoKit)", content: blocks.joined(separator: "\n----------------------------------------\n")).show(over: self.window)
            }
        }
    }

    @objc func cmdBenchmark() {
        let prog = ProgressPanel(title: "Running Benchmark", initialMessage: "Benchmarking native LZMA compression…")
        prog.show(over: window)
        DispatchQueue.global(qos: .userInitiated).async {
            let report = self.engine.runNativeBenchmark(sizeMB: 16)
            prog.close()
            DispatchQueue.main.async {
                ReportDialog(title: "7-Zip Native macOS Benchmark", content: report).show(over: self.window)
            }
        }
    }

    @objc func cmdSelfTest() {
        let prog = ProgressPanel(title: "Running Self-Tests", initialMessage: "Verifying archive engine & ImageIO…")
        prog.show(over: window)
        DispatchQueue.global(qos: .userInitiated).async {
            let res = SelfTests.runAll()
            prog.close()
            DispatchQueue.main.async {
                ReportDialog(title: res.allPassed ? "Self-Tests: ALL PASSED" : "Self-Tests: ISSUES FOUND", content: res.report).show(over: self.window)
            }
        }
    }

    @objc func cmdInstallQuickActions() {
        let fm = FileManager.default
        let bundleQA = Bundle.main.resourceURL?.appendingPathComponent("QuickActions", isDirectory: true)
        let fallbackQA = URL(fileURLWithPath: "/Applications/7-Zip.app/Contents/Resources/QuickActions", isDirectory: true)
        let qaSrc = (bundleQA != nil && fm.fileExists(atPath: bundleQA!.path)) ? bundleQA! : fallbackQA
        let servicesDir = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Services", isDirectory: true)
        do {
            try fm.createDirectory(at: servicesDir, withIntermediateDirectories: true)
            // Remove any legacy 4-item workflows so only 1 clean "7-Zip" entry exists
            for legacy in [
                "7-Zip - Add to Archive....workflow",
                "7-Zip - Compress to .7z.workflow",
                "7-Zip - Extract Here.workflow",
                "7-Zip - Open with 7-Zip.workflow"
            ] {
                let oldURL = servicesDir.appendingPathComponent(legacy)
                if fm.fileExists(atPath: oldURL.path) { try? fm.removeItem(at: oldURL) }
            }
            let workflows = try fm.contentsOfDirectory(at: qaSrc, includingPropertiesForKeys: nil).filter { $0.pathExtension == "workflow" }
            for wf in workflows {
                let dst = servicesDir.appendingPathComponent(wf.lastPathComponent)
                if fm.fileExists(atPath: dst.path) { try fm.removeItem(at: dst) }
                try fm.copyItem(at: wf, to: dst)
            }
            _ = try? ProcessRunner.run(executable: "/System/Library/CoreServices/pbs", arguments: ["-update"])
            showAlert(title: "Finder Menu Updated", message: "Installed a single clean \"7-Zip\" entry in Finder's right-click menu.")
        } catch {
            showAlert(title: "Quick Actions Error", message: error.localizedDescription, style: .warning)
        }
    }

    @objc func cmdUninstallCompletely() {
        let alert = NSAlert()
        alert.messageText = "Uninstall 7-Zip Completely?"
        alert.informativeText = "This will permanently remove 7-Zip.app, its Finder right-click menu entry, settings, caches, and logs from your Mac."
        alert.alertStyle = .critical
        alert.addButton(withTitle: "Uninstall")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        let home = NSHomeDirectory()
        let script = """
        sleep 0.5
        /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u /Applications/7-Zip.app >/dev/null 2>&1 || true
        rm -rf /Applications/7-Zip.app
        rm -rf "\(home)/Library/Services/7-Zip.workflow"
        rm -rf "\(home)/Library/Services/7-Zip - Add to Archive....workflow"
        rm -rf "\(home)/Library/Services/7-Zip - Compress to .7z.workflow"
        rm -rf "\(home)/Library/Services/7-Zip - Extract Here.workflow"
        rm -rf "\(home)/Library/Services/7-Zip - Open with 7-Zip.workflow"
        rm -rf "\(home)/Library/Caches/com.local.sevenzip.mac"
        rm -rf "\(home)/Library/Saved Application State/com.local.sevenzip.mac.savedState"
        rm -f "\(home)/Library/Preferences/com.local.sevenzip.mac.plist"
        rm -f "\(home)/Library/Logs/7-Zip.log"
        rm -f "\(home)/.7zip_mac_config.json"
        /System/Library/CoreServices/pbs -update >/dev/null 2>&1 || true
        """
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/bash")
        proc.arguments = ["-c", script]
        try? proc.run()
        cmdQuit()
    }

    @objc func cmdOptions() {
        let alert = NSAlert()
        alert.messageText = "7-Zip Options"
        alert.informativeText = "Optional path to external 7zz binary (leave empty for 100% built-in zero-dependency macOS engine):"
        let tf = NSTextField(frame: NSRect(x: 0, y: 0, width: 360, height: 24))
        tf.stringValue = config.custom7zPath
        tf.placeholderString = "/opt/homebrew/bin/7zz (optional)"
        alert.accessoryView = tf
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        config.custom7zPath = tf.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        config.save()
        engine.sevenzBinary = ArchiveEngine.find7zBinary(customPath: config.custom7zPath.isEmpty ? nil : config.custom7zPath)
        updateStatusBar()
    }

    @objc func cmdToggleTwoPanels() {
        if let rp = rightPanel {
            panelsSplit.removeArrangedSubview(rp)
            rp.removeFromSuperview()
            rightPanel = nil
            activePanel = leftPanel
            leftPanel.setActiveAppearance(true)
            config.twoPanels = false
        } else {
            enableSecondPanel()
            config.twoPanels = true
        }
        config.save()
    }

    @objc func cmdToggleHidden() {
        config.showHidden.toggle()
        config.save()
        leftPanel.showHidden = config.showHidden
        rightPanel?.showHidden = config.showHidden
        leftPanel.refresh()
        rightPanel?.refresh()
    }

    @objc func cmdToggleTheme() {
        let isCurrentlyDark = (NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
        config.theme = isCurrentlyDark ? "light" : "dark"
        config.save()
        applyTheme()
    }

    @objc func cmdLayoutList() {
        activePanel.applyLayoutMode(.list, notify: true)
    }

    @objc func cmdLayoutCompact() {
        activePanel.applyLayoutMode(.compact, notify: true)
    }

    @objc func cmdLayoutGrid() {
        activePanel.applyLayoutMode(.grid, notify: true)
    }

    @objc func cmdRefresh() {
        leftPanel.refresh()
        rightPanel?.refresh()
    }

    @objc func cmdSelectAll() { activePanel.selectAllItems() }
    @objc func cmdDeselectAll() { activePanel.deselectAllItems() }
    @objc func cmdInvertSelection() { activePanel.invertSelection() }

    @objc func cmdAddFavorite() {
        let dir = activePanel.currentDir
        if !config.favorites.contains(dir) {
            config.favorites.append(dir)
            config.save()
            rebuildSidebar()
            rebuildFavoritesMenu()
        }
    }

    @objc func cmdShortcuts() {
        let text = """
        7-Zip for macOS — Keyboard Shortcuts
        ====================================
        Cmd + F          Instant Live Filter / Search
        Cmd + O          Open Archive
        Cmd + N          Add to Archive
        Cmd + E          Extract Archive
        Cmd + T          Test Archive Integrity
        Cmd + I          File Info & ImageIO Preview
        Cmd + K          Calculate Checksums (CRC32/CRC64/SHA-256/SHA-512)
        Cmd + B          Run Native LZMA Benchmark
        Cmd + 2          Toggle Dual-Pane View
        Cmd + .          Toggle Hidden Files
        Cmd + R          Refresh File List
        Cmd + A          Select All
        Cmd + D          Add Current Folder to Favorites
        Cmd + Backspace  Delete Selected Items
        Cmd + ,          Options
        Cmd + Q          Quit 7-Zip
        """
        ReportDialog(title: "Keyboard Shortcuts", content: text).show(over: window)
    }

    @objc func cmdAbout() {
        let text = """
        7-Zip for macOS (Native Swift Edition)
        Version 25.2 — Zero External Dependencies

        Built exclusively with Apple native frameworks:
        • Swift 5 (-O -whole-module-optimization) + AppKit
        • ImageIO (Pre-cached Retina icons, instant thumbnail & metadata preview)
        • CryptoKit + libcompression (Streaming SHA-256/512, MD5, CRC32/64, LZMA)
        • 100% Async Background I/O + Zero-Allocation Table Scrolling
        • Universal: Apple Silicon (M-series) & Intel (x86_64)
        • macOS 14 Sonoma through macOS Golden Gate+

        Active Engine: \(engine.engineLabel)
        """
        ReportDialog(title: "About 7-Zip for macOS", content: text).show(over: window)
    }

    @objc func cmdQuit() {
        if NSApp.modalWindow != nil {
            NSApp.abortModal()
        }
        ProcessRunner.terminateAll()
        NSApp.terminate(nil)
    }

    func windowWillClose(_ notification: Notification) {
        ProcessRunner.terminateAll()
        NSApp.terminate(nil)
    }

    // MARK: - Single-Instance Incoming Request Handler

    func handleIncomingRequest(flag: String?, paths: [String]) {
        if let win = window {
            if win.isMiniaturized { win.deminiaturize(nil) }
            win.makeKeyAndOrderFront(nil)
        }
        NSApp.activate(ignoringOtherApps: true)

        // If simply re-clicking the app icon with no new folder/files, just bring existing window to front
        if flag == nil && paths.isEmpty {
            return
        }

        // If an archive/zip operation is currently running, ask user permission before interrupting
        if isArchiveOperationActive {
            guard !isShowingSwitchPrompt else { return }
            isShowingSwitchPrompt = true
            let runningName = activeOperationTitle ?? "an archive operation"
            let targetDesc: String
            if let first = paths.first {
                let base = URL(fileURLWithPath: first).lastPathComponent
                targetDesc = paths.count > 1 ? "\"\(base)\" and \(paths.count - 1) other item(s)" : "\"\(base)\""
            } else {
                targetDesc = "the new selection"
            }

            let alert = NSAlert()
            alert.messageText = "Archive Process in Progress"
            alert.informativeText = "7-Zip is currently running \"\(runningName)\".\n\nDo you want to stop the current process and switch to \(targetDesc)?"
            alert.alertStyle = .warning
            alert.addButton(withTitle: "Stop Current & Switch")
            alert.addButton(withTitle: "Keep Current Process")
            let response = alert.runModal()
            isShowingSwitchPrompt = false

            guard response == .alertFirstButtonReturn else {
                return
            }
            cancelActiveOperationForSwitch()
        }

        let executeNewRequest: () -> Void = { [weak self] in
            guard let self = self else { return }
            if let win = self.window {
                if win.isMiniaturized { win.deminiaturize(nil) }
                win.makeKeyAndOrderFront(nil)
            }
            NSApp.activate(ignoringOtherApps: true)

            if let flag = flag, !paths.isEmpty {
                self.handleCLIAction(flag: flag, paths: paths)
            } else if let first = paths.first {
                if ArchiveHelpers.isArchiveFile(first) {
                    self.activePanel.openArchive(at: first)
                } else {
                    var isDir: ObjCBool = false
                    if FileManager.default.fileExists(atPath: first, isDirectory: &isDir), isDir.boolValue {
                        self.activePanel.navigateTo(first)
                    } else {
                        self.activePanel.navigateTo(URL(fileURLWithPath: first).deletingLastPathComponent().path)
                    }
                }
            }
        }

        // Dismiss any previously open modal dialog cleanly so the new folder takes over
        if let modalWin = NSApp.modalWindow {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: executeNewRequest)
            modalWin.orderOut(nil)
            NSApp.stopModal(withCode: .abort)
            if let wakeEvent = NSEvent.otherEvent(
                with: .applicationDefined,
                location: .zero,
                modifierFlags: [],
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 0,
                data1: 0,
                data2: 0
            ) {
                NSApp.postEvent(wakeEvent, atStart: false)
            }
        } else {
            executeNewRequest()
        }
    }

    // MARK: - CLI Action Handler (Finder Quick Actions)

    func handleCLIAction(flag: String, paths: [String]) {
        guard !paths.isEmpty else { return }
        switch flag {
        case "--context-menu":
            let first = paths[0]
            let parent = URL(fileURLWithPath: first).deletingLastPathComponent().path
            activePanel.navigateTo(parent)
            let isArch = paths.count == 1 && ArchiveHelpers.isArchiveFile(first)
            let alert = NSAlert()
            alert.messageText = "7-Zip"
            alert.informativeText = paths.count == 1
                ? "Choose an action for \"\(URL(fileURLWithPath: first).lastPathComponent)\":"
                : "Choose an action for \(paths.count) selected items:"
            if isArch {
                alert.addButton(withTitle: "Extract Here")
                alert.addButton(withTitle: "Open in 7-Zip")
                alert.addButton(withTitle: "Add to Archive…")
                alert.addButton(withTitle: "Cancel")
                let resp = alert.runModal()
                if resp == .alertFirstButtonReturn {
                    performExtract(options: .init(
                        archivePath: first,
                        destDir: parent,
                        selectedItems: nil,
                        pathMode: .full,
                        overwriteMode: .overwrite,
                        eliminateDuplicateRoot: false,
                        password: ""
                    ))
                } else if resp == .alertSecondButtonReturn {
                    activePanel.openArchive(at: first)
                } else if resp == .alertThirdButtonReturn {
                    openAddDialog(sources: paths, destDir: parent)
                }
            } else {
                alert.addButton(withTitle: "Add to Archive…")
                alert.addButton(withTitle: "Quick Compress")
                alert.addButton(withTitle: "Open in 7-Zip")
                alert.addButton(withTitle: "Cancel")
                let resp = alert.runModal()
                if resp == .alertFirstButtonReturn {
                    openAddDialog(sources: paths, destDir: parent)
                } else if resp == .alertSecondButtonReturn {
                    quickCompress(format: engine.sevenzBinary != nil ? "7z" : "zip", explicitSources: paths)
                } else if resp == .alertThirdButtonReturn {
                    var isDir: ObjCBool = false
                    if paths.count == 1, FileManager.default.fileExists(atPath: first, isDirectory: &isDir), isDir.boolValue {
                        activePanel.navigateTo(first)
                    } else {
                        activePanel.navigateTo(parent)
                    }
                }
            }
        case "--add":
            let parent = URL(fileURLWithPath: paths[0]).deletingLastPathComponent().path
            activePanel.navigateTo(parent)
            openAddDialog(sources: paths, destDir: parent)
        case "--quick-7z":
            let parent = URL(fileURLWithPath: paths[0]).deletingLastPathComponent().path
            activePanel.navigateTo(parent)
            quickCompress(format: "7z", explicitSources: paths)
        case "--extract-here":
            let arch = paths[0]
            let parent = URL(fileURLWithPath: arch).deletingLastPathComponent().path
            activePanel.navigateTo(parent)
            performExtract(options: .init(
                archivePath: arch,
                destDir: parent,
                selectedItems: nil,
                pathMode: .full,
                overwriteMode: .overwrite,
                eliminateDuplicateRoot: false,
                password: ""
            ))
        default:
            activePanel.navigateTo(paths[0])
        }
    }
}
