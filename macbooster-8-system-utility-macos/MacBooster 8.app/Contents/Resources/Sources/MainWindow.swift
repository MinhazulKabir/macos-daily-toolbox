import Foundation
import AppKit

// MARK: - Sidebar Navigation Button (Bright macOS Utility Style)

final class SidebarNavButton: NSView {
    let moduleId: String
    let accentColor: NSColor
    private let iconView = NSImageView()
    private let titleLbl: NSTextField
    private var badge: PillBadge?
    private var isSelectedState = false
    private var isHovered = false
    private var trackingArea: NSTrackingArea?
    var onClick: ((String) -> Void)?

    init(moduleId: String, title: String, symbolName: String, accentColor: NSColor, initialBadge: String? = nil) {
        self.moduleId = moduleId
        self.accentColor = accentColor
        self.titleLbl = UIFactory.label(title, size: 12.5, weight: .medium, color: MBTheme.textSoft)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 8

        if let sym = NSImage(systemSymbolName: symbolName, accessibilityDescription: title) {
            iconView.image = sym.withSymbolConfiguration(.init(pointSize: 13.5, weight: .semibold))
        }
        iconView.contentTintColor = accentColor
        iconView.translatesAutoresizingMaskIntoConstraints = false
        titleLbl.translatesAutoresizingMaskIntoConstraints = false
        titleLbl.lineBreakMode = .byTruncatingTail

        addSubview(iconView)
        addSubview(titleLbl)

        var constraints: [NSLayoutConstraint] = [
            heightAnchor.constraint(equalToConstant: 32),
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 18),
            iconView.heightAnchor.constraint(equalToConstant: 18),
            titleLbl.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 9),
            titleLbl.centerYAnchor.constraint(equalTo: centerYAnchor)
        ]

        if let initialBadge = initialBadge {
            let b = PillBadge(text: initialBadge, bg: NSColor(hex: "#F1F5F9"), fg: MBTheme.muted)
            b.translatesAutoresizingMaskIntoConstraints = false
            addSubview(b)
            self.badge = b
            constraints.append(contentsOf: [
                b.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
                b.centerYAnchor.constraint(equalTo: centerYAnchor),
                b.heightAnchor.constraint(equalToConstant: 18),
                titleLbl.trailingAnchor.constraint(lessThanOrEqualTo: b.leadingAnchor, constant: -6)
            ])
        } else {
            constraints.append(titleLbl.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -8))
        }

        NSLayoutConstraint.activate(constraints)
    }

    required init?(coder: NSCoder) { fatalError() }

    func setSelected(_ selected: Bool) {
        isSelectedState = selected
        updateAppearance()
    }

    func updateBadge(text: String, bg: NSColor, fg: NSColor) {
        badge?.update(text: text, bg: bg, fg: fg)
    }

    private func updateAppearance() {
        if isSelectedState {
            layer?.backgroundColor = NSColor(hex: "#E0F2FE").cgColor
            titleLbl.textColor = MBTheme.accent
            titleLbl.font = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
            iconView.contentTintColor = accentColor
        } else if isHovered {
            layer?.backgroundColor = NSColor(hex: "#EEF2F6").cgColor
            titleLbl.textColor = MBTheme.text
            titleLbl.font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
            iconView.contentTintColor = accentColor
        } else {
            layer?.backgroundColor = NSColor.clear.cgColor
            titleLbl.textColor = MBTheme.textSoft
            titleLbl.font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
            iconView.contentTintColor = accentColor
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let ta = trackingArea { removeTrackingArea(ta) }
        let ta = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self, userInfo: nil)
        addTrackingArea(ta)
        trackingArea = ta
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        updateAppearance()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        updateAppearance()
    }

    override func mouseUp(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        if bounds.contains(pt) {
            onClick?(moduleId)
        }
    }
}

// MARK: - Main Window Controller (12 Native Modules + Bright Sidebar + Native Menus)

final class MainWindowController: NSWindowController, NSWindowDelegate, ModuleCoordinator {
    private let sidebarWidth: CGFloat = 244
    private let contentHost = NSView()
    private var navButtons: [String: SidebarNavButton] = [:]
    private var moduleViews: [String: NSView] = [:]
    private var currentModuleId: String = "status"

    private let reclaimedValLbl = UIFactory.label("0 B", size: 15, weight: .bold, color: MBTheme.accent)
    private let toastCard = CardView(bg: NSColor(hex: "#0F172A"), borderColor: NSColor(hex: "#334155"), radius: 10)
    private let toastLbl = UIFactory.label("", size: 12, weight: .medium, color: .white)
    private var toastHideWork: DispatchWorkItem?

    private let statusView = SystemStatusView()
    private let junkView = SystemJunkView()
    private let securityView = SecurityView()
    private let privacyView = PrivacyView()
    private let turboView = TurboBoostView()
    private let memoryView = MemoryCleanView()
    private let startupView = StartupView()
    private let uninstallerView = UninstallerView()
    private let largeView = LargeFilesView()
    private let duplicatesView = DuplicatesView()
    private let photosView = PhotoSweeperView()
    private let toolsView = ToolsView()

    init() {
        let frame = NSRect(x: 0, y: 0, width: 1120, height: 740)
        let style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .resizable]
        let win = NSWindow(contentRect: frame, styleMask: style, backing: .buffered, defer: false)
        win.title = "\(MBConstants.appName) — Full Edition"
        win.minSize = NSSize(width: 960, height: 640)
        win.backgroundColor = MBTheme.mainBg
        win.appearance = NSAppearance(named: .aqua)
        win.center()
        win.isReleasedWhenClosed = false
        super.init(window: win)
        win.delegate = self

        wireCoordinators()
        buildLayout()
        buildMainMenu()
        refreshSidebarReclaimed()
        navigateTo(moduleId: "status")
    }

    required init?(coder: NSCoder) { fatalError() }

    private func wireCoordinators() {
        statusView.coordinator = self
        junkView.coordinator = self
        securityView.coordinator = self
        privacyView.coordinator = self
        turboView.coordinator = self
        memoryView.coordinator = self
        startupView.coordinator = self
        uninstallerView.coordinator = self
        largeView.coordinator = self
        duplicatesView.coordinator = self
        photosView.coordinator = self
        toolsView.coordinator = self

        moduleViews = [
            "status": statusView,
            "junk": junkView,
            "security": securityView,
            "privacy": privacyView,
            "turbo": turboView,
            "memory": memoryView,
            "startup": startupView,
            "uninstaller": uninstallerView,
            "large": largeView,
            "duplicates": duplicatesView,
            "photos": photosView,
            "tools": toolsView
        ]
    }

    private func buildLayout() {
        guard let root = window?.contentView else { return }
        root.wantsLayer = true
        root.layer?.backgroundColor = MBTheme.mainBg.cgColor

        // Left bright sidebar
        let sidebar = NSView()
        sidebar.wantsLayer = true
        sidebar.layer?.backgroundColor = MBTheme.sidebarBg.cgColor
        sidebar.translatesAutoresizingMaskIntoConstraints = false

        let divider = NSView()
        divider.wantsLayer = true
        divider.layer?.backgroundColor = MBTheme.border.cgColor
        divider.translatesAutoresizingMaskIntoConstraints = false

        contentHost.wantsLayer = true
        contentHost.layer?.backgroundColor = MBTheme.mainBg.cgColor
        contentHost.translatesAutoresizingMaskIntoConstraints = false

        root.addSubview(sidebar)
        root.addSubview(divider)
        root.addSubview(contentHost)

        // Brand header
        let brandIcon = NSImageView()
        brandIcon.translatesAutoresizingMaskIntoConstraints = false
        brandIcon.imageScaling = .scaleProportionallyUpOrDown
        if let appImg = ImageIOHelper.shared.loadBundledAsset("app_icon_128.png") {
            brandIcon.image = appImg
        } else if let sym = NSImage(systemSymbolName: "bolt.shield.fill", accessibilityDescription: "MacBooster 8") {
            brandIcon.image = sym.withSymbolConfiguration(.init(pointSize: 28, weight: .bold))
            brandIcon.contentTintColor = MBTheme.accentBright
        }

        let brandTitle = UIFactory.label(MBConstants.appName, size: 16, weight: .bold, color: MBTheme.text)
        let brandSub = UIFactory.label("Full Edition · v\(MBConstants.appVersion)", size: 11, weight: .medium, color: MBTheme.muted)
        brandTitle.translatesAutoresizingMaskIntoConstraints = false
        brandSub.translatesAutoresizingMaskIntoConstraints = false

        sidebar.addSubview(brandIcon)
        sidebar.addSubview(brandTitle)
        sidebar.addSubview(brandSub)

        // Scrollable navigation list
        let navScroll = NSScrollView()
        navScroll.drawsBackground = false
        navScroll.hasVerticalScroller = true
        navScroll.autohidesScrollers = true
        navScroll.borderType = .noBorder
        navScroll.translatesAutoresizingMaskIntoConstraints = false

        let navStack = NSStackView()
        navStack.orientation = .vertical
        navStack.alignment = .leading
        navStack.spacing = 3
        navStack.edgeInsets = NSEdgeInsets(top: 6, left: 10, bottom: 10, right: 10)
        navStack.translatesAutoresizingMaskIntoConstraints = false

        let navClip = FlippedView()
        navClip.translatesAutoresizingMaskIntoConstraints = false
        navClip.addSubview(navStack)
        navScroll.documentView = navClip
        sidebar.addSubview(navScroll)

        func addGroupHeader(_ text: String) {
            let lbl = UIFactory.label(text, size: 10, weight: .bold, color: NSColor(hex: "#64748B"))
            let wrap = NSView()
            wrap.translatesAutoresizingMaskIntoConstraints = false
            lbl.translatesAutoresizingMaskIntoConstraints = false
            wrap.addSubview(lbl)
            NSLayoutConstraint.activate([
                wrap.heightAnchor.constraint(equalToConstant: 24),
                lbl.leadingAnchor.constraint(equalTo: wrap.leadingAnchor, constant: 10),
                lbl.bottomAnchor.constraint(equalTo: wrap.bottomAnchor, constant: -2)
            ])
            navStack.addArrangedSubview(wrap)
            wrap.widthAnchor.constraint(equalTo: navStack.widthAnchor, constant: -20).isActive = true
        }

        func addNavItem(_ id: String, _ title: String, _ symbol: String, _ hex: String, badge: String? = nil) {
            let btn = SidebarNavButton(moduleId: id, title: title, symbolName: symbol, accentColor: NSColor(hex: hex), initialBadge: badge)
            btn.translatesAutoresizingMaskIntoConstraints = false
            btn.onClick = { [weak self] targetId in
                self?.navigateTo(moduleId: targetId)
            }
            navButtons[id] = btn
            navStack.addArrangedSubview(btn)
            btn.widthAnchor.constraint(equalTo: navStack.widthAnchor, constant: -20).isActive = true
        }

        // Exact 12 MacBooster 8 Modules & Groups
        addNavItem("status", "System Status", "gauge.with.dots.needle.67percent", "#0EA5E9", badge: "Unknown")

        addGroupHeader("CLEAN & SECURITY")
        addNavItem("junk", "System Junk", "trash.fill", "#0284C7")
        addNavItem("security", "Virus & Malware Scan", "checkmark.shield.fill", "#059669")
        addNavItem("privacy", "Privacy Protection", "hand.raised.fill", "#4F46E5")

        addGroupHeader("PERFORMANCE")
        addNavItem("turbo", "Turbo Boost", "bolt.fill", "#D97706")
        addNavItem("memory", "Memory Clean", "memorychip.fill", "#0D9488")
        addNavItem("startup", "Startup Optimization", "power.circle.fill", "#EA580C")

        addGroupHeader("TOOLS")
        addNavItem("uninstaller", "Uninstaller", "xmark.app.fill", "#E11D48")
        addNavItem("large", "Large & Old Files", "doc.badge.clock.fill", "#7C3AED")
        addNavItem("duplicates", "Duplicate Finder", "doc.on.doc.fill", "#2563EB")
        addNavItem("photos", "Photo Sweeper", "photo.on.rectangle.angled", "#DB2777")
        addNavItem("tools", "Tools & Restore", "wrench.and.screwdriver.fill", "#475569")

        // Footer Total Cleaned card
        let footerCard = CardView(bg: NSColor(hex: "#FFFFFF"), borderColor: MBTheme.border, radius: 10)
        footerCard.translatesAutoresizingMaskIntoConstraints = false
        let footerTitle = UIFactory.label("TOTAL CLEANED", size: 10, weight: .bold, color: MBTheme.muted)
        footerTitle.translatesAutoresizingMaskIntoConstraints = false
        reclaimedValLbl.translatesAutoresizingMaskIntoConstraints = false
        footerCard.addSubview(footerTitle)
        footerCard.addSubview(reclaimedValLbl)
        sidebar.addSubview(footerCard)

        // Floating toast banner
        toastCard.translatesAutoresizingMaskIntoConstraints = false
        toastCard.isHidden = true
        toastCard.alphaValue = 0
        toastLbl.translatesAutoresizingMaskIntoConstraints = false
        toastLbl.lineBreakMode = .byTruncatingTail
        toastCard.addSubview(toastLbl)
        root.addSubview(toastCard)

        NSLayoutConstraint.activate([
            sidebar.topAnchor.constraint(equalTo: root.topAnchor),
            sidebar.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            sidebar.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            sidebar.widthAnchor.constraint(equalToConstant: sidebarWidth),

            divider.topAnchor.constraint(equalTo: root.topAnchor),
            divider.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            divider.leadingAnchor.constraint(equalTo: sidebar.trailingAnchor),
            divider.widthAnchor.constraint(equalToConstant: 1),

            contentHost.topAnchor.constraint(equalTo: root.topAnchor),
            contentHost.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            contentHost.leadingAnchor.constraint(equalTo: divider.trailingAnchor),
            contentHost.trailingAnchor.constraint(equalTo: root.trailingAnchor),

            brandIcon.topAnchor.constraint(equalTo: sidebar.topAnchor, constant: 16),
            brandIcon.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 16),
            brandIcon.widthAnchor.constraint(equalToConstant: 36),
            brandIcon.heightAnchor.constraint(equalToConstant: 36),

            brandTitle.topAnchor.constraint(equalTo: brandIcon.topAnchor, constant: 1),
            brandTitle.leadingAnchor.constraint(equalTo: brandIcon.trailingAnchor, constant: 10),
            brandTitle.trailingAnchor.constraint(lessThanOrEqualTo: sidebar.trailingAnchor, constant: -12),

            brandSub.topAnchor.constraint(equalTo: brandTitle.bottomAnchor, constant: 1),
            brandSub.leadingAnchor.constraint(equalTo: brandTitle.leadingAnchor),

            navScroll.topAnchor.constraint(equalTo: brandIcon.bottomAnchor, constant: 12),
            navScroll.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor),
            navScroll.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor),
            navScroll.bottomAnchor.constraint(equalTo: footerCard.topAnchor, constant: -10),

            navClip.topAnchor.constraint(equalTo: navScroll.contentView.topAnchor),
            navClip.leadingAnchor.constraint(equalTo: navScroll.contentView.leadingAnchor),
            navClip.trailingAnchor.constraint(equalTo: navScroll.contentView.trailingAnchor),
            navClip.widthAnchor.constraint(equalTo: navScroll.widthAnchor),

            navStack.topAnchor.constraint(equalTo: navClip.topAnchor),
            navStack.leadingAnchor.constraint(equalTo: navClip.leadingAnchor),
            navStack.trailingAnchor.constraint(equalTo: navClip.trailingAnchor),
            navStack.bottomAnchor.constraint(equalTo: navClip.bottomAnchor),

            footerCard.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 12),
            footerCard.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor, constant: -12),
            footerCard.bottomAnchor.constraint(equalTo: sidebar.bottomAnchor, constant: -12),
            footerCard.heightAnchor.constraint(equalToConstant: 56),

            footerTitle.topAnchor.constraint(equalTo: footerCard.topAnchor, constant: 9),
            footerTitle.leadingAnchor.constraint(equalTo: footerCard.leadingAnchor, constant: 12),
            reclaimedValLbl.topAnchor.constraint(equalTo: footerTitle.bottomAnchor, constant: 2),
            reclaimedValLbl.leadingAnchor.constraint(equalTo: footerCard.leadingAnchor, constant: 12),

            toastCard.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
            toastCard.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -18),
            toastCard.widthAnchor.constraint(lessThanOrEqualToConstant: 420),
            toastLbl.topAnchor.constraint(equalTo: toastCard.topAnchor, constant: 9),
            toastLbl.bottomAnchor.constraint(equalTo: toastCard.bottomAnchor, constant: -9),
            toastLbl.leadingAnchor.constraint(equalTo: toastCard.leadingAnchor, constant: 14),
            toastLbl.trailingAnchor.constraint(equalTo: toastCard.trailingAnchor, constant: -14)
        ])
    }

    // MARK: - ModuleCoordinator

    func navigateTo(moduleId: String) {
        guard let targetView = moduleViews[moduleId] else { return }
        currentModuleId = moduleId

        for (id, btn) in navButtons {
            btn.setSelected(id == moduleId)
        }

        for sub in contentHost.subviews {
            sub.removeFromSuperview()
        }

        targetView.translatesAutoresizingMaskIntoConstraints = false
        contentHost.addSubview(targetView)
        NSLayoutConstraint.activate([
            targetView.topAnchor.constraint(equalTo: contentHost.topAnchor),
            targetView.bottomAnchor.constraint(equalTo: contentHost.bottomAnchor),
            targetView.leadingAnchor.constraint(equalTo: contentHost.leadingAnchor),
            targetView.trailingAnchor.constraint(equalTo: contentHost.trailingAnchor)
        ])

        if moduleId == "tools" {
            toolsView.reloadAll()
        }
    }

    func refreshSidebarReclaimed() {
        let total = AppStore.shared.totalReclaimedBytes()
        reclaimedValLbl.stringValue = MBConstants.formatSize(total)
    }

    func updateSidebarHealth(_ health: String) {
        guard let statusBtn = navButtons["status"] else { return }
        switch health {
        case "Good":
            statusBtn.updateBadge(text: "Good", bg: MBTheme.goodBg, fg: MBTheme.good)
        case "Poor":
            statusBtn.updateBadge(text: "Poor", bg: MBTheme.warnBg, fg: MBTheme.warn)
        case "Dangerous":
            statusBtn.updateBadge(text: "Risk", bg: MBTheme.dangerBg, fg: MBTheme.danger)
        default:
            statusBtn.updateBadge(text: health, bg: NSColor(hex: "#F1F5F9"), fg: MBTheme.muted)
        }
    }

    func showToast(_ message: String) {
        toastHideWork?.cancel()
        toastLbl.stringValue = message
        toastCard.isHidden = false
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            toastCard.animator().alphaValue = 1.0
        }
        let work = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.25
                self.toastCard.animator().alphaValue = 0.0
            }, completionHandler: { [weak self] in
                self?.toastCard.isHidden = true
            })
        }
        toastHideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.2, execute: work)
    }

    // MARK: - Native Menu Bar

    private func buildMainMenu() {
        let mainMenu = NSMenu()

        // App Menu
        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About \(MBConstants.appName)", action: #selector(showAboutDialog), keyEquivalent: "").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Settings & Restore…", action: #selector(openToolsModule), keyEquivalent: ",").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide \(MBConstants.appName)", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = appMenu.addItem(withTitle: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit \(MBConstants.appName)", action: #selector(quitCleanly), keyEquivalent: "q").target = self
        appItem.submenu = appMenu

        // Navigate Menu
        let navItem = NSMenuItem()
        mainMenu.addItem(navItem)
        let navMenu = NSMenu(title: "Navigate")
        let shortcuts: [(String, String, String)] = [
            ("status", "System Status", "1"),
            ("junk", "System Junk", "2"),
            ("security", "Virus & Malware Scan", "3"),
            ("privacy", "Privacy Protection", "4"),
            ("turbo", "Turbo Boost", "5"),
            ("memory", "Memory Clean", "6"),
            ("startup", "Startup Optimization", "7"),
            ("uninstaller", "Uninstaller", "8"),
            ("large", "Large & Old Files", "9"),
            ("duplicates", "Duplicate Finder", ""),
            ("photos", "Photo Sweeper", ""),
            ("tools", "Tools & Restore", "")
        ]
        for (id, title, key) in shortcuts {
            let item = NSMenuItem(title: title, action: #selector(menuNavigate(_:)), keyEquivalent: key)
            item.representedObject = id
            item.target = self
            navMenu.addItem(item)
        }
        navItem.submenu = navMenu

        // Tools Menu
        let toolsItem = NSMenuItem()
        mainMenu.addItem(toolsItem)
        let toolsMenu = NSMenu(title: "Tools")
        toolsMenu.addItem(withTitle: "Run Full 3-in-1 Scan", action: #selector(triggerFullScan), keyEquivalent: "r").target = self
        toolsMenu.addItem(withTitle: "Open Safe Trash Folder", action: #selector(openSafeTrashFolder), keyEquivalent: "").target = self
        toolsMenu.addItem(.separator())
        toolsMenu.addItem(withTitle: "Run Native Self-Tests…", action: #selector(runSelfTestsDialog), keyEquivalent: "").target = self
        toolsItem.submenu = toolsMenu

        // Window Menu
        let winItem = NSMenuItem()
        mainMenu.addItem(winItem)
        let winMenu = NSMenu(title: "Window")
        winMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        winMenu.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        winMenu.addItem(.separator())
        winMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        winItem.submenu = winMenu

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = winMenu
    }

    @objc private func menuNavigate(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String {
            navigateTo(moduleId: id)
        }
    }

    @objc private func openToolsModule() {
        navigateTo(moduleId: "tools")
    }

    @objc private func triggerFullScan() {
        navigateTo(moduleId: "status")
        statusView.runFullScan()
    }

    @objc private func openSafeTrashFolder() {
        let dir = SystemEngine.trashDir()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(dir)
    }

    @objc private func runSelfTestsDialog() {
        showToast("Running native self-tests…")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let res = SelfTests.runAll()
            DispatchQueue.main.async {
                guard let self = self else { return }
                UIFactory.infoAlert(
                    title: res.allPassed ? "All Native Self-Tests Passed" : "Self-Test Results",
                    message: res.report
                )
                self.showToast(res.allPassed ? "Self-tests passed" : "Some self-tests failed")
            }
        }
    }

    @objc private func showAboutDialog() {
        UIFactory.infoAlert(
            title: "\(MBConstants.appName) v\(MBConstants.appVersion)",
            message: """
            Pure Native Apple Swift + AppKit + ImageIO Edition
            Zero External Dependencies · Universal (Apple Silicon + Intel)

            Virus DB: \(MBConstants.virusDBVersion)
            12 Integrated macOS Maintenance, Security & Optimization Modules
            Safe Trash & 1-Click Restore enabled by default.
            """
        )
    }

    @objc private func quitCleanly() {
        ProcessRunner.terminateAll()
        NSApp.terminate(nil)
    }

    // MARK: - NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        ProcessRunner.terminateAll()
        NSApp.terminate(nil)
    }
}
