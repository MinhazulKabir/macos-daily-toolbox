import Foundation
import AppKit

// MARK: - Shared AppKit Design System Helpers (Exact MacBooster 8 Palette)

enum MBTheme {
    static let sidebarBg = NSColor(hex: "#F8FAFC")
    static let mainBg = NSColor(hex: "#F3F7FC")
    static let cardBg = NSColor(hex: "#FFFFFF")
    static let border = NSColor(hex: "#E2E8F0")
    static let text = NSColor(hex: "#0F172A")
    static let textSoft = NSColor(hex: "#334155")
    static let muted = NSColor(hex: "#475569")
    static let accent = NSColor(hex: "#0284C7")
    static let accentBright = NSColor(hex: "#0EA5E9")
    static let good = NSColor(hex: "#059669")
    static let goodBg = NSColor(hex: "#ECFDF5")
    static let warn = NSColor(hex: "#D97706")
    static let warnBg = NSColor(hex: "#FFFBEB")
    static let danger = NSColor(hex: "#DC2626")
    static let dangerBg = NSColor(hex: "#FEF2F2")
    static let purple = NSColor(hex: "#7C3AED")
    static let teal = NSColor(hex: "#0D9488")
    static let pink = NSColor(hex: "#DB2777")
    static let indigo = NSColor(hex: "#4F46E5")
}

final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

final class CardView: NSView {
    init(bg: NSColor = MBTheme.cardBg, borderColor: NSColor = MBTheme.border, radius: CGFloat = 12) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = bg.cgColor
        layer?.borderColor = borderColor.cgColor
        layer?.borderWidth = 1.0
        layer?.cornerRadius = radius
    }
    required init?(coder: NSCoder) { fatalError() }
}

final class PillBadge: NSTextField {
    init(text: String, bg: NSColor, fg: NSColor) {
        super.init(frame: .zero)
        self.stringValue = "  \(text)  "
        self.isEditable = false
        self.isBordered = false
        self.drawsBackground = false
        self.font = NSFont.systemFont(ofSize: 11, weight: .bold)
        self.textColor = fg
        self.wantsLayer = true
        self.layer?.backgroundColor = bg.cgColor
        self.layer?.cornerRadius = 9
        self.alignment = .center
    }
    required init?(coder: NSCoder) { fatalError() }

    func update(text: String, bg: NSColor, fg: NSColor) {
        stringValue = "  \(text)  "
        textColor = fg
        layer?.backgroundColor = bg.cgColor
    }
}

final class StyledButton: NSButton {
    private let normalBg: NSColor
    private let hoverBg: NSColor
    private let fgColor: NSColor
    private let borderCol: NSColor?
    private var trackingRef: NSTrackingArea?
    private var isHovered = false

    enum Style { case primary, secondary, danger, success }

    init(title: String, style: Style = .primary, target: AnyObject?, action: Selector) {
        switch style {
        case .primary:
            normalBg = MBTheme.accent
            hoverBg = NSColor(hex: "#0369A1")
            fgColor = .white
            borderCol = nil
        case .secondary:
            normalBg = .white
            hoverBg = NSColor(hex: "#F1F5F9")
            fgColor = MBTheme.text
            borderCol = NSColor(hex: "#CBD5E1")
        case .danger:
            normalBg = MBTheme.danger
            hoverBg = NSColor(hex: "#B91C1C")
            fgColor = .white
            borderCol = nil
        case .success:
            normalBg = MBTheme.good
            hoverBg = NSColor(hex: "#047857")
            fgColor = .white
            borderCol = nil
        }
        super.init(frame: .zero)
        self.title = title
        self.isBordered = false
        self.wantsLayer = true
        self.layer?.cornerRadius = 8
        self.target = target
        self.action = action
        self.font = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
        if let bc = borderCol {
            self.layer?.borderWidth = 1.0
            self.layer?.borderColor = bc.cgColor
        }
        refreshStyle()
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isEnabled: Bool { didSet { refreshStyle() } }
    override var title: String { didSet { refreshStyle() } }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = trackingRef { removeTrackingArea(t) }
        let t = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self, userInfo: nil)
        addTrackingArea(t)
        trackingRef = t
    }
    override func mouseEntered(with event: NSEvent) { isHovered = true; refreshStyle() }
    override func mouseExited(with event: NSEvent) { isHovered = false; refreshStyle() }

    private func refreshStyle() {
        let bg = isEnabled ? (isHovered ? hoverBg : normalBg) : normalBg.withAlphaComponent(0.45)
        layer?.backgroundColor = bg.cgColor
        let p = NSMutableParagraphStyle()
        p.alignment = .center
        attributedTitle = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 12.5, weight: .semibold),
            .foregroundColor: isEnabled ? fgColor : fgColor.withAlphaComponent(0.7),
            .paragraphStyle: p
        ])
    }
}

// MARK: - Signature MacBooster 8 Glowing Circular Scan Button

final class CircularScanButton: NSButton {
    private var isHovered = false
    private var trackingRef: NSTrackingArea?
    var subtitle: String = "" { didSet { needsDisplay = true } }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        isBordered = false
        wantsLayer = true
        title = "Scan"
    }
    required init?(coder: NSCoder) { fatalError() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = trackingRef { removeTrackingArea(t) }
        let t = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self, userInfo: nil)
        addTrackingArea(t)
        trackingRef = t
    }
    override func mouseEntered(with event: NSEvent) { isHovered = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { isHovered = false; needsDisplay = true }

    override func draw(_ dirtyRect: NSRect) {
        let outer = bounds.insetBy(dx: 8, dy: 8)
        // Soft outer halo
        let halo = NSBezierPath(ovalIn: bounds.insetBy(dx: 2, dy: 2))
        MBTheme.accentBright.withAlphaComponent(isHovered ? 0.25 : 0.14).setFill()
        halo.fill()

        // Main gradient circle
        let circle = NSBezierPath(ovalIn: outer)
        let c1 = isEnabled ? (isHovered ? NSColor(hex: "#38BDF8") : NSColor(hex: "#0EA5E9")) : NSColor(hex: "#94A3B8")
        let c2 = isEnabled ? (isHovered ? NSColor(hex: "#0284C7") : NSColor(hex: "#0369A1")) : NSColor(hex: "#64748B")
        if let grad = NSGradient(starting: c1, ending: c2) {
            grad.draw(in: circle, angle: -90)
        }

        // Crisp inner white rim
        NSColor.white.withAlphaComponent(0.35).setStroke()
        let rim = NSBezierPath(ovalIn: outer.insetBy(dx: 3, dy: 3))
        rim.lineWidth = 1.5
        rim.stroke()

        // Title text
        let p = NSMutableParagraphStyle()
        p.alignment = .center
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 22, weight: .bold),
            .foregroundColor: NSColor.white,
            .paragraphStyle: p
        ]
        let str = NSAttributedString(string: title, attributes: attrs)
        let sz = str.size()
        str.draw(in: NSRect(x: 0, y: (bounds.height - sz.height) / 2, width: bounds.width, height: sz.height))
    }
}

// MARK: - Vector Memory Donut Ring

final class DonutChartView: NSView {
    var percent: Double = 0 { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        let center = NSPoint(x: bounds.midX, y: bounds.midY)
        let radius = min(bounds.width, bounds.height) / 2 - 14

        // Track ring
        let track = NSBezierPath()
        track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
        track.lineWidth = 14
        NSColor(hex: "#E2E8F0").setStroke()
        track.stroke()

        // Progress arc
        let clamped = max(0, min(100, percent))
        if clamped > 0 {
            let start: CGFloat = 90
            let end: CGFloat = 90 - CGFloat(clamped / 100.0 * 360.0)
            let arc = NSBezierPath()
            arc.appendArc(withCenter: center, radius: radius, startAngle: start, endAngle: end, clockwise: true)
            arc.lineWidth = 14
            arc.lineCapStyle = .round
            let col: NSColor = clamped >= 85 ? MBTheme.danger : (clamped >= 70 ? MBTheme.warn : MBTheme.teal)
            col.setStroke()
            arc.stroke()
        }

        let p = NSMutableParagraphStyle()
        p.alignment = .center
        let pctStr = NSAttributedString(string: String(format: "%.0f%%", clamped), attributes: [
            .font: NSFont.systemFont(ofSize: 28, weight: .bold),
            .foregroundColor: MBTheme.text,
            .paragraphStyle: p
        ])
        let subStr = NSAttributedString(string: "Used", attributes: [
            .font: NSFont.systemFont(ofSize: 11.5, weight: .medium),
            .foregroundColor: MBTheme.muted,
            .paragraphStyle: p
        ])
        pctStr.draw(in: NSRect(x: 0, y: bounds.midY - 6, width: bounds.width, height: 34))
        subStr.draw(in: NSRect(x: 0, y: bounds.midY - 24, width: bounds.width, height: 18))
    }
}

// MARK: - Shared UI Helpers

enum UIFactory {
    static func label(_ text: String, size: CGFloat = 13, weight: NSFont.Weight = .regular, color: NSColor = MBTheme.text) -> NSTextField {
        let tf = NSTextField(labelWithString: text)
        tf.font = NSFont.systemFont(ofSize: size, weight: weight)
        tf.textColor = color
        tf.lineBreakMode = .byTruncatingMiddle
        return tf
    }

    static func browseFolder(title: String = "Select Folder to Scan") -> String? {
        let panel = NSOpenPanel()
        panel.title = title
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        return panel.runModal() == .OK ? panel.url?.path : nil
    }

    static func revealInFinder(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    static func confirm(title: String, message: String, confirmTitle: String = "Confirm", destructive: Bool = false) -> Bool {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = message
        a.alertStyle = destructive ? .warning : .informational
        a.addButton(withTitle: confirmTitle)
        a.addButton(withTitle: "Cancel")
        return a.runModal() == .alertFirstButtonReturn
    }

    static func infoAlert(title: String, message: String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = message
        a.alertStyle = .informational
        a.addButton(withTitle: "OK")
        _ = a.runModal()
    }

    static func makeScrollList() -> (NSScrollView, NSStackView) {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.translatesAutoresizingMaskIntoConstraints = false

        let doc = FlippedView()
        doc.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        doc.addSubview(stack)

        scroll.documentView = doc

        NSLayoutConstraint.activate([
            doc.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            doc.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            doc.trailingAnchor.constraint(equalTo: scroll.contentView.trailingAnchor),

            stack.topAnchor.constraint(equalTo: doc.topAnchor, constant: 4),
            stack.leadingAnchor.constraint(equalTo: doc.leadingAnchor, constant: 2),
            stack.trailingAnchor.constraint(equalTo: doc.trailingAnchor, constant: -2),
            stack.bottomAnchor.constraint(equalTo: doc.bottomAnchor, constant: -10)
        ])
        return (scroll, stack)
    }
}

protocol ModuleCoordinator: AnyObject {
    func navigateTo(moduleId: String)
    func refreshSidebarReclaimed()
    func updateSidebarHealth(_ health: String)
    func showToast(_ message: String)
}

// MARK: - 1. SYSTEM STATUS VIEW (3-in-1 MacBooster Hero Dashboard)

final class SystemStatusView: NSView {
    weak var coordinator: ModuleCoordinator?
    private let titleLbl = UIFactory.label("System Status", size: 24, weight: .bold)
    private let subLbl = UIFactory.label("Explore the status of your Mac by running a full 3-in-1 scan.", size: 13, color: MBTheme.muted)

    private let junkValLbl = UIFactory.label("—", size: 22, weight: .bold)
    private let junkSubLbl = UIFactory.label("Ready to scan", size: 11.5, color: MBTheme.muted)
    private let secValLbl = UIFactory.label("—", size: 22, weight: .bold)
    private let secSubLbl = UIFactory.label("DB \(MBConstants.virusDBVersion)", size: 11.5, color: MBTheme.muted)
    private let turboValLbl = UIFactory.label("—", size: 22, weight: .bold)
    private let turboSubLbl = UIFactory.label("Performance check", size: 11.5, color: MBTheme.muted)

    private let scanBtn = CircularScanButton(frame: .zero)
    private lazy var fixBtn = StyledButton(title: "Fix All Issues", style: .primary, target: self, action: #selector(runFixAll))
    private let spinner = NSProgressIndicator()

    private var lastStatus: SystemStatusResult?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupUI()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func setupUI() {
        wantsLayer = true
        layer?.backgroundColor = MBTheme.mainBg.cgColor

        titleLbl.alignment = .center
        subLbl.alignment = .center

        let junkCard = makePillarCard(
            title: "System Junk",
            assetName: "iconClean.png",
            fallbackSymbol: "trash.circle.fill",
            accent: MBTheme.accent,
            badgeBg: NSColor(hex: "#E0F2FE"),
            valLbl: junkValLbl,
            subLbl: junkSubLbl,
            targetModule: "junk"
        )
        let secCard = makePillarCard(
            title: "Virus & Malware",
            assetName: "iconWalwareScan.png",
            fallbackSymbol: "checkmark.shield.fill",
            accent: MBTheme.good,
            badgeBg: MBTheme.goodBg,
            valLbl: secValLbl,
            subLbl: secSubLbl,
            targetModule: "security"
        )
        let turboCard = makePillarCard(
            title: "Turbo Boost",
            assetName: "iconStartupOptimization.png",
            fallbackSymbol: "bolt.circle.fill",
            accent: MBTheme.warn,
            badgeBg: MBTheme.warnBg,
            valLbl: turboValLbl,
            subLbl: turboSubLbl,
            targetModule: "turbo"
        )

        let row = NSStackView(views: [junkCard, secCard, turboCard])
        row.orientation = .horizontal
        row.distribution = .fillEqually
        row.spacing = 16
        row.translatesAutoresizingMaskIntoConstraints = false

        scanBtn.target = self
        scanBtn.action = #selector(runFullScan)
        scanBtn.translatesAutoresizingMaskIntoConstraints = false

        fixBtn.isHidden = true
        fixBtn.translatesAutoresizingMaskIntoConstraints = false

        spinner.style = .spinning
        spinner.controlSize = .regular
        spinner.isDisplayedWhenStopped = false
        spinner.translatesAutoresizingMaskIntoConstraints = false

        for v in [titleLbl, subLbl, row, scanBtn, fixBtn, spinner] {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
        }

        NSLayoutConstraint.activate([
            titleLbl.topAnchor.constraint(equalTo: topAnchor, constant: 34),
            titleLbl.centerXAnchor.constraint(equalTo: centerXAnchor),

            subLbl.topAnchor.constraint(equalTo: titleLbl.bottomAnchor, constant: 6),
            subLbl.centerXAnchor.constraint(equalTo: centerXAnchor),

            row.topAnchor.constraint(equalTo: subLbl.bottomAnchor, constant: 28),
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 32),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -32),
            row.heightAnchor.constraint(equalToConstant: 200),

            scanBtn.topAnchor.constraint(equalTo: row.bottomAnchor, constant: 34),
            scanBtn.centerXAnchor.constraint(equalTo: centerXAnchor),
            scanBtn.widthAnchor.constraint(equalToConstant: 144),
            scanBtn.heightAnchor.constraint(equalToConstant: 144),

            spinner.centerXAnchor.constraint(equalTo: centerXAnchor),
            spinner.topAnchor.constraint(equalTo: scanBtn.bottomAnchor, constant: 12),

            fixBtn.topAnchor.constraint(equalTo: scanBtn.bottomAnchor, constant: 16),
            fixBtn.centerXAnchor.constraint(equalTo: centerXAnchor),
            fixBtn.widthAnchor.constraint(equalToConstant: 180),
            fixBtn.heightAnchor.constraint(equalToConstant: 36)
        ])
    }

    private func makePillarCard(
        title: String,
        assetName: String,
        fallbackSymbol: String,
        accent: NSColor,
        badgeBg: NSColor,
        valLbl: NSTextField,
        subLbl: NSTextField,
        targetModule: String
    ) -> NSView {
        let card = CardView()
        let imgView = NSImageView()
        imgView.imageScaling = .scaleProportionallyUpOrDown
        if let asset = ImageIOHelper.shared.loadBundledAsset(assetName) {
            imgView.image = asset
        } else if let sym = NSImage(systemSymbolName: fallbackSymbol, accessibilityDescription: title) {
            imgView.image = sym.withSymbolConfiguration(.init(pointSize: 40, weight: .regular))
            imgView.contentTintColor = accent
        }

        let badge = PillBadge(text: title, bg: badgeBg, fg: accent)
        valLbl.alignment = .center
        subLbl.alignment = .center

        let openBtn = NSButton(title: "Inspect →", target: self, action: #selector(pillarClicked(_:)))
        openBtn.isBordered = false
        openBtn.font = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
        openBtn.contentTintColor = accent
        openBtn.identifier = NSUserInterfaceItemIdentifier(targetModule)

        for v in [imgView, badge, valLbl, subLbl, openBtn] {
            v.translatesAutoresizingMaskIntoConstraints = false
            card.addSubview(v)
        }

        NSLayoutConstraint.activate([
            imgView.topAnchor.constraint(equalTo: card.topAnchor, constant: 18),
            imgView.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            imgView.widthAnchor.constraint(equalToConstant: 56),
            imgView.heightAnchor.constraint(equalToConstant: 56),

            badge.topAnchor.constraint(equalTo: imgView.bottomAnchor, constant: 10),
            badge.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            badge.heightAnchor.constraint(equalToConstant: 20),

            valLbl.topAnchor.constraint(equalTo: badge.bottomAnchor, constant: 10),
            valLbl.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 8),
            valLbl.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -8),

            subLbl.topAnchor.constraint(equalTo: valLbl.bottomAnchor, constant: 4),
            subLbl.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 8),
            subLbl.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -8),

            openBtn.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -10),
            openBtn.centerXAnchor.constraint(equalTo: card.centerXAnchor)
        ])
        return card
    }

    @objc private func pillarClicked(_ sender: NSButton) {
        if let id = sender.identifier?.rawValue {
            coordinator?.navigateTo(moduleId: id)
        }
    }

    @objc func runFullScan() {
        scanBtn.isEnabled = false
        scanBtn.title = "Scanning…"
        fixBtn.isHidden = true
        spinner.startAnimation(nil)
        subLbl.stringValue = "Inspecting caches, security threats, and performance tasks…"

        let ignoreSet = AppStore.shared.getIgnoreSet()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let res = SystemEngine.scanSystemStatus(ignoreSet: ignoreSet)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.lastStatus = res
                self.spinner.stopAnimation(nil)
                self.scanBtn.isEnabled = true
                self.scanBtn.title = "Scan Again"

                self.junkValLbl.stringValue = MBConstants.formatSize(res.junk.totalBytes)
                self.junkSubLbl.stringValue = "\(res.junk.totalItems) junk item(s)"
                self.secValLbl.stringValue = res.security.threatCount == 0 ? "Safe" : "\(res.security.threatCount) Threat(s)"
                self.secValLbl.textColor = res.security.threatCount == 0 ? MBTheme.good : MBTheme.danger
                self.secSubLbl.stringValue = "\(res.security.scannedFiles) files scanned"
                self.turboValLbl.stringValue = "\(res.turbo.issueCount) Tasks"
                self.turboSubLbl.stringValue = "RAM \(String(format: "%.0f%%", res.memory.usedPercent)) used"

                self.titleLbl.stringValue = "Mac Health: \(res.health)"
                self.titleLbl.textColor = res.health == "Good" ? MBTheme.good : (res.health == "Poor" ? MBTheme.warn : MBTheme.danger)
                self.subLbl.stringValue = "Found \(MBConstants.formatSize(res.junk.totalBytes)) junk, \(res.security.threatCount) threat(s), and \(res.turbo.issueCount) boost task(s)."
                self.fixBtn.isHidden = (res.junk.totalItems == 0 && res.security.threatCount == 0 && res.turbo.issueCount == 0)
                self.coordinator?.updateSidebarHealth(res.health)
            }
        }
    }

    @objc private func runFixAll() {
        guard let st = lastStatus else { return }
        guard UIFactory.confirm(
            title: "Fix All Detected Issues?",
            message: "This will safely move \(st.junk.totalItems) junk item(s) and \(st.security.threatCount) threat(s) to Trash and run \(st.turbo.issueCount) Turbo Boost task(s).",
            confirmTitle: "Fix All"
        ) else { return }

        fixBtn.isEnabled = false
        spinner.startAnimation(nil)
        let junkPaths = st.junk.categories.flatMap { $0.items.map { $0.path } }
        let threatPaths = st.security.threats.map { $0.path }
        let taskIds = st.turbo.tasks.map { $0.id }
        let safeTrash = AppStore.shared.getSettings().safeTrash

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let r1 = SystemEngine.safeRemoveItems(paths: junkPaths, module: "System Junk", store: AppStore.shared, permanent: !safeTrash)
            let r2 = SystemEngine.safeRemoveItems(paths: threatPaths, module: "Virus & Malware", store: AppStore.shared, permanent: !safeTrash)
            let r3 = SystemEngine.runTurboBoost(taskIds: taskIds)
            let totalFreed = r1.reclaimedBytes + r2.reclaimedBytes
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.spinner.stopAnimation(nil)
                self.fixBtn.isEnabled = true
                self.fixBtn.isHidden = true
                self.coordinator?.refreshSidebarReclaimed()
                self.coordinator?.showToast("Cleaned \(MBConstants.formatSize(totalFreed)) and boosted \(r3.boostedCount) tasks.")
                self.runFullScan()
            }
        }
    }
}

// MARK: - 2. SYSTEM JUNK VIEW

final class SystemJunkView: NSView {
    weak var coordinator: ModuleCoordinator?
    private let (scrollView, listStack) = UIFactory.makeScrollList()
    private lazy var scanBtn = StyledButton(title: "Scan", style: .primary, target: self, action: #selector(runScan))
    private lazy var cleanBtn = StyledButton(title: "Clean Selected", style: .primary, target: self, action: #selector(runClean))
    private let summaryLbl = UIFactory.label("Click Scan to inspect System Junk across your Mac.", size: 12.5, color: MBTheme.muted)
    private let footerLbl = UIFactory.label("0 items selected", size: 12, color: MBTheme.muted)
    private let spinner = NSProgressIndicator()

    private var categories: [JunkCategory] = []

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupUI()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func setupUI() {
        wantsLayer = true
        layer?.backgroundColor = MBTheme.mainBg.cgColor

        let title = UIFactory.label("System Junk", size: 21, weight: .bold)
        let sub = UIFactory.label("Clean application caches, logs, trash bins, iOS caches, and developer leftovers.", size: 12.5, color: MBTheme.muted)

        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false

        cleanBtn.isEnabled = false

        let footer = CardView(bg: .white, borderColor: MBTheme.border, radius: 0)
        for v in [title, sub, scanBtn, spinner, summaryLbl, scrollView, footer] {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
        }
        for v in [footerLbl, cleanBtn] {
            v.translatesAutoresizingMaskIntoConstraints = false
            footer.addSubview(v)
        }

        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: topAnchor, constant: 22),
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            sub.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 4),
            sub.leadingAnchor.constraint(equalTo: title.leadingAnchor),

            scanBtn.centerYAnchor.constraint(equalTo: title.centerYAnchor, constant: 6),
            scanBtn.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -24),
            scanBtn.widthAnchor.constraint(equalToConstant: 100),
            scanBtn.heightAnchor.constraint(equalToConstant: 32),

            spinner.centerYAnchor.constraint(equalTo: scanBtn.centerYAnchor),
            spinner.trailingAnchor.constraint(equalTo: scanBtn.leadingAnchor, constant: -10),

            summaryLbl.topAnchor.constraint(equalTo: sub.bottomAnchor, constant: 12),
            summaryLbl.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            summaryLbl.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -24),

            scrollView.topAnchor.constraint(equalTo: summaryLbl.bottomAnchor, constant: 12),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 22),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -22),
            scrollView.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -8),

            footer.leadingAnchor.constraint(equalTo: leadingAnchor),
            footer.trailingAnchor.constraint(equalTo: trailingAnchor),
            footer.bottomAnchor.constraint(equalTo: bottomAnchor),
            footer.heightAnchor.constraint(equalToConstant: 52),

            footerLbl.leadingAnchor.constraint(equalTo: footer.leadingAnchor, constant: 24),
            footerLbl.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            cleanBtn.trailingAnchor.constraint(equalTo: footer.trailingAnchor, constant: -24),
            cleanBtn.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            cleanBtn.widthAnchor.constraint(equalToConstant: 130),
            cleanBtn.heightAnchor.constraint(equalToConstant: 32)
        ])
    }

    @objc func runScan() {
        scanBtn.isEnabled = false
        cleanBtn.isEnabled = false
        spinner.startAnimation(nil)
        summaryLbl.stringValue = "Scanning System Junk…"
        let ign = AppStore.shared.getIgnoreSet()

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let res = SystemEngine.scanSystemJunk(ignoreSet: ign)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.spinner.stopAnimation(nil)
                self.scanBtn.isEnabled = true
                self.categories = res.categories
                self.summaryLbl.stringValue = "Total Junk: \(MBConstants.formatSize(res.totalBytes)) across \(res.totalItems) item(s)"
                self.rebuildList()
            }
        }
    }

    private func rebuildList() {
        for v in listStack.arrangedSubviews { listStack.removeArrangedSubview(v); v.removeFromSuperview() }
        if categories.allSatisfy({ $0.items.isEmpty }) {
            let empty = UIFactory.label("Your Mac is clean — no System Junk detected.", size: 13, color: MBTheme.good)
            listStack.addArrangedSubview(empty)
            updateFooter()
            return
        }
        for (ci, cat) in categories.enumerated() where !cat.items.isEmpty {
            let card = CardView()
            card.translatesAutoresizingMaskIntoConstraints = false
            let header = UIFactory.label("\(cat.title) — \(MBConstants.formatSize(cat.size)) (\(cat.count) items)", size: 13, weight: .bold)
            let inner = NSStackView()
            inner.orientation = .vertical
            inner.alignment = .leading
            inner.spacing = 6
            inner.translatesAutoresizingMaskIntoConstraints = false
            inner.addArrangedSubview(header)

            for (ii, item) in cat.items.prefix(25).enumerated() {
                let row = NSStackView()
                row.orientation = .horizontal
                row.spacing = 8
                let cb = NSButton(checkboxWithTitle: "\(item.name)  (\(MBConstants.formatSize(item.size)))", target: self, action: #selector(toggleJunkItem(_:)))
                cb.state = item.selected ? .on : .off
                cb.tag = ci * 10000 + ii
                cb.font = NSFont.systemFont(ofSize: 12)
                row.addArrangedSubview(cb)
                inner.addArrangedSubview(row)
            }
            if cat.items.count > 25 {
                inner.addArrangedSubview(UIFactory.label("… and \(cat.items.count - 25) more items in this category", size: 11, color: MBTheme.muted))
            }
            card.addSubview(inner)
            NSLayoutConstraint.activate([
                inner.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
                inner.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
                inner.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
                inner.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12)
            ])
            listStack.addArrangedSubview(card)
            card.widthAnchor.constraint(equalTo: listStack.widthAnchor).isActive = true
        }
        updateFooter()
    }

    @objc private func toggleJunkItem(_ sender: NSButton) {
        let ci = sender.tag / 10000
        let ii = sender.tag % 10000
        if ci < categories.count && ii < categories[ci].items.count {
            categories[ci].items[ii].selected = (sender.state == .on)
        }
        updateFooter()
    }

    private func updateFooter() {
        let sel = categories.flatMap { $0.items.filter { $0.selected } }
        let bytes = sel.reduce(Int64(0)) { $0 + $1.size }
        footerLbl.stringValue = "\(sel.count) item(s) selected (\(MBConstants.formatSize(bytes)))"
        cleanBtn.isEnabled = !sel.isEmpty
    }

    @objc private func runClean() {
        let paths = categories.flatMap { $0.items.filter { $0.selected }.map { $0.path } }
        guard !paths.isEmpty else { return }
        guard UIFactory.confirm(title: "Clean Selected System Junk?", message: "Move \(paths.count) item(s) to Trash?", confirmTitle: "Clean") else { return }

        cleanBtn.isEnabled = false
        spinner.startAnimation(nil)
        let safeTrash = AppStore.shared.getSettings().safeTrash
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let res = SystemEngine.safeRemoveItems(paths: paths, module: "System Junk", store: AppStore.shared, permanent: !safeTrash)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.spinner.stopAnimation(nil)
                self.coordinator?.refreshSidebarReclaimed()
                self.coordinator?.showToast("Cleaned \(res.succeededCount) items (\(MBConstants.formatSize(res.reclaimedBytes))).")
                self.runScan()
            }
        }
    }
}

// MARK: - 3. VIRUS & MALWARE SCAN VIEW

final class SecurityView: NSView {
    weak var coordinator: ModuleCoordinator?
    private let pathField = NSTextField()
    private lazy var browseBtn = StyledButton(title: "Browse…", style: .secondary, target: self, action: #selector(browseFolder))
    private lazy var scanBtn = StyledButton(title: "Scan", style: .primary, target: self, action: #selector(runScan))
    private lazy var removeBtn = StyledButton(title: "Remove Threats", style: .danger, target: self, action: #selector(removeThreats))
    private let (scrollView, listStack) = UIFactory.makeScrollList()
    private let footerLbl = UIFactory.label("Ready to scan · Virus DB \(MBConstants.virusDBVersion)", size: 12, color: MBTheme.muted)
    private let spinner = NSProgressIndicator()

    private var threats: [ThreatItem] = []

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupUI()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func setupUI() {
        wantsLayer = true
        layer?.backgroundColor = MBTheme.mainBg.cgColor

        let title = UIFactory.label("Virus & Malware Scan", size: 21, weight: .bold)
        let sub = UIFactory.label("Detect adware, malicious LaunchAgents, EICAR signatures & dropper scripts · DB \(MBConstants.virusDBVersion)", size: 12.5, color: MBTheme.muted)

        pathField.placeholderString = "Optional custom folder path (leave blank for standard macOS security scan)"
        pathField.bezelStyle = .roundedBezel
        pathField.font = NSFont.systemFont(ofSize: 12.5)

        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        removeBtn.isEnabled = false

        let bar = CardView()
        for v in [pathField, browseBtn, scanBtn, spinner] {
            v.translatesAutoresizingMaskIntoConstraints = false
            bar.addSubview(v)
        }

        let footer = CardView(bg: .white, borderColor: MBTheme.border, radius: 0)
        for v in [footerLbl, removeBtn] {
            v.translatesAutoresizingMaskIntoConstraints = false
            footer.addSubview(v)
        }

        for v in [title, sub, bar, scrollView, footer] {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
        }

        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: topAnchor, constant: 22),
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            sub.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 4),
            sub.leadingAnchor.constraint(equalTo: title.leadingAnchor),

            bar.topAnchor.constraint(equalTo: sub.bottomAnchor, constant: 14),
            bar.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            bar.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -24),
            bar.heightAnchor.constraint(equalToConstant: 52),

            pathField.leadingAnchor.constraint(equalTo: bar.leadingAnchor, constant: 12),
            pathField.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            pathField.trailingAnchor.constraint(equalTo: browseBtn.leadingAnchor, constant: -8),

            browseBtn.trailingAnchor.constraint(equalTo: scanBtn.leadingAnchor, constant: -8),
            browseBtn.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            browseBtn.widthAnchor.constraint(equalToConstant: 86),
            browseBtn.heightAnchor.constraint(equalToConstant: 30),

            scanBtn.trailingAnchor.constraint(equalTo: bar.trailingAnchor, constant: -12),
            scanBtn.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            scanBtn.widthAnchor.constraint(equalToConstant: 88),
            scanBtn.heightAnchor.constraint(equalToConstant: 30),

            spinner.trailingAnchor.constraint(equalTo: browseBtn.leadingAnchor, constant: -10),
            spinner.centerYAnchor.constraint(equalTo: bar.centerYAnchor),

            scrollView.topAnchor.constraint(equalTo: bar.bottomAnchor, constant: 12),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 22),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -22),
            scrollView.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -8),

            footer.leadingAnchor.constraint(equalTo: leadingAnchor),
            footer.trailingAnchor.constraint(equalTo: trailingAnchor),
            footer.bottomAnchor.constraint(equalTo: bottomAnchor),
            footer.heightAnchor.constraint(equalToConstant: 52),

            footerLbl.leadingAnchor.constraint(equalTo: footer.leadingAnchor, constant: 24),
            footerLbl.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            removeBtn.trailingAnchor.constraint(equalTo: footer.trailingAnchor, constant: -24),
            removeBtn.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            removeBtn.widthAnchor.constraint(equalToConstant: 140),
            removeBtn.heightAnchor.constraint(equalToConstant: 32)
        ])
    }

    @objc private func browseFolder() {
        if let p = UIFactory.browseFolder(title: "Select Folder to Scan for Malware") {
            pathField.stringValue = p
        }
    }

    @objc func runScan() {
        scanBtn.isEnabled = false
        removeBtn.isEnabled = false
        spinner.startAnimation(nil)
        footerLbl.stringValue = "Scanning for adware, malware, and suspicious scripts…"
        let custom = pathField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let paths: [String]? = custom.isEmpty ? nil : [custom]
        let ign = AppStore.shared.getIgnoreSet()

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let res = SystemEngine.scanMalwareAndVirus(scanPaths: paths, ignoreSet: ign)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.spinner.stopAnimation(nil)
                self.scanBtn.isEnabled = true
                self.threats = res.threats
                self.footerLbl.stringValue = "Scanned \(res.scannedFiles) files · \(res.threatCount) threat(s) found · Status: \(res.status)"
                self.rebuildList()
            }
        }
    }

    private func rebuildList() {
        for v in listStack.arrangedSubviews { listStack.removeArrangedSubview(v); v.removeFromSuperview() }
        if threats.isEmpty {
            let safe = CardView(bg: MBTheme.goodBg, borderColor: MBTheme.good.withAlphaComponent(0.35))
            let lbl = UIFactory.label("✓ No threats detected. Your Mac is safe.", size: 13.5, weight: .semibold, color: MBTheme.good)
            lbl.translatesAutoresizingMaskIntoConstraints = false
            safe.addSubview(lbl)
            NSLayoutConstraint.activate([
                lbl.topAnchor.constraint(equalTo: safe.topAnchor, constant: 16),
                lbl.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 16),
                lbl.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -16)
            ])
            listStack.addArrangedSubview(safe)
            safe.widthAnchor.constraint(equalTo: listStack.widthAnchor).isActive = true
            removeBtn.isEnabled = false
            return
        }

        for (i, t) in threats.enumerated() {
            let card = CardView(bg: MBTheme.dangerBg, borderColor: MBTheme.danger.withAlphaComponent(0.35))
            let cb = NSButton(checkboxWithTitle: "[\(t.severity)] \(t.threatName) — \(t.name) (\(MBConstants.formatSize(t.size)))", target: self, action: #selector(toggleThreat(_:)))
            cb.state = t.selected ? .on : .off
            cb.tag = i
            cb.font = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
            let pathLbl = UIFactory.label(t.path, size: 11, color: MBTheme.muted)
            let st = NSStackView(views: [cb, pathLbl])
            st.orientation = .vertical
            st.alignment = .leading
            st.spacing = 4
            st.translatesAutoresizingMaskIntoConstraints = false
            card.addSubview(st)
            NSLayoutConstraint.activate([
                st.topAnchor.constraint(equalTo: card.topAnchor, constant: 10),
                st.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
                st.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
                st.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -10)
            ])
            listStack.addArrangedSubview(card)
            card.widthAnchor.constraint(equalTo: listStack.widthAnchor).isActive = true
        }
        removeBtn.isEnabled = threats.contains { $0.selected }
    }

    @objc private func toggleThreat(_ sender: NSButton) {
        if sender.tag < threats.count {
            threats[sender.tag].selected = (sender.state == .on)
        }
        removeBtn.isEnabled = threats.contains { $0.selected }
    }

    @objc private func removeThreats() {
        let paths = threats.filter { $0.selected }.map { $0.path }
        guard !paths.isEmpty else { return }
        guard UIFactory.confirm(title: "Remove Selected Threats?", message: "Move \(paths.count) detected threat(s) to Trash?", confirmTitle: "Remove", destructive: true) else { return }
        let safeTrash = AppStore.shared.getSettings().safeTrash
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let res = SystemEngine.safeRemoveItems(paths: paths, module: "Virus & Malware", store: AppStore.shared, permanent: !safeTrash)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.coordinator?.refreshSidebarReclaimed()
                self.coordinator?.showToast("Removed \(res.succeededCount) threat(s).")
                self.runScan()
            }
        }
    }
}

// MARK: - 4. TURBO BOOST VIEW

final class TurboBoostView: NSView {
    weak var coordinator: ModuleCoordinator?
    private let (scrollView, listStack) = UIFactory.makeScrollList()
    private lazy var checkBtn = StyledButton(title: "Check", style: .secondary, target: self, action: #selector(runCheck))
    private lazy var boostBtn = StyledButton(title: "Boost", style: .primary, target: self, action: #selector(runBoost))
    private let footerLbl = UIFactory.label("Ready to boost", size: 12, color: MBTheme.muted)
    private let spinner = NSProgressIndicator()
    private var tasks: [TurboTask] = []

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupUI()
        runCheck()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func setupUI() {
        wantsLayer = true
        layer?.backgroundColor = MBTheme.mainBg.cgColor
        let title = UIFactory.label("Turbo Boost", size: 21, weight: .bold)
        let sub = UIFactory.label("Optimize DNS resolver, LaunchServices, third-party app caches, and temporary buffers.", size: 12.5, color: MBTheme.muted)
        spinner.style = .spinning; spinner.controlSize = .small; spinner.isDisplayedWhenStopped = false
        boostBtn.isEnabled = false

        let footer = CardView(bg: .white, borderColor: MBTheme.border, radius: 0)
        for v in [footerLbl, boostBtn] { v.translatesAutoresizingMaskIntoConstraints = false; footer.addSubview(v) }
        for v in [title, sub, checkBtn, spinner, scrollView, footer] { v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v) }

        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: topAnchor, constant: 22),
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            sub.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 4),
            sub.leadingAnchor.constraint(equalTo: title.leadingAnchor),

            checkBtn.centerYAnchor.constraint(equalTo: title.centerYAnchor, constant: 6),
            checkBtn.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -24),
            checkBtn.widthAnchor.constraint(equalToConstant: 96),
            checkBtn.heightAnchor.constraint(equalToConstant: 32),

            spinner.centerYAnchor.constraint(equalTo: checkBtn.centerYAnchor),
            spinner.trailingAnchor.constraint(equalTo: checkBtn.leadingAnchor, constant: -10),

            scrollView.topAnchor.constraint(equalTo: sub.bottomAnchor, constant: 16),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 22),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -22),
            scrollView.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -8),

            footer.leadingAnchor.constraint(equalTo: leadingAnchor),
            footer.trailingAnchor.constraint(equalTo: trailingAnchor),
            footer.bottomAnchor.constraint(equalTo: bottomAnchor),
            footer.heightAnchor.constraint(equalToConstant: 52),

            footerLbl.leadingAnchor.constraint(equalTo: footer.leadingAnchor, constant: 24),
            footerLbl.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            boostBtn.trailingAnchor.constraint(equalTo: footer.trailingAnchor, constant: -24),
            boostBtn.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            boostBtn.widthAnchor.constraint(equalToConstant: 110),
            boostBtn.heightAnchor.constraint(equalToConstant: 32)
        ])
    }

    @objc func runCheck() {
        checkBtn.isEnabled = false
        spinner.startAnimation(nil)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let res = SystemEngine.scanTurboBoost()
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.spinner.stopAnimation(nil)
                self.checkBtn.isEnabled = true
                self.tasks = res.tasks
                self.rebuildList()
            }
        }
    }

    private func rebuildList() {
        for v in listStack.arrangedSubviews { listStack.removeArrangedSubview(v); v.removeFromSuperview() }
        for (i, t) in tasks.enumerated() {
            let card = CardView()
            let cb = NSButton(checkboxWithTitle: "\(t.title)  [\(t.impact) Impact]", target: self, action: #selector(toggleTask(_:)))
            cb.state = t.selected ? .on : .off
            cb.tag = i
            cb.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
            let desc = UIFactory.label(t.description, size: 12, color: MBTheme.muted)
            let st = NSStackView(views: [cb, desc])
            st.orientation = .vertical; st.alignment = .leading; st.spacing = 4
            st.translatesAutoresizingMaskIntoConstraints = false
            card.addSubview(st)
            NSLayoutConstraint.activate([
                st.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
                st.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
                st.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
                st.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -12)
            ])
            listStack.addArrangedSubview(card)
            card.widthAnchor.constraint(equalTo: listStack.widthAnchor).isActive = true
        }
        let selCount = tasks.filter { $0.selected }.count
        footerLbl.stringValue = "\(selCount) optimization task(s) selected"
        boostBtn.isEnabled = selCount > 0
    }

    @objc private func toggleTask(_ sender: NSButton) {
        if sender.tag < tasks.count { tasks[sender.tag].selected = (sender.state == .on) }
        let selCount = tasks.filter { $0.selected }.count
        footerLbl.stringValue = "\(selCount) optimization task(s) selected"
        boostBtn.isEnabled = selCount > 0
    }

    @objc private func runBoost() {
        let ids = tasks.filter { $0.selected }.map { $0.id }
        guard !ids.isEmpty else { return }
        boostBtn.isEnabled = false
        spinner.startAnimation(nil)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let res = SystemEngine.runTurboBoost(taskIds: ids)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.spinner.stopAnimation(nil)
                self.boostBtn.isEnabled = true
                self.footerLbl.stringValue = res.message
                self.coordinator?.showToast(res.message)
            }
        }
    }
}

// MARK: - 5. MEMORY CLEAN VIEW

final class MemoryCleanView: NSView {
    weak var coordinator: ModuleCoordinator?
    private let donut = DonutChartView()
    private let totalLbl = UIFactory.label("—", size: 16, weight: .bold)
    private let usedLbl = UIFactory.label("—", size: 16, weight: .bold)
    private let freeLbl = UIFactory.label("—", size: 16, weight: .bold, color: MBTheme.good)
    private let cleanableLbl = UIFactory.label("—", size: 16, weight: .bold, color: MBTheme.accent)
    private let (scrollView, procStack) = UIFactory.makeScrollList()
    private lazy var refreshBtn = StyledButton(title: "Refresh", style: .secondary, target: self, action: #selector(refreshMemory))
    private lazy var cleanBtn = StyledButton(title: "Clean Memory", style: .primary, target: self, action: #selector(cleanMemory))
    private let footerLbl = UIFactory.label("Live system memory monitor", size: 12, color: MBTheme.muted)
    private let spinner = NSProgressIndicator()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupUI()
        refreshMemory()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func setupUI() {
        wantsLayer = true
        layer?.backgroundColor = MBTheme.mainBg.cgColor
        let title = UIFactory.label("Memory Clean", size: 21, weight: .bold)
        let sub = UIFactory.label("Rearrange memory usage for a smoother experience.", size: 12.5, color: MBTheme.muted)
        spinner.style = .spinning; spinner.controlSize = .small; spinner.isDisplayedWhenStopped = false

        let hero = CardView()
        donut.translatesAutoresizingMaskIntoConstraints = false
        let kpiGrid = NSGridView(views: [
            [makeKPI("Total RAM", totalLbl), makeKPI("Used", usedLbl)],
            [makeKPI("Available / Free", freeLbl), makeKPI("Can Be Cleaned", cleanableLbl)]
        ])
        kpiGrid.rowSpacing = 12
        kpiGrid.columnSpacing = 12
        kpiGrid.translatesAutoresizingMaskIntoConstraints = false
        hero.addSubview(donut)
        hero.addSubview(kpiGrid)

        NSLayoutConstraint.activate([
            donut.leadingAnchor.constraint(equalTo: hero.leadingAnchor, constant: 22),
            donut.centerYAnchor.constraint(equalTo: hero.centerYAnchor),
            donut.widthAnchor.constraint(equalToConstant: 148),
            donut.heightAnchor.constraint(equalToConstant: 148),

            kpiGrid.leadingAnchor.constraint(equalTo: donut.trailingAnchor, constant: 24),
            kpiGrid.trailingAnchor.constraint(equalTo: hero.trailingAnchor, constant: -20),
            kpiGrid.centerYAnchor.constraint(equalTo: hero.centerYAnchor)
        ])

        let procTitle = UIFactory.label("Top Memory-Consuming Processes", size: 13.5, weight: .bold)
        let footer = CardView(bg: .white, borderColor: MBTheme.border, radius: 0)
        for v in [footerLbl, cleanBtn] { v.translatesAutoresizingMaskIntoConstraints = false; footer.addSubview(v) }
        for v in [title, sub, refreshBtn, spinner, hero, procTitle, scrollView, footer] { v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v) }

        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: topAnchor, constant: 22),
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            sub.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 4),
            sub.leadingAnchor.constraint(equalTo: title.leadingAnchor),

            refreshBtn.centerYAnchor.constraint(equalTo: title.centerYAnchor, constant: 6),
            refreshBtn.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -24),
            refreshBtn.widthAnchor.constraint(equalToConstant: 96),
            refreshBtn.heightAnchor.constraint(equalToConstant: 32),

            spinner.centerYAnchor.constraint(equalTo: refreshBtn.centerYAnchor),
            spinner.trailingAnchor.constraint(equalTo: refreshBtn.leadingAnchor, constant: -10),

            hero.topAnchor.constraint(equalTo: sub.bottomAnchor, constant: 14),
            hero.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            hero.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -24),
            hero.heightAnchor.constraint(equalToConstant: 174),

            procTitle.topAnchor.constraint(equalTo: hero.bottomAnchor, constant: 16),
            procTitle.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),

            scrollView.topAnchor.constraint(equalTo: procTitle.bottomAnchor, constant: 8),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 22),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -22),
            scrollView.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -8),

            footer.leadingAnchor.constraint(equalTo: leadingAnchor),
            footer.trailingAnchor.constraint(equalTo: trailingAnchor),
            footer.bottomAnchor.constraint(equalTo: bottomAnchor),
            footer.heightAnchor.constraint(equalToConstant: 52),

            footerLbl.leadingAnchor.constraint(equalTo: footer.leadingAnchor, constant: 24),
            footerLbl.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            cleanBtn.trailingAnchor.constraint(equalTo: footer.trailingAnchor, constant: -24),
            cleanBtn.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            cleanBtn.widthAnchor.constraint(equalToConstant: 130),
            cleanBtn.heightAnchor.constraint(equalToConstant: 32)
        ])
    }

    private func makeKPI(_ label: String, _ val: NSTextField) -> NSView {
        let box = CardView(bg: MBTheme.sidebarBg, borderColor: MBTheme.border, radius: 10)
        let cap = UIFactory.label(label, size: 11, weight: .semibold, color: MBTheme.muted)
        let st = NSStackView(views: [cap, val])
        st.orientation = .vertical; st.alignment = .leading; st.spacing = 3
        st.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(st)
        NSLayoutConstraint.activate([
            st.topAnchor.constraint(equalTo: box.topAnchor, constant: 10),
            st.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 12),
            st.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -12),
            st.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -10)
        ])
        return box
    }

    @objc func refreshMemory() {
        spinner.startAnimation(nil)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let st = SystemEngine.getMemoryStatus()
            DispatchQueue.main.async {
                self?.spinner.stopAnimation(nil)
                self?.applyStatus(st)
            }
        }
    }

    @objc private func cleanMemory() {
        cleanBtn.isEnabled = false
        spinner.startAnimation(nil)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let res = SystemEngine.cleanMemory()
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.spinner.stopAnimation(nil)
                self.cleanBtn.isEnabled = true
                self.applyStatus(res.status)
                self.footerLbl.stringValue = res.message
                self.coordinator?.showToast(res.message)
            }
        }
    }

    private func applyStatus(_ st: MemoryStatus) {
        donut.percent = st.usedPercent
        totalLbl.stringValue = MBConstants.formatSize(st.totalBytes)
        usedLbl.stringValue = MBConstants.formatSize(st.usedBytes)
        freeLbl.stringValue = MBConstants.formatSize(st.freeBytes)
        cleanableLbl.stringValue = MBConstants.formatSize(st.cleanableBytes)

        for v in procStack.arrangedSubviews { procStack.removeArrangedSubview(v); v.removeFromSuperview() }
        for p in st.processes {
            let row = CardView(radius: 8)
            let nameLbl = UIFactory.label("\(p.name)  (PID \(p.pid))", size: 12.5, weight: .medium)
            let memLbl = UIFactory.label(MBConstants.formatSize(p.rssBytes), size: 12.5, weight: .bold, color: MBTheme.accent)
            memLbl.alignment = .right
            for v in [nameLbl, memLbl] { v.translatesAutoresizingMaskIntoConstraints = false; row.addSubview(v) }
            NSLayoutConstraint.activate([
                row.heightAnchor.constraint(equalToConstant: 36),
                nameLbl.leadingAnchor.constraint(equalTo: row.leadingAnchor, constant: 12),
                nameLbl.centerYAnchor.constraint(equalTo: row.centerYAnchor),
                memLbl.trailingAnchor.constraint(equalTo: row.trailingAnchor, constant: -12),
                memLbl.centerYAnchor.constraint(equalTo: row.centerYAnchor)
            ])
            procStack.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: procStack.widthAnchor).isActive = true
        }
    }
}

// MARK: - 6. STARTUP OPTIMIZATION VIEW

final class StartupView: NSView {
    weak var coordinator: ModuleCoordinator?
    private let (scrollView, listStack) = UIFactory.makeScrollList()
    private lazy var refreshBtn = StyledButton(title: "Refresh", style: .primary, target: self, action: #selector(refreshItems))
    private let spinner = NSProgressIndicator()
    private var items: [StartupItem] = []

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupUI()
        refreshItems()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func setupUI() {
        wantsLayer = true
        layer?.backgroundColor = MBTheme.mainBg.cgColor
        let title = UIFactory.label("Startup Optimization", size: 21, weight: .bold)
        let sub = UIFactory.label("Manage macOS LaunchAgents and LaunchDaemons to speed up Mac boot time.", size: 12.5, color: MBTheme.muted)
        spinner.style = .spinning; spinner.controlSize = .small; spinner.isDisplayedWhenStopped = false

        for v in [title, sub, refreshBtn, spinner, scrollView] { v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v) }
        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: topAnchor, constant: 22),
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            sub.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 4),
            sub.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            refreshBtn.centerYAnchor.constraint(equalTo: title.centerYAnchor, constant: 6),
            refreshBtn.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -24),
            refreshBtn.widthAnchor.constraint(equalToConstant: 96),
            refreshBtn.heightAnchor.constraint(equalToConstant: 32),
            spinner.centerYAnchor.constraint(equalTo: refreshBtn.centerYAnchor),
            spinner.trailingAnchor.constraint(equalTo: refreshBtn.leadingAnchor, constant: -10),
            scrollView.topAnchor.constraint(equalTo: sub.bottomAnchor, constant: 16),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 22),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -22),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16)
        ])
    }

    @objc func refreshItems() {
        spinner.startAnimation(nil)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let list = SystemEngine.scanStartupItems()
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.spinner.stopAnimation(nil)
                self.items = list
                self.rebuildList()
            }
        }
    }

    private func rebuildList() {
        for v in listStack.arrangedSubviews { listStack.removeArrangedSubview(v); v.removeFromSuperview() }
        if items.isEmpty {
            listStack.addArrangedSubview(UIFactory.label("No third-party LaunchAgents or LaunchDaemons found.", size: 13, color: MBTheme.muted))
            return
        }
        for (i, item) in items.enumerated() {
            let card = CardView(radius: 10)
            let lbl = UIFactory.label(item.label, size: 13, weight: .semibold)
            let sub = UIFactory.label("\(item.scope) · \(item.program.isEmpty ? item.path : item.program)", size: 11, color: MBTheme.muted)
            let btn = StyledButton(title: item.enabled ? "Disable" : "Enable", style: item.enabled ? .secondary : .success, target: self, action: #selector(toggleClicked(_:)))
            btn.tag = i
            btn.isEnabled = item.writable

            for v in [lbl, sub, btn] { v.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(v) }
            NSLayoutConstraint.activate([
                card.heightAnchor.constraint(equalToConstant: 56),
                lbl.topAnchor.constraint(equalTo: card.topAnchor, constant: 10),
                lbl.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
                lbl.trailingAnchor.constraint(lessThanOrEqualTo: btn.leadingAnchor, constant: -12),
                sub.topAnchor.constraint(equalTo: lbl.bottomAnchor, constant: 3),
                sub.leadingAnchor.constraint(equalTo: lbl.leadingAnchor),
                sub.trailingAnchor.constraint(lessThanOrEqualTo: btn.leadingAnchor, constant: -12),
                btn.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
                btn.centerYAnchor.constraint(equalTo: card.centerYAnchor),
                btn.widthAnchor.constraint(equalToConstant: 82),
                btn.heightAnchor.constraint(equalToConstant: 28)
            ])
            listStack.addArrangedSubview(card)
            card.widthAnchor.constraint(equalTo: listStack.widthAnchor).isActive = true
        }
    }

    @objc private func toggleClicked(_ sender: NSButton) {
        guard sender.tag < items.count else { return }
        let it = items[sender.tag]
        let res = SystemEngine.toggleStartupItem(path: it.path, enable: !it.enabled)
        if res.ok {
            coordinator?.showToast("\(it.label) \(it.enabled ? "disabled" : "enabled").")
            refreshItems()
        } else {
            UIFactory.infoAlert(title: "Cannot Toggle Startup Item", message: res.error ?? "Permission denied.")
        }
    }
}
