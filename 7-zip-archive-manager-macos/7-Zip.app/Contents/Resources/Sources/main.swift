import Foundation
import AppKit
import Darwin

// MARK: - CLI Argument Parsing

struct ParsedCLIArgs {
    let isSelfTest: Bool
    let actionFlag: String?
    let actionPaths: [String]
}

func parseCLIArgs(_ args: [String]) -> ParsedCLIArgs {
    var isSelfTest = false
    var actionFlag: String? = nil
    var actionPaths: [String] = []

    for arg in args {
        if arg == "--self-test" {
            isSelfTest = true
        } else if arg.hasPrefix("-psn_") {
            continue // Ignore macOS LaunchServices process serial number
        } else if ["--add", "--quick-7z", "--extract-here", "--context-menu"].contains(arg) {
            actionFlag = arg
        } else if !arg.hasPrefix("-") {
            actionPaths.append(arg)
        }
    }
    return ParsedCLIArgs(isSelfTest: isSelfTest, actionFlag: actionFlag, actionPaths: actionPaths)
}

let parsedCLI = parseCLIArgs(Array(CommandLine.arguments.dropFirst()))

// MARK: - CLI Self-Test Fast Path (Runs Headlessly Before Launching GUI)

if parsedCLI.isSelfTest {
    let result = SelfTests.runAll()
    print(result.report)
    exit(result.allPassed ? 0 : 1)
}

// MARK: - Single-Instance Lock & Native IPC (Zero External Dependencies)

struct IPCRequest: Codable {
    let flag: String?
    let paths: [String]
    let timestamp: TimeInterval
}

final class SingleInstanceManager: NSObject {
    static let shared = SingleInstanceManager()
    static let notificationName = Notification.Name("com.local.sevenzip.mac.OpenRequest")

    private var lockFD: Int32 = -1
    private var requestHandler: ((IPCRequest) -> Void)?

    private var ipcDir: URL {
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Caches/com.local.sevenzip.mac", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var lockFilePath: String {
        ipcDir.appendingPathComponent("instance.lock").path
    }

    /// Acquires the exclusive single-instance lock.
    /// If another instance is already running, forwards the request via DistributedNotificationCenter and exits immediately.
    func acquireOrForward(flag: String?, paths: [String]) {
        let fd = Darwin.open(lockFilePath, O_CREAT | O_RDWR | O_EXLOCK | O_NONBLOCK, S_IRUSR | S_IWUSR)
        if fd >= 0 {
            // We are the primary single instance — hold lockFD open until exit
            lockFD = fd
            _ = Darwin.ftruncate(fd, 0)
            _ = Darwin.lseek(fd, 0, SEEK_SET)
            let pidStr = "\(getpid())\n"
            pidStr.withCString { ptr in
                _ = Darwin.write(fd, ptr, strlen(ptr))
            }
            return
        }

        // Only forward if another instance holds the exclusive lock; otherwise proceed safely
        guard errno == EWOULDBLOCK || errno == EAGAIN else { return }

        // Another instance holds the lock — read its PID, forward the request, activate it, and exit cleanly
        var existingPID: pid_t = 0
        if let pidText = try? String(contentsOfFile: lockFilePath, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines),
           let parsed = Int32(pidText), parsed > 0 {
            existingPID = parsed
        }

        let reqFile = ipcDir.appendingPathComponent("ipc_\(UUID().uuidString).json")
        let payload = IPCRequest(flag: flag, paths: paths, timestamp: Date().timeIntervalSince1970)
        if let data = try? JSONEncoder().encode(payload) {
            try? data.write(to: reqFile, options: .atomic)
        }

        DistributedNotificationCenter.default().postNotificationName(
            Self.notificationName,
            object: reqFile.path,
            userInfo: nil,
            deliverImmediately: true
        )

        if existingPID > 0, let running = NSRunningApplication(processIdentifier: existingPID) {
            _ = running.activate(options: [])
        } else {
            for app in NSRunningApplication.runningApplications(withBundleIdentifier: "com.local.sevenzip.mac") {
                if app.processIdentifier != getpid() {
                    _ = app.activate(options: [])
                    break
                }
            }
        }

        // Briefly pump the runloop so DistributedNotificationCenter flushes the message before exit
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.08))
        exit(0)
    }

    func startListening(handler: @escaping (IPCRequest) -> Void) {
        self.requestHandler = handler
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(handleDistributedNotification(_:)),
            name: Self.notificationName,
            object: nil,
            suspensionBehavior: .deliverImmediately
        )
    }

    @objc private func handleDistributedNotification(_ notification: Notification) {
        guard let reqPath = notification.object as? String else { return }
        let url = URL(fileURLWithPath: reqPath)
        defer { try? FileManager.default.removeItem(at: url) }
        guard let data = try? Data(contentsOf: url),
              let req = try? JSONDecoder().decode(IPCRequest.self, from: data) else {
            return
        }
        DispatchQueue.main.async {
            self.requestHandler?(req)
        }
    }

    func cleanupStaleIPCFiles() {
        let fm = FileManager.default
        if let items = try? fm.contentsOfDirectory(at: ipcDir, includingPropertiesForKeys: nil) {
            for item in items where item.lastPathComponent.hasPrefix("ipc_") && item.pathExtension == "json" {
                try? fm.removeItem(at: item)
            }
        }
    }
}

// Enforce single instance BEFORE starting NSApplication (prevents extra Dock icons or windows)
SingleInstanceManager.shared.acquireOrForward(flag: parsedCLI.actionFlag, paths: parsedCLI.actionPaths)

// MARK: - Application Delegate

final class SevenZipAppDelegate: NSObject, NSApplicationDelegate {
    var mainController: MainWindowController?
    private var pendingOpenURLs: [URL] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)

        let actionFlag = parsedCLI.actionFlag
        let actionPaths = parsedCLI.actionPaths
        var initialPath: String? = nil

        if actionFlag == nil, let first = actionPaths.first {
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: first, isDirectory: &isDir) {
                if isDir.boolValue {
                    initialPath = first
                } else {
                    initialPath = URL(fileURLWithPath: first).deletingLastPathComponent().path
                }
            }
        }

        let controller = MainWindowController(initialPath: initialPath)
        self.mainController = controller
        NSApp.mainMenu = controller.buildMainMenu()
        controller.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)

        SingleInstanceManager.shared.startListening { [weak self] req in
            self?.mainController?.handleIncomingRequest(flag: req.flag, paths: req.paths)
        }

        if let flag = actionFlag, !actionPaths.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                controller.handleCLIAction(flag: flag, paths: actionPaths)
            }
        } else if let first = actionPaths.first, ArchiveHelpers.isArchiveFile(first) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                controller.activePanel.openArchive(at: first)
            }
        }

        if !pendingOpenURLs.isEmpty {
            let urls = pendingOpenURLs
            pendingOpenURLs.removeAll()
            handleOpenURLs(urls)
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if mainController == nil {
            pendingOpenURLs.append(contentsOf: urls)
            return
        }
        handleOpenURLs(urls)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let win = mainController?.window {
            if win.isMiniaturized { win.deminiaturize(nil) }
            win.makeKeyAndOrderFront(nil)
        }
        NSApp.activate(ignoringOtherApps: true)
        return true
    }

    private func handleOpenURLs(_ urls: [URL]) {
        guard let controller = mainController, !urls.isEmpty else { return }
        controller.handleIncomingRequest(flag: nil, paths: urls.map { $0.path })
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if NSApp.modalWindow != nil {
            NSApp.stopModal(withCode: .abort)
        }
        ProcessRunner.terminateAll()
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        ProcessRunner.terminateAll()
        SingleInstanceManager.shared.cleanupStaleIPCFiles()
        // Clean up temporary archive preview directories on exit
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory
        if let items = try? fm.contentsOfDirectory(at: tmp, includingPropertiesForKeys: nil) {
            for item in items where item.lastPathComponent.hasPrefix("7zip_preview_") || item.lastPathComponent.hasPrefix("7zip_stage_") {
                try? fm.removeItem(at: item)
            }
        }
        exit(0)
    }
}

// MARK: - Entry Point

let app = NSApplication.shared
let delegate = SevenZipAppDelegate()
app.delegate = delegate
app.run()
