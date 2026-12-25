import Foundation
import AppKit
import Darwin

// MARK: - Distributed Notification for Single-Instance Activation

extension Notification.Name {
    static let macBoosterActivate = Notification.Name("com.iobit.MacBooster8.Activate")
}

// MARK: - Single-Instance Lock Manager (Swift 6 Safe: O_EXLOCK | O_NONBLOCK)

final class SingleInstanceManager {
    static let shared = SingleInstanceManager()
    private var lockFD: Int32 = -1

    /// Returns true if this process is the primary single instance.
    /// Returns false if another MacBooster 8 instance is already running (and activates it).
    func acquireOrActivateExisting() -> Bool {
        let cacheDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Caches/\(MBConstants.bundleId)", isDirectory: true)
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
            DistributedNotificationCenter.default().post(name: .macBoosterActivate, object: nil)
            let myPID = ProcessInfo.processInfo.processIdentifier
            let running = NSRunningApplication.runningApplications(withBundleIdentifier: MBConstants.bundleId)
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

// MARK: - Merged CLI Mode (Replaces mb8_cli.py & test_suite.py)

enum CLIRunner {
    static func printJSON<T: Encodable>(_ value: T) {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(value), let str = String(data: data, encoding: .utf8) {
            print(str)
        }
    }

    static func printUsage() {
        print("""
        \(MBConstants.appName) v\(MBConstants.appVersion) (Native Swift CLI)
        Usage: MacBooster8 <command> [options]

        Commands:
          --self-test           Run built-in native self-test suite
          status                Run 3-in-1 System Status scan (JSON)
          junk [--clean]        Scan (or safely clean) System Junk
          malware               Scan for Virus & Malware threats
          turbo [--run]         Scan (or run) Turbo Boost tasks
          memory [--clean]      Check (or clean) RAM status
          startup               List macOS Login / LaunchAgents items
          privacy               Scan browser & app privacy traces
          uninstaller           List installed macOS apps & leftovers
          large [path]          Scan Large & Old files (default: ~/)
          duplicates [path]     Scan exact SHA-256 duplicates (default: ~/Downloads)
          photos [path]         Scan visually similar photos via ImageIO dHash
          history               Show recent cleaning & restore history
        """)
    }

    /// Returns an exit code if CLI mode handled the invocation, or nil to launch GUI.
    static func handleIfCLI(args: [String]) -> Int32? {
        let filtered = args.dropFirst().filter { !$0.hasPrefix("-psn_") && $0 != "-NSDocumentRevisionsDebugMode" }
        guard let cmd = filtered.first else { return nil }

        let subArgs = Array(filtered.dropFirst())
        let ignoreSet = AppStore.shared.getIgnoreSet()

        switch cmd {
        case "--help", "-h", "help":
            printUsage()
            return 0

        case "--self-test":
            let res = SelfTests.runAll()
            print(res.report)
            return res.allPassed ? 0 : 1

        case "status":
            printJSON(SystemEngine.scanSystemStatus(ignoreSet: ignoreSet))
            return 0

        case "junk":
            let scan = SystemEngine.scanSystemJunk(ignoreSet: ignoreSet)
            if subArgs.contains("--clean") {
                let paths = scan.categories.flatMap { $0.items.map { $0.path } }
                let safe = AppStore.shared.getSettings().safeTrash
                let res = SystemEngine.safeRemoveItems(paths: paths, module: "junk", store: AppStore.shared, permanent: !safe)
                printJSON(res)
            } else {
                printJSON(scan)
            }
            return 0

        case "malware":
            printJSON(SystemEngine.scanMalwareAndVirus(ignoreSet: ignoreSet))
            return 0

        case "turbo":
            if subArgs.contains("--run") {
                let scan = SystemEngine.scanTurboBoost()
                let ids = scan.tasks.map { $0.id }
                printJSON(SystemEngine.runTurboBoost(taskIds: ids))
            } else {
                printJSON(SystemEngine.scanTurboBoost())
            }
            return 0

        case "memory":
            if subArgs.contains("--clean") {
                printJSON(SystemEngine.cleanMemory())
            } else {
                printJSON(SystemEngine.getMemoryStatus())
            }
            return 0

        case "startup":
            printJSON(SystemEngine.scanStartupItems())
            return 0

        case "privacy":
            printJSON(SystemEngine.scanPrivacy(ignoreSet: ignoreSet))
            return 0

        case "uninstaller":
            printJSON(SystemEngine.scanUninstaller())
            return 0

        case "large":
            let target = subArgs.first ?? FileManager.default.homeDirectoryForCurrentUser.path
            printJSON(SystemEngine.scanLargeOldFiles(paths: [target], minMB: 50, minDays: 0, ignoreSet: ignoreSet))
            return 0

        case "duplicates":
            let target = subArgs.first ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads").path
            printJSON(DuplicateEngine.scanDuplicates(paths: [target], minSizeBytes: 1024, ignoreSet: ignoreSet))
            return 0

        case "photos":
            let target = subArgs.first ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Pictures").path
            printJSON(DuplicateEngine.findSimilarPhotos(paths: [target], similarityThreshold: 88.0))
            return 0

        case "history":
            printJSON(AppStore.shared.listActions(limit: 50))
            return 0

        default:
            return nil
        }
    }
}

// MARK: - AppKit Application Delegate

final class MacBoosterAppDelegate: NSObject, NSApplicationDelegate {
    private var mainController: MainWindowController?
    private var activationObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let controller = MainWindowController()
        mainController = controller
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
        NSApp.activate()

        activationObserver = DistributedNotificationCenter.default().addObserver(
            forName: .macBoosterActivate,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let win = self?.mainController?.window else { return }
            if win.isMiniaturized { win.deminiaturize(nil) }
            win.makeKeyAndOrderFront(nil)
            NSApp.activate()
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
        ProcessRunner.terminateAll()
        SingleInstanceManager.shared.release()
    }
}

// MARK: - Entry Point

if let cliExitCode = CLIRunner.handleIfCLI(args: CommandLine.arguments) {
    exit(cliExitCode)
}

if !SingleInstanceManager.shared.acquireOrActivateExisting() {
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = MacBoosterAppDelegate()
app.delegate = delegate
app.run()
