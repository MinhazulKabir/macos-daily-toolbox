import Foundation
import AppKit
import ImageIO

// MARK: - Helper to Run Modal Panel Cleanly

final class ModalDialogWindow: NSWindow, NSWindowDelegate {
    var didConfirm = false
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    func runModal(over parent: NSWindow?) -> Bool {
        self.delegate = self
        self.isReleasedWhenClosed = false
        if let parent = parent {
            let pf = parent.frame
            let x = pf.midX - frame.width / 2
            let y = pf.midY - frame.height / 2
            setFrameOrigin(NSPoint(x: max(20, x), y: max(20, y)))
        } else {
            center()
        }
        makeKeyAndOrderFront(nil)
        NSApp.runModal(for: self)
        orderOut(nil)
        return didConfirm
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        didConfirm = false
        NSApp.stopModal()
        return true
    }

    func windowWillClose(_ notification: Notification) {
        if NSApp.modalWindow === self {
            NSApp.stopModal()
        }
    }

    @objc func confirmAction() {
        didConfirm = true
        NSApp.stopModal()
    }

    @objc func cancelAction() {
        didConfirm = false
        NSApp.stopModal()
    }
}

// MARK: - Progress Sheet / Window

final class ProgressPanel {
    private let window: NSWindow
    private let statusLabel: NSTextField
    private let progressBar: NSProgressIndicator

    init(title: String, initialMessage: String = "Working...") {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 120),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.title = title
        window.isReleasedWhenClosed = false

        let content = NSView(frame: window.contentView?.bounds ?? NSRect(x: 0, y: 0, width: 420, height: 120))
        content.autoresizingMask = [.width, .height]

        statusLabel = NSTextField(labelWithString: initialMessage)
        statusLabel.font = NSFont.systemFont(ofSize: 13, weight: .medium)
        statusLabel.frame = NSRect(x: 20, y: 68, width: 380, height: 24)
        statusLabel.lineBreakMode = .byTruncatingMiddle
        content.addSubview(statusLabel)

        progressBar = NSProgressIndicator(frame: NSRect(x: 20, y: 34, width: 380, height: 20))
        progressBar.isIndeterminate = false
        progressBar.minValue = 0
        progressBar.maxValue = 100
        progressBar.doubleValue = 5
        progressBar.style = .bar
        content.addSubview(progressBar)

        window.contentView = content
    }

    func show(over parent: NSWindow?) {
        if let parent = parent {
            let pf = parent.frame
            window.setFrameOrigin(NSPoint(x: pf.midX - 210, y: pf.midY - 60))
        } else {
            window.center()
        }
        window.makeKeyAndOrderFront(nil)
    }

    func update(message: String, percent: Int) {
        DispatchQueue.main.async {
            self.statusLabel.stringValue = message
            self.progressBar.doubleValue = Double(min(100, max(0, percent)))
        }
    }

    func close() {
        DispatchQueue.main.async {
            self.window.orderOut(nil)
        }
    }
}

// MARK: - Add to Archive Dialog

final class AddArchiveDialog: NSObject {
    private let win: ModalDialogWindow
    private let archivePathField = NSTextField()
    private let formatPopup = NSPopUpButton()
    private let levelPopup = NSPopUpButton()
    private let volumeField = NSTextField()
    private let passwordField = NSSecureTextField()
    private let plainPasswordField = NSTextField()
    private let showPwdCheck = NSButton(checkboxWithTitle: "Show password", target: nil, action: nil)
    private let encryptHeadersCheck = NSButton(checkboxWithTitle: "Encrypt file names (.7z only)", target: nil, action: nil)
    private let memLabel = NSTextField(labelWithString: "")

    private let sources: [String]
    private let destDir: String
    private let has7z: Bool

    init(sources: [String], destDir: String, has7z: Bool) {
        self.sources = sources
        self.destDir = destDir
        self.has7z = has7z

        self.win = ModalDialogWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 360),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        super.init()
        setupUI()
    }

    private func setupUI() {
        win.title = "Add to Archive"
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 520, height: 360))

        func addLabel(_ text: String, x: CGFloat, y: CGFloat, w: CGFloat = 135) {
            let lbl = NSTextField(labelWithString: text)
            lbl.font = NSFont.systemFont(ofSize: 12, weight: .medium)
            lbl.frame = NSRect(x: x, y: y, width: w, height: 20)
            root.addSubview(lbl)
        }

        let baseName: String
        if sources.count == 1 {
            baseName = URL(fileURLWithPath: sources[0]).deletingPathExtension().lastPathComponent
        } else {
            baseName = URL(fileURLWithPath: destDir).lastPathComponent
        }
        let defaultFmt = has7z ? "7z" : "zip"
        let defaultPath = (destDir as NSString).appendingPathComponent("\(baseName).\(defaultFmt)")

        // Header info
        let header = NSTextField(labelWithString: "Compressing \(sources.count) selected item(s)")
        header.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        header.frame = NSRect(x: 20, y: 322, width: 480, height: 22)
        root.addSubview(header)

        // Archive path
        addLabel("Archive:", x: 20, y: 282)
        archivePathField.frame = NSRect(x: 155, y: 280, width: 265, height: 24)
        archivePathField.stringValue = defaultPath
        root.addSubview(archivePathField)

        let browseBtn = NSButton(title: "Browse...", target: self, action: #selector(browseArchive))
        browseBtn.bezelStyle = .rounded
        browseBtn.frame = NSRect(x: 428, y: 278, width: 74, height: 28)
        root.addSubview(browseBtn)

        // Format
        addLabel("Archive format:", x: 20, y: 244)
        formatPopup.frame = NSRect(x: 155, y: 240, width: 170, height: 26)
        formatPopup.addItems(withTitles: ["zip", "tar.gz", "tar.bz2", "tar.xz", "tar", "7z"])
        formatPopup.selectItem(withTitle: defaultFmt)
        formatPopup.target = self
        formatPopup.action = #selector(formatChanged)
        root.addSubview(formatPopup)

        let engineHint = NSTextField(labelWithString: has7z ? "7zz active" : "Native macOS built-in")
        engineHint.font = NSFont.systemFont(ofSize: 11)
        engineHint.textColor = .secondaryLabelColor
        engineHint.frame = NSRect(x: 335, y: 244, width: 165, height: 18)
        root.addSubview(engineHint)

        // Compression level
        addLabel("Compression level:", x: 20, y: 206)
        levelPopup.frame = NSRect(x: 155, y: 202, width: 220, height: 26)
        levelPopup.addItems(withTitles: ["0 - Store", "1 - Fastest", "3 - Fast", "5 - Normal", "7 - Maximum", "9 - Ultra"])
        levelPopup.selectItem(at: 3)
        levelPopup.target = self
        levelPopup.action = #selector(updateMemoryLabel)
        root.addSubview(levelPopup)

        // Split to volumes
        addLabel("Split to volumes:", x: 20, y: 168)
        volumeField.frame = NSRect(x: 155, y: 166, width: 170, height: 24)
        volumeField.placeholderString = "Optional (e.g. 10M, 100M)"
        root.addSubview(volumeField)

        // Password
        addLabel("Password:", x: 20, y: 128)
        passwordField.frame = NSRect(x: 155, y: 126, width: 220, height: 24)
        passwordField.placeholderString = "Optional encryption password"
        root.addSubview(passwordField)

        plainPasswordField.frame = passwordField.frame
        plainPasswordField.placeholderString = "Optional encryption password"
        plainPasswordField.isHidden = true
        root.addSubview(plainPasswordField)

        showPwdCheck.frame = NSRect(x: 385, y: 128, width: 120, height: 20)
        showPwdCheck.target = self
        showPwdCheck.action = #selector(togglePassword)
        root.addSubview(showPwdCheck)

        encryptHeadersCheck.frame = NSRect(x: 155, y: 96, width: 260, height: 20)
        encryptHeadersCheck.isEnabled = (defaultFmt == "7z")
        root.addSubview(encryptHeadersCheck)

        // Memory estimate
        memLabel.font = NSFont.systemFont(ofSize: 11)
        memLabel.textColor = .secondaryLabelColor
        memLabel.frame = NSRect(x: 20, y: 60, width: 480, height: 20)
        root.addSubview(memLabel)
        updateMemoryLabel()

        // Buttons
        let okBtn = NSButton(title: "Create Archive", target: win, action: #selector(ModalDialogWindow.confirmAction))
        okBtn.bezelStyle = .rounded
        okBtn.keyEquivalent = "\r"
        okBtn.frame = NSRect(x: 375, y: 16, width: 125, height: 32)
        root.addSubview(okBtn)

        let cancelBtn = NSButton(title: "Cancel", target: win, action: #selector(ModalDialogWindow.cancelAction))
        cancelBtn.bezelStyle = .rounded
        cancelBtn.keyEquivalent = "\u{1b}"
        cancelBtn.frame = NSRect(x: 280, y: 16, width: 85, height: 32)
        root.addSubview(cancelBtn)

        win.contentView = root
    }

    @objc private func formatChanged() {
        let fmt = formatPopup.titleOfSelectedItem ?? "zip"
        let current = archivePathField.stringValue
        let dir = (current as NSString).deletingLastPathComponent
        let file = (current as NSString).lastPathComponent
        let stem = ArchiveHelpers.stripArchiveExtension(file)
        archivePathField.stringValue = (dir as NSString).appendingPathComponent("\(stem).\(fmt)")
        encryptHeadersCheck.isEnabled = (fmt == "7z")
        updateMemoryLabel()
    }

    @objc private func updateMemoryLabel() {
        let fmt = formatPopup.titleOfSelectedItem ?? "zip"
        let level = selectedLevel()
        let threads = ProcessInfo.processInfo.activeProcessorCount
        let est = ArchiveHelpers.estimateMemoryUsageMB(format: fmt, level: level, threads: threads)
        memLabel.stringValue = "Estimated RAM usage: ~\(est.compressMB) MB compress / ~\(est.decompressMB) MB extract (\(threads) CPU threads)"
    }

    @objc private func togglePassword() {
        let show = (showPwdCheck.state == .on)
        if show {
            plainPasswordField.stringValue = passwordField.stringValue
            passwordField.isHidden = true
            plainPasswordField.isHidden = false
        } else {
            passwordField.stringValue = plainPasswordField.stringValue
            plainPasswordField.isHidden = true
            passwordField.isHidden = false
        }
    }

    @objc private func browseArchive() {
        let panel = NSSavePanel()
        panel.title = "Save Archive As"
        let currentURL = URL(fileURLWithPath: archivePathField.stringValue)
        panel.directoryURL = currentURL.deletingLastPathComponent()
        panel.nameFieldStringValue = currentURL.lastPathComponent
        if panel.runModal() == .OK, let url = panel.url {
            archivePathField.stringValue = url.path
        }
    }

    private func selectedLevel() -> Int {
        let levels = [0, 1, 3, 5, 7, 9]
        let idx = max(0, min(levels.count - 1, levelPopup.indexOfSelectedItem))
        return levels[idx]
    }

    func run(over parent: NSWindow?) -> ArchiveEngine.CreateOptions? {
        guard win.runModal(over: parent) else { return nil }
        let pwd = (showPwdCheck.state == .on) ? plainPasswordField.stringValue : passwordField.stringValue
        return ArchiveEngine.CreateOptions(
            archivePath: archivePathField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines),
            sources: sources,
            format: formatPopup.titleOfSelectedItem ?? "zip",
            level: selectedLevel(),
            password: pwd,
            encryptHeaders: encryptHeadersCheck.state == .on,
            volumeSizeSpec: volumeField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }
}

// MARK: - Extract Archive Dialog

final class ExtractArchiveDialog: NSObject {
    private let win: ModalDialogWindow
    private let destField = NSTextField()
    private let pathModePopup = NSPopUpButton()
    private let overwritePopup = NSPopUpButton()
    private let eliminateDupCheck = NSButton(checkboxWithTitle: "Eliminate duplicated root folder", target: nil, action: nil)
    private let passwordField = NSSecureTextField()
    private let plainPasswordField = NSTextField()
    private let showPwdCheck = NSButton(checkboxWithTitle: "Show", target: nil, action: nil)

    private let archivePath: String
    private let selectedItems: [String]?

    init(archivePath: String, defaultDest: String, selectedItems: [String]?) {
        self.archivePath = archivePath
        self.selectedItems = selectedItems

        self.win = ModalDialogWindow(
            contentRect: NSRect(x: 0, y: 0, width: 500, height: 290),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        super.init()
        setupUI(defaultDest: defaultDest)
    }

    private func setupUI(defaultDest: String) {
        win.title = "Extract Archive"
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 500, height: 290))

        func addLabel(_ text: String, x: CGFloat, y: CGFloat) {
            let lbl = NSTextField(labelWithString: text)
            lbl.font = NSFont.systemFont(ofSize: 12, weight: .medium)
            lbl.frame = NSRect(x: x, y: y, width: 130, height: 20)
            root.addSubview(lbl)
        }

        let name = URL(fileURLWithPath: archivePath).lastPathComponent
        let header = NSTextField(labelWithString: "Extract: \(name)")
        header.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        header.lineBreakMode = .byTruncatingMiddle
        header.frame = NSRect(x: 20, y: 252, width: 460, height: 22)
        root.addSubview(header)

        addLabel("Extract to:", x: 20, y: 212)
        destField.frame = NSRect(x: 150, y: 210, width: 250, height: 24)
        destField.stringValue = defaultDest
        root.addSubview(destField)

        let browseBtn = NSButton(title: "Browse...", target: self, action: #selector(browseDest))
        browseBtn.bezelStyle = .rounded
        browseBtn.frame = NSRect(x: 408, y: 208, width: 74, height: 28)
        root.addSubview(browseBtn)

        addLabel("Path mode:", x: 20, y: 174)
        pathModePopup.frame = NSRect(x: 150, y: 170, width: 200, height: 26)
        pathModePopup.addItems(withTitles: [ArchiveEngine.PathMode.full.rawValue, ArchiveEngine.PathMode.flat.rawValue])
        root.addSubview(pathModePopup)

        addLabel("Overwrite mode:", x: 20, y: 138)
        overwritePopup.frame = NSRect(x: 150, y: 134, width: 200, height: 26)
        overwritePopup.addItems(withTitles: [
            ArchiveEngine.OverwriteMode.overwrite.rawValue,
            ArchiveEngine.OverwriteMode.skip.rawValue,
            ArchiveEngine.OverwriteMode.rename.rawValue
        ])
        root.addSubview(overwritePopup)

        eliminateDupCheck.frame = NSRect(x: 150, y: 102, width: 280, height: 20)
        eliminateDupCheck.state = .on
        root.addSubview(eliminateDupCheck)

        addLabel("Password:", x: 20, y: 66)
        passwordField.frame = NSRect(x: 150, y: 64, width: 245, height: 24)
        passwordField.placeholderString = "Optional password"
        root.addSubview(passwordField)

        plainPasswordField.frame = passwordField.frame
        plainPasswordField.placeholderString = "Optional password"
        plainPasswordField.isHidden = true
        root.addSubview(plainPasswordField)

        showPwdCheck.frame = NSRect(x: 405, y: 66, width: 75, height: 20)
        showPwdCheck.target = self
        showPwdCheck.action = #selector(togglePwd)
        root.addSubview(showPwdCheck)

        let okBtn = NSButton(title: "Extract", target: win, action: #selector(ModalDialogWindow.confirmAction))
        okBtn.bezelStyle = .rounded
        okBtn.keyEquivalent = "\r"
        okBtn.frame = NSRect(x: 380, y: 16, width: 100, height: 32)
        root.addSubview(okBtn)

        let cancelBtn = NSButton(title: "Cancel", target: win, action: #selector(ModalDialogWindow.cancelAction))
        cancelBtn.bezelStyle = .rounded
        cancelBtn.keyEquivalent = "\u{1b}"
        cancelBtn.frame = NSRect(x: 285, y: 16, width: 85, height: 32)
        root.addSubview(cancelBtn)

        win.contentView = root
    }

    @objc private func browseDest() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.directoryURL = URL(fileURLWithPath: destField.stringValue)
        if panel.runModal() == .OK, let url = panel.url {
            destField.stringValue = url.path
        }
    }

    @objc private func togglePwd() {
        let show = (showPwdCheck.state == .on)
        if show {
            plainPasswordField.stringValue = passwordField.stringValue
            passwordField.isHidden = true
            plainPasswordField.isHidden = false
        } else {
            passwordField.stringValue = plainPasswordField.stringValue
            plainPasswordField.isHidden = true
            passwordField.isHidden = false
        }
    }

    func run(over parent: NSWindow?) -> ArchiveEngine.ExtractOptions? {
        guard win.runModal(over: parent) else { return nil }
        let pwd = (showPwdCheck.state == .on) ? plainPasswordField.stringValue : passwordField.stringValue
        let pMode = ArchiveEngine.PathMode(rawValue: pathModePopup.titleOfSelectedItem ?? "") ?? .full
        let oMode = ArchiveEngine.OverwriteMode(rawValue: overwritePopup.titleOfSelectedItem ?? "") ?? .overwrite
        return ArchiveEngine.ExtractOptions(
            archivePath: archivePath,
            destDir: destField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines),
            selectedItems: selectedItems,
            pathMode: pMode,
            overwriteMode: oMode,
            eliminateDuplicateRoot: eliminateDupCheck.state == .on,
            password: pwd
        )
    }
}

// MARK: - Split File Dialog

final class SplitFileDialog: NSObject {
    private let win: ModalDialogWindow
    private let sizePopup = NSComboBox()
    private let destField = NSTextField()

    init(sourceFile: String, defaultDest: String) {
        self.win = ModalDialogWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 190),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        super.init()
        win.title = "Split File"
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 460, height: 190))

        let lbl = NSTextField(labelWithString: "Split: \(URL(fileURLWithPath: sourceFile).lastPathComponent)")
        lbl.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        lbl.frame = NSRect(x: 20, y: 152, width: 420, height: 22)
        root.addSubview(lbl)

        let l1 = NSTextField(labelWithString: "Volume size:")
        l1.frame = NSRect(x: 20, y: 112, width: 110, height: 20)
        root.addSubview(l1)

        sizePopup.frame = NSRect(x: 135, y: 108, width: 180, height: 26)
        sizePopup.addItems(withObjectValues: ["1M", "5M", "10M", "25M", "100M", "500M", "1G"])
        sizePopup.stringValue = "10M"
        root.addSubview(sizePopup)

        let l2 = NSTextField(labelWithString: "Output folder:")
        l2.frame = NSRect(x: 20, y: 72, width: 110, height: 20)
        root.addSubview(l2)

        destField.frame = NSRect(x: 135, y: 70, width: 305, height: 24)
        destField.stringValue = defaultDest
        root.addSubview(destField)

        let okBtn = NSButton(title: "Split", target: win, action: #selector(ModalDialogWindow.confirmAction))
        okBtn.bezelStyle = .rounded
        okBtn.keyEquivalent = "\r"
        okBtn.frame = NSRect(x: 350, y: 16, width: 90, height: 32)
        root.addSubview(okBtn)

        let cancelBtn = NSButton(title: "Cancel", target: win, action: #selector(ModalDialogWindow.cancelAction))
        cancelBtn.bezelStyle = .rounded
        cancelBtn.keyEquivalent = "\u{1b}"
        cancelBtn.frame = NSRect(x: 255, y: 16, width: 85, height: 32)
        root.addSubview(cancelBtn)

        win.contentView = root
    }

    func run(over parent: NSWindow?) -> (chunkBytes: Int64, destDir: String)? {
        guard win.runModal(over: parent) else { return nil }
        guard let bytes = ArchiveHelpers.parseVolumeSize(sizePopup.stringValue), bytes > 0 else { return nil }
        return (bytes, destField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

// MARK: - Text Report + Optional ImageIO Preview Window

final class ReportDialog: NSObject {
    private let win: ModalDialogWindow
    private let reportText: String

    init(title: String, content: String, previewImage: NSImage? = nil) {
        self.reportText = content
        let hasImg = (previewImage != nil)
        let width: CGFloat = hasImg ? 740 : 580
        let height: CGFloat = 420
        self.win = ModalDialogWindow(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        super.init()
        win.title = title

        let root = NSView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        root.autoresizingMask = [.width, .height]

        let textWidth: CGFloat = hasImg ? (width - 260) : (width - 40)
        let scroll = NSScrollView(frame: NSRect(x: 20, y: 60, width: textWidth, height: height - 80))
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        scroll.autoresizingMask = [.width, .height]

        let tv = NSTextView(frame: scroll.bounds)
        tv.isEditable = false
        tv.isSelectable = true
        tv.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        tv.string = content
        tv.autoresizingMask = [.width]
        scroll.documentView = tv
        root.addSubview(scroll)

        if let img = previewImage {
            let box = NSBox(frame: NSRect(x: textWidth + 36, y: 60, width: 204, height: height - 80))
            box.title = "ImageIO Preview"
            box.autoresizingMask = [.minXMargin, .height]

            let imgView = NSImageView(frame: NSRect(x: 10, y: 10, width: 180, height: height - 125))
            imgView.image = img
            imgView.imageScaling = .scaleProportionallyDown
            imgView.autoresizingMask = [.width, .height]
            box.addSubview(imgView)
            root.addSubview(box)
        }

        let copyBtn = NSButton(title: "Copy Report", target: self, action: #selector(copyText))
        copyBtn.bezelStyle = .rounded
        copyBtn.frame = NSRect(x: 20, y: 16, width: 115, height: 32)
        root.addSubview(copyBtn)

        let closeBtn = NSButton(title: "Close", target: win, action: #selector(ModalDialogWindow.confirmAction))
        closeBtn.bezelStyle = .rounded
        closeBtn.keyEquivalent = "\r"
        closeBtn.frame = NSRect(x: width - 110, y: 16, width: 90, height: 32)
        closeBtn.autoresizingMask = [.minXMargin]
        root.addSubview(closeBtn)

        win.contentView = root
    }

    @objc private func copyText() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(reportText, forType: .string)
    }

    func show(over parent: NSWindow?) {
        _ = win.runModal(over: parent)
    }
}
