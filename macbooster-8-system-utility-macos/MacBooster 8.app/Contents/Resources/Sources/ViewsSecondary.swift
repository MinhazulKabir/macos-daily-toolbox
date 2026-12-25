import Foundation
import AppKit

// MARK: - 7. PRIVACY PROTECTION VIEW

final class PrivacyView: NSView {
    weak var coordinator: ModuleCoordinator?
    private let (scrollView, listStack) = UIFactory.makeScrollList()
    private lazy var scanBtn = StyledButton(title: "Scan", style: .primary, target: self, action: #selector(runScan))
    private lazy var cleanBtn = StyledButton(title: "Clean Selected", style: .primary, target: self, action: #selector(runClean))
    private let firewallBanner = CardView(bg: MBTheme.sidebarBg)
    private let firewallLbl = UIFactory.label("Click Scan to check browser traces, recent lists, and macOS Firewall status.", size: 12.5, color: MBTheme.muted)
    private let footerLbl = UIFactory.label("0 items selected", size: 12, color: MBTheme.muted)
    private let spinner = NSProgressIndicator()
    private var groups: [PrivacyGroup] = []

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupUI()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func setupUI() {
        wantsLayer = true
        layer?.backgroundColor = MBTheme.mainBg.cgColor
        let title = UIFactory.label("Privacy Protection", size: 21, weight: .bold)
        let sub = UIFactory.label("Clear Safari, Chrome, Recent Item Lists, App Traces & verify macOS Firewall status.", size: 12.5, color: MBTheme.muted)
        spinner.style = .spinning; spinner.controlSize = .small; spinner.isDisplayedWhenStopped = false
        cleanBtn.isEnabled = false

        firewallLbl.translatesAutoresizingMaskIntoConstraints = false
        firewallBanner.addSubview(firewallLbl)
        NSLayoutConstraint.activate([
            firewallLbl.leadingAnchor.constraint(equalTo: firewallBanner.leadingAnchor, constant: 14),
            firewallLbl.trailingAnchor.constraint(equalTo: firewallBanner.trailingAnchor, constant: -14),
            firewallLbl.centerYAnchor.constraint(equalTo: firewallBanner.centerYAnchor)
        ])

        let footer = CardView(bg: .white, borderColor: MBTheme.border, radius: 0)
        for v in [footerLbl, cleanBtn] { v.translatesAutoresizingMaskIntoConstraints = false; footer.addSubview(v) }
        for v in [title, sub, scanBtn, spinner, firewallBanner, scrollView, footer] { v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v) }

        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: topAnchor, constant: 22),
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            sub.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 4),
            sub.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            scanBtn.centerYAnchor.constraint(equalTo: title.centerYAnchor, constant: 6),
            scanBtn.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -24),
            scanBtn.widthAnchor.constraint(equalToConstant: 96),
            scanBtn.heightAnchor.constraint(equalToConstant: 32),
            spinner.centerYAnchor.constraint(equalTo: scanBtn.centerYAnchor),
            spinner.trailingAnchor.constraint(equalTo: scanBtn.leadingAnchor, constant: -10),

            firewallBanner.topAnchor.constraint(equalTo: sub.bottomAnchor, constant: 14),
            firewallBanner.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            firewallBanner.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -24),
            firewallBanner.heightAnchor.constraint(equalToConstant: 40),

            scrollView.topAnchor.constraint(equalTo: firewallBanner.bottomAnchor, constant: 12),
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
        spinner.startAnimation(nil)
        let ign = AppStore.shared.getIgnoreSet()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let res = SystemEngine.scanPrivacy(ignoreSet: ign)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.spinner.stopAnimation(nil)
                self.scanBtn.isEnabled = true
                self.groups = res.groups
                if let fw = res.firewallEnabled {
                    self.firewallLbl.stringValue = fw
                        ? "✓ macOS Application Firewall is ENABLED · Found \(res.totalItems) trace(s) (\(MBConstants.formatSize(res.totalBytes)))"
                        : "⚠ macOS Application Firewall is OFF · Found \(res.totalItems) trace(s) (\(MBConstants.formatSize(res.totalBytes)))"
                    self.firewallLbl.textColor = fw ? MBTheme.good : MBTheme.warn
                } else {
                    self.firewallLbl.stringValue = "Found \(res.totalItems) privacy trace(s) (\(MBConstants.formatSize(res.totalBytes)))"
                    self.firewallLbl.textColor = MBTheme.text
                }
                self.rebuildList()
            }
        }
    }

    private func rebuildList() {
        for v in listStack.arrangedSubviews { listStack.removeArrangedSubview(v); v.removeFromSuperview() }
        for (gi, g) in groups.enumerated() where !g.items.isEmpty {
            let card = CardView()
            let inner = NSStackView()
            inner.orientation = .vertical; inner.alignment = .leading; inner.spacing = 6
            inner.translatesAutoresizingMaskIntoConstraints = false
            inner.addArrangedSubview(UIFactory.label("\(g.title) — \(MBConstants.formatSize(g.size))", size: 13, weight: .bold))
            inner.addArrangedSubview(UIFactory.label(g.description, size: 11.5, color: MBTheme.muted))
            for (ii, it) in g.items.enumerated() {
                let cb = NSButton(checkboxWithTitle: "\(it.label) (\(MBConstants.formatSize(it.size)))", target: self, action: #selector(togglePrivacy(_:)))
                cb.state = it.selected ? .on : .off
                cb.tag = gi * 1000 + ii
                inner.addArrangedSubview(cb)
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

    @objc private func togglePrivacy(_ sender: NSButton) {
        let gi = sender.tag / 1000
        let ii = sender.tag % 1000
        if gi < groups.count && ii < groups[gi].items.count {
            groups[gi].items[ii].selected = (sender.state == .on)
        }
        updateFooter()
    }

    private func updateFooter() {
        let sel = groups.flatMap { $0.items.filter { $0.selected } }
        let bytes = sel.reduce(Int64(0)) { $0 + $1.size }
        footerLbl.stringValue = "\(sel.count) item(s) selected (\(MBConstants.formatSize(bytes)))"
        cleanBtn.isEnabled = !sel.isEmpty
    }

    @objc private func runClean() {
        let paths = groups.flatMap { $0.items.filter { $0.selected }.map { $0.path } }
        guard !paths.isEmpty else { return }
        guard UIFactory.confirm(title: "Clean Privacy Traces?", message: "Move \(paths.count) selected privacy trace(s) to Trash?", confirmTitle: "Clean") else { return }
        let safeTrash = AppStore.shared.getSettings().safeTrash
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let res = SystemEngine.safeRemoveItems(paths: paths, module: "Privacy Protection", store: AppStore.shared, permanent: !safeTrash)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.coordinator?.refreshSidebarReclaimed()
                self.coordinator?.showToast("Cleaned \(res.succeededCount) privacy trace(s).")
                self.runScan()
            }
        }
    }
}

// MARK: - 8. UNINSTALLER VIEW

final class UninstallerView: NSView, NSSearchFieldDelegate {
    weak var coordinator: ModuleCoordinator?
    private let searchField = NSSearchField()
    private lazy var scanBtn = StyledButton(title: "Scan Apps", style: .primary, target: self, action: #selector(runScan))
    private let (scrollView, listStack) = UIFactory.makeScrollList()
    private let spinner = NSProgressIndicator()
    private var allApps: [InstalledAppInfo] = []

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupUI()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func setupUI() {
        wantsLayer = true
        layer?.backgroundColor = MBTheme.mainBg.cgColor
        let title = UIFactory.label("Uninstaller", size: 21, weight: .bold)
        let sub = UIFactory.label("Remove unwanted apps together with all associated caches, preferences, and leftovers.", size: 12.5, color: MBTheme.muted)
        searchField.placeholderString = "Filter applications…"
        searchField.delegate = self
        spinner.style = .spinning; spinner.controlSize = .small; spinner.isDisplayedWhenStopped = false

        for v in [title, sub, searchField, scanBtn, spinner, scrollView] { v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v) }
        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: topAnchor, constant: 22),
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            sub.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 4),
            sub.leadingAnchor.constraint(equalTo: title.leadingAnchor),

            scanBtn.centerYAnchor.constraint(equalTo: title.centerYAnchor, constant: 6),
            scanBtn.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -24),
            scanBtn.widthAnchor.constraint(equalToConstant: 100),
            scanBtn.heightAnchor.constraint(equalToConstant: 32),

            searchField.centerYAnchor.constraint(equalTo: scanBtn.centerYAnchor),
            searchField.trailingAnchor.constraint(equalTo: scanBtn.leadingAnchor, constant: -10),
            searchField.widthAnchor.constraint(equalToConstant: 200),

            spinner.centerYAnchor.constraint(equalTo: scanBtn.centerYAnchor),
            spinner.trailingAnchor.constraint(equalTo: searchField.leadingAnchor, constant: -10),

            scrollView.topAnchor.constraint(equalTo: sub.bottomAnchor, constant: 16),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 22),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -22),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16)
        ])
    }

    func controlTextDidChange(_ obj: Notification) { rebuildList() }

    @objc func runScan() {
        scanBtn.isEnabled = false
        spinner.startAnimation(nil)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let apps = SystemEngine.scanUninstaller()
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.spinner.stopAnimation(nil)
                self.scanBtn.isEnabled = true
                self.allApps = apps
                self.rebuildList()
            }
        }
    }

    private func rebuildList() {
        for v in listStack.arrangedSubviews { listStack.removeArrangedSubview(v); v.removeFromSuperview() }
        let q = searchField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = q.isEmpty ? allApps : allApps.filter { $0.name.lowercased().contains(q) || $0.bundleId.lowercased().contains(q) }
        if filtered.isEmpty {
            listStack.addArrangedSubview(UIFactory.label(allApps.isEmpty ? "Click Scan Apps to inspect installed macOS applications." : "No matching applications.", size: 13, color: MBTheme.muted))
            return
        }
        for app in filtered {
            let idx = allApps.firstIndex(where: { $0.path == app.path }) ?? 0
            let card = CardView(radius: 10)
            let icon = NSImageView()
            icon.image = NSWorkspace.shared.icon(forFile: app.path)
            icon.imageScaling = .scaleProportionallyUpOrDown
            let nameLbl = UIFactory.label("\(app.name) \(app.version.isEmpty ? "" : "v\(app.version)")", size: 13, weight: .semibold)
            let subLbl = UIFactory.label("\(MBConstants.formatSize(app.totalSize)) total · \(app.associated.count) leftover file(s)", size: 11.5, color: MBTheme.muted)
            let remBtn = StyledButton(title: "Complete Removal", style: .danger, target: self, action: #selector(uninstallApp(_:)))
            remBtn.tag = idx

            for v in [icon, nameLbl, subLbl, remBtn] { v.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(v) }
            NSLayoutConstraint.activate([
                card.heightAnchor.constraint(equalToConstant: 58),
                icon.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
                icon.centerYAnchor.constraint(equalTo: card.centerYAnchor),
                icon.widthAnchor.constraint(equalToConstant: 36),
                icon.heightAnchor.constraint(equalToConstant: 36),
                nameLbl.topAnchor.constraint(equalTo: card.topAnchor, constant: 11),
                nameLbl.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 12),
                subLbl.topAnchor.constraint(equalTo: nameLbl.bottomAnchor, constant: 3),
                subLbl.leadingAnchor.constraint(equalTo: nameLbl.leadingAnchor),
                remBtn.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
                remBtn.centerYAnchor.constraint(equalTo: card.centerYAnchor),
                remBtn.widthAnchor.constraint(equalToConstant: 140),
                remBtn.heightAnchor.constraint(equalToConstant: 30)
            ])
            listStack.addArrangedSubview(card)
            card.widthAnchor.constraint(equalTo: listStack.widthAnchor).isActive = true
        }
    }

    @objc private func uninstallApp(_ sender: NSButton) {
        guard sender.tag < allApps.count else { return }
        let app = allApps[sender.tag]
        let paths = [app.path] + app.associated.map { $0.path }
        guard UIFactory.confirm(
            title: "Completely Remove \(app.name)?",
            message: "This will move \(app.name).app and \(app.associated.count) associated leftover item(s) (\(MBConstants.formatSize(app.totalSize))) to Trash.",
            confirmTitle: "Remove",
            destructive: true
        ) else { return }

        let safeTrash = AppStore.shared.getSettings().safeTrash
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let res = SystemEngine.safeRemoveItems(paths: paths, module: "Uninstaller", store: AppStore.shared, permanent: !safeTrash)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.coordinator?.refreshSidebarReclaimed()
                self.coordinator?.showToast("Removed \(app.name) (\(MBConstants.formatSize(res.reclaimedBytes))).")
                self.runScan()
            }
        }
    }
}

// MARK: - 9. LARGE & OLD FILES VIEW

final class LargeFilesView: NSView {
    weak var coordinator: ModuleCoordinator?
    private let pathField = NSTextField()
    private let minMBPopup = NSPopUpButton()
    private let minDaysPopup = NSPopUpButton()
    private lazy var browseBtn = StyledButton(title: "Browse…", style: .secondary, target: self, action: #selector(browseFolder))
    private lazy var scanBtn = StyledButton(title: "Scan", style: .primary, target: self, action: #selector(runScan))
    private lazy var removeBtn = StyledButton(title: "Remove", style: .danger, target: self, action: #selector(removeSelected))
    private let (scrollView, listStack) = UIFactory.makeScrollList()
    private let footerLbl = UIFactory.label("0 files selected", size: 12, color: MBTheme.muted)
    private let spinner = NSProgressIndicator()
    private var files: [LargeFileItem] = []

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupUI()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func setupUI() {
        wantsLayer = true
        layer?.backgroundColor = MBTheme.mainBg.cgColor
        let title = UIFactory.label("Large & Old Files", size: 21, weight: .bold)
        let sub = UIFactory.label("Find and remove large & old files you no longer need to free up space.", size: 12.5, color: MBTheme.muted)

        pathField.stringValue = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads").path
        pathField.bezelStyle = .roundedBezel
        minMBPopup.addItems(withTitles: [">= 10 MB", ">= 50 MB", ">= 100 MB", ">= 500 MB", "Any Size"])
        minMBPopup.selectItem(at: 1)
        minDaysPopup.addItems(withTitles: ["Any Age", "Older than 30d", "Older than 90d", "1 Year Ago"])
        minDaysPopup.selectItem(at: 0)
        spinner.style = .spinning; spinner.controlSize = .small; spinner.isDisplayedWhenStopped = false
        removeBtn.isEnabled = false

        let bar = CardView()
        for v in [pathField, browseBtn, minMBPopup, minDaysPopup, scanBtn, spinner] { v.translatesAutoresizingMaskIntoConstraints = false; bar.addSubview(v) }
        let footer = CardView(bg: .white, borderColor: MBTheme.border, radius: 0)
        for v in [footerLbl, removeBtn] { v.translatesAutoresizingMaskIntoConstraints = false; footer.addSubview(v) }
        for v in [title, sub, bar, scrollView, footer] { v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v) }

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

            browseBtn.trailingAnchor.constraint(equalTo: minMBPopup.leadingAnchor, constant: -8),
            browseBtn.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            browseBtn.widthAnchor.constraint(equalToConstant: 80),
            browseBtn.heightAnchor.constraint(equalToConstant: 30),

            minMBPopup.trailingAnchor.constraint(equalTo: minDaysPopup.leadingAnchor, constant: -6),
            minMBPopup.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            minMBPopup.widthAnchor.constraint(equalToConstant: 105),

            minDaysPopup.trailingAnchor.constraint(equalTo: scanBtn.leadingAnchor, constant: -8),
            minDaysPopup.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            minDaysPopup.widthAnchor.constraint(equalToConstant: 120),

            scanBtn.trailingAnchor.constraint(equalTo: bar.trailingAnchor, constant: -12),
            scanBtn.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            scanBtn.widthAnchor.constraint(equalToConstant: 80),
            scanBtn.heightAnchor.constraint(equalToConstant: 30),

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
            removeBtn.widthAnchor.constraint(equalToConstant: 110),
            removeBtn.heightAnchor.constraint(equalToConstant: 32)
        ])
    }

    @objc private func browseFolder() {
        if let p = UIFactory.browseFolder(title: "Select Folder for Large & Old Files") { pathField.stringValue = p }
    }

    @objc func runScan() {
        let mbVals: [Double] = [10, 50, 100, 500, 0]
        let dayVals: [Int] = [0, 30, 90, 365]
        let minMB = mbVals[max(0, min(mbVals.count - 1, minMBPopup.indexOfSelectedItem))]
        let minDays = dayVals[max(0, min(dayVals.count - 1, minDaysPopup.indexOfSelectedItem))]
        let root = pathField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let target = root.isEmpty ? FileManager.default.homeDirectoryForCurrentUser.path : root
        let ign = AppStore.shared.getIgnoreSet()

        scanBtn.isEnabled = false
        spinner.startAnimation(nil)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let res = SystemEngine.scanLargeOldFiles(paths: [target], minMB: minMB, minDays: minDays, ignoreSet: ign)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.spinner.stopAnimation(nil)
                self.scanBtn.isEnabled = true
                self.files = res.files
                self.rebuildList()
                self.coordinator?.showToast("Scanned \(res.scannedFiles) files — found \(res.files.count) large/old file(s).")
            }
        }
    }

    private func rebuildList() {
        for v in listStack.arrangedSubviews { listStack.removeArrangedSubview(v); v.removeFromSuperview() }
        if files.isEmpty {
            listStack.addArrangedSubview(UIFactory.label("No files matched your size/age filter.", size: 13, color: MBTheme.muted))
            updateFooter()
            return
        }
        for (i, f) in files.prefix(120).enumerated() {
            let card = CardView(radius: 8)
            let cb = NSButton(checkboxWithTitle: "\(f.name)  [\(f.category)] — \(MBConstants.formatSize(f.size))", target: self, action: #selector(toggleFile(_:)))
            cb.state = f.selected ? .on : .off
            cb.tag = i
            cb.font = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
            let pathLbl = UIFactory.label(f.path, size: 11, color: MBTheme.muted)
            let revBtn = StyledButton(title: "Reveal", style: .secondary, target: self, action: #selector(revealFile(_:)))
            revBtn.tag = i

            for v in [cb, pathLbl, revBtn] { v.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(v) }
            NSLayoutConstraint.activate([
                card.heightAnchor.constraint(equalToConstant: 52),
                cb.topAnchor.constraint(equalTo: card.topAnchor, constant: 8),
                cb.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
                cb.trailingAnchor.constraint(lessThanOrEqualTo: revBtn.leadingAnchor, constant: -10),
                pathLbl.topAnchor.constraint(equalTo: cb.bottomAnchor, constant: 3),
                pathLbl.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 32),
                pathLbl.trailingAnchor.constraint(lessThanOrEqualTo: revBtn.leadingAnchor, constant: -10),
                revBtn.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
                revBtn.centerYAnchor.constraint(equalTo: card.centerYAnchor),
                revBtn.widthAnchor.constraint(equalToConstant: 70),
                revBtn.heightAnchor.constraint(equalToConstant: 26)
            ])
            listStack.addArrangedSubview(card)
            card.widthAnchor.constraint(equalTo: listStack.widthAnchor).isActive = true
        }
        updateFooter()
    }

    @objc private func toggleFile(_ sender: NSButton) {
        if sender.tag < files.count { files[sender.tag].selected = (sender.state == .on) }
        updateFooter()
    }
    @objc private func revealFile(_ sender: NSButton) {
        if sender.tag < files.count { UIFactory.revealInFinder(files[sender.tag].path) }
    }

    private func updateFooter() {
        let sel = files.filter { $0.selected }
        let bytes = sel.reduce(Int64(0)) { $0 + $1.size }
        footerLbl.stringValue = "\(sel.count) file(s) selected (\(MBConstants.formatSize(bytes)))"
        removeBtn.isEnabled = !sel.isEmpty
    }

    @objc private func removeSelected() {
        let paths = files.filter { $0.selected }.map { $0.path }
        guard !paths.isEmpty else { return }
        guard UIFactory.confirm(title: "Remove Selected Files?", message: "Move \(paths.count) selected file(s) to Trash?", confirmTitle: "Remove", destructive: true) else { return }
        let safeTrash = AppStore.shared.getSettings().safeTrash
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let res = SystemEngine.safeRemoveItems(paths: paths, module: "Large & Old Files", store: AppStore.shared, permanent: !safeTrash)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.coordinator?.refreshSidebarReclaimed()
                self.coordinator?.showToast("Removed \(res.succeededCount) file(s) (\(MBConstants.formatSize(res.reclaimedBytes))).")
                self.runScan()
            }
        }
    }
}

// MARK: - 10. DUPLICATE FINDER VIEW

final class DuplicatesView: NSView {
    weak var coordinator: ModuleCoordinator?
    private let pathField = NSTextField()
    private lazy var browseBtn = StyledButton(title: "Browse…", style: .secondary, target: self, action: #selector(browseFolder))
    private lazy var scanBtn = StyledButton(title: "Scan", style: .primary, target: self, action: #selector(runScan))
    private lazy var smartBtn = StyledButton(title: "Smart Select", style: .secondary, target: self, action: #selector(smartSelect))
    private lazy var removeBtn = StyledButton(title: "Remove", style: .danger, target: self, action: #selector(removeSelected))
    private let summaryLbl = UIFactory.label("Select a folder and click Scan to find exact SHA-256 duplicates.", size: 12.5, color: MBTheme.muted)
    private let (scrollView, listStack) = UIFactory.makeScrollList()
    private let footerLbl = UIFactory.label("0 duplicates selected", size: 12, color: MBTheme.muted)
    private let spinner = NSProgressIndicator()
    private var groups: [DuplicateGroup] = []

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupUI()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func setupUI() {
        wantsLayer = true
        layer?.backgroundColor = MBTheme.mainBg.cgColor
        let title = UIFactory.label("Duplicate Finder", size: 21, weight: .bold)
        let sub = UIFactory.label("Locate and remove duplicated files quickly with 4-stage CryptoKit SHA-256 verification.", size: 12.5, color: MBTheme.muted)
        pathField.stringValue = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads").path
        pathField.bezelStyle = .roundedBezel
        spinner.style = .spinning; spinner.controlSize = .small; spinner.isDisplayedWhenStopped = false
        smartBtn.isEnabled = false; removeBtn.isEnabled = false

        let bar = CardView()
        for v in [pathField, browseBtn, scanBtn, spinner] { v.translatesAutoresizingMaskIntoConstraints = false; bar.addSubview(v) }
        let footer = CardView(bg: .white, borderColor: MBTheme.border, radius: 0)
        for v in [footerLbl, smartBtn, removeBtn] { v.translatesAutoresizingMaskIntoConstraints = false; footer.addSubview(v) }
        for v in [title, sub, bar, summaryLbl, scrollView, footer] { v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v) }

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

            summaryLbl.topAnchor.constraint(equalTo: bar.bottomAnchor, constant: 10),
            summaryLbl.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),

            scrollView.topAnchor.constraint(equalTo: summaryLbl.bottomAnchor, constant: 8),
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
            removeBtn.widthAnchor.constraint(equalToConstant: 100),
            removeBtn.heightAnchor.constraint(equalToConstant: 32),
            smartBtn.trailingAnchor.constraint(equalTo: removeBtn.leadingAnchor, constant: -8),
            smartBtn.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
            smartBtn.widthAnchor.constraint(equalToConstant: 112),
            smartBtn.heightAnchor.constraint(equalToConstant: 32)
        ])
    }

    @objc private func browseFolder() {
        if let p = UIFactory.browseFolder(title: "Select Folder for Duplicate Scan") { pathField.stringValue = p }
    }

    @objc func runScan() {
        let root = pathField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let target = root.isEmpty ? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads").path : root
        let ign = AppStore.shared.getIgnoreSet()
        let minB = AppStore.shared.getSettings().dupMinBytes

        scanBtn.isEnabled = false
        spinner.startAnimation(nil)
        summaryLbl.stringValue = "Running 4-stage SHA-256 scan…"
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let res = DuplicateEngine.scanDuplicates(paths: [target], minSizeBytes: minB, ignoreSet: ign)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.spinner.stopAnimation(nil)
                self.scanBtn.isEnabled = true
                self.groups = res.groups
                self.summaryLbl.stringValue = "Scanned \(res.totalFilesScanned) files in \(res.elapsedSec)s · \(res.groupCount) group(s) · Reclaimable: \(MBConstants.formatSize(res.wastedBytes))"
                self.rebuildList()
            }
        }
    }

    @objc private func smartSelect() {
        for gi in 0..<groups.count {
            for fi in 0..<groups[gi].files.count {
                groups[gi].files[fi].selected = (fi > 0)
            }
        }
        rebuildList()
    }

    private func rebuildList() {
        for v in listStack.arrangedSubviews { listStack.removeArrangedSubview(v); v.removeFromSuperview() }
        if groups.isEmpty {
            listStack.addArrangedSubview(UIFactory.label("No exact duplicate files found.", size: 13, color: MBTheme.good))
            updateFooter()
            return
        }
        for (gi, g) in groups.prefix(80).enumerated() {
            let card = CardView()
            let inner = NSStackView()
            inner.orientation = .vertical; inner.alignment = .leading; inner.spacing = 6
            inner.translatesAutoresizingMaskIntoConstraints = false
            inner.addArrangedSubview(UIFactory.label("\(g.name) — \(g.files.count) copies · Wasted \(MBConstants.formatSize(g.wastedBytes))", size: 13, weight: .bold))
            for (fi, f) in g.files.enumerated() {
                let tagText = fi == 0 ? " [Keep Original]" : ""
                let cb = NSButton(checkboxWithTitle: "\(f.path)\(tagText)", target: self, action: #selector(toggleDup(_:)))
                cb.state = f.selected ? .on : .off
                cb.tag = gi * 1000 + fi
                cb.font = NSFont.systemFont(ofSize: 11.5)
                inner.addArrangedSubview(cb)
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

    @objc private func toggleDup(_ sender: NSButton) {
        let gi = sender.tag / 1000
        let fi = sender.tag % 1000
        if gi < groups.count && fi < groups[gi].files.count {
            groups[gi].files[fi].selected = (sender.state == .on)
        }
        updateFooter()
    }

    private func updateFooter() {
        let sel = groups.flatMap { $0.files.filter { $0.selected } }
        let bytes = sel.reduce(Int64(0)) { $0 + $1.size }
        footerLbl.stringValue = "\(sel.count) duplicate(s) selected (\(MBConstants.formatSize(bytes)))"
        smartBtn.isEnabled = !groups.isEmpty
        removeBtn.isEnabled = !sel.isEmpty
    }

    @objc private func removeSelected() {
        let paths = groups.flatMap { $0.files.filter { $0.selected }.map { $0.path } }
        guard !paths.isEmpty else { return }
        guard UIFactory.confirm(title: "Remove Selected Duplicates?", message: "Move \(paths.count) duplicate file(s) to Trash?", confirmTitle: "Remove", destructive: true) else { return }
        let safeTrash = AppStore.shared.getSettings().safeTrash
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let res = SystemEngine.safeRemoveItems(paths: paths, module: "Duplicate Finder", store: AppStore.shared, permanent: !safeTrash)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.coordinator?.refreshSidebarReclaimed()
                self.coordinator?.showToast("Removed \(res.succeededCount) duplicate(s) (\(MBConstants.formatSize(res.reclaimedBytes))).")
                self.runScan()
            }
        }
    }
}

// MARK: - 11. PHOTO SWEEPER VIEW (Native ImageIO Thumbnails & 64-bit dHash)

final class PhotoSweeperView: NSView {
    weak var coordinator: ModuleCoordinator?
    private let pathField = NSTextField()
    private let threshSlider = NSSlider(value: 88, minValue: 70, maxValue: 100, target: nil, action: nil)
    private let threshLbl = UIFactory.label("Match: 88%", size: 12, weight: .semibold, color: MBTheme.accent)
    private lazy var browseBtn = StyledButton(title: "Browse…", style: .secondary, target: self, action: #selector(browseFolder))
    private lazy var scanBtn = StyledButton(title: "Scan", style: .primary, target: self, action: #selector(runScan))
    private lazy var removeBtn = StyledButton(title: "Delete Selected", style: .danger, target: self, action: #selector(removeSelected))
    private let (scrollView, listStack) = UIFactory.makeScrollList()
    private let footerLbl = UIFactory.label("0 photos selected", size: 12, color: MBTheme.muted)
    private let spinner = NSProgressIndicator()
    private var groups: [SimilarPhotoGroup] = []

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupUI()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func setupUI() {
        wantsLayer = true
        layer?.backgroundColor = MBTheme.mainBg.cgColor
        let title = UIFactory.label("Photo Sweeper", size: 21, weight: .bold)
        let sub = UIFactory.label("Find visually similar or duplicated photos using Apple ImageIO perceptual dHash.", size: 12.5, color: MBTheme.muted)
        pathField.stringValue = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Pictures").path
        pathField.bezelStyle = .roundedBezel
        threshSlider.target = self
        threshSlider.action = #selector(sliderChanged)
        spinner.style = .spinning; spinner.controlSize = .small; spinner.isDisplayedWhenStopped = false
        removeBtn.isEnabled = false

        let bar = CardView()
        for v in [pathField, browseBtn, threshLbl, threshSlider, scanBtn, spinner] { v.translatesAutoresizingMaskIntoConstraints = false; bar.addSubview(v) }
        let footer = CardView(bg: .white, borderColor: MBTheme.border, radius: 0)
        for v in [footerLbl, removeBtn] { v.translatesAutoresizingMaskIntoConstraints = false; footer.addSubview(v) }
        for v in [title, sub, bar, scrollView, footer] { v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v) }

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
            browseBtn.trailingAnchor.constraint(equalTo: threshLbl.leadingAnchor, constant: -10),
            browseBtn.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            browseBtn.widthAnchor.constraint(equalToConstant: 80),
            browseBtn.heightAnchor.constraint(equalToConstant: 30),
            threshLbl.trailingAnchor.constraint(equalTo: threshSlider.leadingAnchor, constant: -6),
            threshLbl.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            threshSlider.trailingAnchor.constraint(equalTo: scanBtn.leadingAnchor, constant: -10),
            threshSlider.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            threshSlider.widthAnchor.constraint(equalToConstant: 96),
            scanBtn.trailingAnchor.constraint(equalTo: bar.trailingAnchor, constant: -12),
            scanBtn.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            scanBtn.widthAnchor.constraint(equalToConstant: 80),
            scanBtn.heightAnchor.constraint(equalToConstant: 30),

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
            removeBtn.widthAnchor.constraint(equalToConstant: 132),
            removeBtn.heightAnchor.constraint(equalToConstant: 32)
        ])
    }

    @objc private func sliderChanged() {
        threshLbl.stringValue = "Match: \(Int(threshSlider.doubleValue))%"
    }

    @objc private func browseFolder() {
        if let p = UIFactory.browseFolder(title: "Select Photo Folder") { pathField.stringValue = p }
    }

    @objc func runScan() {
        let root = pathField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let target = root.isEmpty ? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Pictures").path : root
        let thresh = threshSlider.doubleValue

        scanBtn.isEnabled = false
        spinner.startAnimation(nil)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let res = DuplicateEngine.findSimilarPhotos(paths: [target], similarityThreshold: thresh)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.spinner.stopAnimation(nil)
                self.scanBtn.isEnabled = true
                self.groups = res.groups
                self.rebuildList()
                self.coordinator?.showToast("Scanned \(res.imagesScanned) photos · \(res.groupCount) similar group(s).")
            }
        }
    }

    private func rebuildList() {
        for v in listStack.arrangedSubviews { listStack.removeArrangedSubview(v); v.removeFromSuperview() }
        if groups.isEmpty {
            listStack.addArrangedSubview(UIFactory.label("No similar photos found at \(Int(threshSlider.doubleValue))% similarity.", size: 13, color: MBTheme.good))
            updateFooter()
            return
        }
        for (gi, g) in groups.prefix(40).enumerated() {
            let card = CardView()
            let inner = NSStackView()
            inner.orientation = .vertical; inner.alignment = .leading; inner.spacing = 8
            inner.translatesAutoresizingMaskIntoConstraints = false
            inner.addArrangedSubview(UIFactory.label("Similar Group (\(String(format: "%.1f%%", g.similarity)) match) · Reclaimable \(MBConstants.formatSize(g.wastedBytes))", size: 13, weight: .bold))

            let thumbsRow = NSStackView()
            thumbsRow.orientation = .horizontal; thumbsRow.spacing = 12
            for (fi, f) in g.files.prefix(6).enumerated() {
                let tile = CardView(bg: MBTheme.sidebarBg, radius: 8)
                let img = NSImageView()
                img.imageScaling = .scaleProportionallyUpOrDown
                img.image = ImageIOHelper.shared.loadThumbnail(at: URL(fileURLWithPath: f.path), maxPixelSize: 160)
                let cb = NSButton(checkboxWithTitle: fi == 0 ? "Best (\(f.width)×\(f.height))" : f.name, target: self, action: #selector(togglePhoto(_:)))
                cb.state = f.selected ? .on : .off
                cb.tag = gi * 1000 + fi
                cb.font = NSFont.systemFont(ofSize: 11)
                let szLbl = UIFactory.label(MBConstants.formatSize(f.size), size: 10.5, color: MBTheme.muted)

                for v in [img, cb, szLbl] { v.translatesAutoresizingMaskIntoConstraints = false; tile.addSubview(v) }
                NSLayoutConstraint.activate([
                    tile.widthAnchor.constraint(equalToConstant: 130),
                    tile.heightAnchor.constraint(equalToConstant: 146),
                    img.topAnchor.constraint(equalTo: tile.topAnchor, constant: 8),
                    img.centerXAnchor.constraint(equalTo: tile.centerXAnchor),
                    img.widthAnchor.constraint(equalToConstant: 96),
                    img.heightAnchor.constraint(equalToConstant: 84),
                    cb.topAnchor.constraint(equalTo: img.bottomAnchor, constant: 6),
                    cb.leadingAnchor.constraint(equalTo: tile.leadingAnchor, constant: 6),
                    cb.trailingAnchor.constraint(equalTo: tile.trailingAnchor, constant: -6),
                    szLbl.topAnchor.constraint(equalTo: cb.bottomAnchor, constant: 2),
                    szLbl.leadingAnchor.constraint(equalTo: tile.leadingAnchor, constant: 24)
                ])
                thumbsRow.addArrangedSubview(tile)
            }
            inner.addArrangedSubview(thumbsRow)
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

    @objc private func togglePhoto(_ sender: NSButton) {
        let gi = sender.tag / 1000
        let fi = sender.tag % 1000
        if gi < groups.count && fi < groups[gi].files.count {
            groups[gi].files[fi].selected = (sender.state == .on)
        }
        updateFooter()
    }

    private func updateFooter() {
        let sel = groups.flatMap { $0.files.filter { $0.selected } }
        let bytes = sel.reduce(Int64(0)) { $0 + $1.size }
        footerLbl.stringValue = "\(sel.count) photo(s) selected (\(MBConstants.formatSize(bytes)))"
        removeBtn.isEnabled = !sel.isEmpty
    }

    @objc private func removeSelected() {
        let paths = groups.flatMap { $0.files.filter { $0.selected }.map { $0.path } }
        guard !paths.isEmpty else { return }
        guard UIFactory.confirm(title: "Delete Selected Photos?", message: "Move \(paths.count) selected photo(s) to Trash?", confirmTitle: "Delete", destructive: true) else { return }
        let safeTrash = AppStore.shared.getSettings().safeTrash
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let res = SystemEngine.safeRemoveItems(paths: paths, module: "Photo Sweeper", store: AppStore.shared, permanent: !safeTrash)
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.coordinator?.refreshSidebarReclaimed()
                self.coordinator?.showToast("Moved \(res.succeededCount) photo(s) to Trash.")
                self.runScan()
            }
        }
    }
}

// MARK: - 12. TOOLS, IGNORE LIST, HISTORY & RESTORE, PREFERENCES VIEW

final class ToolsView: NSView {
    weak var coordinator: ModuleCoordinator?
    private let seg = NSSegmentedControl(labels: ["Action History & Restore", "Ignore List", "Preferences"], trackingMode: .selectOne, target: nil, action: nil)
    private let container = NSView()

    // History pane
    private let historyPane = NSView()
    private let (histScroll, histStack) = UIFactory.makeScrollList()
    private lazy var histRefreshBtn = StyledButton(title: "Refresh", style: .secondary, target: self, action: #selector(reloadHistory))
    private lazy var histClearBtn = StyledButton(title: "Clear Log", style: .danger, target: self, action: #selector(clearHistory))

    // Ignore pane
    private let ignorePane = NSView()
    private let ignoreField = NSTextField()
    private lazy var ignoreBrowseBtn = StyledButton(title: "Browse…", style: .secondary, target: self, action: #selector(browseIgnore))
    private lazy var ignoreAddBtn = StyledButton(title: "Add to Ignore List", style: .primary, target: self, action: #selector(addIgnore))
    private let (ignoreScroll, ignoreStack) = UIFactory.makeScrollList()

    // Preferences pane
    private let prefsPane = NSView()
    private let largeMBField = NSTextField()
    private let oldDaysField = NSTextField()
    private let workersField = NSTextField()
    private let safeTrashCheck = NSButton(checkboxWithTitle: "Always Move to Trash (Safe Removal with 1-Click Restore)", target: nil, action: nil)
    private lazy var savePrefsBtn = StyledButton(title: "Save Preferences", style: .primary, target: self, action: #selector(savePrefs))
    private lazy var selfTestBtn = StyledButton(title: "Run Built-In Self-Tests", style: .secondary, target: self, action: #selector(runSelfTests))

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupUI()
        reloadAll()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func setupUI() {
        wantsLayer = true
        layer?.backgroundColor = MBTheme.mainBg.cgColor
        let title = UIFactory.label("Tools, Ignore List & Restore", size: 21, weight: .bold)
        let sub = UIFactory.label("Manage ignored paths, restore trashed files in 1 click, and configure scan defaults.", size: 12.5, color: MBTheme.muted)

        seg.selectedSegment = 0
        seg.target = self
        seg.action = #selector(tabChanged)

        for v in [title, sub, seg, container] { v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v) }
        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: topAnchor, constant: 22),
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            sub.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 4),
            sub.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            seg.topAnchor.constraint(equalTo: sub.bottomAnchor, constant: 14),
            seg.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            container.topAnchor.constraint(equalTo: seg.bottomAnchor, constant: 14),
            container.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 24),
            container.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -24),
            container.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16)
        ])

        for p in [historyPane, ignorePane, prefsPane] {
            p.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(p)
            NSLayoutConstraint.activate([
                p.topAnchor.constraint(equalTo: container.topAnchor),
                p.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                p.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                p.bottomAnchor.constraint(equalTo: container.bottomAnchor)
            ])
        }

        // History Pane
        for v in [histRefreshBtn, histClearBtn, histScroll] { v.translatesAutoresizingMaskIntoConstraints = false; historyPane.addSubview(v) }
        NSLayoutConstraint.activate([
            histClearBtn.topAnchor.constraint(equalTo: historyPane.topAnchor),
            histClearBtn.trailingAnchor.constraint(equalTo: historyPane.trailingAnchor),
            histClearBtn.widthAnchor.constraint(equalToConstant: 92),
            histClearBtn.heightAnchor.constraint(equalToConstant: 28),
            histRefreshBtn.topAnchor.constraint(equalTo: historyPane.topAnchor),
            histRefreshBtn.trailingAnchor.constraint(equalTo: histClearBtn.leadingAnchor, constant: -8),
            histRefreshBtn.widthAnchor.constraint(equalToConstant: 80),
            histRefreshBtn.heightAnchor.constraint(equalToConstant: 28),
            histScroll.topAnchor.constraint(equalTo: histClearBtn.bottomAnchor, constant: 10),
            histScroll.leadingAnchor.constraint(equalTo: historyPane.leadingAnchor),
            histScroll.trailingAnchor.constraint(equalTo: historyPane.trailingAnchor),
            histScroll.bottomAnchor.constraint(equalTo: historyPane.bottomAnchor)
        ])

        // Ignore Pane
        let igBar = CardView()
        ignoreField.placeholderString = "Path to exclude from all scans…"
        ignoreField.bezelStyle = .roundedBezel
        for v in [ignoreField, ignoreBrowseBtn, ignoreAddBtn] { v.translatesAutoresizingMaskIntoConstraints = false; igBar.addSubview(v) }
        for v in [igBar, ignoreScroll] { v.translatesAutoresizingMaskIntoConstraints = false; ignorePane.addSubview(v) }
        NSLayoutConstraint.activate([
            igBar.topAnchor.constraint(equalTo: ignorePane.topAnchor),
            igBar.leadingAnchor.constraint(equalTo: ignorePane.leadingAnchor),
            igBar.trailingAnchor.constraint(equalTo: ignorePane.trailingAnchor),
            igBar.heightAnchor.constraint(equalToConstant: 50),
            ignoreField.leadingAnchor.constraint(equalTo: igBar.leadingAnchor, constant: 12),
            ignoreField.centerYAnchor.constraint(equalTo: igBar.centerYAnchor),
            ignoreField.trailingAnchor.constraint(equalTo: ignoreBrowseBtn.leadingAnchor, constant: -8),
            ignoreBrowseBtn.trailingAnchor.constraint(equalTo: ignoreAddBtn.leadingAnchor, constant: -8),
            ignoreBrowseBtn.centerYAnchor.constraint(equalTo: igBar.centerYAnchor),
            ignoreBrowseBtn.widthAnchor.constraint(equalToConstant: 80),
            ignoreBrowseBtn.heightAnchor.constraint(equalToConstant: 30),
            ignoreAddBtn.trailingAnchor.constraint(equalTo: igBar.trailingAnchor, constant: -12),
            ignoreAddBtn.centerYAnchor.constraint(equalTo: igBar.centerYAnchor),
            ignoreAddBtn.widthAnchor.constraint(equalToConstant: 140),
            ignoreAddBtn.heightAnchor.constraint(equalToConstant: 30),
            ignoreScroll.topAnchor.constraint(equalTo: igBar.bottomAnchor, constant: 12),
            ignoreScroll.leadingAnchor.constraint(equalTo: ignorePane.leadingAnchor),
            ignoreScroll.trailingAnchor.constraint(equalTo: ignorePane.trailingAnchor),
            ignoreScroll.bottomAnchor.constraint(equalTo: ignorePane.bottomAnchor)
        ])

        // Preferences Pane
        let prefCard = CardView()
        prefCard.translatesAutoresizingMaskIntoConstraints = false
        prefsPane.addSubview(prefCard)
        let grid = NSGridView(views: [
            [UIFactory.label("Large File Default Threshold (MB)", size: 13), largeMBField],
            [UIFactory.label("Old File Default Age (Days)", size: 13), oldDaysField],
            [UIFactory.label("Scanner Worker Threads (1–16)", size: 13), workersField]
        ])
        grid.rowSpacing = 12; grid.columnSpacing = 16
        for f in [largeMBField, oldDaysField, workersField] {
            f.bezelStyle = .roundedBezel
            f.widthAnchor.constraint(equalToConstant: 90).isActive = true
        }
        let btns = NSStackView(views: [savePrefsBtn, selfTestBtn])
        btns.orientation = .horizontal; btns.spacing = 10
        savePrefsBtn.widthAnchor.constraint(equalToConstant: 144).isActive = true
        savePrefsBtn.heightAnchor.constraint(equalToConstant: 32).isActive = true
        selfTestBtn.widthAnchor.constraint(equalToConstant: 170).isActive = true
        selfTestBtn.heightAnchor.constraint(equalToConstant: 32).isActive = true

        let st = NSStackView(views: [grid, safeTrashCheck, btns])
        st.orientation = .vertical; st.alignment = .leading; st.spacing = 16
        st.translatesAutoresizingMaskIntoConstraints = false
        prefCard.addSubview(st)
        NSLayoutConstraint.activate([
            prefCard.topAnchor.constraint(equalTo: prefsPane.topAnchor),
            prefCard.leadingAnchor.constraint(equalTo: prefsPane.leadingAnchor),
            prefCard.trailingAnchor.constraint(equalTo: prefsPane.trailingAnchor),
            st.topAnchor.constraint(equalTo: prefCard.topAnchor, constant: 18),
            st.leadingAnchor.constraint(equalTo: prefCard.leadingAnchor, constant: 18),
            st.trailingAnchor.constraint(equalTo: prefCard.trailingAnchor, constant: -18),
            st.bottomAnchor.constraint(equalTo: prefCard.bottomAnchor, constant: -18)
        ])

        tabChanged()
    }

    @objc private func tabChanged() {
        let idx = seg.selectedSegment
        historyPane.isHidden = (idx != 0)
        ignorePane.isHidden = (idx != 1)
        prefsPane.isHidden = (idx != 2)
    }

    func reloadAll() {
        reloadHistory()
        reloadIgnores()
        let s = AppStore.shared.getSettings()
        largeMBField.stringValue = String(Int(s.minLargeMB))
        oldDaysField.stringValue = String(s.minOldDays)
        workersField.stringValue = String(s.maxWorkers)
        safeTrashCheck.state = s.safeTrash ? .on : .off
    }

    @objc func reloadHistory() {
        for v in histStack.arrangedSubviews { histStack.removeArrangedSubview(v); v.removeFromSuperview() }
        let actions = AppStore.shared.listActions(limit: 120)
        if actions.isEmpty {
            histStack.addArrangedSubview(UIFactory.label("No cleanup actions recorded yet.", size: 13, color: MBTheme.muted))
            return
        }
        for a in actions {
            let card = CardView(radius: 8)
            let name = URL(fileURLWithPath: a.srcPath).lastPathComponent
            let status = a.restored ? "Restored" : (a.actionType == "trash" ? "In Trash" : "Deleted")
            let lbl = UIFactory.label("[\(a.module)] \(name) — \(MBConstants.formatSize(a.fileSize)) · \(status)", size: 12.5, weight: .semibold)
            let sub = UIFactory.label("\(a.createdAt) · \(a.srcPath)", size: 11, color: MBTheme.muted)
            let resBtn = StyledButton(title: a.restored ? "Restored" : "Restore", style: a.restored ? .secondary : .success, target: self, action: #selector(restoreAction(_:)))
            resBtn.tag = a.id
            resBtn.isEnabled = !a.restored && a.actionType == "trash"

            for v in [lbl, sub, resBtn] { v.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(v) }
            NSLayoutConstraint.activate([
                card.heightAnchor.constraint(equalToConstant: 52),
                lbl.topAnchor.constraint(equalTo: card.topAnchor, constant: 8),
                lbl.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
                lbl.trailingAnchor.constraint(lessThanOrEqualTo: resBtn.leadingAnchor, constant: -10),
                sub.topAnchor.constraint(equalTo: lbl.bottomAnchor, constant: 3),
                sub.leadingAnchor.constraint(equalTo: lbl.leadingAnchor),
                sub.trailingAnchor.constraint(lessThanOrEqualTo: resBtn.leadingAnchor, constant: -10),
                resBtn.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
                resBtn.centerYAnchor.constraint(equalTo: card.centerYAnchor),
                resBtn.widthAnchor.constraint(equalToConstant: 82),
                resBtn.heightAnchor.constraint(equalToConstant: 28)
            ])
            histStack.addArrangedSubview(card)
            card.widthAnchor.constraint(equalTo: histStack.widthAnchor).isActive = true
        }
    }

    @objc private func restoreAction(_ sender: NSButton) {
        let res = SystemEngine.restoreItem(actionId: sender.tag, store: AppStore.shared)
        if res.ok {
            coordinator?.refreshSidebarReclaimed()
            coordinator?.showToast("Restored to \(res.restoredTo ?? "original location").")
            reloadHistory()
        } else {
            UIFactory.infoAlert(title: "Restore Failed", message: res.error ?? "Unable to restore item.")
        }
    }

    @objc private func clearHistory() {
        guard UIFactory.confirm(title: "Clear Action History?", message: "Remove all logged history entries? (Files already in Trash remain unaffected.)", confirmTitle: "Clear", destructive: true) else { return }
        AppStore.shared.clearActions()
        coordinator?.refreshSidebarReclaimed()
        reloadHistory()
    }

    @objc private func browseIgnore() {
        if let p = UIFactory.browseFolder(title: "Select Folder to Ignore") { ignoreField.stringValue = p }
    }

    @objc private func addIgnore() {
        let p = ignoreField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !p.isEmpty else { return }
        AppStore.shared.addIgnore(path: p)
        ignoreField.stringValue = ""
        reloadIgnores()
        coordinator?.showToast("Added to Ignore List.")
    }

    private func reloadIgnores() {
        for v in ignoreStack.arrangedSubviews { ignoreStack.removeArrangedSubview(v); v.removeFromSuperview() }
        let list = AppStore.shared.listIgnores()
        if list.isEmpty {
            ignoreStack.addArrangedSubview(UIFactory.label("No ignored paths configured.", size: 13, color: MBTheme.muted))
            return
        }
        for it in list {
            let card = CardView(radius: 8)
            let lbl = UIFactory.label(it.path, size: 12.5, weight: .medium)
            let rem = StyledButton(title: "Remove", style: .secondary, target: self, action: #selector(removeIgnore(_:)))
            rem.tag = it.id
            for v in [lbl, rem] { v.translatesAutoresizingMaskIntoConstraints = false; card.addSubview(v) }
            NSLayoutConstraint.activate([
                card.heightAnchor.constraint(equalToConstant: 42),
                lbl.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
                lbl.centerYAnchor.constraint(equalTo: card.centerYAnchor),
                lbl.trailingAnchor.constraint(lessThanOrEqualTo: rem.leadingAnchor, constant: -10),
                rem.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
                rem.centerYAnchor.constraint(equalTo: card.centerYAnchor),
                rem.widthAnchor.constraint(equalToConstant: 78),
                rem.heightAnchor.constraint(equalToConstant: 26)
            ])
            ignoreStack.addArrangedSubview(card)
            card.widthAnchor.constraint(equalTo: ignoreStack.widthAnchor).isActive = true
        }
    }

    @objc private func removeIgnore(_ sender: NSButton) {
        AppStore.shared.removeIgnore(id: sender.tag)
        reloadIgnores()
    }

    @objc private func savePrefs() {
        var s = AppStore.shared.getSettings()
        if let mb = Double(largeMBField.stringValue), mb >= 1 { s.minLargeMB = mb }
        if let d = Int(oldDaysField.stringValue), d >= 1 { s.minOldDays = d }
        if let w = Int(workersField.stringValue), w >= 1 && w <= 16 { s.maxWorkers = w }
        s.safeTrash = (safeTrashCheck.state == .on)
        AppStore.shared.updateSettings(s)
        coordinator?.showToast("Preferences saved.")
    }

    @objc private func runSelfTests() {
        DispatchQueue.global(qos: .userInitiated).async {
            let res = SelfTests.runAll()
            DispatchQueue.main.async {
                UIFactory.infoAlert(title: res.allPassed ? "All Self-Tests Passed" : "Self-Tests Completed", message: res.report)
            }
        }
    }
}
