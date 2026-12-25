import Foundation
import AppKit

// MARK: - Classic IDM Multi-Segment Progress Bar

final class SegmentProgressView: NSView {
    private var totalSize: Int64 = -1
    private var segments: [SegmentState] = []

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError() }

    func update(totalSize: Int64, segments: [SegmentState]) {
        self.totalSize = totalSize
        self.segments = segments
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let theme = isDark ? IDMTheme.dark : IDMTheme.light

        let bgPath = NSBezierPath(roundedRect: bounds, xRadius: 5, yRadius: 5)
        theme.segBg.setFill()
        bgPath.fill()
        theme.segBorder.setStroke()
        bgPath.lineWidth = 1
        bgPath.stroke()

        let inner = bounds.insetBy(dx: 2, dy: 2)
        guard inner.width > 2, inner.height > 2 else { return }

        if totalSize <= 0 || segments.isEmpty {
            return
        }

        let totalD = Double(totalSize)
        for seg in segments {
            let x0 = inner.minX + CGFloat(Double(seg.start) / totalD) * inner.width
            let segLen = max(1, seg.end - seg.start + 1)
            let fillBytes = min(seg.downloaded, segLen)
            let fillW = CGFloat(Double(fillBytes) / totalD) * inner.width
            if fillW > 0.5 {
                let isComplete = (seg.status == IDMConstants.statusComplete) || fillBytes >= segLen
                let color = isComplete ? theme.segDone : theme.segActive
                color.setFill()
                NSRect(x: x0, y: inner.minY, width: fillW, height: inner.height).fill()
            }
            if seg.index > 0 {
                theme.segDiv.setStroke()
                let sep = NSBezierPath()
                sep.move(to: NSPoint(x: x0, y: inner.minY))
                sep.line(to: NSPoint(x: x0, y: inner.maxY))
                sep.lineWidth = 1
                sep.stroke()
            }
        }
    }
}

// MARK: - 1. Add URL Dialog

final class AddUrlDialog {
    static func runModal(initialURL: String = "", parentWindow: NSWindow? = nil) -> (url: String, user: String, pass: String)? {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 210),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        panel.title = "Enter New Address to Download"
        panel.center()

        let root = NSView(frame: panel.contentView!.bounds)
        root.autoresizingMask = [.width, .height]
        panel.contentView = root

        let urlLbl = NSTextField(labelWithString: "Address:")
        urlLbl.font = .systemFont(ofSize: 12.5, weight: .semibold)
        let urlField = NSTextField(string: initialURL)
        urlField.placeholderString = "https://example.com/file.zip  or  magnet:?xt=urn:btih:..."

        let authCheck = NSButton(checkboxWithTitle: "Use authorization (HTTP Basic Auth)", target: nil, action: nil)
        let userField = NSTextField(string: "")
        userField.placeholderString = "Username"
        userField.isEnabled = false
        let passField = NSSecureTextField(string: "")
        passField.placeholderString = "Password"
        passField.isEnabled = false

        var result: (String, String, String)? = nil

        final class Handler: NSObject {
            let authCheck: NSButton
            let userField: NSTextField
            let passField: NSSecureTextField
            let urlField: NSTextField
            let panel: NSPanel
            var onOK: ((String, String, String) -> Void)?
            init(authCheck: NSButton, userField: NSTextField, passField: NSSecureTextField, urlField: NSTextField, panel: NSPanel) {
                self.authCheck = authCheck; self.userField = userField; self.passField = passField
                self.urlField = urlField; self.panel = panel
            }
            @objc func toggleAuth() {
                let on = authCheck.state == .on
                userField.isEnabled = on
                passField.isEnabled = on
            }
            @objc func okClicked() {
                let raw = urlField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                guard raw.lowercased().hasPrefix("http://") || raw.lowercased().hasPrefix("https://") || raw.lowercased().hasPrefix("magnet:?") else {
                    let a = NSAlert()
                    a.messageText = "Invalid URL"
                    a.informativeText = "Please enter a valid http://, https://, or magnet:? download address."
                    a.runModal()
                    return
                }
                let u = authCheck.state == .on ? userField.stringValue.trimmingCharacters(in: .whitespaces) : ""
                let p = authCheck.state == .on ? passField.stringValue : ""
                onOK?(raw, u, p)
                NSApp.stopModal(withCode: .OK)
                panel.close()
            }
            @objc func cancelClicked() {
                NSApp.stopModal(withCode: .cancel)
                panel.close()
            }
        }

        let handler = Handler(authCheck: authCheck, userField: userField, passField: passField, urlField: urlField, panel: panel)
        handler.onOK = { u, usr, pwd in result = (u, usr, pwd) }
        authCheck.target = handler
        authCheck.action = #selector(Handler.toggleAuth)

        let cancelBtn = NSButton(title: "Cancel", target: handler, action: #selector(Handler.cancelClicked))
        cancelBtn.keyEquivalent = "\u{1b}"
        let okBtn = NSButton(title: "OK", target: handler, action: #selector(Handler.okClicked))
        okBtn.keyEquivalent = "\r"
        okBtn.bezelColor = .controlAccentColor

        for v in [urlLbl, urlField, authCheck, userField, passField, cancelBtn, okBtn] {
            v.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(v)
        }

        NSLayoutConstraint.activate([
            urlLbl.topAnchor.constraint(equalTo: root.topAnchor, constant: 20),
            urlLbl.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
            urlLbl.widthAnchor.constraint(equalToConstant: 66),

            urlField.centerYAnchor.constraint(equalTo: urlLbl.centerYAnchor),
            urlField.leadingAnchor.constraint(equalTo: urlLbl.trailingAnchor, constant: 8),
            urlField.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),

            authCheck.topAnchor.constraint(equalTo: urlField.bottomAnchor, constant: 16),
            authCheck.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),

            userField.topAnchor.constraint(equalTo: authCheck.bottomAnchor, constant: 10),
            userField.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
            userField.widthAnchor.constraint(equalToConstant: 232),

            passField.centerYAnchor.constraint(equalTo: userField.centerYAnchor),
            passField.leadingAnchor.constraint(equalTo: userField.trailingAnchor, constant: 12),
            passField.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),

            okBtn.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -16),
            okBtn.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),
            okBtn.widthAnchor.constraint(equalToConstant: 84),

            cancelBtn.centerYAnchor.constraint(equalTo: okBtn.centerYAnchor),
            cancelBtn.trailingAnchor.constraint(equalTo: okBtn.leadingAnchor, constant: -10),
            cancelBtn.widthAnchor.constraint(equalToConstant: 84)
        ])

        panel.initialFirstResponder = urlField
        _ = NSApp.runModal(for: panel)
        _ = handler
        return result
    }
}

// MARK: - 2. Download File Info Dialog (Async Probe + Save As + Category + Queue)

struct DownloadSpec {
    var url: String
    var filename: String
    var savePath: String
    var category: String
    var queueName: String
    var description: String
    var totalSize: Int64
    var resumable: Bool
    var startImmediately: Bool
}

final class DownloadInfoDialog {
    static func runModal(
        url: String,
        authUser: String,
        authPass: String,
        storage: AppStorage
    ) -> DownloadSpec? {
        let settings = storage.getSettings()
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 580, height: 320),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        panel.title = "Download File Info"
        panel.center()

        let root = NSView(frame: panel.contentView!.bounds)
        root.autoresizingMask = [.width, .height]
        panel.contentView = root

        let initialFilename = URLProber.extractFilename(from: URL(string: url) ?? URL(fileURLWithPath: "download.bin"), headers: [:])
        let initialCat = IDMConstants.detectCategory(filename: initialFilename)

        func makePath(cat: String, fname: String) -> String {
            let base = URL(fileURLWithPath: settings.downloadDir, isDirectory: true)
                .appendingPathComponent(cat, isDirectory: true)
            return base.appendingPathComponent(fname).path
        }

        let urlField = NSTextField(string: url)
        urlField.isEditable = false
        let catPopup = NSPopUpButton()
        catPopup.addItems(withTitles: IDMConstants.categories)
        catPopup.selectItem(withTitle: initialCat)

        let saveField = NSTextField(string: makePath(cat: initialCat, fname: initialFilename))
        let browseBtn = NSButton(title: "Browse…", target: nil, action: nil)

        let queuePopup = NSPopUpButton()
        queuePopup.addItems(withTitles: IDMConstants.defaultQueues)

        let descField = NSTextField(string: "")
        descField.placeholderString = "Optional description"

        let sizeLbl = NSTextField(labelWithString: "Probing server…")
        sizeLbl.font = .systemFont(ofSize: 13, weight: .bold)
        sizeLbl.textColor = .controlAccentColor
        let resumeLbl = NSTextField(labelWithString: "Resume capability: Checking…")
        resumeLbl.font = .systemFont(ofSize: 11.5)
        resumeLbl.textColor = .secondaryLabelColor

        var resultSpec: DownloadSpec? = nil

        final class Handler: NSObject {
            var currentURL: String
            var currentFilename: String
            var probedSize: Int64 = -1
            var probedResumable: Bool = false
            let baseDir: String
            let catPopup: NSPopUpButton
            let saveField: NSTextField
            let queuePopup: NSPopUpButton
            let descField: NSTextField
            let sizeLbl: NSTextField
            let resumeLbl: NSTextField
            let panel: NSPanel
            var onFinish: ((DownloadSpec) -> Void)?

            init(url: String, fname: String, baseDir: String, catPopup: NSPopUpButton, saveField: NSTextField, queuePopup: NSPopUpButton, descField: NSTextField, sizeLbl: NSTextField, resumeLbl: NSTextField, panel: NSPanel) {
                self.currentURL = url; self.currentFilename = fname; self.baseDir = baseDir
                self.catPopup = catPopup; self.saveField = saveField; self.queuePopup = queuePopup
                self.descField = descField; self.sizeLbl = sizeLbl; self.resumeLbl = resumeLbl; self.panel = panel
            }

            @objc func categoryChanged() {
                let cat = catPopup.titleOfSelectedItem ?? "General"
                let fname = URL(fileURLWithPath: saveField.stringValue).lastPathComponent
                let useName = fname.isEmpty ? currentFilename : fname
                saveField.stringValue = URL(fileURLWithPath: baseDir, isDirectory: true)
                    .appendingPathComponent(cat, isDirectory: true)
                    .appendingPathComponent(useName).path
            }

            @objc func browseClicked() {
                let sp = NSSavePanel()
                let cur = URL(fileURLWithPath: saveField.stringValue)
                sp.directoryURL = cur.deletingLastPathComponent()
                sp.nameFieldStringValue = cur.lastPathComponent
                if sp.runModal() == .OK, let u = sp.url {
                    saveField.stringValue = u.path
                    currentFilename = u.lastPathComponent
                }
            }

            @objc func startLater() { finish(startNow: false) }
            @objc func startNow() { finish(startNow: true) }
            @objc func cancelClicked() {
                NSApp.stopModal(withCode: .cancel)
                panel.close()
            }

            private func finish(startNow: Bool) {
                let path = saveField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                let fname = URL(fileURLWithPath: path).lastPathComponent
                let spec = DownloadSpec(
                    url: currentURL,
                    filename: fname.isEmpty ? currentFilename : fname,
                    savePath: path,
                    category: catPopup.titleOfSelectedItem ?? "General",
                    queueName: queuePopup.titleOfSelectedItem ?? "Main Download Queue",
                    description: descField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines),
                    totalSize: probedSize,
                    resumable: probedResumable,
                    startImmediately: startNow
                )
                onFinish?(spec)
                NSApp.stopModal(withCode: .OK)
                panel.close()
            }
        }

        let handler = Handler(
            url: url, fname: initialFilename, baseDir: settings.downloadDir,
            catPopup: catPopup, saveField: saveField, queuePopup: queuePopup,
            descField: descField, sizeLbl: sizeLbl, resumeLbl: resumeLbl, panel: panel
        )
        handler.onFinish = { resultSpec = $0 }
        catPopup.target = handler
        catPopup.action = #selector(Handler.categoryChanged)
        browseBtn.target = handler
        browseBtn.action = #selector(Handler.browseClicked)

        let laterBtn = NSButton(title: "Download Later", target: handler, action: #selector(Handler.startLater))
        let startBtn = NSButton(title: "Start Download", target: handler, action: #selector(Handler.startNow))
        startBtn.keyEquivalent = "\r"
        startBtn.bezelColor = .controlAccentColor
        let cancelBtn = NSButton(title: "Cancel", target: handler, action: #selector(Handler.cancelClicked))
        cancelBtn.keyEquivalent = "\u{1b}"

        let labels = ["URL:", "Category:", "Save As:", "Queue:", "Description:"].map { text -> NSTextField in
            let l = NSTextField(labelWithString: text)
            l.font = .systemFont(ofSize: 12, weight: .semibold)
            l.alignment = .right
            return l
        }

        for v in labels + [urlField, catPopup, saveField, browseBtn, queuePopup, descField, sizeLbl, resumeLbl, laterBtn, startBtn, cancelBtn] {
            v.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(v)
        }

        NSLayoutConstraint.activate([
            labels[0].topAnchor.constraint(equalTo: root.topAnchor, constant: 20),
            labels[0].leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            labels[0].widthAnchor.constraint(equalToConstant: 82),
            urlField.centerYAnchor.constraint(equalTo: labels[0].centerYAnchor),
            urlField.leadingAnchor.constraint(equalTo: labels[0].trailingAnchor, constant: 10),
            urlField.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),

            labels[1].topAnchor.constraint(equalTo: labels[0].bottomAnchor, constant: 18),
            labels[1].leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            labels[1].widthAnchor.constraint(equalToConstant: 82),
            catPopup.centerYAnchor.constraint(equalTo: labels[1].centerYAnchor),
            catPopup.leadingAnchor.constraint(equalTo: labels[1].trailingAnchor, constant: 10),
            catPopup.widthAnchor.constraint(equalToConstant: 180),

            sizeLbl.centerYAnchor.constraint(equalTo: catPopup.centerYAnchor),
            sizeLbl.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),

            labels[2].topAnchor.constraint(equalTo: labels[1].bottomAnchor, constant: 18),
            labels[2].leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            labels[2].widthAnchor.constraint(equalToConstant: 82),
            saveField.centerYAnchor.constraint(equalTo: labels[2].centerYAnchor),
            saveField.leadingAnchor.constraint(equalTo: labels[2].trailingAnchor, constant: 10),
            saveField.trailingAnchor.constraint(equalTo: browseBtn.leadingAnchor, constant: -8),
            browseBtn.centerYAnchor.constraint(equalTo: saveField.centerYAnchor),
            browseBtn.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),
            browseBtn.widthAnchor.constraint(equalToConstant: 82),

            labels[3].topAnchor.constraint(equalTo: labels[2].bottomAnchor, constant: 18),
            labels[3].leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            labels[3].widthAnchor.constraint(equalToConstant: 82),
            queuePopup.centerYAnchor.constraint(equalTo: labels[3].centerYAnchor),
            queuePopup.leadingAnchor.constraint(equalTo: labels[3].trailingAnchor, constant: 10),
            queuePopup.widthAnchor.constraint(equalToConstant: 210),

            resumeLbl.centerYAnchor.constraint(equalTo: queuePopup.centerYAnchor),
            resumeLbl.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),

            labels[4].topAnchor.constraint(equalTo: labels[3].bottomAnchor, constant: 18),
            labels[4].leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            labels[4].widthAnchor.constraint(equalToConstant: 82),
            descField.centerYAnchor.constraint(equalTo: labels[4].centerYAnchor),
            descField.leadingAnchor.constraint(equalTo: labels[4].trailingAnchor, constant: 10),
            descField.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),

            cancelBtn.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -16),
            cancelBtn.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),
            cancelBtn.widthAnchor.constraint(equalToConstant: 84),

            startBtn.centerYAnchor.constraint(equalTo: cancelBtn.centerYAnchor),
            startBtn.trailingAnchor.constraint(equalTo: cancelBtn.leadingAnchor, constant: -10),
            startBtn.widthAnchor.constraint(equalToConstant: 126),

            laterBtn.centerYAnchor.constraint(equalTo: cancelBtn.centerYAnchor),
            laterBtn.trailingAnchor.constraint(equalTo: startBtn.leadingAnchor, constant: -10),
            laterBtn.widthAnchor.constraint(equalToConstant: 124)
        ])

        // Async probe while dialog is open
        URLProber.probe(urlString: url, authUser: authUser, authPass: authPass, userAgent: settings.userAgent) { res in
            DispatchQueue.main.async {
                handler.currentURL = res.finalURL
                handler.currentFilename = res.filename
                handler.probedSize = res.totalSize
                handler.probedResumable = res.resumable
                sizeLbl.stringValue = "Size: \(IDMConstants.formatSize(res.totalSize))"
                resumeLbl.stringValue = "Resume: \(res.resumable ? "Yes" : "No")"
                catPopup.selectItem(withTitle: res.category)
                saveField.stringValue = makePath(cat: res.category, fname: res.filename)
            }
        }

        _ = NSApp.runModal(for: panel)
        return resultSpec
    }
}

// MARK: - 3. Live Download Progress Window (Multi-Segment Bar + Details + Per-Task Limiter)

final class DownloadProgressWindow: NSWindowController, NSTableViewDataSource, NSTableViewDelegate {
    let downloadId: Int
    private let storage: AppStorage
    private let manager: DownloadManager

    private let urlLbl = NSTextField(labelWithString: "")
    private let statusLbl = NSTextField(labelWithString: "Connecting...")
    private let sizeLbl = NSTextField(labelWithString: "Unknown")
    private let downloadedLbl = NSTextField(labelWithString: "0 B (0%)")
    private let speedLbl = NSTextField(labelWithString: "—")
    private let etaLbl = NSTextField(labelWithString: "—")
    private let resumeLbl = NSTextField(labelWithString: "No")

    private let overallBar = NSProgressIndicator()
    private let segmentView = SegmentProgressView()
    private let segTable = NSTableView()
    private let limitCheck = NSButton(checkboxWithTitle: "Limit download speed (KB/s):", target: nil, action: nil)
    private let limitField = NSTextField(string: "500")
    private let pauseBtn = NSButton(title: "Pause", target: nil, action: nil)

    private var segments: [SegmentState] = []
    private var isPaused = false

    init(record: DownloadRecord, storage: AppStorage, manager: DownloadManager) {
        self.downloadId = record.id
        self.storage = storage
        self.manager = manager
        self.segments = record.segments

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 420),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        win.title = record.filename
        win.center()
        win.isReleasedWhenClosed = false
        super.init(window: win)

        buildUI(record: record)
    }

    required init?(coder: NSCoder) { fatalError() }

    private func buildUI(record: DownloadRecord) {
        guard let root = window?.contentView else { return }

        urlLbl.stringValue = record.url
        urlLbl.font = .systemFont(ofSize: 11.5)
        urlLbl.textColor = .secondaryLabelColor
        urlLbl.lineBreakMode = .byTruncatingMiddle

        statusLbl.font = .systemFont(ofSize: 12.5, weight: .semibold)
        statusLbl.stringValue = record.status
        sizeLbl.stringValue = IDMConstants.formatSize(record.totalSize)
        resumeLbl.stringValue = record.resumable ? "Yes" : "No"

        overallBar.isIndeterminate = false
        overallBar.minValue = 0
        overallBar.maxValue = 100
        overallBar.controlSize = .regular

        let grid = NSGridView(views: [
            [makeKey("Status:"), statusLbl, makeKey("Resume:"), resumeLbl],
            [makeKey("File Size:"), sizeLbl, makeKey("Transfer Rate:"), speedLbl],
            [makeKey("Downloaded:"), downloadedLbl, makeKey("Time Left:"), etaLbl]
        ])
        grid.rowSpacing = 6
        grid.columnSpacing = 12

        // Segment details table
        let segScroll = NSScrollView()
        segScroll.hasVerticalScroller = true
        segScroll.borderType = .bezelBorder
        let cols: [(String, String, CGFloat)] = [
            ("n", "N.", 46),
            ("dl", "Downloaded", 130),
            ("info", "Info", 320)
        ]
        for (id, title, w) in cols {
            let c = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
            c.title = title
            c.width = w
            segTable.addTableColumn(c)
        }
        segTable.dataSource = self
        segTable.delegate = self
        segTable.usesAlternatingRowBackgroundColors = true
        segTable.rowHeight = 20
        segScroll.documentView = segTable

        let curLim = manager.getTask(id: downloadId)?.getTaskSpeedLimit() ?? 0
        limitCheck.state = curLim > 0 ? .on : .off
        limitField.stringValue = curLim > 0 ? "\(curLim)" : "500"
        limitField.isEnabled = curLim > 0
        limitCheck.target = self
        limitCheck.action = #selector(applySpeedLimit)
        let applyLimBtn = NSButton(title: "Apply", target: self, action: #selector(applySpeedLimit))

        pauseBtn.target = self
        pauseBtn.action = #selector(togglePause)
        pauseBtn.bezelColor = .controlAccentColor
        let closeBtn = NSButton(title: "Hide", target: self, action: #selector(closeWin))

        for v in [urlLbl, grid, overallBar, segmentView, segScroll, limitCheck, limitField, applyLimBtn, pauseBtn, closeBtn] {
            v.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(v)
        }

        NSLayoutConstraint.activate([
            urlLbl.topAnchor.constraint(equalTo: root.topAnchor, constant: 14),
            urlLbl.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            urlLbl.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),

            grid.topAnchor.constraint(equalTo: urlLbl.bottomAnchor, constant: 10),
            grid.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            grid.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),

            overallBar.topAnchor.constraint(equalTo: grid.bottomAnchor, constant: 12),
            overallBar.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            overallBar.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),

            segmentView.topAnchor.constraint(equalTo: overallBar.bottomAnchor, constant: 8),
            segmentView.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            segmentView.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            segmentView.heightAnchor.constraint(equalToConstant: 24),

            segScroll.topAnchor.constraint(equalTo: segmentView.bottomAnchor, constant: 10),
            segScroll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            segScroll.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            segScroll.bottomAnchor.constraint(equalTo: limitCheck.topAnchor, constant: -12),

            limitCheck.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            limitCheck.bottomAnchor.constraint(equalTo: pauseBtn.topAnchor, constant: -14),

            limitField.centerYAnchor.constraint(equalTo: limitCheck.centerYAnchor),
            limitField.leadingAnchor.constraint(equalTo: limitCheck.trailingAnchor, constant: 8),
            limitField.widthAnchor.constraint(equalToConstant: 78),

            applyLimBtn.centerYAnchor.constraint(equalTo: limitCheck.centerYAnchor),
            applyLimBtn.leadingAnchor.constraint(equalTo: limitField.trailingAnchor, constant: 8),

            closeBtn.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -14),
            closeBtn.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            closeBtn.widthAnchor.constraint(equalToConstant: 84),

            pauseBtn.centerYAnchor.constraint(equalTo: closeBtn.centerYAnchor),
            pauseBtn.trailingAnchor.constraint(equalTo: closeBtn.leadingAnchor, constant: -10),
            pauseBtn.widthAnchor.constraint(equalToConstant: 96)
        ])
    }

    private func makeKey(_ text: String) -> NSTextField {
        let l = NSTextField(labelWithString: text)
        l.font = .systemFont(ofSize: 12, weight: .semibold)
        l.textColor = .secondaryLabelColor
        return l
    }

    func update(payload: ProgressPayload) {
        statusLbl.stringValue = payload.errorMessage.isEmpty ? payload.status : "\(payload.status): \(payload.errorMessage)"
        sizeLbl.stringValue = IDMConstants.formatSize(payload.totalSize)
        resumeLbl.stringValue = payload.resumable ? "Yes" : "No"
        speedLbl.stringValue = payload.speedBps > 0 ? IDMConstants.formatSpeed(payload.speedBps) : "—"
        etaLbl.stringValue = IDMConstants.formatETA(payload.etaSec).isEmpty ? "—" : IDMConstants.formatETA(payload.etaSec)

        if payload.totalSize > 0 {
            let pct = min(100.0, Double(payload.downloadedSize) * 100.0 / Double(payload.totalSize))
            overallBar.doubleValue = pct
            downloadedLbl.stringValue = String(format: "%@ (%.1f%%)", IDMConstants.formatSize(payload.downloadedSize), pct)
            window?.title = String(format: "%.1f%% — %@", pct, storage.getDownload(id: downloadId)?.filename ?? "Download")
        } else {
            downloadedLbl.stringValue = IDMConstants.formatSize(payload.downloadedSize)
        }

        segments = payload.segments
        segmentView.update(totalSize: payload.totalSize, segments: payload.segments)
        segTable.reloadData()

        isPaused = (payload.status == IDMConstants.statusPaused || payload.status == IDMConstants.statusError)
        pauseBtn.title = isPaused ? "Resume" : "Pause"
        pauseBtn.isEnabled = (payload.status != IDMConstants.statusComplete)
    }

    @objc private func togglePause() {
        if isPaused {
            manager.startDownload(id: downloadId)
            pauseBtn.title = "Pause"
            isPaused = false
        } else {
            manager.pauseDownload(id: downloadId)
            pauseBtn.title = "Resume"
            isPaused = true
        }
    }

    @objc private func applySpeedLimit() {
        let on = limitCheck.state == .on
        limitField.isEnabled = on
        let kbps = on ? max(1, Int(limitField.stringValue) ?? 500) : 0
        manager.getTask(id: downloadId)?.setTaskSpeedLimit(kbps: kbps)
    }

    @objc private func closeWin() {
        window?.close()
    }

    func numberOfRows(in tableView: NSTableView) -> Int { segments.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard row < segments.count, let colId = tableColumn?.identifier.rawValue else { return nil }
        let seg = segments[row]
        let txt: String
        switch colId {
        case "n": txt = "\(seg.index + 1)"
        case "dl": txt = IDMConstants.formatSize(seg.downloaded)
        default: txt = seg.status
        }
        let tf = NSTextField(labelWithString: txt)
        tf.font = .systemFont(ofSize: 11.5)
        tf.lineBreakMode = .byTruncatingTail
        return tf
    }
}

// MARK: - 4. Download Complete Dialog

final class DownloadCompleteDialog {
    static func show(record: DownloadRecord) {
        let alert = NSAlert()
        alert.messageText = "Download Complete"
        alert.informativeText = """
        File: \(record.filename)
        Size: \(IDMConstants.formatSize(record.totalSize))
        Saved to: \(record.savePath)
        """
        alert.addButton(withTitle: "Open File")
        alert.addButton(withTitle: "Open Folder")
        alert.addButton(withTitle: "Close")
        let resp = alert.runModal()
        if resp == .alertFirstButtonReturn {
            NSWorkspace.shared.open(URL(fileURLWithPath: record.savePath))
        } else if resp == .alertSecondButtonReturn {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: record.savePath)])
        }
    }
}

// MARK: - 5. Options & Speed Limiter Dialog

final class OptionsDialog {
    static func runModal(storage: AppStorage, manager: DownloadManager, initialTab: Int = 0, onThemeChanged: @escaping (String) -> Void) {
        let s = storage.getSettings()
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 340),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        panel.title = "MacIDM Options"
        panel.center()

        let root = NSView(frame: panel.contentView!.bounds)
        root.autoresizingMask = [.width, .height]
        panel.contentView = root

        let tabs = NSTabView()
        tabs.translatesAutoresizingMaskIntoConstraints = false

        // Tab 1: General & Save To
        let genView = NSView()
        let clipCheck = NSButton(checkboxWithTitle: "Monitor clipboard for downloadable URLs", target: nil, action: nil)
        clipCheck.state = s.clipboardMonitor ? .on : .off
        let compCheck = NSButton(checkboxWithTitle: "Show Download Complete dialog", target: nil, action: nil)
        compCheck.state = s.showCompleteDialog ? .on : .off
        let themeLbl = NSTextField(labelWithString: "Appearance:")
        let themePopup = NSPopUpButton()
        themePopup.addItems(withTitles: ["dark", "light"])
        themePopup.selectItem(withTitle: s.theme)
        let dirLbl = NSTextField(labelWithString: "Default Save Folder:")
        let dirField = NSTextField(string: s.downloadDir)
        let browseBtn = NSButton(title: "Browse…", target: nil, action: nil)
        for v in [clipCheck, compCheck, themeLbl, themePopup, dirLbl, dirField, browseBtn] {
            v.translatesAutoresizingMaskIntoConstraints = false
            genView.addSubview(v)
        }
        NSLayoutConstraint.activate([
            clipCheck.topAnchor.constraint(equalTo: genView.topAnchor, constant: 18),
            clipCheck.leadingAnchor.constraint(equalTo: genView.leadingAnchor, constant: 16),
            compCheck.topAnchor.constraint(equalTo: clipCheck.bottomAnchor, constant: 12),
            compCheck.leadingAnchor.constraint(equalTo: genView.leadingAnchor, constant: 16),
            themeLbl.topAnchor.constraint(equalTo: compCheck.bottomAnchor, constant: 18),
            themeLbl.leadingAnchor.constraint(equalTo: genView.leadingAnchor, constant: 16),
            themePopup.centerYAnchor.constraint(equalTo: themeLbl.centerYAnchor),
            themePopup.leadingAnchor.constraint(equalTo: themeLbl.trailingAnchor, constant: 10),
            themePopup.widthAnchor.constraint(equalToConstant: 120),
            dirLbl.topAnchor.constraint(equalTo: themeLbl.bottomAnchor, constant: 20),
            dirLbl.leadingAnchor.constraint(equalTo: genView.leadingAnchor, constant: 16),
            dirField.topAnchor.constraint(equalTo: dirLbl.bottomAnchor, constant: 6),
            dirField.leadingAnchor.constraint(equalTo: genView.leadingAnchor, constant: 16),
            dirField.trailingAnchor.constraint(equalTo: browseBtn.leadingAnchor, constant: -8),
            browseBtn.centerYAnchor.constraint(equalTo: dirField.centerYAnchor),
            browseBtn.trailingAnchor.constraint(equalTo: genView.trailingAnchor, constant: -16)
        ])
        let tab1 = NSTabViewItem(identifier: "gen"); tab1.label = "General & Save"; tab1.view = genView
        tabs.addTabViewItem(tab1)

        // Tab 2: Connection
        let connView = NSView()
        let maxConnLbl = NSTextField(labelWithString: "Default max connections per download (1–16):")
        let maxConnField = NSTextField(string: "\(s.maxConnections)")
        let maxSimLbl = NSTextField(labelWithString: "Max simultaneous queue downloads (1–10):")
        let maxSimField = NSTextField(string: "\(s.maxSimultaneous)")
        let timeoutLbl = NSTextField(labelWithString: "Connection timeout (seconds):")
        let timeoutField = NSTextField(string: "\(s.timeoutSec)")
        let retryLbl = NSTextField(labelWithString: "Retries per segment:")
        let retryField = NSTextField(string: "\(s.retries)")
        let grid2 = NSGridView(views: [
            [maxConnLbl, maxConnField],
            [maxSimLbl, maxSimField],
            [timeoutLbl, timeoutField],
            [retryLbl, retryField]
        ])
        grid2.rowSpacing = 12; grid2.columnSpacing = 12
        grid2.translatesAutoresizingMaskIntoConstraints = false
        connView.addSubview(grid2)
        NSLayoutConstraint.activate([
            grid2.topAnchor.constraint(equalTo: connView.topAnchor, constant: 18),
            grid2.leadingAnchor.constraint(equalTo: connView.leadingAnchor, constant: 16),
            grid2.trailingAnchor.constraint(equalTo: connView.trailingAnchor, constant: -16),
            maxConnField.widthAnchor.constraint(equalToConstant: 80)
        ])
        let tab2 = NSTabViewItem(identifier: "conn"); tab2.label = "Connection"; tab2.view = connView
        tabs.addTabViewItem(tab2)

        // Tab 3: Speed Limiter
        let limView = NSView()
        let limCheck = NSButton(checkboxWithTitle: "Enable Global Speed Limiter", target: nil, action: nil)
        limCheck.state = s.speedLimitEnabled ? .on : .off
        let limLbl = NSTextField(labelWithString: "Maximum download speed (KB/sec):")
        let limField = NSTextField(string: "\(s.speedLimitKBps > 0 ? s.speedLimitKBps : 1024)")
        for v in [limCheck, limLbl, limField] {
            v.translatesAutoresizingMaskIntoConstraints = false
            limView.addSubview(v)
        }
        NSLayoutConstraint.activate([
            limCheck.topAnchor.constraint(equalTo: limView.topAnchor, constant: 22),
            limCheck.leadingAnchor.constraint(equalTo: limView.leadingAnchor, constant: 16),
            limLbl.topAnchor.constraint(equalTo: limCheck.bottomAnchor, constant: 18),
            limLbl.leadingAnchor.constraint(equalTo: limView.leadingAnchor, constant: 16),
            limField.centerYAnchor.constraint(equalTo: limLbl.centerYAnchor),
            limField.leadingAnchor.constraint(equalTo: limLbl.trailingAnchor, constant: 10),
            limField.widthAnchor.constraint(equalToConstant: 100)
        ])
        let tab3 = NSTabViewItem(identifier: "lim"); tab3.label = "Speed Limiter"; tab3.view = limView
        tabs.addTabViewItem(tab3)

        tabs.selectTabViewItem(at: max(0, min(2, initialTab)))

        final class Handler: NSObject {
            let panel: NSPanel
            let dirField: NSTextField
            var onSave: (() -> Void)?
            init(panel: NSPanel, dirField: NSTextField) { self.panel = panel; self.dirField = dirField }
            @objc func browse() {
                let op = NSOpenPanel()
                op.canChooseFiles = false; op.canChooseDirectories = true
                if op.runModal() == .OK, let u = op.url { dirField.stringValue = u.path }
            }
            @objc func save() { onSave?(); NSApp.stopModal(withCode: .OK); panel.close() }
            @objc func cancel() { NSApp.stopModal(withCode: .cancel); panel.close() }
        }
        let handler = Handler(panel: panel, dirField: dirField)
        handler.onSave = {
            let newTheme = themePopup.titleOfSelectedItem ?? "dark"
            let limOn = limCheck.state == .on
            let limVal = max(0, Int(limField.stringValue) ?? 0)
            storage.updateSettings {
                $0.clipboardMonitor = (clipCheck.state == .on)
                $0.showCompleteDialog = (compCheck.state == .on)
                $0.theme = newTheme
                $0.downloadDir = dirField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                $0.maxConnections = max(1, min(16, Int(maxConnField.stringValue) ?? 8))
                $0.maxSimultaneous = max(1, min(10, Int(maxSimField.stringValue) ?? 4))
                $0.timeoutSec = max(5, min(300, Int(timeoutField.stringValue) ?? 30))
                $0.retries = max(1, min(10, Int(retryField.stringValue) ?? 3))
                $0.speedLimitEnabled = limOn
                $0.speedLimitKBps = limVal
            }
            manager.setGlobalSpeedLimit(enabled: limOn, kbps: limVal)
            onThemeChanged(newTheme)
        }
        browseBtn.target = handler; browseBtn.action = #selector(Handler.browse)

        let saveBtn = NSButton(title: "Save", target: handler, action: #selector(Handler.save))
        saveBtn.keyEquivalent = "\r"; saveBtn.bezelColor = .controlAccentColor
        let cancelBtn = NSButton(title: "Cancel", target: handler, action: #selector(Handler.cancel))
        cancelBtn.keyEquivalent = "\u{1b}"

        for v in [tabs, saveBtn, cancelBtn] {
            v.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(v)
        }
        NSLayoutConstraint.activate([
            tabs.topAnchor.constraint(equalTo: root.topAnchor, constant: 14),
            tabs.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 14),
            tabs.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -14),
            tabs.bottomAnchor.constraint(equalTo: saveBtn.topAnchor, constant: -14),
            saveBtn.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -14),
            saveBtn.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            saveBtn.widthAnchor.constraint(equalToConstant: 84),
            cancelBtn.centerYAnchor.constraint(equalTo: saveBtn.centerYAnchor),
            cancelBtn.trailingAnchor.constraint(equalTo: saveBtn.leadingAnchor, constant: -10),
            cancelBtn.widthAnchor.constraint(equalToConstant: 84)
        ])

        _ = NSApp.runModal(for: panel)
        _ = handler
    }
}

// MARK: - 6. Queue Scheduler Dialog

final class SchedulerDialog {
    static func runModal(scheduler: QueueScheduler) {
        let sched = scheduler.getSchedule()
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 240),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        panel.title = "Download Scheduler"
        panel.center()

        let root = NSView(frame: panel.contentView!.bounds)
        root.autoresizingMask = [.width, .height]
        panel.contentView = root

        let qPopup = NSPopUpButton()
        qPopup.addItems(withTitles: IDMConstants.defaultQueues)
        qPopup.selectItem(withTitle: sched.queue)

        let startCheck = NSButton(checkboxWithTitle: "Start queue at (HH:MM):", target: nil, action: nil)
        startCheck.state = sched.start.isEmpty ? .off : .on
        let startField = NSTextField(string: sched.start.isEmpty ? "23:00" : sched.start)

        let stopCheck = NSButton(checkboxWithTitle: "Stop queue at (HH:MM):", target: nil, action: nil)
        stopCheck.state = sched.stop.isEmpty ? .off : .on
        let stopField = NSTextField(string: sched.stop.isEmpty ? "07:00" : sched.stop)

        final class Handler: NSObject {
            let panel: NSPanel; let scheduler: QueueScheduler
            let qPopup: NSPopUpButton; let startCheck: NSButton; let startField: NSTextField
            let stopCheck: NSButton; let stopField: NSTextField
            init(panel: NSPanel, scheduler: QueueScheduler, qPopup: NSPopUpButton, startCheck: NSButton, startField: NSTextField, stopCheck: NSButton, stopField: NSTextField) {
                self.panel = panel; self.scheduler = scheduler; self.qPopup = qPopup
                self.startCheck = startCheck; self.startField = startField; self.stopCheck = stopCheck; self.stopField = stopField
            }
            @objc func apply() {
                let q = qPopup.titleOfSelectedItem ?? "Main Download Queue"
                let s1 = startCheck.state == .on ? startField.stringValue.trimmingCharacters(in: .whitespaces) : ""
                let s2 = stopCheck.state == .on ? stopField.stringValue.trimmingCharacters(in: .whitespaces) : ""
                scheduler.setSchedule(queueName: q, startHHMM: s1, stopHHMM: s2)
                NSApp.stopModal(withCode: .OK); panel.close()
            }
            @objc func startNow() {
                let q = qPopup.titleOfSelectedItem ?? "Main Download Queue"
                scheduler.startQueue(q)
            }
            @objc func stopNow() {
                let q = qPopup.titleOfSelectedItem ?? "Main Download Queue"
                scheduler.stopQueue(q)
            }
            @objc func closeWin() { NSApp.stopModal(withCode: .cancel); panel.close() }
        }

        let handler = Handler(panel: panel, scheduler: scheduler, qPopup: qPopup, startCheck: startCheck, startField: startField, stopCheck: stopCheck, stopField: stopField)
        let startNowBtn = NSButton(title: "Start Now", target: handler, action: #selector(Handler.startNow))
        let stopNowBtn = NSButton(title: "Stop Now", target: handler, action: #selector(Handler.stopNow))
        let applyBtn = NSButton(title: "Apply", target: handler, action: #selector(Handler.apply))
        applyBtn.bezelColor = .controlAccentColor; applyBtn.keyEquivalent = "\r"
        let closeBtn = NSButton(title: "Close", target: handler, action: #selector(Handler.closeWin))
        closeBtn.keyEquivalent = "\u{1b}"

        let qLbl = NSTextField(labelWithString: "Queue:")
        qLbl.font = .systemFont(ofSize: 12.5, weight: .semibold)
        for v in [qLbl, qPopup, startCheck, startField, stopCheck, stopField, startNowBtn, stopNowBtn, applyBtn, closeBtn] {
            v.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(v)
        }

        NSLayoutConstraint.activate([
            qLbl.topAnchor.constraint(equalTo: root.topAnchor, constant: 20),
            qLbl.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
            qPopup.centerYAnchor.constraint(equalTo: qLbl.centerYAnchor),
            qPopup.leadingAnchor.constraint(equalTo: qLbl.trailingAnchor, constant: 10),
            qPopup.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),

            startCheck.topAnchor.constraint(equalTo: qPopup.bottomAnchor, constant: 20),
            startCheck.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
            startField.centerYAnchor.constraint(equalTo: startCheck.centerYAnchor),
            startField.leadingAnchor.constraint(equalTo: startCheck.trailingAnchor, constant: 12),
            startField.widthAnchor.constraint(equalToConstant: 90),

            stopCheck.topAnchor.constraint(equalTo: startCheck.bottomAnchor, constant: 14),
            stopCheck.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
            stopField.centerYAnchor.constraint(equalTo: stopCheck.centerYAnchor),
            stopField.leadingAnchor.constraint(equalTo: startField.leadingAnchor),
            stopField.widthAnchor.constraint(equalToConstant: 90),

            startNowBtn.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -16),
            startNowBtn.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
            stopNowBtn.centerYAnchor.constraint(equalTo: startNowBtn.centerYAnchor),
            stopNowBtn.leadingAnchor.constraint(equalTo: startNowBtn.trailingAnchor, constant: 8),

            closeBtn.centerYAnchor.constraint(equalTo: startNowBtn.centerYAnchor),
            closeBtn.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),
            applyBtn.centerYAnchor.constraint(equalTo: startNowBtn.centerYAnchor),
            applyBtn.trailingAnchor.constraint(equalTo: closeBtn.leadingAnchor, constant: -8)
        ])

        _ = NSApp.runModal(for: panel)
        _ = handler
    }
}

// MARK: - 7. Site Grabber Dialog

final class SiteGrabberDialog: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    private var links: [GrabbedLink] = []
    private var selectedLinks: [GrabbedLink] = []
    private let panel: NSPanel
    private let urlField = NSTextField(string: "")
    private let statusLbl = NSTextField(labelWithString: "Enter a webpage URL and click Scan Page.")
    private let table = NSTableView()
    private var catChecks: [String: NSButton] = [:]

    static func runModal() -> [GrabbedLink] {
        let dlg = SiteGrabberDialog()
        _ = NSApp.runModal(for: dlg.panel)
        return dlg.selectedLinks
    }

    override init() {
        self.panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 680, height: 460),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        super.init()
        panel.title = "MacIDM Site Grabber"
        panel.center()
        buildUI()
    }

    private func buildUI() {
        let root = NSView(frame: panel.contentView!.bounds)
        root.autoresizingMask = [.width, .height]
        panel.contentView = root

        urlField.placeholderString = "https://example.com/downloads/"
        let scanBtn = NSButton(title: "Scan Page", target: self, action: #selector(scanClicked))
        scanBtn.bezelColor = .controlAccentColor

        let catRow = NSStackView()
        catRow.orientation = .horizontal
        catRow.spacing = 12
        for cat in ["Compressed", "Documents", "Music", "Programs", "Video"] {
            let cb = NSButton(checkboxWithTitle: cat, target: nil, action: nil)
            cb.state = .on
            catChecks[cat] = cb
            catRow.addArrangedSubview(cb)
        }

        statusLbl.font = .systemFont(ofSize: 11.5)
        statusLbl.textColor = .secondaryLabelColor

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        for (id, title, w) in [("sel", "✓", 32), ("file", "File Name", 210), ("cat", "Category", 95), ("url", "URL", 310)] as [(String, String, CGFloat)] {
            let c = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
            c.title = title; c.width = w
            table.addTableColumn(c)
        }
        table.dataSource = self
        table.delegate = self
        table.usesAlternatingRowBackgroundColors = true
        table.rowHeight = 22
        scroll.documentView = table

        let addBtn = NSButton(title: "Add Selected to Queue", target: self, action: #selector(addClicked))
        addBtn.bezelColor = .controlAccentColor
        let cancelBtn = NSButton(title: "Close", target: self, action: #selector(cancelClicked))
        cancelBtn.keyEquivalent = "\u{1b}"

        for v in [urlField, scanBtn, catRow, statusLbl, scroll, addBtn, cancelBtn] {
            v.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(v)
        }

        NSLayoutConstraint.activate([
            urlField.topAnchor.constraint(equalTo: root.topAnchor, constant: 16),
            urlField.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            urlField.trailingAnchor.constraint(equalTo: scanBtn.leadingAnchor, constant: -10),
            scanBtn.centerYAnchor.constraint(equalTo: urlField.centerYAnchor),
            scanBtn.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            scanBtn.widthAnchor.constraint(equalToConstant: 96),

            catRow.topAnchor.constraint(equalTo: urlField.bottomAnchor, constant: 10),
            catRow.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),

            statusLbl.topAnchor.constraint(equalTo: catRow.bottomAnchor, constant: 8),
            statusLbl.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),

            scroll.topAnchor.constraint(equalTo: statusLbl.bottomAnchor, constant: 8),
            scroll.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 16),
            scroll.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            scroll.bottomAnchor.constraint(equalTo: addBtn.topAnchor, constant: -12),

            cancelBtn.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -14),
            cancelBtn.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -16),
            addBtn.centerYAnchor.constraint(equalTo: cancelBtn.centerYAnchor),
            addBtn.trailingAnchor.constraint(equalTo: cancelBtn.leadingAnchor, constant: -10)
        ])
    }

    @objc private func scanClicked() {
        let u = urlField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        var cats = Set<String>()
        for (k, cb) in catChecks where cb.state == .on { cats.insert(k) }
        statusLbl.stringValue = "Scanning page…"
        SiteGrabber.grabLinks(pageURLString: u, categories: cats) { [weak self] found, err in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if let e = err {
                    self.statusLbl.stringValue = "Error: \(e)"
                } else {
                    self.links = found
                    self.table.reloadData()
                    self.statusLbl.stringValue = "Found \(found.count) downloadable link(s)."
                }
            }
        }
    }

    @objc private func toggleRowCheck(_ sender: NSButton) {
        let idx = sender.tag
        if idx >= 0 && idx < links.count {
            links[idx].selected = (sender.state == .on)
        }
    }

    @objc private func addClicked() {
        selectedLinks = links.filter { $0.selected }
        NSApp.stopModal(withCode: .OK)
        panel.close()
    }

    @objc private func cancelClicked() {
        selectedLinks = []
        NSApp.stopModal(withCode: .cancel)
        panel.close()
    }

    func numberOfRows(in tableView: NSTableView) -> Int { links.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard row < links.count, let colId = tableColumn?.identifier.rawValue else { return nil }
        let item = links[row]
        if colId == "sel" {
            let cb = NSButton(checkboxWithTitle: "", target: self, action: #selector(toggleRowCheck(_:)))
            cb.tag = row
            cb.state = item.selected ? .on : .off
            return cb
        }
        let tf = NSTextField(labelWithString: colId == "file" ? item.filename : (colId == "cat" ? item.category : item.url))
        tf.font = .systemFont(ofSize: 11.5)
        tf.lineBreakMode = .byTruncatingMiddle
        return tf
    }
}


// MARK: - 8. Add Torrent File or Magnet Link Dialog

struct TorrentSpec {
    var source: String
    var name: String
    var savePath: String
    var queueName: String
    var totalSize: Int64
    var description: String
    var startImmediately: Bool
}

final class AddTorrentDialog {
    static func runModal(initialSource: String = "", storage: AppStorage) -> TorrentSpec? {
        let settings = storage.getSettings()
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 580, height: 310),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        panel.title = "Add Torrent (.torrent File or Magnet Link)"
        panel.center()

        let root = NSView(frame: panel.contentView!.bounds)
        root.autoresizingMask = [.width, .height]
        panel.contentView = root

        let srcLbl = NSTextField(labelWithString: "Torrent / Magnet:")
        srcLbl.font = .systemFont(ofSize: 12, weight: .semibold)
        let srcField = NSTextField(string: initialSource)
        srcField.placeholderString = "Paste magnet:?xt=urn:btih:... or click Browse .torrent…"
        let browseTorrentBtn = NSButton(title: "Browse .torrent…", target: nil, action: nil)

        let infoLbl = NSTextField(labelWithString: "Select a .torrent file or paste a magnet / .torrent link.")
        infoLbl.font = .systemFont(ofSize: 12, weight: .medium)
        infoLbl.textColor = .controlAccentColor
        infoLbl.lineBreakMode = .byTruncatingTail

        let saveLbl = NSTextField(labelWithString: "Save Folder:")
        saveLbl.font = .systemFont(ofSize: 12, weight: .semibold)
        let defaultTorDir = URL(fileURLWithPath: settings.downloadDir, isDirectory: true)
            .appendingPathComponent("Torrents", isDirectory: true).path
        let saveField = NSTextField(string: defaultTorDir)
        let browseDirBtn = NSButton(title: "Browse…", target: nil, action: nil)

        let queueLbl = NSTextField(labelWithString: "Queue:")
        queueLbl.font = .systemFont(ofSize: 12, weight: .semibold)
        let queuePopup = NSPopUpButton()
        queuePopup.addItems(withTitles: IDMConstants.defaultQueues)

        var resultSpec: TorrentSpec? = nil

        final class Handler: NSObject {
            let panel: NSPanel
            let srcField: NSTextField
            let infoLbl: NSTextField
            let saveField: NSTextField
            let queuePopup: NSPopUpButton
            var parsedName = "Torrent Download"
            var parsedSize: Int64 = -1
            var parsedDesc = "BitTorrent"
            var onFinish: ((TorrentSpec) -> Void)?

            init(panel: NSPanel, srcField: NSTextField, infoLbl: NSTextField, saveField: NSTextField, queuePopup: NSPopUpButton) {
                self.panel = panel; self.srcField = srcField; self.infoLbl = infoLbl
                self.saveField = saveField; self.queuePopup = queuePopup
            }

            func inspectSource(_ raw: String) {
                let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                if s.isEmpty { return }
                if FileManager.default.fileExists(atPath: s),
                   let data = try? Data(contentsOf: URL(fileURLWithPath: s)),
                   let meta = TorrentParser.parseTorrentData(data) {
                    parsedName = meta.name
                    parsedSize = meta.totalSize
                    parsedDesc = "Torrent (\(meta.files.count) file(s), \(meta.trackers.count) trackers)"
                    infoLbl.stringValue = "\(meta.name)  •  \(IDMConstants.formatSize(meta.totalSize))  •  \(meta.files.count) file(s)"
                } else if let mag = TorrentParser.parseMagnet(s) {
                    parsedName = mag.displayName
                    parsedSize = -1
                    parsedDesc = "Magnet (\(mag.trackers.count) trackers)"
                    infoLbl.stringValue = "Magnet: \(mag.displayName)  •  Hash: \(mag.infoHashHex.prefix(12))…"
                } else if s.lowercased().hasPrefix("http://") || s.lowercased().hasPrefix("https://") {
                    let fname = URL(string: s)?.deletingPathExtension().lastPathComponent ?? "Torrent"
                    parsedName = IDMConstants.sanitizeFilename(fname)
                    parsedSize = -1
                    parsedDesc = "Remote .torrent URL"
                    infoLbl.stringValue = "Remote .torrent URL: \(parsedName)"
                }
            }

            @objc func browseTorrent() {
                let op = NSOpenPanel()
                op.canChooseFiles = true
                op.canChooseDirectories = false
                op.allowsMultipleSelection = false
                if op.runModal() == .OK, let u = op.url {
                    srcField.stringValue = u.path
                    inspectSource(u.path)
                }
            }

            @objc func browseDir() {
                let op = NSOpenPanel()
                op.canChooseFiles = false
                op.canChooseDirectories = true
                if op.runModal() == .OK, let u = op.url {
                    saveField.stringValue = u.path
                }
            }

            @objc func startLater() { finish(startNow: false) }
            @objc func startNow() { finish(startNow: true) }
            @objc func cancelClicked() { NSApp.stopModal(withCode: .cancel); panel.close() }

            private func finish(startNow: Bool) {
                let raw = srcField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !raw.isEmpty else {
                    let a = NSAlert()
                    a.messageText = "No Torrent Selected"
                    a.informativeText = "Please choose a .torrent file or paste a magnet:? / .torrent link."
                    a.runModal()
                    return
                }
                inspectSource(raw)
                let dir = saveField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                let fullSave = URL(fileURLWithPath: dir, isDirectory: true).appendingPathComponent(parsedName).path
                onFinish?(TorrentSpec(
                    source: raw,
                    name: parsedName,
                    savePath: fullSave,
                    queueName: queuePopup.titleOfSelectedItem ?? "Main Download Queue",
                    totalSize: parsedSize,
                    description: parsedDesc,
                    startImmediately: startNow
                ))
                NSApp.stopModal(withCode: .OK)
                panel.close()
            }
        }

        let handler = Handler(panel: panel, srcField: srcField, infoLbl: infoLbl, saveField: saveField, queuePopup: queuePopup)
        handler.onFinish = { resultSpec = $0 }
        browseTorrentBtn.target = handler; browseTorrentBtn.action = #selector(Handler.browseTorrent)
        browseDirBtn.target = handler; browseDirBtn.action = #selector(Handler.browseDir)

        if !initialSource.isEmpty {
            handler.inspectSource(initialSource)
        }

        let laterBtn = NSButton(title: "Download Later", target: handler, action: #selector(Handler.startLater))
        let startBtn = NSButton(title: "Start Torrent", target: handler, action: #selector(Handler.startNow))
        startBtn.keyEquivalent = "\r"; startBtn.bezelColor = .controlAccentColor
        let cancelBtn = NSButton(title: "Cancel", target: handler, action: #selector(Handler.cancelClicked))
        cancelBtn.keyEquivalent = "\u{1b}"

        for v in [srcLbl, srcField, browseTorrentBtn, infoLbl, saveLbl, saveField, browseDirBtn, queueLbl, queuePopup, laterBtn, startBtn, cancelBtn] {
            v.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(v)
        }

        NSLayoutConstraint.activate([
            srcLbl.topAnchor.constraint(equalTo: root.topAnchor, constant: 20),
            srcLbl.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),

            srcField.topAnchor.constraint(equalTo: srcLbl.bottomAnchor, constant: 6),
            srcField.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
            srcField.trailingAnchor.constraint(equalTo: browseTorrentBtn.leadingAnchor, constant: -8),
            browseTorrentBtn.centerYAnchor.constraint(equalTo: srcField.centerYAnchor),
            browseTorrentBtn.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),
            browseTorrentBtn.widthAnchor.constraint(equalToConstant: 126),

            infoLbl.topAnchor.constraint(equalTo: srcField.bottomAnchor, constant: 10),
            infoLbl.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
            infoLbl.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),

            saveLbl.topAnchor.constraint(equalTo: infoLbl.bottomAnchor, constant: 16),
            saveLbl.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),

            saveField.topAnchor.constraint(equalTo: saveLbl.bottomAnchor, constant: 6),
            saveField.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
            saveField.trailingAnchor.constraint(equalTo: browseDirBtn.leadingAnchor, constant: -8),
            browseDirBtn.centerYAnchor.constraint(equalTo: saveField.centerYAnchor),
            browseDirBtn.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),
            browseDirBtn.widthAnchor.constraint(equalToConstant: 84),

            queueLbl.topAnchor.constraint(equalTo: saveField.bottomAnchor, constant: 16),
            queueLbl.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 18),
            queuePopup.centerYAnchor.constraint(equalTo: queueLbl.centerYAnchor),
            queuePopup.leadingAnchor.constraint(equalTo: queueLbl.trailingAnchor, constant: 10),
            queuePopup.widthAnchor.constraint(equalToConstant: 210),

            cancelBtn.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -16),
            cancelBtn.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -18),
            cancelBtn.widthAnchor.constraint(equalToConstant: 84),

            startBtn.centerYAnchor.constraint(equalTo: cancelBtn.centerYAnchor),
            startBtn.trailingAnchor.constraint(equalTo: cancelBtn.leadingAnchor, constant: -10),
            startBtn.widthAnchor.constraint(equalToConstant: 118),

            laterBtn.centerYAnchor.constraint(equalTo: cancelBtn.centerYAnchor),
            laterBtn.trailingAnchor.constraint(equalTo: startBtn.leadingAnchor, constant: -10),
            laterBtn.widthAnchor.constraint(equalToConstant: 120)
        ])

        _ = NSApp.runModal(for: panel)
        _ = handler
        return resultSpec
    }
}
