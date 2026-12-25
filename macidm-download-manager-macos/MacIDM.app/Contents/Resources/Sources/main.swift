import Foundation
import AppKit
import Darwin

// MARK: - Single-Instance Lock Manager (Swift 6 Safe: O_EXLOCK | O_NONBLOCK)

extension Notification.Name {
    static let macIDMActivate = Notification.Name("com.macidm.downloadmanager.Activate")
}

final class SingleInstanceManager {
    static let shared = SingleInstanceManager()
    private var lockFD: Int32 = -1

    func acquireOrActivateExisting() -> Bool {
        let cacheDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Caches/\(IDMConstants.bundleId)", isDirectory: true)
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        let lockPath = cacheDir.appendingPathComponent("instance.lock").path

        let fd = Darwin.open(lockPath, O_CREAT | O_RDWR | O_EXLOCK | O_NONBLOCK, S_IRUSR | S_IWUSR)
        if fd >= 0 {
            lockFD = fd
            let pidStr = "\(ProcessInfo.processInfo.processIdentifier)\n"
            _ = ftruncate(fd, 0)
            _ = pidStr.withCString { Darwin.write(fd, $0, strlen($0)) }
            return true
        }

        if errno == EWOULDBLOCK || errno == EAGAIN {
            DistributedNotificationCenter.default().post(name: .macIDMActivate, object: nil)
            let myPID = ProcessInfo.processInfo.processIdentifier
            let running = NSRunningApplication.runningApplications(withBundleIdentifier: IDMConstants.bundleId)
            for app in running where app.processIdentifier != myPID {
                app.activate(options: [])
            }
            return false
        }

        return true
    }

    func release() {
        if lockFD >= 0 {
            Darwin.close(lockFD)
            lockFD = -1
        }
    }
}

// MARK: - AppKit Application Delegate

final class MacIDMAppDelegate: NSObject, NSApplicationDelegate {
    private var storage: AppStorage!
    private var manager: DownloadManager!
    private var scheduler: QueueScheduler!
    private var mainController: MainWindowController?
    private var pendingExternalURL: URL?
    private var activationObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        storage = AppStorage.shared
        storage.recoverInterruptedDownloads()
        manager = DownloadManager(storage: storage)
        scheduler = QueueScheduler(storage: storage, manager: manager)

        let controller = MainWindowController(storage: storage, manager: manager, scheduler: scheduler)
        mainController = controller
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
        if let pending = pendingExternalURL {
            pendingExternalURL = nil
            handleIncomingURL(pending)
        }

        activationObserver = DistributedNotificationCenter.default().addObserver(
            forName: .macIDMActivate,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let win = self?.mainController?.window else { return }
            if win.isMiniaturized { win.deminiaturize(nil) }
            win.makeKeyAndOrderFront(nil)
            NSApp.activate()
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let first = urls.first else { return }
        if mainController == nil {
            pendingExternalURL = first
        } else {
            handleIncomingURL(first)
        }
    }

    private func handleIncomingURL(_ url: URL) {
        let src = url.isFileURL ? url.path : url.absoluteString
        if IDMConstants.isTorrentSource(src) {
            NSApp.activate()
            mainController?.window?.makeKeyAndOrderFront(nil)
            mainController?.openExternalTorrentOrMagnet(src)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let win = mainController?.window {
            if win.isMiniaturized { win.deminiaturize(nil) }
            win.makeKeyAndOrderFront(nil)
            NSApp.activate()
        }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let obs = activationObserver {
            DistributedNotificationCenter.default().removeObserver(obs)
            activationObserver = nil
        }
        scheduler?.shutdown()
        manager?.stopAll()
        SingleInstanceManager.shared.release()
    }
}

// MARK: - Entry Point

if !SingleInstanceManager.shared.acquireOrActivateExisting() {
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = MacIDMAppDelegate()
app.delegate = delegate
app.run()
